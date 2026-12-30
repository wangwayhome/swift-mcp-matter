import Foundation

struct WatchHealth: Sendable, Decodable {
    enum CodingKeys: String, CodingKey {
        case startedMS = "started_ms", lastReportMS = "last_report_ms", lastChangeMS = "last_change_ms"
        case state, reports, changes, latest, recoveries, activity, offlineEvents = "offline_events"
        case unavailableSinceMS = "unavailable_since_ms", longestReportGapMS = "longest_report_gap_ms"
        case clockReversed = "clock_reversed"
    }
    let startedMS: Int
    var lastReportMS: Int?
    var lastChangeMS: Int?
    var state = "unknown"
    var reports = 0
    var changes = 0
    var offlineEvents = 0
    var recoveries = 0
    var unavailableSinceMS: Int?
    var longestReportGapMS = 0
    var clockReversed = false
    var latest = 0
    // Absent on a 1.1 desktop. Do not turn missing counters into measured zeros.
    var activity: ActivityCounts? = ActivityCounts()
    var retained: Int { min(latest, WatchTrace.capacity) }
    var evicted: Int { latest - retained }

    var json: [String: Any] {
        ["started_ms": startedMS, "last_report_ms": lastReportMS as Any,
         "last_change_ms": lastChangeMS as Any, "state": state, "reports": reports, "changes": changes,
         "offline_events": offlineEvents, "recoveries": recoveries,
         "unavailable_since_ms": unavailableSinceMS as Any, "longest_report_gap_ms": longestReportGapMS,
         "clock_reversed": clockReversed, "latest": latest, "retained": retained, "evicted": evicted,
         "capacity": WatchTrace.capacity, "activity": activity?.json as Any]
    }
}

struct TimelinePage: Sendable, Codable {
    private(set) var format = 1
    let startedMS: Int
    let capturedMS: Int
    let clockWarning: Bool
    let evicted: Int
    let through: Int
    let next: Int
    let gap: Bool
    let events: [TraceEntry]
    let complete: Bool

    func text(watchID: String) throws -> String {
        struct Reply: Encodable { let watch_id: String; let page: TimelinePage }
        return String(decoding: try JSONEncoder().encode(Reply(watch_id: watchID, page: self)), as: UTF8.self)
    }
}

/// Accessed only under the device delegate's lock. The UI gets a small copy of
/// recent events. The longer ring is never copied for a normal status refresh.
struct WatchJournal {
    private(set) var recent = EventBuffer()
    private(set) var health: WatchHealth
    private var slots: [TraceEntry] = []
    private var activity = ActivityDetector()
    private var episodes = AvailabilityEpisodes()
    private var lastTime: Int

    init(started: Date = Date()) {
        health = WatchHealth(startedMS: started.epochMS)
        lastTime = started.epochMS
    }

    private mutating func observeTime(_ date: Date) {
        if date.epochMS < lastTime { health.clockReversed = true }
        lastTime = date.epochMS
    }

    mutating func received(at date: Date = Date()) {
        observeTime(date)
        if let previous = health.lastReportMS {
            health.longestReportGapMS = max(health.longestReportGapMS, date.epochMS - previous)
        }
        health.lastReportMS = date.epochMS
        health.reports += 1
    }

    mutating func updateState(_ state: String, at date: Date = Date()) {
        guard health.state != state else { return }
        health.state = state
        switch episodes.observe(state) {
        case .lost: health.unavailableSinceMS = date.epochMS
        case .recovered: health.unavailableSinceMS = nil
        case nil: break
        }
        health.offlineEvents = episodes.offline
        health.recoveries = episodes.recoveries
        recent.updateState(state, at: date)
        appendLatest()
    }

    mutating func report(_ key: AttributeKey, raw: Any?, at date: Date = Date()) {
        recent.report(key, raw: raw, at: date)
        appendLatest()
    }

    mutating func event(_ key: AttributeKey, at date: Date = Date()) {
        recent.add("event", MatterNames.cluster(key.cluster), path: key, at: date)
        appendLatest()
    }

    private mutating func appendLatest() {
        guard recent.sequence > health.latest, let event = recent.events.last else { return }
        observeTime(event.date)
        health.latest = event.id
        if event.kind == "change", event.value != nil {
            health.lastChangeMS = event.date.epochMS
            health.changes += 1
        }
        let item = TraceEntry(event)
        _ = activity.observe(item)
        health.activity = activity.counts
        if slots.count < WatchTrace.capacity {
            slots.append(item)
        } else {
            slots[(event.id - 1) % WatchTrace.capacity] = item
        }
    }

    private func entries(after: Int, through: Int) -> [TraceEntry] {
        guard through > after else { return [] }
        return (after..<through).map { slots[$0 % WatchTrace.capacity] }
    }

    func trace(at date: Date = Date()) -> WatchTrace {
        .init(startedMS: health.startedMS, capturedMS: date.epochMS, evicted: health.evicted,
              events: entries(after: health.evicted, through: health.latest),
              clockWarning: health.clockReversed || date.epochMS < lastTime)
    }

    /// A caller can pin the upper cursor across multiple pages while new data arrives.
    /// If the ring overtakes that caller, report the missing span, never stitch two chunks.
    func page(after: Int, through requested: Int?, limit: Int, at date: Date = Date()) throws -> TimelinePage {
        let end = requested ?? health.latest
        guard (0...health.latest).contains(end), (0...end).contains(after), (1...512).contains(limit) else {
            throw MatterError.invalidArgument("回放游标不在本次订阅范围内，请核对 watch_id、after、through 与 limit")
        }
        let first = max(after, health.evicted)
        let next = first >= end ? end : first + min(limit, end - first)
        return TimelinePage(startedMS: health.startedMS, capturedMS: date.epochMS,
                            clockWarning: health.clockReversed || date.epochMS < lastTime, evicted: health.evicted,
                            through: end, next: next, gap: after < health.evicted,
                            events: entries(after: first, through: next), complete: next == end)
    }
}
