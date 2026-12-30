import Foundation
import Testing
@testable import swift_mcp_matter

private let counter = AttributeKey(0, 0x33, 1)
private let uptime = AttributeKey(0, 0x33, 2)
private let power = AttributeKey(1, 6, 0)
private let origin = 1_770_000_000_000
private func time(_ delta: Int) -> Date { Date(epochMS: origin + delta) }

private func example() -> WatchJournal {
    var j = WatchJournal(started: time(0))
    j.updateState("reachable", at: time(1))
    j.report(counter, raw: 18, at: time(1))
    j.report(uptime, raw: 456789, at: time(1))
    j.report(power, raw: true, at: time(1))
    j.report(counter, raw: 21, at: time(401))
    j.report(uptime, raw: 222, at: time(450))
    j.event(.init(0, 0x33, 3), at: time(452))
    j.report(power, raw: false, at: time(453))
    j.report(power, raw: false, at: time(454))
    j.report(counter, raw: 1, at: time(901))
    j.report(uptime, raw: NSNull(), at: time(902))
    j.report(uptime, raw: 5, at: time(903))
    return j
}

@Test func restartsAvailabilityAndPowerAreIndependent() throws {
    var journal = example()
    let snapshot = journal.trace(at: time(904))
    let result = TraceActivity(snapshot.events)
    #expect(result.counts.counterRises == 1 && result.counts.counterFalls == 1)
    #expect(result.counts.uptimeDrops == 1 && result.counts.switches == 1)
    #expect(result.counts.deviceEvents == 1 && result.counts.invalidations == 1)
    #expect(result.counts == journal.health.activity && journal.health.offlineEvents == 0)
    #expect(result.signals.map(\.kind) == [.online, .rise, .uptime, .event, .power, .fall, .invalid])
    #expect(snapshot.summary["activity"] as? [String: Int] == result.counts.json)
    let recent = TraceActivity(Array(snapshot.events.dropFirst(4)))
    #expect(recent.counts.counterRises == 0 && recent.counts.uptimeDrops == 0)
    #expect(recent.counts.counterFalls == 1 && recent.counts.switches == 1)
    journal.updateState("unreachable", at: time(905))
    journal.updateState("reachable", at: time(908))
    journal.report(power, raw: true, at: time(909))
    journal.report(counter, raw: 22, at: time(910))
    journal.report(uptime, raw: 1, at: time(912))
    #expect(journal.health.activity == result.counts)
    #expect(journal.health.offlineEvents == 1 && journal.health.recoveries == 1)
    let text = try MatterJSON.stringify(journal.health.json)
    let decoded = try JSONDecoder().decode(WatchHealth.self, from: Data(text.utf8))
    #expect(decoded.activity == result.counts)
    var old = journal.health.json
    old["activity"] = nil
    let legacy = try JSONDecoder().decode(WatchHealth.self, from: Data(MatterJSON.stringify(old).utf8))
    #expect(legacy.activity == nil)
}

@Test func endpointSpecificCountersNeverCollide() {
    var j = WatchJournal(started: time(0))
    j.report(counter, raw: 20, at: time(1))
    j.report(.init(3, 0x33, 1), raw: 60, at: time(2))
    j.report(counter, raw: 21, at: time(3))
    j.report(.init(3, 0x33, 1), raw: 55, at: time(4))
    #expect(j.health.activity?.counterRises == 1 && j.health.activity?.counterFalls == 1)
    j.report(counter, raw: NSNull(), at: time(5))
    j.report(counter, raw: 275, at: time(6))
    #expect(j.health.activity?.counterRises == 1)
}

private func decode(_ page: String) throws -> [String: Any] {
    let part = try #require(page.components(separatedBy: "const activity=").last?.split(separator: ";").first)
    return try #require(JSONSerialization.jsonObject(with: Data(part.utf8)) as? [String: Any])
}

@Test func activityPageOmitsPrivateTimesAndCountsEveryKindExactlyOnce() throws {
    var j = example()
    j.updateState("unreachable", at: time(1000))
    j.updateState("unknown", at: time(1200))
    j.updateState("unreachable", at: time(1300))
    j.updateState("reachable", at: time(1900))
    let trace = j.trace(at: time(2000))
    #expect(j.health.offlineEvents == 1 && j.health.recoveries == 1)
    #expect(trace.summary["offline_events"] as? Int == 1 && trace.summary["recoveries"] as? Int == 1)
    let html = try ActivityReport.html(trace: trace)
    #expect(html.contains("default-src 'none'"))
    for label in ["timeMS", "456789", String(origin), "sensor.", "node_id", "watch_id",
                  "value\":", "fetch(", "/*ACTIVITY_DATA*/", "<script src"] {
        #expect(!html.contains(label))
    }
    let data = try decode(html)
    let bins = try #require(data["bins"] as? [[String: Any]])
    func sum(_ key: String) -> Int { bins.reduce(0) { $0 + ($1[key] as? Int ?? -1) } }
    #expect(bins.count == 96)
    #expect(sum("total") == trace.events.count)
    #expect(sum("changes") + sum("initial") + sum("invalid") + sum("device") + sum("connections") == trace.events.count)
    #expect(sum("offline") == 1 && sum("recovery") == 1)
    #expect(sum("rises") == 1 && sum("falls") == 1 && sum("power") == 1 && sum("drops") == 1)
    #expect(data["duration"] as? Int == 1999)
}

@Test func activityUsesOrderOnReversalAndBoundsLongEventLists() throws {
    var journal = WatchJournal(started: time(0))
    for i in 0..<1600 { journal.event(.init(1, 1, 1), at: time(1600 - i)) }
    let trace = journal.trace(at: time(1700))
    let report = try decode(ActivityReport.html(trace: trace))
    #expect(report["duration"] == nil && report["clockWarning"] as? Bool == true)
    #expect(report["signalCount"] as? Int == 1600)
    let markers = try #require(report["markers"] as? [[String: Any]])
    #expect(markers.count == 512)
    #expect(markers.first?["sequence"] as? String == "1600" && markers.last?["sequence"] as? String == "1089")
    #expect(markers.first?["offset"] as? Int == 1599)
    #expect(throws: MatterError.self) {
        try ActivityReport.html(trace: WatchTrace(startedMS: 1, capturedMS: 2, evicted: 0, events: []))
    }
}

@Test func activityCommandUsesNewFilesAndMatchesDesktopOutput() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let input = directory.appendingPathComponent("replay.json")
    let out = directory.appendingPathComponent("activity.html")
    let trace = example().trace(at: time(1200))
    try trace.text.write(to: input, atomically: true, encoding: .utf8)
    let args = ["--activity-report", input.path, out.path]
    _ = try ReplayCommand.run(args)
    #expect(try String(contentsOf: out, encoding: .utf8) == ActivityReport.html(trace: trace))
    #expect(throws: MatterError.self) { try ReplayCommand.run(args) }
    #expect(throws: MatterError.self) { try ReplayCommand.run(Array(args.dropLast())) }
}
