import Foundation
import Testing
@testable import swift_mcp_matter

private let origin = 1_767_225_600_000
private let sensor = TraceChannel(endpoint: 1, key: "temperature_c")
private let switchChannel = TraceChannel(endpoint: 2, key: "on")
private let first = HistoryReport.Selection(channel: sensor, entity: "sensor.private_room")
private let second = HistoryReport.Selection(channel: switchChannel, entity: "switch.private_switch")
private let csv = """
entity_id,state,last_changed
sensor.private_room,21.37,2026-01-01T00:00:00Z
sensor.private_room,21.42,2026-01-01T00:00:01.350Z
sensor.private_room,21.42,2026-01-01T00:00:04Z
switch.private_switch,on,2026-01-01T00:00:00Z
switch.private_switch,off,2026-01-01T00:00:01.980Z
switch.private_switch,off,2026-01-01T00:00:04Z
"""

private func sample() -> WatchTrace {
    var stream = WatchJournal(started: .init(epochMS: origin))
    stream.report(.init(0, 0x33, 2), raw: 15, at: .init(epochMS: origin))
    stream.report(.init(1, 0x402, 0), raw: 2137, at: .init(epochMS: origin))
    stream.report(.init(2, 6, 0), raw: true, at: .init(epochMS: origin))
    stream.report(.init(1, 0x402, 0), raw: 2142, at: .init(epochMS: origin + 1000))
    stream.report(.init(2, 6, 0), raw: false, at: .init(epochMS: origin + 2000))
    return stream.trace(at: .init(epochMS: origin + 5000))
}

private func payload(_ html: String) throws -> [[String: Any]] {
    let fragment = try #require(html.components(separatedBy: "const report=").last?.split(separator: ";").first)
    let data = try #require(JSONSerialization.jsonObject(with: Data(fragment.utf8)) as? [String: Any])
    return try #require(data["tracks"] as? [[String: Any]])
}

@Test func reportRecomputesEveryWindowWithoutExportingEntitiesOrActualValues() throws {
    let history = try HAHistoryFile(csv)
    let html = try HistoryReport.html(trace: sample(), file: history, selections: [first, second])
    for privateText in ["2026-01-01", String(origin), "21.37", "21.42", "private_", "sensor.", "switch.",
                        "node_id", "watch_id", "/*HISTORY_DATA*/", "<script src", "fetch("] {
        #expect(!html.contains(privateText))
    }
    #expect(html.contains("default-src 'none'"))
    let tracks = try payload(html)
    #expect(tracks.count == 2)
    let frames = try #require(tracks.first?["frames"] as? [[String: Any]])
    #expect(frames.compactMap { $0["window"] as? Int } == HistoryReport.windows)
    #expect(frames[0]["median"] == nil && frames[0]["p95"] == nil)
    #expect((frames[0]["offsets"] as? [[Int]]) == [])
    #expect((frames[0]["reasons"] as? [[Int]])?.first == [1, 1])
    #expect((frames[2]["offsets"] as? [[Int]]) == [[1000, 350]])
    #expect(frames[2]["median"] as? Int == 350)
    let flags = try #require(tracks.last?["frames"] as? [[String: Any]])
    #expect((flags[0]["offsets"] as? [[Int]]) == [[2000, -20]])
    #expect(flags[0]["p95"] as? Int == 20)
    #expect(throws: MatterError.self) { try HistoryReport.html(trace: sample(), file: history, selections: []) }
    #expect(throws: MatterError.self) { try HistoryReport.html(trace: sample(), file: history, selections: [first, first]) }
    #expect(throws: MatterError.self) {
        try HistoryReport.html(trace: sample(), file: history, selections: [first], preferred: 1001)
    }
}

@Test func historyCommandWritesPrivateFilesAndRefusesOverwritesAndLinks() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let trace = dir.appendingPathComponent("trace.json")
    let history = dir.appendingPathComponent("history.csv")
    let report = dir.appendingPathComponent("report.html")
    try sample().text.write(to: trace, atomically: true, encoding: .utf8)
    try csv.write(to: history, atomically: true, encoding: .utf8)
    let args = ["--history-report", trace.path, history.path, report.path, "1", sensor.key, first.entity,
                "2", switchChannel.key, second.entity]
    _ = try ReplayCommand.run(args)
    let html = try String(contentsOf: report, encoding: .utf8)
    #expect(try payload(html).count == 2)
    let attrs = try FileManager.default.attributesOfItem(atPath: report.path)
    #expect(attrs[.posixPermissions] as? Int == 0o600)
    #expect(throws: MatterError.self) { try ReplayCommand.run(args) }
    #expect(throws: MatterError.self) { try ReplayCommand.run(Array(args.dropLast())) }
    #expect(throws: MatterError.self) { try ReplayCommand.run(["--trace-summary", history.path]) }
    let link = dir.appendingPathComponent("symlink")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: trace)
    #expect(throws: MatterError.self) { try HistoryReport.writeNew("replaced", to: link.path) }
    #expect(throws: MatterError.self) { try WatchTrace.load(link) }
    #expect(try WatchTrace.load(trace).events == sample().events)
    let raw = try ReplayCommand.run(["--ha-history-reference", history.path, second.entity])
    #expect(try HAHistorySeries.parse(raw).binary)
    let result = try ReplayCommand.run(["--compare-ha-history", trace.path, "2", "on", history.path, second.entity])
    let obj = try #require(JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: Any])
    #expect(obj["matched"] as? Int == 1 && obj["median_delta_ms"] as? Int == -20)
}

@MainActor
private func finish(_ workspace: ReplayWorkspace) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while workspace.busy, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
    try #require(!workspace.busy)
    try #require(workspace.problem == nil)
}

@MainActor
@Test func desktopSelectionsCannotMixSnapshotsOrUseCancelledResults() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try csv.write(to: url, atomically: true, encoding: .utf8)
    let desk = ReplayWorkspace()
    desk.set(sample(), node: 8, title: "lab")
    #expect(desk.channel == sensor)
    #expect(desk.plot?.samples.count == 2)
    desk.loadHistory(url)
    try await finish(desk)
    desk.entity = first.entity
    desk.compare()
    try await finish(desk)
    #expect(desk.offsetPlot?.samples.first?.value == 350)
    desk.addSelection()
    desk.addSelection()
    #expect(desk.selections == [first])
    desk.select(switchChannel)
    #expect(desk.entity.isEmpty && desk.offsetPlot == nil && desk.comparison == nil)
    desk.entity = second.entity
    desk.compare()
    try await finish(desk)
    desk.addSelection()
    #expect(desk.selections == [first, second])
    desk.select(sensor)
    #expect(desk.entity == first.entity)
    var html = ""
    desk.exportHTML(combined: true) { html = $0 }
    try await finish(desk)
    #expect(try payload(html).count == 2)
    desk.removeSelection(second)
    #expect(desk.selections == [first])
    desk.window = 100
    desk.compare()
    try await finish(desk)
    #expect(desk.comparison?.matched == 0 && desk.offsetPlot?.samples.isEmpty == true)
    desk.set(sample(), node: 8, title: "lab")
    #expect(desk.selections.isEmpty && desk.history != nil && desk.comparison == nil)
    desk.compare()
    desk.set(sample(), node: 9, title: "another")
    try await Task.sleep(for: .milliseconds(20))
    #expect(!desk.busy && desk.comparison == nil && desk.history == nil && desk.entity.isEmpty)
    desk.loadHistory(url)
    desk.clear()
    try await Task.sleep(for: .milliseconds(20))
    #expect(desk.snapshot == nil && desk.history == nil && desk.plot == nil)
}

@Test func reducedPlotPreservesExtremesAndAllScrubberPositions() throws {
    let samples = (0..<16_384).map { i -> TracePlot.Sample in
        let v: Double = i == 700 ? -200 : (i == 56 ? 100 : 0)
        return .init(id: i, ms: i * 10, value: v, segment: 0)
    }
    let graph = TracePlot(samples: samples, deltas: true)
    #expect(graph.visible.count <= 800)
    let ids = graph.visible.map(\.id)
    #expect(ids == ids.sorted() && ids.first == 0 && ids.last == 16_383)
    #expect(ids.contains(56) && ids.contains(700) && graph.peak == 700)
    #expect(graph.domain.contains(100) && graph.domain.contains(-200))
    #expect(graph.closest(to: 3521) == 352 && graph.closest(to: 3528) == 353)
    #expect(graph.closest(to: -1) == 0 && graph.closest(to: 999_999) == 16_383)
    #expect(TracePlot(samples: samples, deltas: false).peak == 56)
    #expect(TracePlot(samples: [], deltas: false).closest(to: 0) == nil)
}
