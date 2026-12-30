import Foundation
import Testing
@testable import swift_mcp_matter

private let temperatureKey = AttributeKey(1, 0x402, 0)

@Test func duplicateReportsUpdateReceiptButAreNotChanges() throws {
    var journal = WatchJournal(started: .init(epochMS: 500))
    journal.updateState("reachable", at: .init(epochMS: 520))
    for t in [554, 1555, 2562] {
        let date = Date(epochMS: t)
        journal.received(at: date)
        journal.report(temperatureKey, raw: 2100, at: date)
    }
    #expect(journal.health.reports == 3)
    #expect(journal.health.lastReportMS == 2562)
    #expect(journal.health.longestReportGapMS == 1007)
    #expect(journal.health.changes == 0)
    #expect(journal.health.latest == 2)
    #expect(journal.recent.events.last?.json["time_ms"] as? Int == 554)
    journal.report(temperatureKey, raw: 2101, at: Date(epochMS: 2563))
    #expect(journal.health.changes == 1)
    #expect(journal.health.lastChangeMS == 2563)
    journal.report(temperatureKey, raw: NSNull(), at: Date(epochMS: 2565))
    journal.report(temperatureKey, raw: 2102, at: Date(epochMS: 2566))
    #expect(journal.health.changes == 1)
    #expect(journal.recent.events.last?.kind == "initial")
    try journal.trace().validate()
}

@Test func observedConnectionRecoveryStartsNewValues() throws {
    var journal = WatchJournal()
    journal.updateState("reachable")
    journal.report(temperatureKey, raw: 1234)
    for s in ["unreachable", "unreachable", "unknown", "unreachable", "reachable", "reachable"] {
        journal.updateState(s)
    }
    journal.report(temperatureKey, raw: 1235)
    #expect(journal.health.offlineEvents == 1)
    #expect(journal.health.recoveries == 1)
    #expect(journal.health.unavailableSinceMS == nil)
    #expect(journal.health.changes == 0)
    #expect(journal.recent.events.last?.kind == "initial")
    #expect(!journal.health.clockReversed)
    journal.received(at: Date(epochMS: 50))
    journal.event(.init(1, 6, 0), at: Date(epochMS: 50))
    #expect(journal.health.clockReversed)
    let trace = journal.trace()
    try trace.validate()
    #expect(trace.clockReversed)
    #expect(trace.events.last?.event == 0 && trace.events.last?.key == nil)
}

@Test func longRingRecoversEvictedRecentPagesAndPinsTheSnapshot() throws {
    var stream = WatchJournal(started: Date(epochMS: 0))
    for i in 1...600 {
        stream.report(temperatureKey, raw: i, at: Date(epochMS: i))
    }
    #expect(stream.recent.events.count == 256)
    #expect(stream.recent.page(after: 0, limit: 50)["gap"] as? Bool == true)
    let start = try stream.page(after: 0, through: nil, limit: 512)
    #expect(start.events.count == 512 && start.next == 512)
    #expect(start.through == 600 && !start.complete && !start.gap)
    stream.report(temperatureKey, raw: 123, at: Date(epochMS: 620))
    let end = try stream.page(after: start.next, through: start.through, limit: 512)
    #expect(end.events.count == 88 && end.complete && end.next == 600)
    #expect((start.events + end.events).map(\.sequence) == Array(1...600))
    #expect(throws: MatterError.self) { try stream.page(after: 0, through: nil, limit: 513) }
    #expect(throws: MatterError.self) { try stream.page(after: -1, through: nil, limit: 1) }
    #expect(throws: MatterError.self) { try stream.page(after: Int.max, through: nil, limit: 1) }
    #expect(throws: MatterError.self) { try stream.page(after: 3, through: 2, limit: 1) }
    #expect(throws: MatterError.self) { try stream.page(after: 0, through: 602, limit: 1) }
}

@Test func ringWrapNeverSplicesOrMislabelsOldCursors() throws {
    var history = WatchJournal(started: Date(epochMS: 0))
    let total = WatchTrace.capacity + 411
    for i in 1...total {
        history.report(temperatureKey, raw: i, at: Date(epochMS: i))
    }
    let full = history.trace()
    #expect(full.evicted == 411)
    #expect(full.events.count == WatchTrace.capacity)
    #expect(full.events.first?.sequence == 412 && full.events.last?.sequence == total)
    #expect(full.events.map(\.timeMS) == Array(412...total))
    try full.validate()
    let page1 = try history.page(after: 0, through: 409, limit: 20)
    #expect(page1.gap && page1.events.isEmpty && page1.complete && page1.next == 409)
    let page2 = try history.page(after: 405, through: 500, limit: 20)
    #expect(page2.gap && page2.next == 431 && page2.events.first?.sequence == 412)
    let page3 = try history.page(after: 411, through: 480, limit: 120)
    #expect(!page3.gap && page3.events.count == 69 && page3.complete)
}

@Test func portableReplayOnlyStoresNormalizedFieldsAndRejectsGaps() throws {
    var stream = WatchJournal()
    stream.updateState("reachable")
    stream.report(.init(0, 40, 15), raw: "private-serial")
    stream.report(.init(1, 6, 0), raw: true)
    stream.report(.init(1, 6, 0), raw: false)
    stream.event(.init(1, 6, 0))
    let trace = stream.trace()
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let text = try trace.text
    #expect(!text.contains("private") && !text.contains("node") && !text.contains("watch_id"))
    #expect(trace.channels.count == 1)
    #expect(trace.events.map(\.value) == [nil, 1, 0, nil])
    try text.write(to: file, atomically: true, encoding: .utf8)
    #expect(try WatchTrace.load(file).events == trace.events)
    let bad = WatchTrace(startedMS: 0, capturedMS: 1, evicted: 1, events: trace.events)
    #expect(throws: MatterError.self) { try bad.validate() }
    let overflow = WatchTrace(startedMS: 0, capturedMS: 1, evicted: .max, events: trace.events)
    #expect(throws: MatterError.self) { try overflow.validate() }
}

@Test func refreshMergesInFlightChangesWithoutApplyingOldOrCachedValues() throws {
    var screen = labDevice()
    let request = screen.date.addingTimeInterval(-1)
    screen.readingsRequestedAt = request
    let key = AttributeKey(1, 6, 0)
    var old = EventBuffer()
    old.report(key, raw: false, at: request.addingTimeInterval(-5))
    old.report(key, raw: true, at: request.addingTimeInterval(-3))
    screen.mergeReports(old, after: 0)
    #expect(screen.endpoints[1].readings["on"] == .flag(false))
    var log = EventBuffer()
    log.report(key, raw: true, at: request.addingTimeInterval(0.2))
    screen.mergeReports(log, after: 0)
    #expect(screen.endpoints[1].readings["on"] == .flag(false))
    log.report(key, raw: false, at: request.addingTimeInterval(0.4))
    log.report(key, raw: true, at: request.addingTimeInterval(0.6))
    log.report(temperatureKey, raw: 2314, at: screen.date)
    screen.mergeReports(log, after: 1)
    #expect(screen.endpoints[1].readings == ["on": .flag(true)])
    let last = log.sequence
    log.report(key, raw: nil, at: screen.date.addingTimeInterval(1))
    screen.mergeReports(log, after: last)
    #expect(screen.endpoints[1].readings.isEmpty)
}

@Test func unchangedReportsPreserveClockWarningsAcrossSerialization() throws {
    var journal = WatchJournal(started: .init(epochMS: 0))
    journal.report(temperatureKey, raw: 2100, at: .init(epochMS: 1000))
    journal.received(at: .init(epochMS: 2000))
    journal.received(at: .init(epochMS: 1900))
    journal.report(temperatureKey, raw: 2100, at: .init(epochMS: 1900))
    let trace = journal.trace(at: .init(epochMS: 3000))
    #expect(trace.events.count == 1)
    let imported = try JSONDecoder().decode(WatchTrace.self, from: Data(trace.text.utf8))
    #expect(imported.clockReversed)
    #expect(try journal.page(after: 0, through: nil, limit: 1).clockWarning)
}

@Test func normalizedTraceRejectsImpossibleRangesAndFractionalWireValues() throws {
    for (key, valid, invalid) in [("humidity_percent", 99.99, -0.01), ("temperature_c", -0.05, 22.001),
                                  ("occupied", 1, 2), ("on", 0, -1), ("energy_kwh", 0.000001, 0.0000001),
                                  ("level", 254, 255), ("battery_percent", 99.5, 99.4)] {
        let channel = TraceChannel(endpoint: 1, key: key)
        let spec = try #require(channel.spec)
        #expect(spec.acceptsNormalized(valid))
        #expect(!spec.acceptsNormalized(invalid))
        #expect(!spec.acceptsNormalized(.nan))
        let event = #"{"sequence":1,"kind":"initial","timeMS":1,"endpoint":1,"key":"\#(key)","value":\#(invalid)}"#
        let bad = try JSONDecoder().decode(TraceEntry.self, from: Data(event.utf8))
        #expect(!bad.valid)
    }
}
