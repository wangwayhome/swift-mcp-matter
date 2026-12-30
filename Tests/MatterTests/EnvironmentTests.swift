import Testing
@testable import swift_mcp_matter

@Test func liftDirectionAndInvalidArguments() throws {
    #expect(try CoverAction(action: "position", openPercent: 75) == .position(2500))
    #expect(try CoverAction(action: "position", openPercent: 0) == .position(10000))
    #expect(try CoverAction(action: "position", openPercent: 100) == .position(0))
    #expect(throws: MatterError.self) { try CoverAction(action: "open", openPercent: 1) }
    #expect(throws: MatterError.self) { try CoverAction(action: "position", openPercent: 101) }
    #expect(throws: MatterError.self) { try CoverAction(action: "position", openPercent: nil) }
}

@Test func thermostatLimitsAndDeadBand() throws {
    let heating = try ClimateSetpoint(kind: "heating", celsius: 20.5)
    let cooling = try ClimateSetpoint(kind: "cooling", celsius: 21.75)
    #expect(heating.hundredths == 2050 && heating.attribute == 0x12)
    #expect(cooling.hundredths == 2175 && cooling.attribute == 0x11)
    var values: [UInt32: Int] = [0xfffc: 0x23, 0x11: 2400, 0x12: 1800, 0x15: 500, 0x16: 3000, 5: 1600, 6: 3200, 0x19: 20]
    try heating.validate(values)
    try cooling.validate(values)
    values[0x11] = 2200
    #expect(throws: MatterError.self) { try heating.validate(values) }
    values[0x12] = 2100
    #expect(throws: MatterError.self) { try cooling.validate(values) }
    values[0xfffc] = 1
    #expect(throws: MatterError.self) { try cooling.validate(values) }
    values[0x16] = 2000
    #expect(throws: MatterError.self) { try heating.validate(values) }
    #expect(throws: MatterError.self) { try ClimateSetpoint(kind: "heating", celsius: .nan) }
    #expect(throws: MatterError.self) { try ClimateSetpoint(kind: "heating", celsius: 10.123) }
}
