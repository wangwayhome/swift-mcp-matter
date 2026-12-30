import Foundation
import Testing
@testable import swift_mcp_matter

private func journal(_ count: Int) -> WatchJournal {
    var result = WatchJournal(started: .init(epochMS: 100))
    for i in 1..<(count + 1) {
        result.report(.init(1, 0x402, 0), raw: 2000 + (i % 17), at: Date(epochMS: i + 100))
    }
    return result
}

private func folder() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    return dir
}

private func file(_ stream: WatchJournal, url: URL, pageSize: Int = 512) async throws -> ArchiveStats {
    try await ArchiveRecorder.run(to: url, seconds: 0, read: { after, pin in
        try stream.page(after: after, through: pin, limit: pageSize)
    })
}

@Test func archiveRoundTripIsPrivateAndPreservesCursors() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("private.matterlog")
    let output = temp.appendingPathComponent("part.json")
    let stream = journal(1311)
    let stats = try await file(stream, url: url)
    #expect(stats.end == .duration && stats.blocks == 4)
    #expect(stats.count == 1311 && stats.skipped == 0 && stats.changes == 1310)
    let bytes = try Data(contentsOf: url)
    let text = String(decoding: bytes, as: UTF8.self)
    for name in ["node_id", "watch_id", "name", "room", "raw", "fabric_id", "token", url.path] {
        #expect(!text.contains(name))
    }
    #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
    let archive = try WatchArchive.load(url)
    #expect(archive.events == stream.trace().events)
    #expect(archive.unfinishedBytes == 0)
    #expect(try ReplayCommand.run(["--archive-summary", url.path]).contains("duration"))
    let params = ["--archive-extract", url.path, "509", "300", output.path]
    _ = try ReplayCommand.run(params)
    let trace = try WatchTrace.load(output)
    #expect(trace.events == Array(archive.events[508..<808]))
    #expect(trace.evicted == 508 && trace.unavailablePrefix == 0)
    #expect(trace.summary["evicted"] as? Int == 0)
    #expect(trace.summary["first_sequence"] as? Int == 509)
    #expect(trace.summary["last_sequence"] as? Int == 808)
    #expect(trace.capturedMS == trace.events.last?.timeMS)
    #expect(throws: MatterError.self) { try ReplayCommand.run(params) }
    #expect(throws: MatterError.self) { try archive.slice(first: 0) }
    #expect(throws: MatterError.self) { try archive.slice(first: 1312) }
    #expect(throws: MatterError.self) { try archive.slice(first: 1311, limit: 16385) }
    await #expect(throws: MatterError.self) { try await file(stream, url: url) }
    #expect(try Data(contentsOf: url) == bytes)
    let link = temp.appendingPathComponent("alias")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
    await #expect(throws: MatterError.self) { try await file(stream, url: link) }
    #expect(throws: MatterError.self) { try WatchArchive.load(link) }
}

@Test func partialTailReadableButCorruptCompletedBlockRejected() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("source")
    _ = try await file(journal(120), url: url, pageSize: 40)
    let data = try Data(contentsOf: url)
    let parts = data.split(separator: 10).map { Data($0) + Data([10]) }
    let open = try WatchArchive(data: parts[0] + parts[1])
    #expect(open.stats.end == nil && open.stats.count == 80 && open.unfinishedBytes == 0)
    let tail = try WatchArchive(data: parts[0] + parts[1].prefix(26))
    #expect(tail.stats.count == 40 && tail.unfinishedBytes == 26)
    var examples: [Data] = [parts[0] + parts[2], parts[0] + parts[0], parts[1], Data([10])]
    examples.append(parts[0] + Data("bad\n".utf8))
    examples.append(contentsOf: [data + parts[0], data + Data([1]), data + data])
    examples.append(parts[0] + Data(repeating: 1, count: ArchiveStats.lineLimit))
    for broken in examples {
        #expect(throws: MatterError.self) { try WatchArchive(data: broken) }
    }
    let mutations: [String: Any] = ["archive": UUID().uuidString, "number": 1, "through": Int.max,
                                    "startedMS": 123, "format": "unknown", "end": "stopped"]
    for (field, value) in mutations {
        var row = try #require(JSONSerialization.jsonObject(with: parts[1]) as? [String: Any])
        row[field] = value
        let wrong = try JSONSerialization.data(withJSONObject: row)
        #expect(throws: MatterError.self) { try WatchArchive(data: parts[0] + wrong + Data([10])) }
    }
}

@Test func recordingThatStartsAfterRolloverExposesMissingPrefix() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("wrapped")
    let stream = journal(WatchTrace.capacity + 25)
    let result = try await file(stream, url: url)
    #expect(result.skipped == 25 && result.first == 26 && result.count == 16384)
    let archive = try WatchArchive.load(url)
    #expect(archive.events == stream.trace().events)
    let part = try archive.slice(first: 100, limit: 512)
    #expect(part.unavailablePrefix == 25 && part.evicted == 99)
    #expect(throws: MatterError.self) { try archive.slice(first: 25) }
    #expect(try archive.slice(first: result.through, limit: 100).events.count == 1)
}

@Test func offlineEpisodeSpanningMultipleBlocksMatchesLiveHealth() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("state")
    var j = journal(12)
    for state in ["unreachable", "unknown", "unreachable", "reachable"] { j.updateState(state) }
    _ = try await file(j, url: url, pageSize: 1)
    let log = try WatchArchive.load(url)
    #expect(log.stats.offlineEvents == j.health.offlineEvents && j.health.offlineEvents == 1)
    #expect(log.summary["recoveries"] as? Int == 1)
    let trace = try log.slice(first: 1)
    #expect(trace.summary["offline_events"] as? Int == 1)
}

@Test func changingSubscriptionOrMidReadGapStopsBeforeAppending() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let start = journal(64)
    let later = journal(WatchTrace.capacity + 45)
    let new = WatchJournal(started: Date(epochMS: 500))
    for reason in [RecordingEnd.disconnected, .gap, .disconnected].enumerated() {
        let url = temp.appendingPathComponent("segment\(reason.offset)")
        let result = try await ArchiveRecorder.run(to: url, seconds: 0) { cursor, pin in
            if pin == nil { return try start.page(after: cursor, through: nil, limit: 8) }
            if reason.offset == 0 { return try new.page(after: 0, through: nil, limit: 8) }
            if reason.offset == 1 { return try later.page(after: cursor, through: pin, limit: 8) }
            throw MatterError.notStarted
        }
        #expect(result.end == reason.element && result.count == 8)
        let saved = try WatchArchive.load(url)
        #expect(saved.events == Array(start.trace().events.prefix(8)))
        #expect(saved.stats.end == reason.element)
    }
}

private func acrossRollover(_ url: URL) async throws -> WatchArchive {
    let old = journal(WatchTrace.capacity)
    let newer = journal(WatchTrace.capacity + 1_271)
    let task = Task {
        try await ArchiveRecorder.run(to: url, seconds: 300, read: { after, pin in
            let source = (pin ?? after) <= WatchTrace.capacity && after < WatchTrace.capacity ? old : newer
            return try source.page(after: after, through: pin, limit: 512)
        }, progress: { _ in
            // Simulate a stop between two flushes. The final drain must
            // include the newer pages despite the parent task's cancellation.
            withUnsafeCurrentTask { $0?.cancel() }
        })
    }
    let stats = try await task.value
    #expect(stats.end == .stopped && stats.count == 17_655 && stats.skipped == 0)
    return try WatchArchive.load(url)
}

@Test func archiveFinalDrainCrossesRingWithoutLossOrDuplication() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let archive = try await acrossRollover(temp.appendingPathComponent("wrap"))
    let left = try archive.slice(first: 1)
    let right = try archive.slice(first: 16_385)
    #expect(left.events.count == 16_384 && right.events.count == 1_271)
    #expect(left.events + right.events == archive.events)
    #expect(archive.events.enumerated().allSatisfy { $0.offset + 1 == $0.element.sequence })
    #expect(try archive.slice(first: 1_272).events == journal(17_655).trace().events)
    #expect(right.unavailablePrefix == 0 && right.summary["archive_last"] as? Int == 17_655)
    #expect(archive.stats.blocks == 36)
}

@Test func malformedAndEmptyPagesCannotCreateAnArchive() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let path = temp.appendingPathComponent("empty")
    await #expect(throws: MatterError.self) { try await file(journal(0), url: path) }
    let page = TimelinePage(startedMS: 1, capturedMS: 2, clockWarning: false, evicted: 0,
                            through: 2, next: 0, gap: false, events: [], complete: false)
    await #expect(throws: MatterError.self) {
        try await ArchiveRecorder.run(to: path, seconds: 0) { _, _ in page }
    }
    await #expect(throws: MatterError.self) {
        try await ArchiveRecorder.run(to: path, seconds: 86_401) { _, _ in page }
    }
    #expect(!FileManager.default.fileExists(atPath: path.path))
}

@Test func logClockWarningSurvivesSliceAndRejectsFalseAttribution() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("clock")
    var stream = journal(10)
    stream.received(at: Date(epochMS: 50))
    _ = try await file(stream, url: url)
    let archive = try WatchArchive.load(url)
    #expect(throws: MatterError.self) { try HistoryInput(archive: archive) }
    let trace = try archive.slice(first: 7)
    #expect(archive.stats.clockWarning && trace.clockReversed)
    let history = try HAHistorySeries(binary: false, points: [.init(timeMS: 1, value: 2), .init(timeMS: 400, value: 3)])
    #expect(throws: MatterError.self) {
        try HistoryComparison(trace: trace, channel: .init(endpoint: 1, key: "temperature_c"), history: history)
    }
}

/// A quiet temperature channel only occurs on the first page. A switch on
/// another endpoint straddles the exact 16,384 / 16,385 display boundary.
private func boundaryArchive(_ url: URL) async throws -> WatchArchive {
    let epoch = 1_767_225_600_000
    func stamp(_ ms: Int) -> Date { Date(epochMS: epoch + ms) }
    var stream = WatchJournal(started: stamp(0))
    stream.report(.init(1, 0x402, 0), raw: 2200, at: stamp(0))
    stream.report(.init(1, 0x402, 0), raw: 2201, at: stamp(100))
    for _ in 3..<WatchTrace.capacity { stream.event(.init(1, 6, 1), at: stamp(500)) }
    stream.report(.init(2, 6, 0), raw: true, at: stamp(1000))
    let before = stream
    stream.report(.init(2, 6, 0), raw: false, at: stamp(2000))
    stream.event(.init(1, 6, 1), at: stamp(5000))
    let after = stream
    let task = Task {
        try await ArchiveRecorder.run(to: url, seconds: 30, read: { cursor, through in
            let source = cursor < WatchTrace.capacity ? before : after
            return try source.page(after: cursor, through: through, limit: 512)
        }, progress: { _ in withUnsafeCurrentTask { $0?.cancel() } })
    }
    _ = try await task.value
    return try WatchArchive.load(url)
}

@MainActor
@Test func historyAcrossArchiveBoundaryUsesOneBaselineAndSurvivesPaging() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("whole.matterlog")
    let csv = temp.appendingPathComponent("history.csv")
    let html = temp.appendingPathComponent("report.html")
    let archive = try await boundaryArchive(url)
    let rows = """
    entity_id,state,last_changed
    switch.private,on,2026-01-01T00:00:00Z
    switch.private,off,2026-01-01T00:00:02.025Z
    switch.private,off,2026-01-01T00:00:04Z
    """
    try rows.write(to: csv, atomically: true, encoding: .utf8)
    let ha = try HAHistoryFile.load(csv).series(for: "switch.private")
    let channel = TraceChannel(endpoint: 2, key: "on")
    let complete = try HistoryComparison(input: HistoryInput(archive: archive), channel: channel, history: ha)
    #expect(complete.matched == 1 && complete.signedMedian == 25)
    #expect(complete.span?.first == 1 && complete.span?.last == 16_386)
    #expect(complete.evicted == 0 && complete.unmatchedHA == 0 && complete.unmatchedMatter == 0)
    #expect(complete.markdown.contains("归档 #1 – #16386"))
    let left = try archive.slice(first: 1)
    #expect(left.events.last?.timeMS == left.capturedMS)
    // The switch first appears exactly at the end of this slice. It
    // establishes no common observation interval by itself.
    #expect(throws: MatterError.self) { try HistoryComparison(trace: left, channel: channel, history: ha) }
    let right = try archive.slice(first: 16_385)
    let report = try HistoryComparison(trace: right, channel: channel, history: ha)
    #expect(report.matched == 0 && report.span?.isSlice == true)
    let summary = try ReplayCommand.run(["--compare-ha-history", url.path, "2", "on", csv.path, "switch.private"])
    let data = try #require(JSONSerialization.jsonObject(with: Data(summary.utf8)) as? [String: Any])
    #expect(data["matched"] as? Int == 1)
    #expect((data["recording"] as? [String: Any])?["scope"] as? String == "archive")
    _ = try ReplayCommand.run(["--history-report", url.path, csv.path, html.path, "2", "on", "switch.private"])
    let result = try String(contentsOf: html, encoding: .utf8)
    #expect(result.contains("归档 #1 – #16386") && !result.contains("switch.private"))
    #expect(result.components(separatedBy: "[1000,25]").count - 1 == HistoryReport.windows.count)
    let workspace = ReplayWorkspace()
    func idle() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(8))
        while workspace.busy && .now < deadline { try await Task.sleep(for: .milliseconds(5)) }
        try #require(!workspace.busy && workspace.problem == nil)
    }
    workspace.loadArchive(url)
    try await idle()
    #expect(workspace.snapshot?.channels.contains(.init(endpoint: 1, key: "temperature_c")) == true)
    workspace.showArchive(first: 16_385)
    workspace.loadHistory(csv)
    try await idle()
    workspace.select(channel)
    workspace.entity = "switch.private"
    workspace.compare()
    try await idle()
    #expect(workspace.comparison?.matched == 1)
    workspace.addSelection()
    workspace.showArchive(first: 1)
    #expect(workspace.comparison?.matched == 1 && workspace.selections.count == 1)
    var exported = ""
    workspace.exportHTML(combined: true) { exported = $0 }
    try await idle()
    #expect(exported == result)
}

@MainActor
@Test func desktopArchiveCanNavigateAndRejectsAnUnrelatedRefresh() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("long.matterlog")
    let alternate = temp.appendingPathComponent("other.matterlog")
    _ = try await acrossRollover(url)
    _ = try await file(journal(8), url: alternate)
    let workspace = ReplayWorkspace()
    func idle() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while workspace.busy && .now < deadline { try await Task.sleep(for: .milliseconds(5)) }
        try #require(!workspace.busy)
    }
    workspace.loadArchive(url)
    try await idle()
    #expect(workspace.snapshot?.trace.events.first?.sequence == 1272)
    #expect(workspace.archive?.stats.count == 17_655)
    workspace.showArchive(first: 1)
    #expect(workspace.snapshot?.trace.events.last?.sequence == 16_384)
    workspace.showArchive(first: 16_385)
    #expect(workspace.plot?.samples.count == 1271)
    workspace.loadArchive(alternate, refresh: true)
    try await idle()
    #expect(workspace.problem != nil && workspace.archiveURL == url)
    workspace.loadArchive(url, refresh: true)
    try await idle()
    #expect(workspace.problem == nil && workspace.snapshot?.trace.events.first?.sequence == 1272)
    workspace.clear()
    #expect(workspace.archive == nil && workspace.archiveURL == nil && workspace.snapshot == nil)
}

@MainActor
@Test func desktopStopsAndFlushesOnlyItsChosenRecording() async throws {
    let temp = try folder()
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("capture")
    let other = temp.appendingPathComponent("ignored")
    let stream = journal(50)
    let record = ArchiveRecording()
    let read: ArchiveRecorder.Source = { after, pin in try stream.page(after: after, through: pin, limit: 10) }
    record.start(node: 1, title: "A", to: url, seconds: 3600, read: read)
    record.start(node: 2, title: "B", to: other, seconds: 0, read: read)
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while record.stats == nil && .now < deadline { try await Task.sleep(for: .milliseconds(5)) }
    #expect(record.node == 1 && record.stats?.count == 50)
    await record.stop()
    #expect(record.stats?.end == .stopped && record.node == nil && !record.active)
    #expect(try WatchArchive.load(url).events == stream.trace().events)
    #expect(!FileManager.default.fileExists(atPath: other.path))
    record.dismiss()
    #expect(record.output == nil && record.stats == nil)
}
