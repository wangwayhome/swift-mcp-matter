import Foundation
import Testing
@testable import swift_mcp_matter

@Test func callbackBeforeWaitIsKept() async throws {
    let p = PendingResult<Int>()
    p.finish(.success(5))
    p.finish(.success(9))
    let value = try await p.wait(seconds: 0.1, operation: "test")
    #expect(value == 5)
}

@Test func timeoutAndLateCallback() async throws {
    let p = PendingResult<Int>()
    do {
        _ = try await p.wait(seconds: 0.025, operation: "test")
        Issue.record("expected timeout")
    } catch MatterError.timeout { }
    p.finish(.success(1))
}

@Test func cancelledCallbackWait() async throws {
    let p = PendingResult<Int>()
    let task = Task { try await p.wait(seconds: 20, operation: "test") }
    task.cancel()
    do {
        _ = try await task.value
        Issue.record("expected cancellation")
    } catch is CancellationError {}
}

@Test func fabricIsExclusivelyOwned() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    do {
        let first = try FabricStore(rootURL: dir)
        try first.rememberDevice(nodeID: 1, name: "Test")
        _ = withExtendedLifetime(first) {
            #expect(throws: MatterError.self) { try FabricStore(rootURL: dir) }
        }
    }
    let reopened = try FabricStore(rootURL: dir)
    #expect(reopened.knownNodeIDs() == [1])
}

@Test func selectionMustBeUnambiguous() throws {
    #expect(try EndpointSelection.resolve(matches: [2], preferred: nil, clusterID: 6) == 2)
    #expect(try EndpointSelection.resolve(matches: [1, 2], preferred: 2, clusterID: 6) == 2)
    #expect(throws: MatterError.self) { try EndpointSelection.resolve(matches: [1, 2], preferred: nil, clusterID: 6) }
    #expect(throws: MatterError.self) { try EndpointSelection.resolve(matches: [1, 2], preferred: 3, clusterID: 6) }
    #expect(throws: MatterError.self) { try EndpointSelection.resolve(matches: [], preferred: nil, clusterID: 6) }
}

@Test func missingSecretsNeverReplaceAnExistingIdentity() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = try FabricStore(rootURL: dir)
    try store.rememberDevice(nodeID: 1, name: "Existing")
    #expect(throws: MatterError.self) { try store.rootKeyData() }
    #expect(throws: MatterError.self) { try store.ipk() }
    #expect(throws: MatterError.self) { try store.storageDirectory() }
    #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("ipk.bin").path))
    #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("root-key.bin").path))
    #expect(store.knownNodeIDs() == [1])
}

@Test func missingManifestNeverOverwritesAnExistingIdentity() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appendingPathComponent("root-key.bin")
    try Data([1, 2, 3]).write(to: file)
    #expect(throws: MatterError.self) { try FabricStore(rootURL: dir) }
    #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("fabric.json").path))
    #expect(try Data(contentsOf: file) == Data([1, 2, 3]))
}

@Test func reservedNodeIsRejectedWithoutIntegerOverflow() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let record = FabricRecord(fabricID: 1, vendorID: 65521, controllerNodeID: 2, nextNodeID: .max, devices: [])
    try JSONEncoder().encode(record).write(to: dir.appendingPathComponent("fabric.json"))
    let store = try FabricStore(rootURL: dir)
    #expect(throws: MatterError.self) { try store.allocateNodeID() }
    #expect(store.snapshot.nextNodeID == .max)
}
