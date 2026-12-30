import Foundation
import MCP

/// All our tools take flat, scalar arguments. The SDK passes raw values to
/// untyped handlers, so reject typos and malformed optionals before defaults apply.
struct ToolInput: Sendable {
    let schema: Value
    private let fields: [String: Value]
    private let required: [String]

    init(_ input: Value) {
        var root = input.objectValue ?? [:]
        var properties = root["properties"]?.objectValue ?? [:]
        for (key, high) in ["endpoint": 65534, "cluster_id": 4294967294, "command_id": 4294967294,
                            "attribute_id": 4294967294, "transition_time": 65534] {
            guard var detail = properties[key]?.objectValue else { continue }
            if detail["minimum"] == nil { detail["minimum"] = 0 }
            detail["maximum"] = .int(high)
            properties[key] = .object(detail)
        }
        if var node = properties["node_id"]?.objectValue {
            node["minimum"] = 1
            properties["node_id"] = .object(node)
        }
        root["properties"] = .object(properties)
        root["additionalProperties"] = false
        schema = .object(root)
        fields = properties
        required = root["required"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    func validate(_ args: [String: Value]) throws {
        guard args.keys.allSatisfy({ fields[$0] != nil }) else {
            throw MatterError.invalidArgument("包含未声明的参数，请核对工具定义")
        }
        for key in required where args[key] == nil { throw MatterError.invalidArgument("缺少 \(key)") }
        for (key, value) in args {
            let rule = fields[key]?.objectValue ?? [:]
            let invalid = MatterError.invalidArgument("\(key) 类型或取值不符合工具定义")
            switch rule["type"]?.stringValue {
            case "string":
                guard let text = value.stringValue else { throw invalid }
                if let limit = rule["maxLength"]?.intValue, text.count > limit { throw invalid }
            case "integer", "number":
                if key == "node_id", let text = value.stringValue,
                   let n = UInt64(text), n > 0, String(n) == text { continue }
                if rule["type"]?.stringValue == "integer", value.intValue == nil { throw invalid }
                guard let number = args.double(key), number.isFinite else { throw invalid }
                if let minimum = rule.double("minimum"), number < minimum { throw invalid }
                if let maximum = rule.double("maximum"), number > maximum { throw invalid }
            case "boolean": guard value.boolValue != nil else { throw invalid }
            default: throw invalid
            }
            if let choices = rule["enum"]?.arrayValue, !choices.contains(value) { throw invalid }
            if let constant = rule["const"], constant != value { throw invalid }
        }
    }
}

extension Server {
    func addCheckedTool(_ definition: Tool,
                        handler: @escaping @Sendable ([String: Value], HandlerContext) async throws -> CallTool.Result) {
        var tool = definition
        let input = ToolInput(tool.inputSchema)
        tool.inputSchema = input.schema
        if MatterMCPServer.schemaOnly {
            addTool(tool) { _, _ in .error("仅检查本地工具定义，不能执行工具") }
            return
        }
        addTool(tool) { args, context in
            try await MCPOperationLog.shared.call(tool: definition.name, input: input, args: args) {
                try await handler(args, context)
            }
        }
    }
}
