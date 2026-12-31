import Darwin
import Foundation

/// The offline chart receives only relative times and differences. All correspondence
/// decisions are made here by the same code as desktop and MCP, including ambiguity.
enum HistoryReport {
    static let windows = [100, 250, 500, 1000, 2000, 5000, 10000, 30000]

    static let maxTracks = 6

    struct Selection: Sendable, Equatable {
        let channel: TraceChannel
        let entity: String
    }

    private struct Frame: Encodable {
        let window: Int
        let local: Int
        let remote: Int
        let median: Double?
        let p95: Int?
        let reasons: [[Int]]
        let offsets: [[Int]]

        init(_ report: HistoryComparison) {
            window = report.window
            local = report.matched + report.unmatchedMatter
            remote = report.matched + report.unmatchedHA
            median = report.signedMedian
            p95 = report.p95Absolute
            let groups = Dictionary(grouping: report.rows, by: \.status)
            let categories: [[HistoryMatch.Status]] = [[.matterOnly, .haOnly], [.ambiguous], [.boundary], [.unavailable]]
            reasons = categories.map { category in
                let unmatched = category.flatMap { groups[$0] ?? [] }
                return [unmatched.filter { $0.matter != nil }.count, unmatched.filter { $0.ha != nil }.count]
            }
            offsets = report.rows.compactMap { row in
                guard let delta = row.difference, let received = row.matter else { return nil }
                return [received - report.start, delta]
            }
        }
    }

    private struct Track: Encodable {
        let label: String
        let duration: Int
        let evicted: Int
        let gaps: Int
        let coverage: HistoryComparison.Coverage
        let frames: [Frame]
    }

    private struct Payload: Encodable {
        let tracks: [Track]
        let window: Int
        let recording: String?
    }

    static func html(trace: WatchTrace, file: HAHistoryFile, selections: [Selection],
                     preferred: Int = 2000) throws -> String {
        try html(input: HistoryInput(trace: trace), file: file, selections: selections, preferred: preferred)
    }

    static func html(input: HistoryInput, file: HAHistoryFile, selections: [Selection],
                     preferred: Int = 2000) throws -> String {
        guard (1...maxTracks).contains(selections.count), Set(selections.map(\.channel)).count == selections.count,
              Set(selections.map(\.entity)).count == selections.count, windows.contains(preferred) else {
            throw MatterError.invalidArgument("请选择 1–6 对不重复的测量项和 HA 实体")
        }
        var tracks = [Track]()
        for selection in selections {
            let series = try file.series(for: selection.entity)
            var frames = [Frame]()
            var duration = 0, gaps = 0
            var coverage: HistoryComparison.Coverage?
            for width in windows {
                try Task.checkCancellation()
                let result = try HistoryComparison(input: input, channel: selection.channel, history: series, windowMS: width)
                duration = result.end - result.start
                coverage = result.coverage
                gaps = result.gaps
                frames.append(Frame(result))
            }
            guard let coverage else { throw MatterError.invalidArgument("缺少对照窗口") }
            tracks.append(Track(label: selection.channel.label, duration: duration, evicted: input.unavailablePrefix,
                                gaps: gaps, coverage: coverage, frames: frames))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(Payload(tracks: tracks, window: preferred, recording: input.span?.label))
        let payload = String(decoding: bytes, as: UTF8.self)
        guard !payload.contains("<"), !payload.contains(">"), !payload.contains("&") else {
            throw MatterError.invalidArgument("导出内容无效")
        }
        return historyHTML.replacingOccurrences(of: "/*HISTORY_DATA*/", with: payload)
    }

    static func writeNew(_ text: String, to path: String) throws {
        try writeNew(Data(text.utf8), to: path)
    }

    static func writeNew(_ data: Data, to path: String) throws {
        let fd = Darwin.open(path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw MatterError.storage("需要新的可写文件名，不会覆盖已有报告") }
        let out = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try out.write(contentsOf: data)
            try out.synchronize()
            try out.close()
        } catch {
            try? out.close()
            throw MatterError.storage("写入未完成，请检查磁盘空间与文件权限")
        }
    }
}
