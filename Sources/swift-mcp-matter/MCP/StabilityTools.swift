import Foundation
import MCP

extension MatterMCPServer {
    static func registerStability(on server: Server, controller: MatterController, owner: UUID) async {
        await server.addCheckedTool(Tool(
            name: "start_stability_test",
            description: "发起有限轮次的只读稳定性测试。指定 node_id 或显式传 all_devices=true。每轮结束后才等待间隔。返回 test_id；独立进程须保持连接，桌面端可持续采样。结果保留在本机。",
            inputSchema: [
                "type": "object", "properties": [
                    "node_id": ["type": "integer"],
                    "all_devices": ["type": "boolean"],
                    "rounds": ["type": "integer", "minimum": 1, "maximum": 600, "default": 3],
                    "interval_seconds": ["type": "integer", "minimum": 5, "maximum": 3600, "default": 30],
                ],
            ], annotations: [.nonDestructive]
        )) { args, _ in
            let id = args.uint64("node_id")
            let all = args.bool("all_devices") == true
            guard (id != nil) != all else { return .error("请选择 node_id 或 all_devices=true 中的一项") }
            return try await jsonResult {
                let ids: [UInt64]
                if let id { ids = [id] } else { ids = try await controller.records().map(\.id) }
                let test = try await controller.startStability(nodes: ids, rounds: args["rounds"]?.intValue ?? 3,
                    interval: args["interval_seconds"]?.intValue ?? 30, owner: owner)
                return try MatterJSON.stringify(test.json(details: false, includeNodes: true))
            }
        }
        await server.addCheckedTool(Tool(
            name: "get_stability_report", description: "查询当前或指定的稳定性测试。返回按设备的连接成功次数、恢复次数、延迟和近期 test_id。details=true 附逐轮采样。",
            inputSchema: ["type": "object", "properties": [
                "test_id": ["type": "string", "maxLength": 36], "details": ["type": "boolean", "default": false],
            ]], annotations: [.readOnly]
        )) { args, _ in
            let id = args.string("test_id").flatMap(UUID.init(uuidString:))
            guard args["test_id"] == nil || id != nil else { return .error("无效的 test_id") }
            return try await jsonResult { try await controller.stabilityResult(id: id, details: args.bool("details") == true) }
        }
        await server.addCheckedTool(Tool(
            name: "stop_stability_test", description: "停止本会话发起的指定测试并保留已完成的采样。不会改变设备状态。",
            inputSchema: ["type": "object", "required": ["test_id"], "properties": [
                "test_id": ["type": "string", "maxLength": 36],
            ]], annotations: [.nonDestructive]
        )) { args, _ in
            guard let id = args.string("test_id").flatMap(UUID.init(uuidString:)) else { return .error("需要完整的 test_id") }
            return try await jsonResult {
                let result = try await controller.stopStability(id: id, owner: owner)
                return try MatterJSON.stringify(result.json(details: false, includeNodes: true))
            }
        }
    }
}
