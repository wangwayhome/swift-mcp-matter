import Foundation
import Testing
@testable import swift_mcp_matter

private func tempFolder() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    return root
}

private func series(_ count: Int, start: Int = 500, changed: Int = -1) -> WatchJournal {
    var journal = WatchJournal(started: Date(epochMS: start))
    for n in 0..<count {
        journal.report(.init(1, 0x402, 0), raw: n == changed ? 2400 : 2000 + n % 17, at: Date(epochMS: start + 1 + n))
    }
    return journal
}

private func input(_ stream: WatchJournal, page: Int = 389) -> ArchiveRecorder.Source {
    { cursor, pin in try stream.page(after: cursor, through: pin, limit: page, at: Date(epochMS: 100_000)) }
}

private func directory(_ parent: URL, samples: [Int] = [3], size: Int = 512) throws -> ArchiveGroup {
    try ArchiveGroup.create(at: parent.appendingPathComponent("recording"), samples: samples, seconds: 0, partSize: size)
}

@Test func groupRotationSplitsPagesWithoutChangingCursorOrFilesAtExactLimit() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root, samples: [6, 1, 4, 2, 3, 5])
    let sizes = [1, 511, 512, 513, 1024, 1611]
    for (track, count) in zip(group.tracks, sizes) {
        let stream = series(count)
        let stats = try await group.record(track, read: input(stream))
        let folder = group.directory(for: track)
        let log = try WatchArchive.load(folder)
        #expect(stats.fileCount == (count + 511) / 512 && stats.fileCount == log.stats.fileCount)
        #expect(stats.archive == track.series && log.stats.archive == track.series)
        #expect(log.stats.through == count && log.events == stream.trace().events)
        #expect(log.stats.count == stats.count && log.stats.end == .duration && stats.end == .duration)
        let fm = FileManager.default
        for file in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            let part = try WatchArchive.load(file)
            #expect(part.stats.volume?.series == track.series && part.stats.skipped == 0)
            #expect(try part.slice(first: part.stats.first).unavailablePrefix == 0)
            #expect(part.stats.end == (part.stats.through == count ? .duration : .rotated))
            #expect(try fm.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
            let raw = try String(contentsOf: file, encoding: .utf8)
            #expect(!raw.contains("node_id") && !raw.contains("watch_id") && !raw.contains(folder.path))
        }
        #expect(try fm.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int == 0o700)
        await #expect(throws: MatterError.self) { try await group.record(track, read: input(stream)) }
        #expect(try group.read(track).events == log.events)
    }
    let reopened = try ArchiveGroup.open(group.root)
    let report = try GroupSummary(reopened)
    #expect(report.complete && report.records == sizes.reduce(0, +))
    #expect(report.rows.map(\.sample) == [1, 2, 3, 4, 5, 6])
    #expect(report.rows.compactMap(\.stats?.fileCount) == [1, 1, 1, 2, 2, 4])
    let text = try MatterJSON.stringify(report.json)
    #expect(!text.contains(group.tracks[0].series.uuidString) && !text.contains(root.path))
}

@Test func groupPreservesAvailabilityAndActivityAcrossFileBoundaries() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root)
    var journal = series(511)
    let time = Date(epochMS: 3000)
    journal.updateState("unreachable", at: time)
    journal.updateState("unknown", at: time)
    journal.updateState("unreachable", at: time)
    journal.updateState("reachable", at: time)
    for _ in 516...1023 { journal.event(.init(1, 6, 1), at: time) }
    journal.report(.init(1, 6, 0), raw: true, at: time)
    journal.report(.init(1, 6, 0), raw: false, at: Date(epochMS: 5000))
    let stats = try await group.record(group.tracks[0], read: input(journal))
    let report = try GroupSummary(group)
    let log = try group.read(group.tracks[0])
    #expect(stats.fileCount == 3 && stats.count == 1025)
    #expect(log.stats.offlineEvents == 1 && log.stats.offlineEvents == stats.offlineEvents)
    #expect(log.stats.json["recoveries"] as? Int == 1)
    #expect(report.rows[0].activity?.switches == 1)
    #expect(try ActivityReport.html(archive: log).contains("\"power\":1"))
    let data = try HAHistorySeries(binary: true, points: [
        .init(timeMS: 3000, value: 1), .init(timeMS: 5025, value: 0), .init(timeMS: 6000, value: 0)])
    let source = try HistoryInput.load(group.directory(for: group.tracks[0]))
    let channel = TraceChannel(endpoint: 1, key: "on")
    let nearGap = try HistoryComparison(input: source, channel: channel, history: data)
    #expect(nearGap.matched == 0 && nearGap.rows.allSatisfy { $0.status == .unavailable })
    let result = try HistoryComparison(input: source, channel: channel, history: data, windowMS: 1000)
    #expect(result.matched == 1 && result.signedMedian == 25)
}

@Test func groupSeparatesPartialAndFailedDevicesWithIdenticalStartTime() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root, samples: [1, 2, 3])
    let stream = series(1311)
    let good = group.tracks[0], partial = group.tracks[1], bad = group.tracks[2]
    _ = try await group.record(good, read: input(stream))
    _ = try await group.record(partial, read: input(stream))
    _ = try await group.record(bad, read: input(stream))
    let prefix = group.directory(for: partial).appendingPathComponent("part-0003.matterlog")
    let last = try Data(contentsOf: prefix)
    try last.dropLast(26).write(to: prefix)
    let first = group.directory(for: good).appendingPathComponent("part-0002.matterlog")
    let swapped = group.directory(for: bad).appendingPathComponent("part-0002.matterlog")
    try Data(contentsOf: first).write(to: swapped)
    #expect(throws: MatterError.self) { try group.read(bad) }
    let report = try GroupSummary(group)
    #expect(!report.complete && report.rows[0].complete)
    #expect(report.rows[1].stats?.end == nil && (report.rows[1].unfinished ?? 0) > 0)
    #expect(report.rows[1].stats?.count == 1311 && report.rows[2].stats == nil)
    #expect(report.records == 2622 && report.rows[2].problem != nil)
    try FileManager.default.removeItem(at: swapped)
    #expect(throws: MatterError.self) { try group.read(bad) }
    try FileManager.default.createSymbolicLink(at: swapped, withDestinationURL: first)
    #expect(throws: MatterError.self) { try group.read(bad) }
    try FileManager.default.removeItem(at: prefix)
    #expect(throws: MatterError.self) { try group.read(partial) }
}

@Test func groupConfigurationRejectsInvalidPlansAndManifestSubstitution() throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    for bad in [[], [0], [1, 1], [-1], Array(1...17)] {
        #expect(throws: MatterError.self) { try directory(root, samples: bad) }
    }
    #expect(throws: MatterError.self) { try directory(root, size: 0) }
    #expect(throws: MatterError.self) { try ArchiveGroup.validate([1], seconds: 259201, size: 512) }
    try ArchiveGroup.validate(Array(1...16), seconds: 259200, size: 65536)
    let group = try directory(root, samples: [1, 2])
    #expect(throws: MatterError.self) { try directory(root) }
    let alias = root.appendingPathComponent("alias")
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: group.root)
    #expect(throws: MatterError.self) { try ArchiveGroup.open(alias) }
    let index = group.root.appendingPathComponent("session.json")
    let contents = try String(contentsOf: index, encoding: .utf8)
    let bad = contents.replacingOccurrences(of: group.tracks[0].series.uuidString, with: group.tracks[1].series.uuidString)
    try bad.write(to: index, atomically: true, encoding: .utf8)
    #expect(throws: MatterError.self) { try ArchiveGroup.open(group.root) }
}

@Test func groupFinalDrainAfterRolloverRotatesAndHonorsOriginalPrefix() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try ArchiveGroup.create(at: root.appendingPathComponent("wrap"), samples: [1], seconds: 200000, partSize: 4096)
    let initial = series(17_000), later = series(18_000)
    let task = Task {
        try await group.record(group.tracks[0], read: { cursor, pin in
            let source = cursor < 17_000 ? initial : later
            return try source.page(after: cursor, through: pin, limit: 347)
        }, progress: { _ in withUnsafeCurrentTask { $0?.cancel() } })
    }
    let written = try await task.value
    let combined = try group.read(group.tracks[0])
    #expect(written.end == .stopped && written.fileCount == 5)
    #expect(combined.events == initial.trace().events + Array(later.trace().events.suffix(1000)))
    #expect(combined.stats.skipped == 616 && combined.stats.count == 17384)
    #expect(try combined.slice(first: 17_001).unavailablePrefix == 616)
}

private func sampleLog(_ stream: WatchJournal, _ start: Int, _ end: Int, in root: URL,
                       clock: Bool = false, reason: RecordingEnd? = .duration) throws -> URL {
    let path = root.appendingPathComponent(UUID().uuidString + ".matterlog")
    let entries = stream.trace().events
    let id = UUID()
    let encoder = JSONEncoder()
    var data = Data()
    var index = 0
    func write(_ rows: [TraceEntry]) throws {
        index += 1
        let block = ArchiveBlock(archive: id, number: index, startedMS: stream.health.startedMS,
            capturedMS: end + 1000, clockWarning: clock, through: rows.last?.sequence ?? end,
            events: rows, end: rows.isEmpty ? reason : nil)
        data += try encoder.encode(block)
        data.append(10)
    }
    for n in stride(from: start - 1, to: end, by: 512) { try write(Array(entries[n..<min(n + 512, end)])) }
    if reason != nil { try write([]) }
    try data.write(to: path)
    return path
}

@Test func joinChecksAllOverlapsOutOfOrderAndPreservesCutoffAndMissingPrefix() throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let stream = series(2150)
    let early = try sampleLog(stream, 120, 1150, in: root)
    let middle = try sampleLog(stream, 190, 900, in: root)
    let late = try sampleLog(stream, 600, 2150, in: root)
    let out = root.appendingPathComponent("joined.matterlog")
    let summary = try ReplayCommand.run(["--archive-join", out.path, late.path, early.path, middle.path])
    let log = try WatchArchive.load(out)
    #expect(log.stats.skipped == 119 && log.stats.through == 2150 && log.stats.count == 2031)
    #expect(log.stats.capturedMS == 3150 && log.stats.end == .joined)
    #expect(log.events == Array(stream.trace().events.dropFirst(119)))
    let json = try #require(JSONSerialization.jsonObject(with: Data(summary.utf8)) as? [String: Any])
    #expect(json["duplicates_checked"] as? Int == 1262)
    #expect(try FileManager.default.attributesOfItem(atPath: out.path)[.posixPermissions] as? Int == 0o600)
    let old = try Data(contentsOf: early)
    let product = try ArchiveJoin([early, late])
    #expect(throws: MatterError.self) { try product.write(to: early) }
    #expect(try Data(contentsOf: early) == old)
    let withWarning = try sampleLog(stream, 140, 400, in: root, clock: true)
    let other = try ArchiveJoin([early, withWarning, late])
    #expect(other.archive.stats.clockWarning)
    #expect(throws: MatterError.self) { try HistoryInput(archive: other.archive) }
}

@Test func joinRejectsGapsAdjacencyAmbiguityCopiesAndReplacedOrPartialInputs() throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let out = root.appendingPathComponent("new.matterlog")
    let stream = series(1000)
    let early = try sampleLog(stream, 1, 600, in: root)
    let copy = root.appendingPathComponent("copy.matterlog")
    try FileManager.default.copyItem(at: early, to: copy)
    for bad in try [copy, sampleLog(stream, 601, 800, in: root), sampleLog(stream, 678, 800, in: root),
                    sampleLog(stream, 600, 900, in: root), sampleLog(series(1000, changed: 500), 10, 900, in: root),
                    sampleLog(series(1000, start: 501), 1, 700, in: root), sampleLog(stream, 1, 700, in: root, reason: nil),
                    sampleLog(stream, 1, 700, in: root, reason: .disconnected), sampleLog(stream, 1, 700, in: root, reason: .gap)] {
        #expect(throws: MatterError.self) { try ReplayCommand.run(["--archive-join", out.path, early.path, bad.path]) }
        #expect(!FileManager.default.fileExists(atPath: out.path))
    }
    #expect(throws: MatterError.self) { try ArchiveJoin([early]) }
    #expect(throws: MatterError.self) { try ArchiveJoin(Array(repeating: early, count: 9)) }
}

@Test func groupRejectsReorderedVolumeOrBadMetadataWithinValidFiles() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root)
    let track = group.tracks[0]
    _ = try await group.record(track, read: input(series(1600)))
    let url = group.directory(for: track).appendingPathComponent("part-0002.matterlog")
    let raw = try Data(contentsOf: url)
    var lines = raw.split(separator: 10).map { Data($0) + Data([10]) }
    let first = lines[0]
    for field in ["limit", "index", "series"] {
        var info = try #require(JSONSerialization.jsonObject(with: first) as? [String: Any])
        var volume = try #require(info["volume"] as? [String: Any])
        volume[field] = field == "series" ? UUID().uuidString : 0 as Any
        info["volume"] = volume
        lines[0] = try JSONSerialization.data(withJSONObject: info) + Data([10])
        try lines.reduce(Data(), +).write(to: url)
        #expect(throws: MatterError.self) { try group.read(track) }
    }
    try raw.write(to: url)
    let text = try String(contentsOf: url, encoding: .utf8)
    let truncated = text.replacingOccurrences(of: "rotated", with: "duration")
    try truncated.write(to: url, atomically: true, encoding: .utf8)
    #expect(throws: MatterError.self) { try group.read(track) }
}

@MainActor private func pending(_ check: () -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(8))
    while !check() && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(check())
}

@MainActor
@Test func archiveCenterStopsOneTrackWithoutAffectingNeighborsAndReopensDirectory() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let center = ArchiveCenter()
    let stream = series(940)
    let longer = series(1097)
    let picks: [ArchiveCenter.Input] = [
        .init(node: 11, sample: 5, title: "first", read: input(stream)),
        .init(node: 22, sample: 2, title: "second", read: { cursor, pin in
            let current = cursor < 940 ? stream : longer
            return try current.page(after: cursor, through: pin, limit: 393)
        }),
    ]
    let group = root.appendingPathComponent("duo")
    try center.start(picks, at: group, seconds: 3600, size: 512)
    try await pending { center.records == 1880 }
    #expect(center.runningCount == 2 && center.files == 4)
    #expect(throws: MatterError.self) { try center.start(picks, at: root.appendingPathComponent("again"), seconds: 0, size: 512) }
    await center.stop(11)
    #expect(center.runningCount == 1 && center.rows[1].stats?.end == .stopped && center.rows[0].running)
    center.dismiss()
    #expect(center.active && center.group != nil)
    center.inspect(group)
    try await pending { !center.busy }
    #expect(center.summary?.complete == false && center.summary?.records == 1880)
    #expect(center.summary?.rows[0].stats?.end == nil)
    let page = ReplayWorkspace()
    let folder = center.rows[0].folder
    page.loadArchive(folder)
    try await pending { !page.busy }
    #expect(page.archive?.events == stream.trace().events && page.problem == nil)
    await center.stop()
    #expect(!center.active && center.deadline == nil && center.records == 2037 && center.files == 5)
    #expect(center.rows.allSatisfy { $0.stats?.end == .stopped && !$0.stopping })
    page.loadArchive(folder, refresh: true)
    try await pending { !page.busy }
    #expect(page.problem == nil && page.archive?.events == longer.trace().events)
    #expect(page.archive?.stats.fileCount == 3)
    center.dismiss()
    center.inspect(group)
    try await pending { !center.busy }
    #expect(center.summary?.complete == true && center.summary?.records == 2037)
    center.clearSummary()
    #expect(center.rows.isEmpty && center.summary == nil)
}

@MainActor
@Test func archiveCenterPartialFailureKeepsOtherDeviceAndSeparateJoinPreview() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let center = ArchiveCenter()
    let stream = series(1200)
    let group = root.appendingPathComponent("mixed")
    let picks: [ArchiveCenter.Input] = [
        .init(node: 100, sample: 1, title: "left", read: input(stream)),
        .init(node: 200, sample: 2, title: "right", read: { _, _ in throw MatterError.notStarted })
    ]
    try center.start(picks, at: group, seconds: 0, size: 4096)
    try await pending { !center.active }
    #expect(center.rows[0].stats?.count == 1200 && center.rows[1].problem != nil && center.rows[1].stats == nil)
    center.inspect(group)
    try await pending { !center.busy }
    #expect(center.summary?.complete == false && center.summary?.rows[0].complete == true)
    let early = try sampleLog(stream, 1, 1000, in: root)
    let late = try sampleLog(stream, 501, 1200, in: root)
    center.compare([early, early])
    try await pending { !center.busy }
    #expect(center.join == nil && center.problem != nil)
    center.compare([late, early])
    try await pending { !center.busy }
    #expect(center.join?.duplicates == 500 && center.join?.archive.stats.through == 1200 && center.problem == nil)
    var opened: URL?
    center.saveJoin(early) { opened = $0 }
    try await pending { !center.busy }
    #expect(center.problem != nil && opened == nil && center.join != nil)
    let output = root.appendingPathComponent("preview.matterlog")
    center.saveJoin(output) { opened = $0 }
    try await pending { !center.busy }
    #expect(center.problem == nil && opened == output && center.join == nil)
    #expect(try WatchArchive.load(output).events == stream.trace().events)
}

@Test func groupReportSharesOneClockAcrossTracksWithNoPrivateLabelsOrValues() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root, samples: [1, 2, 3, 4])
    let base = 1_778_123_456_789
    func at(_ ms: Int) -> Date { Date(epochMS: base + ms) }
    var first = WatchJournal(started: at(0))
    first.report(.init(0, 0x33, 1), raw: 123456, at: at(0))
    first.report(.init(0, 0x33, 2), raw: 7712345, at: at(1))
    for n in 2..<512 { first.event(.init(1, 6, 1), at: at(n)) }
    first.report(.init(0, 0x33, 1), raw: 123457, at: at(600))
    first.report(.init(0, 0x33, 2), raw: 20, at: at(620))
    first.updateState("unreachable", at: at(630))
    first.updateState("reachable", at: at(640))
    var other = WatchJournal(started: at(299))
    other.report(.init(1, 6, 0), raw: true, at: at(300))
    other.report(.init(1, 6, 0), raw: false, at: at(600))
    other.report(.init(1, 6, 0), raw: NSNull(), at: at(700))
    var reversed = WatchJournal(started: at(200))
    reversed.event(.init(1, 6, 1), at: at(190))
    for (i, stream) in [first, other, reversed].enumerated() {
        let captured = at(i == 0 ? 959 : 749)
        _ = try await group.record(group.tracks[i], read: { cursor, pin in
            try stream.page(after: cursor, through: pin, limit: 219, at: captured)
        })
    }
    let report = try GroupSummary(group)
    let data = try GroupReport.timeline(report)
    #expect(data.duration == 959 && data.width == 96)
    let a = data.lines[0], b = data.lines[1]
    #expect(a.start == 0 && a.end == 959 && a.parts == 2)
    #expect(b.start == 300 && b.end == 749)
    #expect(a.bins[60].rises == 1 && a.bins[60].first == "513" && b.bins[60].switches == 1)
    #expect(a.bins[62].drops == 1 && a.bins[63].offline == 1 && a.bins[64].recoveries == 1)
    #expect(a.bins.reduce(0) { $0 + $1.events } == 510)
    #expect(b.bins[70].invalid == 1 && b.bins[29].records == 0)
    #expect(data.lines[2].bins.isEmpty && data.lines[3].bins.isEmpty)
    let html = try GroupReport.html(report)
    #expect(html.contains("default-src 'none'") && html.contains("时钟倒退") && html.contains("未能读取"))
    for value in [String(base), "7712345", "123456", "timeMS", "node_id", "watch_id", "value\":",
                  "fetch(", "<script src", "/*GROUP_DATA*/", group.tracks[0].series.uuidString, root.path] {
        #expect(!html.contains(value))
    }
    let file = root.appendingPathComponent("out.html")
    let args = ["--group-report", group.root.path, file.path]
    _ = try ReplayCommand.run(args)
    #expect(try String(contentsOf: file, encoding: .utf8) == html)
    #expect(throws: MatterError.self) { try ReplayCommand.run(args) }
}

@Test func groupReportHandlesSingleMillisecondAndEmptyDirectories() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root)
    let empty = try GroupSummary(group)
    #expect(throws: MatterError.self) { try GroupReport.timeline(empty) }
    let source = series(1)
    _ = try await group.record(group.tracks[0], read: { cursor, pin in
        try source.page(after: cursor, through: pin, limit: 512, at: .init(epochMS: 501))
    })
    let data = try GroupReport.timeline(GroupSummary(group))
    #expect(data.duration == 0 && data.width == 1 && data.lines[0].bins[0].records == 1)
}

@Test func groupReportFreezesTheRecordedPrefixWhileNewBatchesArrive() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let group = try directory(root)
    let track = group.tracks[0]
    _ = try await group.record(track, read: input(series(500)))
    let path = group.directory(for: track).appendingPathComponent("part-0001.matterlog")
    let full = try Data(contentsOf: path)
    let line = try #require(full.firstIndex(of: 10))
    try full[...line].write(to: path)
    let snapshot = try GroupSummary(group)
    #expect(!snapshot.complete && snapshot.records == 389)
    let frozen = try GroupReport.html(snapshot)
    try full.write(to: path)
    #expect(try GroupReport.html(snapshot) == frozen)
    #expect(try GroupReport.html(GroupSummary(group)) != frozen)

    // A middle event can move without changing sequence bounds, endpoints,
    // total changes or the first and last timestamps.
    let text = String(decoding: full, as: UTF8.self)
    let changed = text.replacingOccurrences(of: "\"timeMS\":671", with: "\"timeMS\":672")
    #expect(changed != text)
    try Data(changed.utf8).write(to: path)
    #expect(try GroupSummary(group).records == 500)
    #expect(throws: MatterError.self) { try GroupReport.html(snapshot) }
}
