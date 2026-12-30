import Foundation
import Testing
import MCP
@testable import swift_mcp_matter

private func sampleSchema() -> ToolInput {
    ToolInput([
        "type": "object",
        "properties": [
            "node_id": ["type": "integer"], "endpoint": ["type": "integer"], "cluster_id": ["type": "integer"],
            "action": ["type": "string", "enum": ["on", "off"]], "duration": ["type": "integer", "minimum": 180, "maximum": 900],
            "command_fields": ["type": "string"], "read_only": ["type": "boolean"],
            "confirm": ["type": "boolean", "const": true]
        ],
        "required": ["node_id", "confirm"],
    ])
}

@Test func invalidOptionalFieldsFailClosed() throws {
    let schema = sampleSchema()
    let base: [String: Value] = ["node_id": 1, "confirm": true]
    try schema.validate(base)
    try schema.validate(["node_id": "18446744073709551615", "confirm": true, "read_only": false, "endpoint": 0, "cluster_id": 6])
    try schema.validate(["node_id": 3, "duration": 180, "action": "on", "endpoint": 65534, "confirm": true])
    let bad: [[String: Value]] = [
        ["endpoint": -1], ["endpoint": 65535], ["endpoint": true], ["endpont": 1], ["confirm": false],
        ["confirm": "true"], ["confirm": 1], ["node_id": 0], ["duration": 901], ["duration": "250"],
        ["node_id": "01"], ["read_only": "false"], ["command_fields": ["0": 0]], ["cluster_id": 4294967295],
        ["duration": 179], ["action": "invalid"], ["endpoint": .null], ["command_fields": 1],
    ]
    for item in bad {
        let args = base.merging(item) { _, new in new }
        #expect(throws: MatterError.self) { try schema.validate(args) }
    }
    #expect(throws: MatterError.self) { try schema.validate(["node_id": 1]) }
    #expect(throws: MatterError.self) { try schema.validate([:]) }
}

@Test func commandsThatAffectAdministrationNeedConfirmation() throws {
    for cluster: UInt32 in [0x001f, 0x0030, 0x0031, 0x003c, 0x003e, 0x003f, 0x101] {
        #expect(throws: MatterError.self) { try CommandPolicy.validate(cluster: cluster, command: 0, confirmed: false) }
        try CommandPolicy.validate(cluster: cluster, command: 0, confirmed: true)
    }
    try CommandPolicy.validate(cluster: 6, command: 0, confirmed: false)
    #expect(throws: MatterError.self) { try CommandPolicy.validate(cluster: 6, command: .max, confirmed: true) }
}

@Test func preexistingDevicePermissionsSurviveUpgrades() throws {
    let data = Data(#"{"nodeID":34,"name":"Legacy","commissionedAt":"2024-02-15T12:44:26Z"}"#.utf8)
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let device = try decoder.decode(DeviceRecord.self, from: data)
    #expect(device.id == 34 && device.name == "Legacy" && device.attestation == nil)
    #expect(device.readOnly != true)
}

@Test func roomAndPermissionsPersistWithoutRenumbering() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    do {
        let store = try FabricStore(rootURL: dir)
        try store.rememberDevice(nodeID: 2, name: "Test", attestation: "verified", readOnly: false)
        try store.updateDevice(nodeID: 2, name: "  reading lamp  ", room: "  office ", readOnly: true)
        #expect(throws: MatterError.self) {
            try store.updateDevice(nodeID: 2, name: "a", room: String(repeating: "X", count: 49), readOnly: false)
        }
        #expect(throws: MatterError.self) {
            try store.updateDevice(nodeID: 3, name: "", room: "", readOnly: false)
        }
    }
    let after = try FabricStore(rootURL: dir)
    let record = try #require(after.snapshot.devices.first)
    #expect(record.name == "reading lamp" && record.room == "office")
    #expect(record.nodeID == 2 && record.attestation == "verified" && record.readOnly == true)
}
