import Foundation

/// Unknown is not a recovery. Keep the current outage open until a positive
/// reachable notification, including when the observations span two blocks.
struct AvailabilityEpisodes: Sendable {
    enum Change { case lost, recovered }
    private(set) var offline = 0
    private(set) var recoveries = 0

    @discardableResult
    mutating func observe(_ state: String?) -> Change? {
        if state == "unreachable", offline == recoveries {
            offline += 1
            return .lost
        }
        if state == "reachable", offline > recoveries {
            recoveries += 1
            return .recovered
        }
        return nil
    }
}

/// Separate observations. A counter update, a drop in uptime and a reachability
/// notification can refer to the same incident, and must never be added up.
struct ActivityCounts: Decodable, Sendable, Equatable {
    enum CodingKeys: String, CodingKey {
        case counterRises = "reboot_counter_rises", counterFalls = "reboot_counter_falls"
        case uptimeDrops = "uptime_drops", switches = "on_off_changes"
        case deviceEvents = "device_events", invalidations
    }
    var counterRises = 0, counterFalls = 0, uptimeDrops = 0
    var switches = 0, deviceEvents = 0, invalidations = 0

    var json: [String: Int] {
        ["reboot_counter_rises": counterRises, "reboot_counter_falls": counterFalls,
         "uptime_drops": uptimeDrops, "on_off_changes": switches,
         "device_events": deviceEvents, "invalidations": invalidations]
    }
}

struct ActivitySignal: Identifiable, Sendable {
    enum Kind: String, Sendable {
        case online = "在线", offline = "离线", unknown = "连接未知"
        case rise = "重启计数增加", fall = "重启计数下降", uptime = "运行时长回退"
        case power = "开关变化", invalid = "读数不可用", event = "设备事件"
    }

    let item: TraceEntry
    let kind: Kind
    var id: Int { item.sequence }

    var description: String {
        if let channel = item.channel {
            if kind == .invalid { return "\(channel.label) 不可用" }
            return "EP \(channel.endpoint) · \(kind.rawValue) · \(channel.text(item.value))"
        }
        if let endpoint = item.endpoint, let cluster = item.cluster, let event = item.event {
            return "EP \(endpoint) · 集群 \(cluster) · 事件 \(event)"
        }
        return kind.rawValue
    }
}

struct ActivityDetector: Sendable {
    private var previous: [TraceChannel: Double] = [:]
    private(set) var counts = ActivityCounts()

    mutating func observe(_ item: TraceEntry) -> ActivitySignal.Kind? {
        if item.kind == "availability" {
            if item.state == "unreachable" {
                previous.removeAll()
                return .offline
            }
            return item.state == "reachable" ? .online : .unknown
        }
        if item.kind == "event" {
            counts.deviceEvents += 1
            return .event
        }
        guard let channel = item.channel else { return nil }
        guard let value = item.value else {
            previous[channel] = nil
            counts.invalidations += 1
            return .invalid
        }
        if channel.key == "on", item.kind == "change" {
            counts.switches += 1
            return .power
        }
        guard channel.key == "reboots" || channel.key == "uptime_s" else { return nil }
        let old = previous.updateValue(value, forKey: channel)
        guard item.kind == "change", let old, old != value else { return nil }
        if channel.key == "reboots" {
            if value > old {
                counts.counterRises += 1
                return .rise
            }
            counts.counterFalls += 1
            return .fall
        }
        if value < old {
            counts.uptimeDrops += 1
            return .uptime
        }
        return nil
    }

    static func summarize(_ events: [TraceEntry]) -> ActivityCounts {
        var detector = ActivityDetector()
        for event in events { _ = detector.observe(event) }
        return detector.counts
    }
}

struct TraceActivity: Sendable {
    let counts: ActivityCounts
    let signals: [ActivitySignal]

    init(_ events: [TraceEntry]) {
        var detector = ActivityDetector()
        signals = events.compactMap { event in
            detector.observe(event).map { ActivitySignal(item: event, kind: $0) }
        }
        counts = detector.counts
    }
}
