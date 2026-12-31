import Foundation

/// Explicit, offline comparison of overlapping, independently closed files.
/// A timestamp match or adjacent sequence numbers alone are never sufficient.
/// Older logs have no common identity, so the caller must also verify origin.
struct ArchiveJoin: Sendable {
    let archive: WatchArchive
    let inputs: Int
    let duplicates: Int

    init(_ urls: [URL]) throws {
        guard (2...8).contains(urls.count) else { throw MatterError.invalidArgument("请选择同一次订阅的 2–8 份独立归档") }
        var ids = Set<UUID>()
        var logs = [WatchArchive]()
        var total = 0
        for url in urls {
            try Task.checkCancellation()
            let log = try WatchArchive.load(url)
            let stats = log.stats
            guard let id = stats.archive, ids.insert(id).inserted else {
                throw MatterError.invalidArgument("重复选择了同一份归档，请移除重复的文件或副本")
            }
            guard stats.volume == nil, [.stopped, .duration, .joined, .capacity].contains(stats.end) else {
                throw MatterError.invalidArgument("请选择已正常封存的归档或整台设备的归档目录。不能单独拼接分卷、未封存、缺口或中断的文件")
            }
            guard logs.first.map({ $0.stats.startedMS == stats.startedMS }) ?? true else {
                throw MatterError.invalidArgument("订阅起点不同，不能跨重启或跨订阅合并")
            }
            total += stats.count
            guard total <= 2 * ArchiveStats.maxEvents else {
                throw MatterError.invalidArgument("所选文件合计超过 524288 条，请分批核对")
            }
            logs.append(log)
        }
        logs.sort { a, b in
            a.stats.first == b.stats.first ? a.stats.through > b.stats.through : a.stats.first < b.stats.first
        }
        guard let first = logs.first else { throw MatterError.invalidArgument("没有可合并的归档") }
        var events = first.events
        var end = first.stats.capturedMS
        var through = first.stats.through
        for file in logs.dropFirst() {
            try Task.checkCancellation()
            guard file.stats.first <= through else {
                if file.stats.first == through + 1 {
                    throw MatterError.invalidArgument("序号相邻但没有重叠记录，无法核对来源")
                }
                throw MatterError.invalidArgument("缺少 #\(through + 1)–#\(file.stats.first - 1)，无法生成连续归档")
            }
            let offset = file.stats.first - first.stats.first
            let overlap = min(events.count - offset, file.stats.count)
            var firstChange: Int?
            var confirmed = false
            for i in 0..<overlap {
                let event = file.events[i]
                guard events[offset + i] == event else {
                    throw MatterError.invalidArgument("第 #\(event.sequence) 条的时间或内容不一致，无法合并")
                }
                if event.kind == "change", event.value != nil {
                    if let firstChange {
                        if firstChange != event.timeMS { confirmed = true }
                    } else { firstChange = event.timeMS }
                }
            }
            guard confirmed else {
                throw MatterError.invalidArgument("重叠部分至少需要两个不同接收时刻的值变化，初值和连接状态不足以核对来源")
            }
            guard events.count + file.stats.count - overlap <= ArchiveStats.maxEvents else {
                throw MatterError.invalidArgument("合并后超过 262144 条，请减少输入文件")
            }
            events.append(contentsOf: file.events.dropFirst(overlap))
            // Only a file that observed the last sequence can supply its cutoff.
            if file.stats.through > through { end = file.stats.capturedMS }
            else if file.stats.through == through { end = max(end, file.stats.capturedMS) }
            through = max(through, file.stats.through)
        }
        var state = ArchiveStats()
        try state.consume(events, id: UUID(), start: first.stats.startedMS, captured: end,
                          warning: logs.contains { $0.stats.clockWarning }, end: .joined)
        archive = WatchArchive(stats: state, events: events, unfinishedBytes: 0)
        inputs = logs.count
        duplicates = total - events.count
    }

    var summary: [String: Any] {
        var data = archive.summary
        data["input_archives"] = inputs
        data["duplicates_checked"] = duplicates
        return data
    }

    /// Validate and encode before opening the new output. Even the shortest
    /// valid join may include an already evicted prefix.
    func write(to url: URL) throws {
        let state = archive.stats
        guard url.isFileURL, url.pathExtension.lowercased() == "matterlog", let id = state.archive else {
            throw MatterError.invalidArgument("请选择新的 .matterlog 文件")
        }
        var data = Data()
        let encoder = JSONEncoder()
        var number = 0
        func block(_ items: [TraceEntry], end: RecordingEnd?) throws {
            number += 1
            let block = ArchiveBlock(archive: id, number: number, startedMS: state.startedMS,
                capturedMS: state.capturedMS, clockWarning: state.clockWarning,
                through: items.last?.sequence ?? state.through, events: items, end: end)
            let bytes = try encoder.encode(block)
            guard bytes.count < ArchiveStats.lineLimit, data.count + bytes.count + 1 <= ArchiveStats.maxBytes else {
                throw MatterError.storage("合并后的归档超出文件容量限制")
            }
            data.append(bytes)
            data.append(10)
        }
        for offset in stride(from: 0, to: archive.events.count, by: 512) {
            try Task.checkCancellation()
            try block(Array(archive.events[offset..<min(archive.events.count, offset + 512)]), end: nil)
        }
        try block([], end: .joined)
        try Task.checkCancellation()
        try HistoryReport.writeNew(data, to: url.path)
    }
}
