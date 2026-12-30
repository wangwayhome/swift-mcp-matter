import Foundation
import Testing
@testable import swift_mcp_matter

@Test func noPhantomReachability() {
    var data = AttributeValues()
    data.data[.init(0, 40, 1)] = "Vendor"
    #expect(throws: MatterError.self) { try data.topology() }
    data.data[.init(0, 29, 1)] = [NSNumber]()
    #expect(throws: MatterError.self) { try data.topology() }
}

@Test func topologyDoesNotForgetMissingEndpoints() throws {
    var data = AttributeValues()
    data.data[.init(0, 29, 0)] = [["0": NSNumber(value: 22)]]
    data.data[.init(0, 29, 1)] = [29, 40]
    data.data[.init(0, 29, 3)] = [1, 1, 2]
    data.data[.init(1, 29, 0)] = [["0": NSNumber(value: 259)]]
    data.data[.init(1, 29, 1)] = [6, 29]
    let (endpoints, warnings) = try data.topology()
    #expect(endpoints.map(\.id) == [0, 1, 2])
    #expect(endpoints[1].types == [259])
    #expect(!endpoints[1].isLight)
    #expect(warnings.count == 1)
    #expect(endpoints[2].clusters.isEmpty)
}

@Test func unitsNullsAndRanges() {
    func decode(_ key: String, _ value: Any) -> Reading? {
        MeasurementSpec.all.first { $0.key == key }?.decode(value)
    }
    #expect(decode("temperature_c", -755) == .number(-7.55))
    #expect(decode("temperature_c", -32768) == nil)
    #expect(decode("humidity_percent", 6675) == .number(66.75))
    #expect(decode("humidity_percent", 65535) == nil)
    #expect(decode("on", NSNull()) == nil)
    #expect(decode("on", false) == .flag(false))
    #expect(decode("occupied", 2) == .flag(false))
    #expect(decode("occupied", 3) == .flag(true))
    #expect(decode("power_w", -7125) == .number(-7.125))
    #expect(decode("battery_percent", 175) == .number(87.5))
    #expect(decode("lift_closed_percent", 9550) == .number(95.5))
    #expect(decode("energy_kwh", ["0": 122345000]) == .number(122.345))
    #expect(decode("level", 255) == nil)
    #expect(decode("color_temperature_mireds", 0) == nil)
    #expect(Set(MeasurementSpec.all.map(\.key)).count == MeasurementSpec.all.count)
}

@Test func capabilitiesDoNotInventAccess() throws {
    let missing = Capability(endpoint: 1, cluster: 6, values: AttributeValues())
    #expect(missing.commands == nil && missing.attributes == nil)
    let json = try MatterJSON.stringify(missing.json)
    let decoded = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    #expect(decoded["attributes"] is NSNull)
    var values = AttributeValues()
    values.data[.init(1, 6, 0xfffb)] = [NSNumber(value: 0)]
    values.data[.init(1, 6, 0xfff9)] = [NSNumber(value: 1), NSNumber(value: 0)]
    let filled = Capability(endpoint: 1, cluster: 6, values: values)
    #expect(filled.attributes == [0])
    #expect(filled.commands == [0, 1])
    #expect(MatterNames.cluster(6) == "OnOff")
}

@Test func offlineTrustIsOptionalButInvalidFilesFail() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect(try ProductionTrust.load(in: dir) == nil)
    let bad = #"{"source":"https://on.dcl.csa-iot.org/dcl/pki","updated":"","paa":["YWJj"],"cd":["YWJj"]}"#
    try Data(bad.utf8).write(to: dir.appendingPathComponent("production-trust.json"))
    #expect(throws: MatterError.self) { try ProductionTrust.load(in: dir) }
}

@Test func onlySingleFilteredLabelIsShown() {
    var state = AttributeValues()
    let key = AttributeKey(0, 0x3e, 1)
    #expect(state.localFabricLabel == nil)
    state.data[key] = [["5": ""]]
    #expect(state.localFabricLabel == nil)
    state.data[key] = [["5": "Matter Desk"]]
    #expect(state.localFabricLabel == "Matter Desk")
    state.data[key] = [["5": "Other"], ["5": "Matter Desk"]]
    #expect(state.localFabricLabel == nil)
}
