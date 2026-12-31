import Foundation

/// All paths are read locally and only on the command line. MCP tools take data, never file paths.
enum ReplayCommand {
    static let flags = ["--trace-summary", "--ha-history-reference", "--compare-ha-history", "--history-report",
                        "--archive-summary", "--group-report", "--archive-join", "--archive-extract", "--activity-report"]

    static func run(_ args: [String]) throws -> String {
        let usage = MatterError.invalidArgument("回放参数无效，请运行 --help 查看用法")
        guard let command = args.first else { throw usage }
        switch command {
        case "--group-report":
            guard args.count == 3 else { throw usage }
            let report = try GroupSummary(ArchiveGroup.open(URL(fileURLWithPath: args[1], isDirectory: true)))
            try HistoryReport.writeNew(GroupReport.html(report), to: args[2])
            return "已创建多设备离线活动报告。"
        case "--archive-join":
            guard (4...10).contains(args.count) else { throw usage }
            let result = try ArchiveJoin(args.dropFirst(2).map { URL(fileURLWithPath: $0) })
            try result.write(to: URL(fileURLWithPath: args[1]))
            return try MatterJSON.stringify(result.summary)
        case "--archive-summary":
            guard args.count == 2 else { throw usage }
            return try MatterJSON.stringify(WatchArchive.load(URL(fileURLWithPath: args[1])).summary)
        case "--activity-report":
            guard args.count == 3 else { throw usage }
            let url = URL(fileURLWithPath: args[1])
            let page = url.pathExtension.lowercased() == "json"
                ? try ActivityReport.html(trace: WatchTrace.load(url))
                : try ActivityReport.html(archive: WatchArchive.load(url))
            try HistoryReport.writeNew(page, to: args[2])
            return "已创建离线活动报告。"
        case "--archive-extract":
            guard args.count == 5, let first = Int(args[2]), let limit = Int(args[3]) else { throw usage }
            let log = try WatchArchive.load(URL(fileURLWithPath: args[1]))
            let trace = try log.slice(first: first, limit: limit)
            try HistoryReport.writeNew(trace.text, to: args[4])
            return try MatterJSON.stringify(trace.summary)
        case "--trace-summary":
            guard args.count == 2 else { throw usage }
            return try MatterJSON.stringify(WatchTrace.load(URL(fileURLWithPath: args[1])).summary)
        case "--ha-history-reference":
            guard args.count == 3 else { throw usage }
            return try HAHistoryFile.load(URL(fileURLWithPath: args[1])).series(for: args[2]).text
        case "--history-report":
            guard (7...22).contains(args.count), (args.count - 4) % 3 == 0 else { throw usage }
            let mappings = try stride(from: 4, to: args.count, by: 3).map { i -> HistoryReport.Selection in
                guard let ep = UInt16(args[i]), ep != UInt16.max else { throw usage }
                return .init(channel: .init(endpoint: ep, key: args[i + 1]), entity: args[i + 2])
            }
            let input = try HistoryInput.load(URL(fileURLWithPath: args[1]))
            let file = try HAHistoryFile.load(URL(fileURLWithPath: args[2]))
            let html = try HistoryReport.html(input: input, file: file, selections: mappings)
            try HistoryReport.writeNew(html, to: args[3])
            return "已创建离线交互报告。"
        case "--compare-ha-history":
            guard (6...7).contains(args.count), let ep = UInt16(args[2]), ep != UInt16.max,
                  let window = Int(args.count == 7 ? args[6] : "2000") else { throw usage }
            let input = try HistoryInput.load(URL(fileURLWithPath: args[1]))
            let history = try HAHistoryFile.load(URL(fileURLWithPath: args[4])).series(for: args[5])
            let report = try HistoryComparison(input: input, channel: .init(endpoint: ep, key: args[3]),
                                               history: history, windowMS: window)
            return try MatterJSON.stringify(report.summary)
        default: throw usage
        }
    }
}
