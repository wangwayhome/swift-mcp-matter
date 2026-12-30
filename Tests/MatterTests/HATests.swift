import Foundation
import Testing
@testable import swift_mcp_matter

private func fixture(_ changes: [String: Any] = [:]) throws -> Data {
    let paths: [String: Any] = [
        "0/29/0": [["0": 22]], "0/29/1": [40,29], "0/29/3": [1],
        "1/29/0": [["0": 266]], "1/29/1": [6], "1/6/0": true,
        "0/40/2": 151, "0/40/4": 27, "0/40/10": "1.0",
        "0/40/15": "private-serial", "0/40/5": "private-label", "0/62/1": [["0": "private-fabric"]]
    ]
    let node: [String: Any] = ["node_id": 71289273, "available": false,
        "attributes": paths.merging(changes) { _, value in value }]
    return try JSONSerialization.data(withJSONObject: ["data": ["node": node], "log": "private-log"] as [String: Any])
}

@Test func haComparisonSeparatesCachedFromLive() throws {
    let raw = try fixture()
    let ref = try HAReference(HomeAssistantSnapshot(data: raw))
    let text = try ref.text
    let cached = try HAReference.parse(text)
    let report = try HAComparison(cached, labDevice())
    #expect(report.different == 1 && report.same == 5 && report.unknown == 0)
    #expect(report.available == false && !report.livePartial)
    let field = try #require(report.rows.first { $0.key == "on" })
    #expect(field.cached == "开" && field.current == "关" && field.state == .different)
    let outputs = [text, try MatterJSON.stringify(report.json), report.markdown]
    #expect(outputs.allSatisfy { !$0.contains("private-") && !$0.contains("71289273") && !$0.contains("91827364") })
    #expect(report.json["ha_live"] as? Bool == false)
    #expect(report.markdown.contains("同步延迟"))
    #expect(try HAComparison(cached, labDevice(on: true)).different == 0)
}

@Test func haRequiresAnExplicitMatchingModel() throws {
    let ref = try HAReference(HomeAssistantSnapshot(data: fixture()))
    #expect(throws: MatterError.self) { try HAComparison(ref, labDevice(vendor: 700)) }
    for invalid: Any in [NSNull(), -1, true, 65536, 0.3, "151"] {
        let snapshot = try HomeAssistantSnapshot(data: fixture(["0/40/2": invalid]))
        #expect(snapshot.vendorID == nil)
        #expect(throws: MatterError.self) { try HAReference(snapshot) }
    }
}

@Test func incompleteComparisonsKeepGapsAndUnitPrecision() throws {
    let cache = try HomeAssistantSnapshot(data: fixture(["0/29/3": [1, 2], "1/29/1": [1026, 1029],
                                                         "1/1026/0": 2232, "1/1029/0": 6327]))
    let summary = try HAReference.parse(HAReference(cache).text)
    var device = labDevice(clusters: [1029, 1026], warnings: ["private-error"])
    device.endpoints[1].readings = ["temperature_c": .number(22.32)]
    let report = try HAComparison(summary, device)
    #expect(report.unknown == 3 && report.different == 0 && report.haPartial && report.livePartial)
    #expect(report.rows.first { $0.key == "temperature_c" }?.cached == "22.32 °C")
    #expect(report.rows.first { $0.key == "humidity_percent" }?.cached == "63.27%")
    #expect(!report.markdown.contains("private-error"))
}

@Test func haRejectsFilesPathsUnknownKeysAndMismatchedTypes() throws {
    let data = try fixture()
    let text = try HAReference(HomeAssistantSnapshot(data: data)).text
    for bad in [String(decoding: data, as: UTF8.self), "/nonexistent/diagnostic.json",
                String(repeating: "a", count: HAReference.maxBytes + 1),
                text.replacingOccurrences(of: "\"on\":true", with: "\"on\":3"),
                text.replacingOccurrences(of: "\"on\":true", with: "\"temperature_c\":30"),
                text.replacingOccurrences(of: "\"id\":1", with: "\"id\":0"),
                text.replacingOccurrences(of: "\"id\":1", with: "\"id\":1,\"node_id\":1"),
                text.replacingOccurrences(of: "\"partial\"", with: "\"name\":\"private\",\"partial\"")] {
        #expect(throws: MatterError.self) { try HAReference.parse(bad) }
    }
}
