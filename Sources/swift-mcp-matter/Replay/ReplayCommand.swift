import Foundation

/// All paths are read locally and only on the command line. MCP tools take data, never file paths.
enum ReplayCommand {
    static let flags = ["--trace-summary", "--ha-history-reference", "--compare-ha-history", "--history-report"]

    static func run(_ args: [String]) throws -> String {
        let usage = MatterError.invalidArgument("回放参数无效，请运行 --help 查看用法")
        guard let command = args.first else { throw usage }
        switch command {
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
            let trace = try WatchTrace.load(URL(fileURLWithPath: args[1]))
            let file = try HAHistoryFile.load(URL(fileURLWithPath: args[2]))
            let html = try HistoryReport.html(trace: trace, file: file, selections: mappings)
            try HistoryReport.writeNew(html, to: args[3])
            return "已创建离线交互报告。"
        case "--compare-ha-history":
            guard (6...7).contains(args.count), let ep = UInt16(args[2]), ep != UInt16.max,
                  let window = Int(args.count == 7 ? args[6] : "2000") else { throw usage }
            let trace = try WatchTrace.load(URL(fileURLWithPath: args[1]))
            let history = try HAHistoryFile.load(URL(fileURLWithPath: args[4])).series(for: args[5])
            let report = try HistoryComparison(trace: trace, channel: .init(endpoint: ep, key: args[3]),
                                               history: history, windowMS: window)
            return try MatterJSON.stringify(report.summary)
        default: throw usage
        }
    }
}
