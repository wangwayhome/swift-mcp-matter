import Foundation
import MCP

extension MatterMCPServer {
    static func registerInspector(on server: Server, controller: MatterController) async {
        let tools: [(String, String, [String], Bool)] = [
            ("inspect_capabilities", "读取设备报告的属性清单、可用命令、功能位和版本。可限定端点或集群。", [], true),
            ("network_diagnostics", "读取网络诊断、运行时间、重启次数和可用 Fabric 名额，不列出密钥或网络地址。", [], false),
            ("preview_target", "只读检查某个集群的端点匹配及控制权限，不发送控制命令。", ["cluster_id"], true),
        ]
        for (name, description, required, filters) in tools {
            var fields: [String: Value] = ["node_id": ["type": "integer", "minimum": 1]]
            if name == "network_diagnostics" {
                fields["include_controllers"] = [
                    "type": "boolean", "default": false,
                    "description": "只读统计各控制器厂商占用的名额及是否包含本机。不返回其他平台的标签、索引或标识。"
                ]
            }
            if filters {
                fields["endpoint"] = ["type": "integer", "minimum": 0, "maximum": 65534]
                fields["cluster_id"] = ["type": "integer", "minimum": 0, "maximum": 4294967295]
            }
            let schema: Value = [
                "type": "object", "properties": .object(fields),
                "required": .array((["node_id"] + required).map { .string($0) }), "additionalProperties": false,
            ]
            await server.addCheckedTool(Tool(name: name, description: description, inputSchema: schema, annotations: [.readOnly])) { args, _ in
                guard let id = args.uint64("node_id"), id > 0, args.validEndpoint,
                      args["cluster_id"] == nil || args.uint32("cluster_id") != nil else { return .error("参数缺失或越界") }
                let endpoint = args.uint16("endpoint")
                let cluster = args.uint32("cluster_id")
                return try await jsonResult {
                    switch name {
                    case "network_diagnostics": return try await controller.diagnostics(id, includeControllers: args.bool("include_controllers") ?? false)
                    case "preview_target":
                        guard let cluster else { throw MatterError.invalidArgument("请指定 cluster_id") }
                        return try await controller.preview(id, endpoint: endpoint, cluster: cluster)
                    default: return try await controller.inspectCapabilities(id, endpoint: endpoint, cluster: cluster)
                    }
                }
            }
        }
    }
}
