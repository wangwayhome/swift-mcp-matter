import Foundation
import MCP

extension MatterMCPServer {
    static func registerEnvironment(on server: Server, controller: MatterController) async {
        let controls: [(String, String, [String: Value], [String])] = [
            ("set_cover", "开、关、停止窗帘或指定开启百分比。0 为全闭，100 为全开。回执不代表已到位。",
             ["action": ["type": "string", "enum": ["open", "close", "stop", "position"]],
              "open_percent": ["type": "integer", "minimum": 0, "maximum": 100]], ["action"]),
            ("set_fan", "写入风机设定百分比并回读。0 会关机。",
             ["percent": ["type": "integer", "minimum": 0, "maximum": 100]], ["percent"]),
            ("set_thermostat", "按设备允许范围调整制热或制冷的占用设定温度并回读，不切换运行模式。",
             ["kind": ["type": "string", "enum": ["heating", "cooling"]], "celsius": ["type": "number"]],
             ["kind", "celsius"]),
        ]
        for (name, description, arguments, required) in controls {
            var fields = arguments
            fields["node_id"] = ["type": "integer", "minimum": 1]
            fields["endpoint"] = ["type": "integer", "minimum": 0, "maximum": 65534]
            let schema: Value = [
                "type": "object", "properties": .object(fields),
                "required": .array((["node_id"] + required).map { .string($0) }), "additionalProperties": false,
            ]
            await server.addCheckedTool(Tool(name: name, description: description, inputSchema: schema)) { args, _ in
                guard let id = args.uint64("node_id"), id > 0, args.validEndpoint else { return .error("请检查节点号和端点") }
                let ep = args.uint16("endpoint")
                return try await jsonResult {
                    switch name {
                    case "set_cover":
                        guard let action = args.string("action"), args["open_percent"] == nil || args["open_percent"]?.intValue != nil
                        else { throw MatterError.invalidArgument("请检查 action 和 open_percent") }
                        return try await controller.setCover(nodeID: id, endpoint: ep, action: action, openPercent: args["open_percent"]?.intValue)
                    case "set_fan":
                        guard let percent = args["percent"]?.intValue else { throw MatterError.invalidArgument("请指定 percent") }
                        return try await controller.setFan(nodeID: id, endpoint: ep, percent: percent)
                    default:
                        guard let kind = args.string("kind"), let temp = args.double("celsius")
                        else { throw MatterError.invalidArgument("请指定 kind 和 celsius") }
                        return try await controller.setThermostat(nodeID: id, endpoint: ep, kind: kind, celsius: temp)
                    }
                }
            }
        }
    }
}
