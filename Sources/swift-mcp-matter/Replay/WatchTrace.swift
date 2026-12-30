import Foundation

/// Receipt time on this Mac. An ISO string rounded to seconds cannot separate fast changes.
extension Date {
    var epochMS: Int { Int((timeIntervalSince1970 * 1000).rounded()) }
    init(epochMS: Int) { self.init(timeIntervalSince1970: Double(epochMS) / 1000) }
}

struct TraceChannel: Hashable, Identifiable, Sendable {
    let endpoint: UInt16
    let key: String
    var id: String { "\(endpoint)/\(key)" }
    var spec: MeasurementSpec? { MeasurementSpec.all.first { $0.key == key } }
    var label: String { "EP \(endpoint) · \(spec?.label ?? key)" }
    var unit: String { spec?.unit ?? "" }
    var isFlag: Bool { spec?.isBoolean == true }

    static func collect(_ entries: [TraceEntry]) -> [TraceChannel] {
        Set(entries.lazy.compactMap(\.channel)).sorted {
            $0.endpoint == $1.endpoint ? $0.key < $1.key : $0.endpoint < $1.endpoint
        }
    }

    func text(_ value: Double?) -> String {
        guard let value else { return "不可用" }
        if isFlag { return value == 1 ? "开" : "关" }
        if key == "energy_kwh" { return value.formatted(.number.precision(.fractionLength(0...6))) + unit }
        return Reading.number(value).text + unit
    }
}

/// Portable data only. No labels supplied by users, controller IDs, or raw Matter payloads.
struct TraceEntry: Codable, Sendable, Identifiable, Equatable {
    let sequence: Int
    let timeMS: Int
    let kind: String
    let endpoint: UInt16?
    let key: String?
    let value: Double?
    let state: String?
    let cluster: UInt32?
    let event: UInt32?

    var id: Int { sequence }
    var date: Date { Date(epochMS: timeMS) }
    var channel: TraceChannel? {
        guard let endpoint, let key else { return nil }
        return .init(endpoint: endpoint, key: key)
    }

    init(_ item: WatchEvent) {
        sequence = item.id
        timeMS = item.date.epochMS
        kind = item.kind
        endpoint = item.path?.endpoint
        key = item.kind == "event" ? nil : item.path.flatMap(MeasurementSpec.find)?.key
        value = item.value?.number ?? item.value?.flag.map { $0 ? 1 : 0 }
        state = kind == "availability" ? item.detail : nil
        cluster = kind == "event" ? item.path?.cluster : nil
        event = kind == "event" ? item.path?.attribute : nil
    }

    var valid: Bool {
        guard (0...WatchTrace.maxTime).contains(timeMS), endpoint != UInt16.max else { return false }
        switch kind {
        case "availability":
            return ["unknown", "reachable", "unreachable"].contains(state) &&
                endpoint == nil && key == nil && value == nil && cluster == nil && event == nil
        case "event":
            return endpoint != nil && event != nil && cluster != nil && key == nil && value == nil && state == nil
        case "initial", "change":
            guard let spec = channel?.spec, cluster == nil, event == nil, state == nil else { return false }
            guard let value else { return kind == "change" }
            return spec.acceptsNormalized(value)
        default: return false
        }
    }
}

struct WatchTrace: Codable, Sendable {
    struct ArchiveRange: Codable, Sendable {
        let first: Int
        let last: Int
    }
    static let capacity = 16_384
    static let maxTime = 253_402_300_799_999
    let format: Int
    let startedMS: Int
    let capturedMS: Int
    let evicted: Int
    let events: [TraceEntry]
    // Keep original sequence numbers on export. Entries before a selected
    // slice may still be available in its archive.
    let archiveRange: ArchiveRange?
    var unavailablePrefix: Int { archiveRange.map { $0.first - 1 } ?? evicted }
    // A clock regression can occur in an unchanged report or in an evicted
    // part of the ring. Retain the warning even if the visible times look sorted.
    private let clockWarning: Bool?

    init(startedMS: Int, capturedMS: Int, evicted: Int, events: [TraceEntry], clockWarning: Bool = false,
         archiveRange: ArchiveRange? = nil) {
        self.format = 1
        self.startedMS = startedMS
        self.capturedMS = capturedMS
        self.evicted = evicted
        self.events = events
        self.archiveRange = archiveRange
        self.clockWarning = clockWarning ? true : nil
    }

    var channels: [TraceChannel] { TraceChannel.collect(events) }

    var clockReversed: Bool {
        if clockWarning == true { return true }
        var previous = startedMS
        for entry in events {
            if entry.timeMS < previous { return true }
            previous = entry.timeMS
        }
        return capturedMS < previous
    }

    func validate() throws {
        guard format == 1, events.count <= Self.capacity, (0...Self.maxTime).contains(startedMS),
              (0...Self.maxTime).contains(capturedMS), (0...Int.max - Self.capacity).contains(evicted),
              events.enumerated().allSatisfy({ $0.element.sequence == evicted + $0.offset + 1 && $0.element.valid }) else {
            throw MatterError.invalidArgument("回放版本、序号或测量值无效。请导出同一次订阅的完整保留段。")
        }
        if let range = archiveRange {
            guard !events.isEmpty, range.first > 0, range.first <= evicted + 1,
                  range.last >= evicted + events.count, range.last <= Int.max - Self.capacity,
                  range.last - range.first < ArchiveStats.maxEvents else {
                throw MatterError.invalidArgument("归档片段超出原始序号范围")
            }
        }
    }

    var text: String {
        get throws {
            try validate()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return String(decoding: try encoder.encode(self), as: UTF8.self)
        }
    }

    static func load(_ url: URL) throws -> WatchTrace {
        let result: WatchTrace
        do { result = try PrivateLabFiles.read(Self.self, at: url, limit: 8 * 1024 * 1024) }
        catch { throw MatterError.invalidArgument("无法读取回放。请选择不超过 8 MiB 的 Matter Desk 回放 JSON 文件。") }
        try result.validate()
        return result
    }

    var summary: [String: Any] {
        let counts = Dictionary(grouping: events, by: \.kind).mapValues(\.count)
        var episodes = AvailabilityEpisodes()
        for item in events where item.kind == "availability" { episodes.observe(item.state) }
        let byChannel = Dictionary(grouping: events, by: \.channel)
        let stats = channels.map { ch -> [String: Any] in
            let rows = byChannel[ch] ?? []
            return ["endpoint": ch.endpoint, "key": ch.key, "changes": rows.filter { $0.kind == "change" && $0.value != nil }.count,
                    "unavailable": rows.filter { $0.value == nil }.count]
        }
        var data: [String: Any] = ["format": format, "started_ms": startedMS, "captured_ms": capturedMS, "evicted": unavailablePrefix,
                "retained": events.count, "clock_reversed": clockReversed, "counts": counts, "channels": stats,
                "offline_events": episodes.offline, "recoveries": episodes.recoveries,
                "activity": ActivityDetector.summarize(events).json]
        if let archiveRange {
            data["archive_first"] = archiveRange.first
            data["archive_last"] = archiveRange.last
            data["first_sequence"] = evicted + 1
            data["last_sequence"] = evicted + events.count
        }
        return data
    }
}
