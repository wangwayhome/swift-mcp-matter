import Foundation
import MCP

enum MatterMCPServer {
    // Captured at registration time. A schema check cannot forward into the
    // running desktop, initialize a fabric or execute any tool body.
    @TaskLocal static var schemaOnly = false

    static func run(transport: StdioTransport = StdioTransport()) async throws {
        let controller = MatterController.shared
        let server = Server(
            name: "swift-mcp-matter",
            version: AppVersion.current,
            instructions: """
            这是运行在 Mac 上的 Matter 控制器。它会创建自己的 Matter fabric。
            已加入 Apple Home 或其他生态的设备，需要先打开配对窗口，再用 commission_device 做 Multi-Admin 配对。
            先用 list_devices 确认本机节点和 mcp_access 权限。read_only 只读，control 仅允许六项 set_* 日常控制，full 允许高级操作。
            多端点设备请先 preview_target。设备控制权限仅可在桌面端设置。
            控制后检查 verified，灯光验收后检查 restored。门锁和权限变更等敏感命令需要 confirm=true。
            配对码和网络凭据只应在本机输入，不要复述。
            """
        )

        let owner = UUID()
        await registerEvents(on: server, controller: controller, owner: owner)
        await registerEnvironment(on: server, controller: controller)
        await registerVerification(on: server, controller: controller)
        await registerStability(on: server, controller: controller, owner: owner)
        await registerProfiles(on: server, controller: controller)
        await registerTools(on: server, controller: controller)
        await registerInspector(on: server, controller: controller)
        Log.info("MCP session started")
        try await server.start(transport: transport)
        do { try await server.waitUntilFinished() }
        catch {
            await controller.disconnect(owner)
            throw error
        }
        await controller.disconnect(owner)
    }

    private static func registerTools(on server: Server, controller: MatterController) async {
        await server.addCheckedTool(
            Tool(
                name: "matter_status",
                description: "查看本机 Matter 控制器、fabric 和已配对节点状态。",
                inputSchema: emptySchema,
                annotations: [.readOnly]
            )
        ) { _, _ in
            try await jsonResult { try await controller.status() }
        }

        await server.addCheckedTool(
            Tool(
                name: "list_operational_devices",
                description: "扫描局域网中已经入网、正在广播的 Matter 设备。这些设备要先打开配对窗口，才能加入本控制器。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "seconds": [
                            "type": "number",
                            "description": "扫描时长，默认 5 秒，最大 20 秒", "minimum": 1, "maximum": 20,
                        ],
                    ],
                ],
                annotations: [.readOnly]
            )
        ) { args, _ in
            let seconds = args.double("seconds") ?? 5
            return try await jsonResult { try await controller.listOperational(seconds: seconds) }
        }

        await server.addCheckedTool(
            Tool(
                name: "list_commissionable_devices",
                description: "扫描局域网中处于配对模式的 Matter 设备。已入网设备需要先打开配对窗口。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "seconds": [
                            "type": "number",
                            "description": "扫描时长，默认 5 秒，最大 20 秒", "minimum": 1, "maximum": 20,
                        ],
                    ],
                ],
                annotations: [.readOnly]
            )
        ) { args, _ in
            let seconds = args.double("seconds") ?? 5
            return try await jsonResult { try await controller.listCommissionable(seconds: seconds) }
        }

        await server.addCheckedTool(
            Tool(
                name: "commission_device",
                description: "用二维码内容（MT:...）或手动配对码，把 Matter 设备加入本控制器的 fabric。已在其他生态中的设备请先打开配对窗口。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "payload": [
                            "type": "string",
                            "description": "Matter 二维码内容或手动配对码",
                        ],
                        "name": [
                            "type": "string",
                            "description": "本地备注名，可选", "maxLength": 80,
                        ],
                        "read_only": [
                            "type": "boolean", "default": true,
                            "description": "默认只读。已获授权控制的设备可传 false 以允许日常控制。高级权限需在 Matter Desk 设置。",
                        ],
                        "wifi_ssid": [
                            "type": "string",
                            "description": "首次配网时的 Wi-Fi 名称，可选",
                        ],
                        "wifi_password": [
                            "type": "string",
                            "description": "首次配网时的 Wi-Fi 密码，可选",
                        ],
                        "thread_dataset_hex": [
                            "type": "string",
                            "description": "首次 Thread 配网时的 operational dataset 十六进制，可选",
                        ],
                    ],
                    "required": ["payload"],
                ]
            )
        ) { args, _ in
            guard let payload = args.string("payload") else {
                return .error("缺少 payload")
            }
            return try await jsonResult {
                try await controller.commission(
                    payload: payload,
                    name: args.string("name"),
                    wifiSSID: args.string("wifi_ssid"),
                    wifiPassword: args.string("wifi_password"),
                    threadDatasetHex: args.string("thread_dataset_hex"),
                    readOnly: args.bool("read_only") ?? true
                )
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "list_devices",
                description: "列出已配对设备、固件、能力、可达性、传感器和开关等状态。",
                inputSchema: emptySchema,
                annotations: [.readOnly]
            )
        ) { _, _ in
            try await jsonResult { try await controller.listDevices() }
        }

        await server.addCheckedTool(
            Tool(
                name: "get_device",
                description: "读取单个已配对 Matter 设备的详细信息和各 endpoint 状态。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer", "description": "commission 后得到的 node_id"],
                    ],
                    "required": ["node_id"],
                ],
                annotations: [.readOnly]
            )
        ) { args, _ in
            guard let nodeID = args.uint64("node_id") else {
                return .error("缺少 node_id")
            }
            return try await jsonResult { try await controller.inspectDevice(nodeID: nodeID) }
        }

        await server.addCheckedTool(
            Tool(
                name: "set_on_off",
                description: "打开、关闭或切换灯、插座等 On/Off 设备。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "endpoint": ["type": "integer", "description": "仅有一个匹配端点时可省略。多路开关必须指定"],
                        "action": ["type": "string", "enum": ["on", "off", "toggle"]],
                    ],
                    "required": ["node_id", "action"],
                ]
            )
        ) { args, _ in
            guard args.validEndpoint else { return .error("无效的 endpoint") }
            guard let nodeID = args.uint64("node_id"), let action = args.string("action") else {
                return .error("缺少 node_id 或 action")
            }
            return try await jsonResult {
                try await controller.setOnOff(nodeID: nodeID, endpoint: args.uint16("endpoint"), action: action)
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "set_level",
                description: "设置支持 Level Control 的灯或插座亮度，范围 0-254。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "endpoint": ["type": "integer"],
                        "level": ["type": "integer", "minimum": 0, "maximum": 254],
                        "transition_time": ["type": "integer", "description": "过渡时间，单位 1/10 秒，默认 0"],
                    ],
                    "required": ["node_id", "level"],
                ]
            )
        ) { args, _ in
            guard args.validEndpoint, args.validUInt16("transition_time") else { return .error("无效的端点或过渡时间") }
            guard let nodeID = args.uint64("node_id"), let level = args.uint8("level") else {
                return .error("缺少 node_id 或 level")
            }
            return try await jsonResult {
                try await controller.setLevel(
                    nodeID: nodeID,
                    endpoint: args.uint16("endpoint"),
                    level: level,
                    transitionTime: args.uint16("transition_time")
                )
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "set_color",
                description: "设置彩灯颜色。可传 hue(0-254)+saturation(0-254)，或 color_temperature_mireds。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "endpoint": ["type": "integer"],
                        "hue": ["type": "integer", "minimum": 0, "maximum": 254],
                        "saturation": ["type": "integer", "minimum": 0, "maximum": 254],
                        "color_temperature_mireds": ["type": "integer", "minimum": 1, "maximum": 65534],
                    ],
                    "required": ["node_id"],
                ]
            )
        ) { args, _ in
            guard args.validEndpoint, args.validUInt16("color_temperature_mireds"),
                  ["hue", "saturation"].allSatisfy({ args[$0] == nil || args.uint8($0) != nil }) else {
                return .error("无效的端点或颜色参数")
            }
            guard let nodeID = args.uint64("node_id") else {
                return .error("缺少 node_id")
            }
            return try await jsonResult {
                try await controller.setColor(
                    nodeID: nodeID,
                    endpoint: args.uint16("endpoint"),
                    hue: args.uint8("hue"),
                    saturation: args.uint8("saturation"),
                    colorTemperatureMireds: args.uint16("color_temperature_mireds")
                )
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "read_attribute",
                description: "读取任意 Matter 属性。cluster_id 和 attribute_id 使用十进制整数。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "endpoint": ["type": "integer"],
                        "cluster_id": ["type": "integer"],
                        "attribute_id": ["type": "integer"],
                    ],
                    "required": ["node_id", "endpoint", "cluster_id", "attribute_id"],
                ],
                annotations: [.readOnly]
            )
        ) { args, _ in
            guard
                let nodeID = args.uint64("node_id"),
                let endpoint = args.uint16("endpoint"),
                let clusterID = args.uint32("cluster_id"),
                let attributeID = args.uint32("attribute_id")
            else {
                return .error("缺少 node_id、endpoint、cluster_id 或 attribute_id")
            }
            return try await jsonResult {
                try await controller.readAttribute(
                    nodeID: nodeID,
                    endpoint: endpoint,
                    clusterID: clusterID,
                    attributeID: attributeID
                )
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "invoke_command",
                description: "调用任意 Matter 命令。command_fields 为 JSON 对象，键是字段编号。门锁、访问控制、网络配置和管理权限等操作需要 confirm=true。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "endpoint": ["type": "integer"],
                        "cluster_id": ["type": "integer"],
                        "command_id": ["type": "integer"],
                        "command_fields": ["type": "string", "description": "JSON 对象字符串，例如 {\"0\": 1}"],
                        "confirm": ["type": "boolean", "description": "门锁等敏感操作需要设为 true"],
                    ],
                    "required": ["node_id", "endpoint", "cluster_id", "command_id"],
                ],
                annotations: [.destructive]
            )
        ) { args, _ in
            guard
                let nodeID = args.uint64("node_id"),
                let endpoint = args.uint16("endpoint"),
                let clusterID = args.uint32("cluster_id"),
                let commandID = args.uint32("command_id")
            else {
                return .error("缺少 node_id、endpoint、cluster_id 或 command_id")
            }
            return try await jsonResult {
                try await controller.invokeCommand(
                    nodeID: nodeID,
                    endpoint: endpoint,
                    clusterID: clusterID,
                    commandID: commandID,
                    commandFieldsJSON: args.string("command_fields"),
                    confirm: args.bool("confirm") ?? false
                )
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "open_commissioning_window",
                description: "在已配对设备上打开共享窗口，返回临时配对信息。需此设备的完整 MCP 权限并确认本次共享，传 confirm=true。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "duration": ["type": "integer", "minimum": 180, "maximum": 900, "description": "窗口打开秒数，默认 180"],
                        "confirm": ["type": "boolean", "const": true],
                    ],
                    "required": ["node_id", "confirm"],
                ],
                annotations: [.destructive]
            )
        ) { args, _ in
            guard let nodeID = args.uint64("node_id"), args.bool("confirm") == true else {
                return .error("共享设备需要 node_id 与 confirm=true")
            }
            let duration = args.uint16("duration") ?? 180
            return try await jsonResult {
                try await controller.openCommissioningWindow(nodeID: nodeID, duration: duration)
            }
        }

        await server.addCheckedTool(
            Tool(
                name: "forget_device",
                description: "仅清除本机节点记录，设备仍可能保留控制器名额。需明确确认，先在设备管理平台核对授权。",
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "node_id": ["type": "integer"],
                        "confirm": ["type": "boolean", "const": true],
                    ],
                    "required": ["node_id", "confirm"],
                ],
                annotations: [.destructive]
            )
        ) { args, _ in
            guard let nodeID = args.uint64("node_id") else {
                return .error("缺少 node_id")
            }
            guard args.bool("confirm") == true else { return .error("清除本机记录需要 confirm=true") }
            return try await jsonResult { try await controller.forgetDevice(nodeID: nodeID) }
        }
    }

    private static var emptySchema: Value {
        [
            "type": "object",
            "properties": [:],
        ]
    }

    static func jsonResult(_ body: () async throws -> String) async throws -> CallTool.Result {
        do {
            return .text(try await body())
        } catch {
            return .error(error.localizedDescription)
        }
    }
}

extension Dictionary where Key == String, Value == MCP.Value {
    func validUInt16(_ key: String) -> Bool { self[key] == nil || uint16(key) != nil }
    var validEndpoint: Bool { validUInt16("endpoint") && uint16("endpoint") != UInt16.max }

    func string(_ key: String) -> String? {
        self[key]?.stringValue
    }

    func bool(_ key: String) -> Bool? {
        self[key]?.boolValue
    }

    func double(_ key: String) -> Double? {
        if let value = self[key]?.doubleValue {
            return value
        }
        if let value = self[key]?.intValue {
            return Double(value)
        }
        return nil
    }

    func uint64(_ key: String) -> UInt64? {
        if let value = self[key]?.intValue, value >= 0 {
            return UInt64(value)
        }
        if let text = self[key]?.stringValue, let value = UInt64(text) {
            return value
        }
        return nil
    }

    func uint32(_ key: String) -> UInt32? {
        guard let value = uint64(key), value <= UInt32.max else { return nil }
        return UInt32(value)
    }

    func uint16(_ key: String) -> UInt16? {
        guard let value = uint64(key), value <= UInt16.max else { return nil }
        return UInt16(value)
    }

    func uint8(_ key: String) -> UInt8? {
        guard let value = uint64(key), value <= UInt8.max else { return nil }
        return UInt8(value)
    }
}
