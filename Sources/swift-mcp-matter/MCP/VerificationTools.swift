import Foundation
import MCP

extension MatterMCPServer {
    static func registerVerification(on server: Server, controller: MatterController) async {
        await server.addCheckedTool(Tool(
            name: "audit_device", description: "只读验收，检查可达性、端点、集群和读数，返回分项报告。",
            inputSchema: [
                "type": "object", "required": ["node_id"], "additionalProperties": false,
                "properties": ["node_id": ["type": "integer"], "samples": ["type": "integer", "minimum": 1, "maximum": 10]],
            ], annotations: [.readOnly]
        )) { args, _ in
            guard let id = args.uint64("node_id"), args["samples"] == nil || args["samples"]?.intValue != nil else {
                return .error("请确认 node_id 和 samples")
            }
            return try await jsonResult {
                let report = try await controller.audit(id, samples: args["samples"]?.intValue ?? 2)
                return try MatterJSON.stringify(report.json)
            }
        }
        await server.addCheckedTool(Tool(
            name: "run_light_test",
            description: "会实际开关灯、按能力调光和调色温，再尝试恢复并回读。仅限已授权灯具，需人工确认本次测试。先看 restored 再判断是否恢复。",
            inputSchema: [
                "type": "object", "required": ["node_id", "endpoint", "confirm"], "additionalProperties": false,
                "properties": ["node_id": ["type": "integer"], "endpoint": ["type": "integer", "minimum": 1, "maximum": 65534],
                               "confirm": ["type": "boolean", "const": true]],
            ], annotations: [.destructive]
        )) { args, _ in
            guard let id = args.uint64("node_id"), let ep = args.uint16("endpoint"), (1...65534).contains(ep),
                  args.bool("confirm") == true else { return .error("实控测试需要明确的 node_id、endpoint 和 confirm=true") }
            return try await jsonResult {
                let report = try await controller.lightTest(id, endpoint: ep)
                return try MatterJSON.stringify(report.json)
            }
        }
    }
}
