import Foundation

/// The tool name is chosen by registration, never decoded from client-supplied arguments.
/// Task-local scope prevents one MCP client's permissions leaking into another or into SwiftUI.
enum MCPInvocation {
    @TaskLocal static var tool: String?
}

enum DeviceWrite: String, Sendable, CaseIterable {
    case power = "set_on_off", level = "set_level", color = "set_color"
    case cover = "set_cover", fan = "set_fan", thermostat = "set_thermostat"
    case invoke = "invoke_command", share = "open_commissioning_window", forget = "forget_device"
    case lightTest = "run_light_test"

    var controlCluster: UInt32? {
        switch self {
        case .power: return 6
        case .level: return 8
        case .color: return 0x300
        case .cover: return 0x102
        case .fan: return 0x202
        case .thermostat: return 0x201
        case .invoke, .share, .forget, .lightTest: return nil
        }
    }
}

enum MCPAccess: String, Sendable, Codable, CaseIterable {
    case readOnly = "read_only"
    case control
    case full

    var title: String {
        switch self {
        case .readOnly: return "仅查看"
        case .control: return "日常控制"
        case .full: return "完整权限"
        }
    }

    var detail: String {
        switch self {
        case .readOnly: return "MCP 可读状态、订阅、保存基线和执行只读验收，不能向此设备发送控制命令。"
        case .control: return "允许开关、亮度、颜色、窗帘、风机、温控。禁止通用命令、实控验收、共享和移除。"
        case .full: return "包括通用命令、实控验收、共享和移除。敏感操作仍需单独确认。"
        }
    }

    func permits(_ operation: DeviceWrite) -> Bool {
        switch self {
        case .readOnly: return false
        case .control: return operation.controlCluster != nil
        case .full: return true
        }
    }
}

extension DeviceRecord {
    // Preserve the previous behaviour for writable devices saved before the per-MCP setting.
    var effectiveMCPAccess: MCPAccess {
        readOnly == true ? .readOnly : (mcpAccess ?? .full)
    }

    func authorize(_ operation: DeviceWrite? = nil) throws {
        guard readOnly != true else {
            throw MatterError.underlying("设备处于只读模式，未发送命令。请在 Matter Desk 里修改权限。")
        }
        guard let tool = MCPInvocation.tool else { return }
        guard let registered = DeviceWrite(rawValue: tool), operation == nil || operation == registered,
              effectiveMCPAccess.permits(registered) else {
            throw MatterError.underlying("此设备的 MCP 权限不允许该操作，未发送命令。只能在 Matter Desk 本机设置中修改。")
        }
    }

    func previewBlocker(_ cluster: UInt32) -> String? {
        if readOnly == true { return "read_only" }
        switch effectiveMCPAccess {
        case .readOnly: return "mcp_read_only"
        case .control:
            return DeviceWrite.allCases.contains { $0.controlCluster == cluster } ? nil : "mcp_control_only"
        case .full: return nil
        }
    }
}
