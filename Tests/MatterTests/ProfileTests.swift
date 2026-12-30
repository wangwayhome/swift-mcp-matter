import Testing
import Foundation
@testable import swift_mcp_matter

private func profile(_ snapshot: DeviceSnapshot, incomplete: Bool = false, newer: Bool = false) throws -> CapabilityProfile {
    var capabilities = [Capability]()
    for ep in snapshot.endpoints {
        for cluster in ep.clusters {
            var data = AttributeValues()
            let changing = cluster == 6 && newer
            if !incomplete || cluster != 6 {
                data.data[.init(ep.id, cluster, 0xfffb)] = (changing ? [0, 2] : [0, 1]) as [NSNumber]
            }
            data.data[.init(ep.id, cluster, 0xfff9)] = (changing ? [2, 4] : [2]) as [NSNumber]
            data.data[.init(ep.id, cluster, 0xfffd)] = NSNumber(value: changing ? 2 : 1)
            data.data[.init(ep.id, cluster, 0xfffc)] = NSNumber(value: changing ? 8 : 0)
            capabilities.append(Capability(endpoint: ep.id, cluster: cluster, values: data))
        }
    }
    return try CapabilityProfile(snapshot: snapshot, capabilities: capabilities)
}

@Test func sameModelProfilesIgnoreFabricNamesAndLiveValues() throws {
    let a = try profile(labDevice())
    let b = try profile(labDevice(42, on: true))
    let diff = try ProfileDiff(a, b)
    #expect(diff.changes.isEmpty)
    #expect(a.complete)
    let text = try a.text
    #expect(!text.contains("private-") && !text.contains("91827364") && !text.contains("nodeID"))
    #expect(try !MatterJSON.stringify(diff.json).contains("private"))
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try text.write(to: url, atomically: true, encoding: .utf8)
    let parsed = try CapabilityProfile.load(url)
    #expect(try ProfileDiff(parsed, b).changes.isEmpty)
}

@Test func missingAttributeListIsUnknownNotRemoved() throws {
    let a = try profile(labDevice())
    let b = try profile(labDevice(), incomplete: true)
    let diff = try ProfileDiff(a, b)
    #expect(!b.complete)
    #expect(diff.unknown == 1 && diff.differences == 0)
    #expect(diff.changes.first?.kind == .unknown)
    #expect(diff.changes.first?.path == "EP 1 / 0x0006")
    #expect(!diff.changes.contains { $0.kind == .removed })
}

@Test func simulatedUpgradeIdentifiesGranularChangesOnce() throws {
    let a = try profile(labDevice())
    var device = labDevice(clusters: [6, 8], firmware: "2|[example](file)")
    device.endpoints.append(.init(id: 2, types: [259], clusters: [6, 8, 29]))
    let b = try profile(device, newer: true)
    let diff = try ProfileDiff(a, b)
    #expect(diff.changes.map(\.kind).filter { $0 == .removed }.count == 1)
    #expect(diff.changes.filter { $0.path.hasPrefix("EP 2") }.count == 1)
    #expect(diff.differences == 8 && diff.unknown == 0)
    #expect(diff.changes.contains { $0.subject == "功能位" && $0.after == "0x00000008" })
    #expect(diff.changes.contains { $0.subject == "命令 0x0004" && $0.kind == .added })
    #expect(Set(diff.changes.map(\.id)).count == diff.changes.count)
    #expect(diff.markdown.contains("2\\|\\[example\\]"))
    let reverse = try ProfileDiff(b, a)
    #expect(reverse.differences == diff.differences)
    #expect(reverse.changes.filter { $0.kind == .added }.count == 1)
}

@Test func baselineRejectsConflictsAndInvalidPaths() throws {
    let a = try profile(labDevice())
    let b = try profile(labDevice(vendor: 335))
    #expect(throws: MatterError.self) { try ProfileDiff(a, b) }
    #expect(throws: MatterError.self) { try profile(labDevice(warnings: ["missing endpoint"])) }
    #expect(throws: MatterError.self) { try profile(labDevice(clusters: [6, 6])) }
    #expect(throws: MatterError.self) { try CapabilityProfile(snapshot: labDevice(), capabilities: []) }
    #expect(throws: MatterError.self) { try profile(labDevice(firmware: "multi\nline")) }
}

@Test func baselinesSurviveRestartAndNeverSilentlyReplaceExistingRecords() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let files = PrivateLabFiles(root: root)
    var history = BaselineLibrary()
    history.open(files)
    let a = try profile(labDevice())
    let b = try profile(labDevice(), incomplete: true)
    #expect(throws: MatterError.self) { try history.add(b, node: 1) }
    let first = try history.add(a, node: 1)
    _ = try history.add(a, node: 2)
    for _ in 1..<BaselineLibrary.capacity { _ = try history.add(a, node: 1) }
    #expect(throws: MatterError.self) { try history.add(a, node: 1) }
    var loaded = BaselineLibrary()
    loaded.open(files)
    #expect(loaded.list(1).last?.id == first.id && loaded.list(2).count == 1)
    try loaded.remove(first.id, node: 1)
    #expect(loaded.list(1).count == BaselineLibrary.capacity - 1)
    try loaded.remove(nil, node: 1)
    #expect(loaded.list(1).isEmpty && loaded.list(2).count == 1)
}
