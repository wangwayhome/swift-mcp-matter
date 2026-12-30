import Foundation
import Testing
@testable import swift_mcp_matter

@Test func multipleAdministratorsCanHaveTheSameVendor() throws {
    let groups = try ControllerGroup.summarize([(4631, 1), (65521, 2), (4937, 5), (4996, 7), (65521, 12)], local: 12)
    #expect(groups.map(\.name) == ["Alexa Elements", "Apple Home", "Apple Keychain", "Test"])
    #expect(groups.map(\.count) == [1, 1, 1, 2])
    #expect(groups.filter(\.includesLocal).count == 1)
    #expect(groups.last?.includesLocal == true)
    for group in groups {
        #expect(Set(group.json.keys) == ["vendor_id", "vendor", "count", "includes_local"])
    }
}

@Test func vendorNameAloneCannotIdentifyTheLocalController() {
    #expect(throws: MatterError.self) { try ControllerGroup.summarize([(65521, 1)], local: 2) }
    #expect(throws: MatterError.self) { try ControllerGroup.summarize([(65521, 1), (65521, 1)], local: 1) }
    #expect(throws: MatterError.self) { try ControllerGroup.summarize([(65521, 0)], local: 0) }
    #expect(throws: MatterError.self) { try ControllerGroup.summarize([(65521, 255)], local: 255) }
}

@Test func labelsAreNotGuessedForOtherVendors() throws {
    let groups = try ControllerGroup.summarize([(4447, 1), (24582, 2), (55555, 3)], local: 1)
    #expect(groups.map(\.name) == ["Aqara", "Google LLC", "Vendor 55555"])
}

@Test func controllerCountsMustAgreeBeforeReportingVacancies() throws {
    let groups = try ControllerGroup.summarize([(4631, 1), (65521, 2), (4937, 3), (4996, 4), (65521, 5)], local: 5)
    let full = try ControllerInventory(groups: groups, used: 5, capacity: 5)
    #expect(full.free == 0)
    #expect(full.summary.contains("Test × 2（含本机）"))
    let spare = try ControllerInventory(groups: groups, used: 5, capacity: 10)
    #expect(spare.free == 5)
    for (used, capacity) in [(4, 5), (5, 4), (5, 0), (5, 255), (0, 5)] {
        #expect(throws: MatterError.self) { try ControllerInventory(groups: groups, used: used, capacity: capacity) }
    }
    #expect(throws: MatterError.self) { try ControllerInventory(groups: groups, used: nil, capacity: 5) }
    #expect(throws: MatterError.self) { try ControllerInventory(groups: groups, used: 5, capacity: nil) }
    #expect(throws: MatterError.self) { try ControllerInventory(groups: [], used: 0, capacity: 5) }
}

@Test func vendorExportPreservesOrderAndUnknownResults() throws {
    let testGroups = try ControllerGroup.summarize([(65521, 1), (65521, 2), (65521, 3)], local: 1)
    let result = try ControllerInventory(groups: testGroups, used: 3, capacity: 5)
    let export = ControllerInventory.markdown([nil, result], at: Date(timeIntervalSince1970: 0))
    #expect(export.contains("已核实 1 台"))
    #expect(export.contains("| 1 | — | — | 未能核实 |"))
    #expect(export.contains("| 2 | 3 / 5 | 2 | Test × 3（含本机） |"))
    #expect(!export.contains("65521"))
    #expect(!export.contains("Home Assistant"))
}

@Test func outOfOrderControllerResultsStayWithTheirOwnDevice() async throws {
    let ids: [UInt64] = [91, 7, 0x1_0000_0001, 300, 2]
    let groups = try ControllerGroup.summarize([(65521, 1), (65521, 2)], local: 2)
    let results = await ControllerCheck.batch(ids) { id in
        if id == 7 { throw MatterError.timeout("离线") }
        if id == 91 { try await Task.sleep(for: .milliseconds(24)) }
        let capacity = id == 300 ? 2 : 5
        return try ControllerInventory(groups: groups, used: 2, capacity: capacity)
    }
    #expect(Set(results.keys) == Set(ids))
    #expect(results[7]?.problem?.contains("离线") == true)
    #expect(ids.map { results[$0]?.inventory?.free } == [3, nil, 3, 0, 3])
    #expect(results.values.allSatisfy { ($0.inventory == nil) != ($0.problem == nil) })
}
