import Foundation

/// An offline review of the whole recording, including entries that no longer
/// fit in the live ring. Never embed the source file or absolute timestamps.
enum ActivityReport {
    private struct Bucket: Encodable {
        var total = 0, changes = 0, initial = 0, invalid = 0, connections = 0, device = 0
        var rises = 0, falls = 0, drops = 0, power = 0, offline = 0, recovery = 0
        var first: String?
        var last: String?
    }

    private struct Marker: Encodable {
        let sequence: String
        let offset: Int
        let category: String
        let label: String
        let endpoint: UInt16?
    }

    private struct Payload: Encodable {
        let status: String
        let duration: Int?
        let clockWarning: Bool
        let records: Int
        let missing: Int
        let bins: [Bucket]
        let signalCount: Int
        let markers: [Marker]
    }

    static func html(archive: WatchArchive) throws -> String {
        let stats = archive.stats
        let status = stats.end?.title ?? "尚无结束标记，仅读取完整批次"
        return try make(events: archive.events, captured: stats.capturedMS, missing: stats.skipped,
                        clockWarning: stats.clockWarning, status: status)
    }

    static func html(trace: WatchTrace) throws -> String {
        try trace.validate()
        return try make(events: trace.events, captured: trace.capturedMS, missing: trace.unavailablePrefix,
                        clockWarning: trace.clockReversed, status: trace.archiveRange == nil ? "回放快照" : "归档片段")
    }

    private static func make(events: [TraceEntry], captured: Int, missing: Int,
                             clockWarning: Bool, status: String) throws -> String {
        guard let start = events.first?.timeMS else { throw MatterError.invalidArgument("没有可汇总的记录") }
        // Use sequence order when wall time has regressed or all entries are simultaneous.
        let duration = !clockWarning && captured > start ? captured - start : nil
        let extent = duration.map { $0 + 1 } ?? events.count
        var bins = Array(repeating: Bucket(), count: min(96, extent))
        var detector = ActivityDetector()
        var markers = [Marker]()
        var signalCount = 0
        var episodes = AvailabilityEpisodes()
        for (i, event) in events.enumerated() {
            if i.isMultiple(of: 512) { try Task.checkCancellation() }
            let offset = duration == nil ? i : event.timeMS - start
            let index = offset * bins.count / extent
            guard bins.indices.contains(index) else { throw MatterError.invalidArgument("归档时间范围无效") }
            if bins[index].first == nil { bins[index].first = String(event.sequence) }
            bins[index].last = String(event.sequence)
            bins[index].total += 1
            switch event.kind {
            case "initial": bins[index].initial += 1
            case "change":
                if event.value == nil { bins[index].invalid += 1 } else { bins[index].changes += 1 }
            case "availability": bins[index].connections += 1
            case "event": bins[index].device += 1
            default: break
            }
            guard let kind = detector.observe(event) else { continue }
            let category: String
            switch kind {
            case .rise: category = "restart"; bins[index].rises += 1
            case .fall: category = "restart"; bins[index].falls += 1
            case .uptime: category = "restart"; bins[index].drops += 1
            case .power: category = "power"; bins[index].power += 1
            case .offline, .online, .unknown:
                category = "state"
                switch episodes.observe(event.state) {
                case .lost: bins[index].offline += 1
                case .recovered: bins[index].recovery += 1
                case nil: break
                }
            case .invalid, .event: category = "other"
            }
            signalCount += 1
            if markers.count == 1024 { markers.removeFirst(512) }
            markers.append(Marker(sequence: String(event.sequence), offset: offset, category: category,
                                  label: kind.rawValue, endpoint: event.endpoint))
        }
        let payload = Payload(status: status, duration: duration, clockWarning: clockWarning,
                              records: events.count, missing: missing, bins: bins,
                              signalCount: signalCount, markers: Array(markers.suffix(512).reversed()))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(payload), as: UTF8.self)
        guard !json.contains("<"), !json.contains(">"), !json.contains("&") else {
            throw MatterError.invalidArgument("活动报告含意外文本")
        }
        return activityHTML.replacingOccurrences(of: "/*ACTIVITY_DATA*/", with: json)
    }
}
