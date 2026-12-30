import Foundation
import MCP

extension MatterMCPServer {
    static func registerTimeline(on server: Server, controller: MatterController, owner: UUID) async {
        await server.addCheckedTool(Tool(name: "get_watch_overview",
            description: "汇总本会话已加入的订阅。latest 为累计记录数，等于 retained 加 evicted。estimated_full_ms 按平均变化频率估算，安静或已满时为空。不会建立额外订阅。",
            inputSchema: ["type": "object", "properties": [:]], annotations: [.readOnly])) { _, _ in
            try await jsonResult {
                let overview = await controller.overview(owner: owner)
                return try MatterJSON.stringify(overview.json(includeNodes: true))
            }
        }

        let common: [String: Value] = [
            "node_id": ["type": "integer"],
            "watch_id": ["type": "string", "maxLength": 36, "description": "本会话 watch_device 返回的 watch_id"],
        ]
        let required: Value = ["node_id", "watch_id"]
        await server.addCheckedTool(Tool(name: "get_watch_health",
            description: "查看当前订阅的报告批次、值变化、离线、恢复和回放保留量。安静不表示离线。只统计本机接收到的内容。",
            inputSchema: ["type": "object", "properties": .object(common), "required": required],
            annotations: [.readOnly])) { args, _ in
            guard let id = args.uint64("node_id"), let token = args.string("watch_id") else {
                return .error("缺少设备或本次订阅标识")
            }
            return try await jsonResult {
                let watch = try await controller.ownedWatch(id, owner: owner, expected: token)
                return try MatterJSON.stringify(watch.health().json)
            }
        }

        var comparison = common
        comparison["endpoint"] = ["type": "integer"]
        comparison["key"] = ["type": "string", "maxLength": 48, "description": "回放中的属性名，例如 temperature_c"]
        comparison["history_json"] = ["type": "string", "maxLength": .int(HAHistorySeries.maxBytes)]
        comparison["window_ms"] = ["type": "integer", "minimum": 1, "maximum": 30000, "default": 2000]
        await server.addCheckedTool(Tool(name: "compare_ha_history",
            description: "用 --ha-history-reference 提取的单实体数据，与当前订阅同一端点的属性变化对照。需确认同一实物和单位。返回聚合时间差。不要传文件路径、原始 CSV 或凭据。",
            inputSchema: ["type": "object", "properties": .object(comparison),
                          "required": ["node_id", "watch_id", "endpoint", "key", "history_json"]],
            annotations: [.readOnly])) { args, _ in
            guard let id = args.uint64("node_id"), let token = args.string("watch_id"),
                  let endpoint = args.uint16("endpoint"), let key = args.string("key"),
                  let content = args.string("history_json") else { return .error("缺少订阅、测量项或历史数据") }
            return try await jsonResult {
                let watch = try await controller.ownedWatch(id, owner: owner, expected: token)
                let history = try HAHistorySeries.parse(content)
                let report = try HistoryComparison(trace: watch.snapshot(), channel: .init(endpoint: endpoint, key: key),
                                                   history: history, windowMS: args["window_ms"]?.intValue ?? 2000)
                return try MatterJSON.stringify(report.summary)
            }
        }

        var fields = common
        fields["after"] = ["type": "integer", "minimum": 0, "default": 0]
        fields["through"] = ["type": "integer", "minimum": 0]
        fields["limit"] = ["type": "integer", "minimum": 1, "maximum": 512, "default": 128]
        await server.addCheckedTool(Tool(name: "get_watch_timeline",
            description: "分页回放同一订阅最近 16384 条记录。下一页沿用首个 page.through，after 取 page.next。gap 表示已有记录被覆盖。时间为 Unix 毫秒，布尔值为 0 或 1。结果包含真实读数。",
            inputSchema: ["type": "object", "properties": .object(fields), "required": required], annotations: [.readOnly])) { args, _ in
            guard let id = args.uint64("node_id"), let token = args.string("watch_id") else {
                return .error("缺少设备或本次订阅标识")
            }
            return try await jsonResult {
                let watch = try await controller.ownedWatch(id, owner: owner, expected: token)
                return try watch.timeline(after: args["after"]?.intValue ?? 0, through: args["through"]?.intValue,
                                          limit: args["limit"]?.intValue ?? 128).text(watchID: token)
            }
        }
    }
}
