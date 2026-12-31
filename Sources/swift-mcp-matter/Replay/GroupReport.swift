import Foundation

/// All tracks use the same half-open grid. Load one device at a time and
/// stop at its frozen high-water mark even if the user is still recording.
enum GroupReport {
    struct Bin: Encodable, Sendable {
        var records = 0, changes = 0, offline = 0, recoveries = 0
        var switches = 0, events = 0, invalid = 0, rises = 0, drops = 0
        var first: String?
        var last: String?
    }

    struct Line: Encodable, Sendable {
        let sample: Int
        let status: String
        let parts: Int
        let missing: String
        let start: Int?
        let end: Int?
        let bins: [Bin]
    }

    struct DataSet: Encodable, Sendable {
        let width: Int
        let duration: Int
        let lines: [Line]
    }

    static func timeline(_ summary: GroupSummary) throws -> DataSet {
        let valid = summary.rows.compactMap(\.stats).filter { !$0.clockWarning }
        guard let first = valid.compactMap(\.firstTimeMS).min(), let last = valid.map(\.capturedMS).max(),
              last >= first else {
            throw MatterError.invalidArgument("没有时间连续的有效记录，无法绘制多设备活动")
        }
        let duration = last - first
        let width = min(96, duration + 1)
        var lines = [Line]()
        for (track, row) in zip(summary.group.tracks, summary.rows) {
            try Task.checkCancellation()
            guard let stats = row.stats, !stats.clockWarning, let head = stats.firstTimeMS else {
                lines.append(Line(sample: row.sample, status: row.stats == nil ? "未能读取" : "时钟倒退",
                                  parts: row.stats?.fileCount ?? 0, missing: row.stats.map { String($0.skipped) } ?? "—",
                                  start: nil, end: nil, bins: []))
                continue
            }
            let file = try summary.group.read(track)
            let changed = MatterError.invalidArgument("归档已变更，请重新核对目录")
            guard file.stats.archive == stats.archive, file.stats.startedMS == stats.startedMS,
                  file.stats.first == stats.first, file.events.count >= stats.count,
                  file.events.prefix(stats.count).hashValue == row.eventHash else { throw changed }
            if let end = stats.end {
                guard file.stats.end == end, file.stats.through == stats.through,
                      file.stats.capturedMS == stats.capturedMS, !file.stats.clockWarning else { throw changed }
            }
            var detector = ActivityDetector()
            var episodes = AvailabilityEpisodes()
            var bins = Array(repeating: Bin(), count: width)
            var previous = head, changes = 0
            for item in file.events.prefix(stats.count) {
                if item.sequence.isMultiple(of: 1024) { try Task.checkCancellation() }
                guard item.timeMS >= previous, item.timeMS <= stats.capturedMS else { throw changed }
                previous = item.timeMS
                let slot = (item.timeMS - first) * width / (duration + 1)
                if bins[slot].first == nil { bins[slot].first = String(item.sequence) }
                bins[slot].last = String(item.sequence)
                bins[slot].records += 1
                if item.kind == "change", item.value != nil {
                    bins[slot].changes += 1
                    changes += 1
                }
                switch detector.observe(item) {
                case .offline, .online, .unknown:
                    switch episodes.observe(item.state) {
                    case .lost: bins[slot].offline += 1
                    case .recovered: bins[slot].recoveries += 1
                    case nil: break
                    }
                case .power: bins[slot].switches += 1
                case .event: bins[slot].events += 1
                case .invalid: bins[slot].invalid += 1
                case .rise: bins[slot].rises += 1
                case .uptime: bins[slot].drops += 1
                case .fall, nil: break
                }
            }
            guard changes == stats.changes, episodes.offline == stats.offlineEvents, detector.counts == row.activity else { throw changed }
            lines.append(Line(sample: row.sample, status: stats.end?.title ?? "尚未封存",
                              parts: stats.fileCount, missing: String(stats.skipped), start: head - first,
                              end: stats.capturedMS - first, bins: bins))
        }
        return DataSet(width: width, duration: duration, lines: lines)
    }

    static func html(_ summary: GroupSummary) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(timeline(summary)), as: UTF8.self)
        guard !json.contains("<"), !json.contains(">"), !json.contains("&") else {
            throw MatterError.invalidArgument("活动报告含意外文本")
        }
        return groupHTML.replacingOccurrences(of: "/*GROUP_DATA*/", with: json)
    }
}
