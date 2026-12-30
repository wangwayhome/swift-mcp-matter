import Foundation
import MCP

extension MatterMCPServer {
    static func registerProfiles(on server: Server, controller: MatterController) async {
        await server.addCheckedTool(Tool(name: "compare_ha_snapshot",
            description: "用本机指定节点的最新读数对照 HA 诊断缓存。snapshot_json 仅接收 --ha-reference 导出的精简 JSON 字符串，请勿传原始诊断、路径或凭据。需人工确认同一设备。差异不能证明实时不同步。",
            inputSchema: ["type": "object", "properties": [
                "node_id": ["type": "integer"],
                "snapshot_json": ["type": "string", "maxLength": .int(HAReference.maxBytes)]],
                "required": ["node_id", "snapshot_json"]], annotations: [.readOnly])) { args, _ in
            guard let node = args.uint64("node_id"), let text = args.string("snapshot_json") else {
                return .error("缺少 node_id 或 snapshot_json")
            }
            return try await jsonResult {
                let reference = try HAReference.parse(text)
                let live = try await controller.snapshot(node)
                return try MatterJSON.stringify(HAComparison(reference, live).json)
            }
        }

        let actions = [
            ("capture_device_profile", "读取型号、版本、端点和能力清单。输出可用于 --compare-profiles，不保存到本机基线库。"),
            ("save_device_baseline", "读取并在本机保存本设备的一份新能力基线。最多保留 6 份，不覆盖旧基线，无设备控制操作。"),
            ("list_device_baselines", "列出指定节点在本机保存的能力基线、版本与日期。"),
            ("compare_device_baseline", "用最新设备读数对照指定或最近的能力基线。缺失信息记为 unknown，不能视为删除。"),
        ]
        for (name, description) in actions {
            var properties: [String: Value] = ["node_id": ["type": "integer"]]
            if name == "compare_device_baseline" { properties["baseline_id"] = ["type": "string", "maxLength": 36] }
            let schema: Value = ["type": "object", "properties": .object(properties), "required": ["node_id"]]
            await server.addCheckedTool(Tool(name: name, description: description, inputSchema: schema,
                    annotations: name == "save_device_baseline" ? [.nonDestructive] : [.readOnly])) { args, _ in
                guard let node = args.uint64("node_id") else { return .error("缺少 node_id") }
                return try await jsonResult {
                    switch name {
                    case "capture_device_profile":
                        return try await controller.captureProfile(node).text
                    case "save_device_baseline":
                        let saved = try await controller.addBaseline(node)
                        return try MatterJSON.stringify(saved.summary)
                    case "list_device_baselines":
                        let list = try await controller.baselineList(node)
                        return try MatterJSON.stringify(list.map(\.summary))
                    default:
                        let saved = try await controller.baselineList(node)
                        let id = args.string("baseline_id")
                        guard let base = saved.first(where: { id == nil || $0.id == id.flatMap(UUID.init(uuidString:)) }) else {
                            throw MatterError.invalidArgument("未找到指定设备的基线，请检查 baseline_id 或先保存基线")
                        }
                        let profile = try await controller.captureProfile(node)
                        let diff = try ProfileDiff(base.profile, profile)
                        var result = diff.json
                        result["baseline_id"] = base.id.uuidString
                        return try MatterJSON.stringify(result)
                    }
                }
            }
        }
    }
}
