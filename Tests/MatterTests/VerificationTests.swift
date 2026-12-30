import Foundation
import Testing
@testable import swift_mcp_matter

private actor FakeBulb {
    var state: LightState
    let fail: LightAction?
    var actions: [LightAction] = []
    let delay: Bool

    init(_ original: LightState, fail: LightAction? = nil, delay: Bool = false) {
        state = original
        self.fail = fail
        self.delay = delay
    }

    nonisolated var driver: LightDriver {
        .init(read: { await self.state }, send: { try await self.send($0) })
    }

    func send(_ action: LightAction) async throws {
        actions.append(action)
        if action == fail { throw MatterError.timeout("simulated") }
        switch action {
        case .power(let flag): state.on = flag
        case .level(let level): state.level = level
        case .temperature(let value): state.mireds = value
        }
        if delay && action == .power(true) { try await Task.sleep(for: .seconds(10)) }
    }
}

private func bulb(on: Bool = false) -> EndpointSummary {
    .init(id: 1, types: [0x010c], clusters: [6, 8, 0x300], readings: [
        "on": .flag(on), "level": .number(229), "color_temperature_mireds": .number(344),
        "min_mireds": .number(153), "max_mireds": .number(500), "color_mode": .number(2),
    ])
}

@Test func testRejectsPlugsAndMissingBaseline() {
    for device in [266, 259, 22] {
        let ep = EndpointSummary(id: 1, types: [UInt32(device)], clusters: [6], readings: ["on": .flag(false)])
        #expect(throws: MatterError.self) { try LightPlan(ep) }
    }
    var light = bulb()
    light.readings["level"] = nil
    #expect(throws: MatterError.self) { try LightPlan(light) }
}

@Test(arguments: [false, true])
func livePlanRestoresBothStartingStates(on: Bool) async throws {
    let plan = try LightPlan(bulb(on: on))
    let fake = FakeBulb(plan.original)
    let result = try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "Sample | Light", id: 1)
    #expect(result.passed)
    #expect(result.restored == true)
    #expect(await fake.state == plan.original)
    #expect(result.markdown.contains("Sample \\| Light"))
    #expect(result.steps.contains { $0.name == "色温" })
    _ = try MatterJSON.stringify(result.json)
}

@Test func testDoesNotChangeRGBMode() throws {
    var ep = bulb()
    ep.readings["color_mode"] = .number(1)
    let plan = try LightPlan(ep)
    #expect(plan.actions == [.power(true), .level(127)])
}

@Test func failureHaltsAndRestores() async throws {
    let plan = try LightPlan(bulb())
    let fake = FakeBulb(plan.original, fail: .level(127))
    let result = try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1)
    #expect(!result.passed && result.restored == true)
    #expect(await fake.actions == [.power(true), .level(127), .power(false)])
}

@Test func failedRestorationIsReported() async throws {
    let plan = try LightPlan(bulb())
    let fake = FakeBulb(plan.original, fail: .power(false))
    let result = try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1)
    #expect(!result.passed && result.restored == false)
    #expect(result.steps.last?.status == .failed)
}

@Test func changedBaselinePreventsWrites() async throws {
    let plan = try LightPlan(bulb())
    let fake = FakeBulb(.init(on: true, level: 102, mireds: 222))
    await #expect(throws: MatterError.self) {
        try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1)
    }
    #expect(await fake.actions.isEmpty)
}

@Test func cancellationStillRestores() async throws {
    let plan = try LightPlan(bulb())
    let fake = FakeBulb(plan.original, delay: true)
    let task = Task { try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1) }
    for _ in 0..<100 where await fake.actions.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
    task.cancel()
    let result = try await task.value
    #expect(result.restored == true && !result.passed)
    #expect(await fake.state == plan.original)
}

@Test func reportsStayBoundedAndSeparateByNode() {
    var log = VerificationHistory()
    for index in 0...15 {
        log.add(VerificationReport(name: "Test \(index)", nodeID: 1, endpoint: nil, mode: "read"))
    }
    log.add(VerificationReport(name: "Other", nodeID: 2, endpoint: 2, mode: "light"))
    #expect(log.entries[1]?.count == 10)
    #expect(log.entries[1]?.first?.name == "Test 15")
    #expect(log.entries[1]?.last?.name == "Test 6")
    #expect(log.entries[2]?.first?.name == "Other")
    #expect(log.revision == 17)
    log.remove(1)
    #expect(log.revision == 18 && log.entries[1] == nil)
    #expect(log.entries[2]?.count == 1)
}

/// Another controller adjusts the level between our verified command and our next write.
private actor SharedBulb {
    var state: LightState
    let after: LightAction
    let changeOnRead: Int
    let loseReply: Bool
    var actions = [LightAction]()
    var readsAfterAction = 0

    init(_ initial: LightState, after: LightAction, changeOnRead: Int = 2, loseReply: Bool = false) {
        state = initial
        self.after = after
        self.changeOnRead = changeOnRead
        self.loseReply = loseReply
    }

    func apply(_ action: LightAction) throws {
        switch action {
        case .power(let flag): state.on = flag
        case .level(let value): state.level = value
        case .temperature(let value): state.mireds = value
        }
        actions.append(action)
        readsAfterAction = 0
        if action == after && loseReply { throw MatterError.timeout("simulated") }
    }

    func read() -> LightState {
        readsAfterAction += 1
        if actions.last == after, readsAfterAction == changeOnRead { state.level = 69 }
        return state
    }

    nonisolated var driver: LightDriver {
        .init(read: { await self.read() }, send: { try await self.apply($0) })
    }
}

@Test(arguments: [LightAction.level(127), .temperature(250), .temperature(344)], [false, true])
func overlappingDimmerDoesNotGetOverwritten(action: LightAction, loseReply: Bool) async throws {
    let plan = try LightPlan(bulb(on: true))
    let fake = SharedBulb(plan.original, after: action, changeOnRead: 1, loseReply: loseReply)
    let result = try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1)
    #expect(!result.passed && result.restored == false)
    #expect(result.steps.last?.name == "状态冲突")
    #expect(await fake.actions.last == action)
    #expect(await fake.state.level == 69)
}

@Test(arguments: [LightAction.power(false), .level(127), .temperature(250)])
func appliedWriteWithLostReplyStillRestores(action: LightAction) async throws {
    let plan = try LightPlan(bulb(on: true))
    let fake = SharedBulb(plan.original, after: action, changeOnRead: -1, loseReply: true)
    let result = try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1)
    #expect(!result.passed && result.restored == true)
    #expect(!result.steps.contains { $0.name == "状态冲突" })
    #expect(await fake.state == plan.original)
    #expect(await fake.actions.filter { $0 == action }.count == 1)
}

@Test(arguments: [LightAction.power(true), .level(127), .temperature(250), .temperature(344)])
func conflictingReadingPreservesConcurrentChange(after: LightAction) async throws {
    let plan = try LightPlan(bulb())
    let fake = SharedBulb(plan.original, after: after)
    let result = try await LightVerification(driver: fake.driver, plan: plan, attempts: 1).run(name: "light", id: 1)
    #expect(!result.passed && result.restored == false)
    #expect(result.steps.last?.name == "状态冲突")
    #expect(await fake.actions.last == after)
    #expect(await fake.state.level == 69)
}
