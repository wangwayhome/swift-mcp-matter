import Foundation
import MCP
import Testing
@testable import swift_mcp_matter

private func accessRecord(_ access: MCPAccess?, readOnly: Bool = false) -> DeviceRecord {
    DeviceRecord(nodeID: 123456789, name: "private-thing", commissionedAt: Date(),
                 readOnly: readOnly, mcpAccess: access)
}

@Test func permissionsFailClosedForUnknownOrDifferentOperations() throws {
    let old = accessRecord(nil)
    #expect(old.effectiveMCPAccess == .full)
    for access in MCPAccess.allCases {
        let device = accessRecord(access)
        let locked = accessRecord(access, readOnly: true)
        #expect(locked.effectiveMCPAccess == .readOnly)
        for operation in DeviceWrite.allCases {
            // Local UI retains its own rights.
            try device.authorize(operation)
            #expect(throws: MatterError.self) { try locked.authorize(operation) }
            try MCPInvocation.$tool.withValue(operation.rawValue) {
                let allowed = access == .full || (access == .control && operation.controlCluster != nil)
                if allowed {
                    try device.authorize(operation)
                    try device.authorize()
                } else {
                    #expect(throws: MatterError.self) { try device.authorize(operation) }
                    #expect(throws: MatterError.self) { try device.authorize() }
                }
                #expect(throws: MatterError.self) { try locked.authorize(operation) }
                try old.authorize(operation)
            }
        }
        for other in ["set_level", "get_device", "unrecognized"] {
            MCPInvocation.$tool.withValue(other) {
                #expect(throws: MatterError.self) { try device.authorize(.invoke) }
            }
        }
        #expect(MCPInvocation.tool == nil)
    }
    #expect(DeviceWrite.allCases.compactMap(\.controlCluster).count == 6)
}

@Test func previewExplainsMCPRestrictions() {
    #expect(accessRecord(.readOnly, readOnly: true).previewBlocker(6) == "read_only")
    #expect(accessRecord(.readOnly).previewBlocker(6) == "mcp_read_only")
    #expect(accessRecord(.control).previewBlocker(0x101) == "mcp_control_only")
    #expect(accessRecord(.control).previewBlocker(6) == nil)
    #expect(accessRecord(.full).previewBlocker(0x101) == nil)
}

@Test func newDeviceAccessAndLocalRestrictionsPersist() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    do {
        let store = try FabricStore(rootURL: dir)
        try store.rememberDevice(nodeID: 71, name: nil, readOnly: false)
        try store.rememberDevice(nodeID: 72, name: nil, readOnly: true)
        #expect(store.snapshot.devices.map(\.effectiveMCPAccess) == [.control, .readOnly])
        try store.updateDevice(nodeID: 71, name: "desk", room: "", readOnly: false, mcpAccess: .readOnly)
        try store.updateDevice(nodeID: 71, name: "light", room: "studio", readOnly: false)
        #expect(throws: MatterError.self) {
            try store.updateDevice(nodeID: 71, name: String(repeating: "x", count: 81),
                                   room: "", readOnly: false, mcpAccess: .full)
        }
    }
    let after = try FabricStore(rootURL: dir)
    let current = try #require(after.snapshot.devices.first)
    #expect(current.readOnly == false && current.mcpAccess == .readOnly)
    try current.authorize(.color)
    MCPInvocation.$tool.withValue("set_color") {
        #expect(throws: MatterError.self) { try current.authorize(.color) }
    }
}

private let opSchema = ToolInput(["type": "object", "required": ["node_id"],
    "properties": ["node_id": ["type": "integer"], "text": ["type": "string"]]])

@Test func clientScopesDoNotLeakAndExportsContainNoArguments() async throws {
    let log = MCPOperationLog()
    let device = accessRecord(.control)
    try await withThrowingTaskGroup(of: Void.self) { group in
        for operation in DeviceWrite.allCases {
            group.addTask {
                let result = try await log.call(tool: operation.rawValue, input: opSchema,
                    args: ["node_id": 123456789, "text": "private-arg"]) {
                    await Task.yield()
                    #expect(MCPInvocation.tool == operation.rawValue)
                    return await Task {
                        do { try device.authorize(operation); return CallTool.Result.text("private-result") }
                        catch { return CallTool.Result.error("private-error") }
                    }.value
                }
                #expect(result.isError == (operation.controlCluster == nil))
                #expect(MCPInvocation.tool == nil)
            }
        }
        try await group.waitForAll()
    }
    let bad = try await log.call(tool: "commission_device", input: opSchema, args: ["secret": "private-password"]) {
        Issue.record("Invalid calls must never reach the handler")
        return .init()
    }
    #expect(bad.isError)
    let changes = await log.changes(after: 0)
    let entries = try #require(changes)
    #expect(entries.first?.result == .refused && entries.first?.node == nil)
    #expect(entries.filter { $0.result == .returned }.count == 6)
    #expect(entries.filter { $0.result == .error }.count == 4)
    #expect(entries.allSatisfy { $0.isWrite })
    let exported = try MatterJSON.stringify(entries.map(\.json))
    #expect(!exported.contains("private-") && !exported.contains("123456789") && !exported.contains("node_id"))
    let unchanged = await log.changes(after: entries[0].id)
    #expect(unchanged == nil)
}

@Test func operationRetentionIsBoundedEvenOnFailure() async throws {
    let log = MCPOperationLog()
    for _ in 0...MCPOperationLog.capacity {
        _ = try await log.call(tool: "get_device", input: opSchema, args: ["node_id": 1]) { .init() }
    }
    do {
        _ = try await log.call(tool: "get_device", input: opSchema, args: ["node_id": 1]) {
            throw MatterError.timeout("private-leak")
        }
        Issue.record("Unexpected success")
    } catch {}
    let entries = await log.changes(after: 0) ?? []
    #expect(entries.count == MCPOperationLog.capacity)
    #expect(entries.first?.result == .error && entries.last?.id == 3)
    #expect(entries.allSatisfy { !$0.isWrite })
    #expect(MCPInvocation.tool == nil)
}
