import Foundation
import MCP

struct MCPOperation: Identifiable, Sendable {
    enum Result: String, Sendable {
        case returned, refused, error
        var title: String {
            switch self {
            case .returned: return "已返回"
            case .refused: return "参数拒绝"
            case .error: return "调用失败"
            }
        }
    }

    let id: UInt64
    let date: Date
    let tool: String
    let node: UInt64?
    let result: Result
    let elapsedMS: Int
    var isWrite: Bool { DeviceWrite(rawValue: tool) != nil || tool == "commission_device" }
    var json: [String: Any] {
        ["completed_at": date, "tool": tool, "result": result.rawValue,
         "elapsed_ms": elapsedMS, "device_write_tool": isWrite]
    }
}

/// In-memory only. Never retain arguments, response bodies, pairing data or error text.
actor MCPOperationLog {
    static let shared = MCPOperationLog()
    static let capacity = 300
    private var sequence: UInt64 = 0
    private var latest: [MCPOperation] = []

    func changes(after last: UInt64) -> [MCPOperation]? { sequence == last ? nil : latest }

    private func append(_ tool: String, node: UInt64?, result: MCPOperation.Result, start: UInt64) {
        sequence &+= 1
        let milliseconds = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        latest.insert(.init(id: sequence, date: Date(), tool: tool, node: node, result: result, elapsedMS: milliseconds), at: 0)
        if latest.count > Self.capacity { latest.removeLast() }
    }

    nonisolated func call(tool: String, input: ToolInput, args: [String: Value],
                          execute: @Sendable () async throws -> CallTool.Result) async throws -> CallTool.Result {
        let start = DispatchTime.now().uptimeNanoseconds
        do { try input.validate(args) }
        catch {
            await append(tool, node: nil, result: .refused, start: start)
            return .error(error.localizedDescription)
        }
        let node = args.uint64("node_id")
        do {
            let result = try await MCPInvocation.$tool.withValue(tool) { try await execute() }
            await append(tool, node: node, result: result.isError ? .error : .returned, start: start)
            return result
        } catch {
            await append(tool, node: node, result: .error, start: start)
            throw error
        }
    }
}
