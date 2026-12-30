import Foundation
import Testing
@testable import swift_mcp_matter

private func haDiagnostic(_ attributes: [String: Any]) throws -> Data {
    let node: [String: Any] = ["node_id": 45678, "available": false, "attributes": attributes, "network": "private-credential"]
    return try JSONSerialization.data(withJSONObject: ["data": ["node": node]])
}

@Test func offlineImportExcludesCredentialsAndNodeIDs() throws {
    let data = try haDiagnostic([
        "0/29/0": [["0": 22, "1": 1]], "0/29/1": [29, 40, 62], "0/29/3": [1, 2],
        "0/40/15": "private-serial", "0/62/1": [["5": "private-label"]], "0/62/2": 5, "0/62/3": 4,
        "1/29/0": [["0": 266]], "1/29/1": [3, 4, 5, 6, 29], "1/6/0": true,
        "2/29/0": [["0": 266]], "2/29/1": [3, 4, 5, 6, 29], "2/6/0": false,
        "broken": "unrelated", "2/6/0/extra": true,
    ])
    let summary = try HomeAssistantSnapshot(data: data)
    #expect(summary.warnings.isEmpty)
    #expect(summary.available == false)
    #expect(summary.endpoints.map(\.id) == [0, 1, 2])
    #expect(summary.endpoints[0].readings["commissioned_fabrics"] == .number(4))
    #expect(summary.endpoints[1].readings["on"] == .flag(true))
    #expect(summary.endpoints[2].readings["on"] == .flag(false))
    let json = try MatterJSON.stringify(summary.json)
    #expect(!json.contains("private-"))
    #expect(!json.contains("node_id"))
    #expect(!json.contains("45678"))
    #expect(!json.contains("unrelated"))
    #expect(summary.json["live"] as? Bool == false)
}

@Test func offlineInputRejectsMalformedTypesAndOversizedFiles() throws {
    for data in [
        Data(), Data("[]".utf8), Data(repeating: 0, count: HomeAssistantSnapshot.maxBytes + 1),
        try haDiagnostic(["0/29/1": [29], "0/29/3": [65535]]),
        try haDiagnostic(["0/29/1": [29], "0/29/3": [true]]),
        try haDiagnostic(["0/29/1": [-1]]),
        try haDiagnostic(["0/29/1": ["no"]]),
        try haDiagnostic(["0/29/1": [1.5]]),
        try haDiagnostic(["0/29/1": [4294967296]]),
        try haDiagnostic(["0/29/1": [29], "0/29/0": [["0": -1]]]),
    ] {
        #expect(throws: MatterError.self) { try HomeAssistantSnapshot(data: data) }
    }
}

@Test func offlineImportDoesNotGuessMissingReadings() throws {
    let summary = try HomeAssistantSnapshot(data: haDiagnostic([
        "0/29/0": [["0": 22]], "0/29/1": [29], "0/29/3": [1, 2],
        "1/29/0": [["0": 266]], "1/29/1": [6], "1/6/0": NSNull(),
    ]))
    #expect(summary.endpoints[1].readings["on"] == nil)
    #expect(!summary.warnings.isEmpty)
}
