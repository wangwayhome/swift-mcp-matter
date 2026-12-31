import Foundation

/// Loading one track at a time bounds peak memory, even when every device
/// recorded the full session. An unreadable track must never appear empty.
struct GroupSummary: Sendable {
    struct Row: Identifiable, Sendable {
        let sample: Int
        let stats: ArchiveStats?
        let activity: ActivityCounts?
        // In-process change detection for deferred export. Never persisted.
        let eventHash: Int?
        let unfinished: Int?
        let problem: String?
        var id: Int { sample }
        var complete: Bool { stats?.end == .stopped || stats?.end == .duration }

        var json: [String: Any] {
            var data = stats?.json ?? [:]
            data["sample"] = sample
            data["complete"] = complete
            data["activity"] = activity?.json as Any
            data["unfinished_bytes"] = unfinished as Any
            data["problem"] = problem as Any
            return data
        }
    }

    let group: ArchiveGroup
    let rows: [Row]
    let missing: Int

    init(_ group: ArchiveGroup) throws {
        self.group = group
        rows = try group.tracks.map { item in
            try Task.checkCancellation()
            do {
                let archive = try group.read(item)
                return Row(sample: item.sample, stats: archive.stats, activity: ActivityDetector.summarize(archive.events),
                           eventHash: archive.events[...].hashValue, unfinished: archive.unfinishedBytes, problem: nil)
            } catch is CancellationError { throw CancellationError() }
            catch {
                return Row(sample: item.sample, stats: nil, activity: nil, eventHash: nil, unfinished: nil,
                           problem: (error as? MatterError)?.localizedDescription ?? "无法读取设备目录，请检查文件与权限")
            }
        }
        missing = try rows.reduce(0) { total, row in
            let (value, overflow) = total.addingReportingOverflow(row.stats?.skipped ?? 0)
            guard !overflow else { throw MatterError.invalidArgument("归档缺失计数超过上限") }
            return value
        }
    }

    var complete: Bool { rows.allSatisfy(\.complete) }
    var records: Int { rows.reduce(0) { $0 + ($1.stats?.count ?? 0) } }
    var json: [String: Any] {
        let totals: [String: Int] = [
            "devices": rows.count, "readable": rows.filter { $0.stats != nil }.count,
            "complete": rows.filter(\.complete).count, "records": records,
            "files": rows.reduce(0) { $0 + ($1.stats?.fileCount ?? 0) },
            "missing_before": missing,
            "changes": rows.reduce(0) { $0 + ($1.stats?.changes ?? 0) },
            "offline_events": rows.reduce(0) { $0 + ($1.stats?.offlineEvents ?? 0) }
        ]
        return ["format": "matter_desk_group_v1", "seconds": group.seconds,
                "part_size": group.partSize, "complete": complete, "totals": totals, "devices": rows.map(\.json)]
    }
}
