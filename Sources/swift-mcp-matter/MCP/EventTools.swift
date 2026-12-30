import Foundation
import MCP

extension MatterMCPServer {
    static func registerEvents(on server: Server, controller: MatterController, owner: UUID) async {
        await registerTimeline(on: server, controller: controller, owner: owner)
        for (name, description) in [
            ("watch_device", "监听已配对设备的状态、属性和事件。订阅异步建立，首次报告 initial 与真实变化 change 分开。"),
            ("get_events", "读取本会话中某台设备的订阅记录。将上次 next 作为 after，gap 表示历史不连续，可用 get_watch_timeline 回查。传入 watch_id 可拒绝旧订阅游标。"),
            ("stop_watch", "停止当前会话对一台设备的监听，不影响其他客户端。")
        ] {
            var fields: [String: Value] = ["node_id": ["type": "integer", "minimum": 1]]
            if name == "get_events" {
                fields["watch_id"] = ["type": "string", "maxLength": 36]
                fields["after"] = ["type": "integer", "minimum": 0]
                fields["limit"] = ["type": "integer", "minimum": 1, "maximum": 256]
            }
            let schema: Value = ["type": "object", "properties": .object(fields), "required": ["node_id"], "additionalProperties": false]
            await server.addCheckedTool(Tool(name: name, description: description, inputSchema: schema, annotations: [.readOnly])) { args, _ in
                let after = args["after"]?.intValue ?? (args["after"] == nil ? 0 : -1)
                let limit = args["limit"]?.intValue ?? (args["limit"] == nil ? 64 : -1)
                guard let id = args.uint64("node_id"), id > 0, after >= 0, (1...EventBuffer.capacity).contains(limit) else {
                    return .error("请提供 node_id、非负 after 和 1–256 的 limit")
                }
                return try await jsonResult {
                    try await controller.eventResponse(id, owner: owner, operation: name, after: after, limit: limit, expected: args.string("watch_id"))
                }
            }
        }
    }
}
