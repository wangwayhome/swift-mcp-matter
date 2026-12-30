import Foundation
import Testing
@testable import swift_mcp_matter

@Test func overviewSeparatesReportsChangesAndCapacity() throws {
    var sensor = WatchHealth(startedMS: 1_000)
    sensor.state = "reachable"
    sensor.latest = WatchTrace.capacity + 130
    sensor.reports = 13_531
    sensor.changes = 16_498
    var light = WatchHealth(startedMS: 1_200)
    light.state = "unreachable"
    light.reports = 7
    light.latest = 16
    light.offlineEvents = 1
    let device = WatchHealth(startedMS: 99_999)
    let summary = WatchOverview([.init(node: 771, health: sensor), .init(node: 821, health: light),
                                 .init(node: 1_037, health: device)], observedMS: 100_000)
    let totals = try #require(summary.json()["totals"] as? [String: Int])
    #expect(totals["watching"] == 3 && totals["reachable"] == 1)
    #expect(totals["unreachable"] == 1 && totals["unknown"] == 1)
    #expect(totals["latest"] == 16_530)
    #expect(totals["changes"] == 16_498 && totals["reports"] == 13_538)
    #expect(totals["retained"] == 16_400 && totals["evicted"] == 130 && totals["at_capacity"] == 1)
    #expect(totals["offline_events"] == 1 && totals["recoveries"] == 0)
    let text = try MatterJSON.stringify(summary.json())
    #expect(!text.contains("node_id") && !text.contains("watch_id") && !text.contains("events\" : ["))
    let mcp = try #require(summary.json(includeNodes: true)["devices"] as? [[String: Any]])
    #expect(mcp.compactMap { $0["node_id"] as? UInt64 } == [771, 821, 1_037])
    #expect(mcp.allSatisfy { $0["sample"] == nil && $0["watch_id"] == nil })
    let empty = try #require(WatchOverview([]).json()["totals"] as? [String: Int])
    #expect(empty.values.allSatisfy { $0 == 0 })
}

@Test func overviewOnlyPredictsAnActiveSteadyWatch() throws {
    let t = 61_500
    var h = WatchHealth(startedMS: 1_500)
    h.state = "reachable"
    h.latest = 112
    h.reports = 500
    h.changes = 99
    h.lastChangeMS = 60_000
    #expect(h.estimatedFullMS(at: t) == nil)
    h.changes = 100
    #expect(h.estimatedFullMS(at: t) == t + (16_384 - 112) * 600)
    #expect(h.estimatedFullMS(at: t - 1) == nil)
    #expect(h.estimatedFullMS(at: t + 60_000) == nil)
    h.latest = 16_384
    #expect(h.estimatedFullMS(at: t) == nil)
    h.latest = 300
    h.state = "unreachable"
    #expect(h.estimatedFullMS(at: t) == nil)
    h.state = "reachable"
    h.clockReversed = true
    #expect(h.estimatedFullMS(at: t) == nil)
    h.clockReversed = false
    h.offlineEvents = 1
    h.recoveries = 1
    #expect(h.estimatedFullMS(at: t) == nil)
    let encoded = try MatterJSON.stringify(h.json)
    let decoded = try JSONDecoder().decode(WatchHealth.self, from: Data(encoded.utf8))
    #expect(decoded.latest == 300 && decoded.offlineEvents == 1 && decoded.lastChangeMS == 60_000)
    #expect(decoded.lastReportMS == nil && decoded.startedMS == 1500 && decoded.reports == 500)
}

@Test func newMcpOwnerHasNoInheritedWatch() async {
    let controller = MatterController()
    let data = await controller.overview(owner: UUID())
    #expect(data.rows.isEmpty && data.total == 0)
}
