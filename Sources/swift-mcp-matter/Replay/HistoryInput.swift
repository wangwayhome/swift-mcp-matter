import Foundation

/// Compare one continuous, validated source. Splitting an archive into display
/// pages would lose every transition whose baseline is on a previous page.
struct HistoryInput: Sendable {
    struct Span: Sendable {
        let first: Int
        let last: Int
        let isSlice: Bool
        let end: RecordingEnd?

        var label: String {
            let range = "#\(first) – #\(last)"
            if isSlice { return "归档片段 \(range)" }
            return "归档 \(range) · \(end?.title ?? "尚无结束标记，仅含完整批次")"
        }

        var json: [String: Any] {
            var data: [String: Any] = ["scope": isSlice ? "slice" : "archive",
                                       "first_sequence": first, "last_sequence": last]
            if !isSlice {
                data["sealed"] = end != nil
                data["end"] = end?.rawValue as Any
            }
            return data
        }
    }

    let events: [TraceEntry]
    let capturedMS: Int
    let unavailablePrefix: Int
    let span: Span?

    init(trace: WatchTrace) throws {
        try trace.validate()
        guard !trace.clockReversed else {
            throw MatterError.invalidArgument("回放中本机时间发生倒退，无法可靠对照")
        }
        events = trace.events
        capturedMS = trace.capturedMS
        unavailablePrefix = trace.unavailablePrefix
        span = trace.archiveRange == nil ? nil : Span(first: trace.evicted + 1,
            last: trace.evicted + trace.events.count, isSlice: true, end: nil)
    }

    init(archive: WatchArchive) throws {
        let stats = archive.stats
        guard !stats.clockWarning else {
            throw MatterError.invalidArgument("归档中本机时间发生倒退，无法可靠对照")
        }
        events = archive.events
        capturedMS = stats.capturedMS
        unavailablePrefix = stats.skipped
        span = Span(first: stats.first, last: stats.through, isSlice: false, end: stats.end)
    }

    static func load(_ url: URL) throws -> HistoryInput {
        let folder = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory
        if url.pathExtension.lowercased() == "matterlog" || folder == true {
            return try HistoryInput(archive: WatchArchive.load(url))
        }
        return try HistoryInput(trace: WatchTrace.load(url))
    }
}
