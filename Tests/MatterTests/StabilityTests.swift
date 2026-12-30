import Foundation
import Testing
@testable import swift_mcp_matter

func labDevice(_ id: UInt64 = 91827364, on: Bool = false, clusters: [UInt32] = [6],
               firmware: String = "1.0", vendor: UInt16 = 151, warnings: [String] = []) -> DeviceSnapshot {
    DeviceSnapshot(record: DeviceRecord(nodeID: id, name: "private-lab", commissionedAt: Date()),
                   vendor: "vendor", product: "product", nodeLabel: "private-label", firmware: firmware,
                   hardware: "1", localFabricLabel: "private-controller", vendorID: vendor, productID: 27,
                   endpoints: [.init(id: 0, types: [22], clusters: [29, 40]),
                               .init(id: 1, types: [266], clusters: clusters, readings: ["on": .flag(on)])],
                   warnings: warnings, date: Date(), latencyMS: 80)
}

@Test func stabilityBoundsAndPercentiles() throws {
    for ids: [UInt64] in [[], [4, 4], [0], Array(1...33)] {
        #expect(throws: MatterError.self) { try StabilityPlan(nodes: ids, rounds: 2, interval: 30) }
    }
    for (rounds, interval) in [(0, 30), (601, 5), (3, 1), (1, 3601), (26, 3600)] {
        #expect(throws: MatterError.self) { try StabilityPlan(nodes: [1], rounds: rounds, interval: interval) }
    }
    var window = ObservationWindow()
    var points = (1...20).map { window.evaluate(labDevice(), round: $0, elapsedMS: $0 * 10) }
    points.append(window.evaluate(nil, round: 21, elapsedMS: 50_000, timedOut: true))
    let metrics = StabilityMetrics(points)
    #expect(metrics.p50 == 100 && metrics.p95 == 190 && metrics.peak == 200)
    #expect(metrics.failed == 1)
    #expect(StabilityMetrics([]).p50 == nil)
}

@Test func dataGapsAndTopologyChangesAreDifferent() {
    var window = ObservationWindow()
    var a = labDevice()
    a.endpoints[1].readings = [:]
    let frames: [DeviceSnapshot?] = [labDevice(warnings: ["partial"]), labDevice(), labDevice(on: true),
                                     nil, labDevice(), a, labDevice(clusters: [6, 29]), labDevice(on: true)]
    let points = frames.enumerated().map { window.evaluate($0.element, round: $0.offset + 1, elapsedMS: 4) }
    let metrics = StabilityMetrics(points)
    #expect(points.map(\.outcome) == [.incomplete, .ok, .ok, .readFailed, .ok, .incomplete, .topologyChanged, .ok])
    #expect(metrics.changed == 1 && metrics.recoveries == 1 && metrics.successful == 4)
}

@Test func optionalTelemetryMustNotDisappearSilently() {
    var window = ObservationWindow()
    let unsupported = labDevice(clusters: [6, 0x90])
    var reporting = unsupported
    reporting.endpoints[1].readings["power_w"] = .number(14)
    var topologyChange = reporting
    topologyChange.endpoints.removeLast()
    let frames = [unsupported, reporting, unsupported, topologyChange, reporting, unsupported]
    let points = frames.enumerated().map { window.evaluate($0.element, round: $0.offset + 1, elapsedMS: 1) }
    #expect(points.map(\.outcome) == [.ok, .ok, .incomplete, .topologyChanged, .ok, .incomplete])
    #expect(points.allSatisfy { $0.changes == 0 })
}

@Test func malformedCompletedOrUnevenHistoriesAreNotTrusted() throws {
    var run = StabilityReport(plan: try StabilityPlan(nodes: [1, 2], rounds: 2, interval: 5))
    var window = ObservationWindow()
    run.state = .completed
    run.ended = Date()
    #expect(!run.valid)
    run.state = .running
    #expect(!run.valid)
    run.ended = nil
    run.samples[0] = (1...2).map { window.evaluate(labDevice(), round: $0, elapsedMS: 3) }
    #expect(!run.valid)
    run.samples[1] = run.samples[0]
    run.ended = Date()
    run.state = .completed
    #expect(run.valid && run.passed)
}

@Test func mixedDevicesRemainIndependentAndExportsAreAnonymous() async throws {
    let plan = try StabilityPlan(nodes: [91827364, 92, 104, 65, 1], rounds: 3, interval: 5)
    let result = await StabilityRunner.run(.init(plan: plan), read: { node in
        if node == 92 { throw MatterError.timeout("private-network") }
        if node == 65 { throw MatterError.deviceNotFound(node) }
        return labDevice(node)
    }, sleep: { _ in }, publish: { _, _ in })
    #expect(result.count == 15 && result.good == 9 && !result.passed)
    #expect(result.state == .completed)
    #expect(result.samples[1].allSatisfy { $0.outcome == .timeout })
    #expect(result.samples[3].allSatisfy { $0.outcome == .readFailed })
    let json = try MatterJSON.stringify(result.json())
    #expect(!json.contains("node_id") && !json.contains("private-") && !json.contains("91827364"))
    #expect(!result.markdown.contains("91827364") && result.markdown.contains("读取失败"))
    #expect(result.json(details: false, includeNodes: true)["devices"] != nil)
}

@Test func cancellationLeavesAPartialReport() async throws {
    let plan = try StabilityPlan(nodes: [3, 7], rounds: 2, interval: 5)
    let result = await StabilityRunner.run(.init(plan: plan), read: { labDevice($0) },
        sleep: { _ in throw CancellationError() }, publish: { _, _ in })
    #expect(result.count == 2 && result.target == 4 && result.good == 2)
    #expect(!result.passed && result.state == .cancelled)
}

@Test func privateLabArchiveRecoversWithoutResumingOrClobberingBadData() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let files = PrivateLabFiles(root: root)
    var history = StabilityHistory()
    history.open(files)
    let plan = try StabilityPlan(nodes: [4], rounds: 2, interval: 5)
    for _ in 0..<10 { history.publish(.init(plan: plan), save: true) }
    #expect(history.reports.count == StabilityHistory.capacity)
    var restored = StabilityHistory()
    restored.open(files)
    #expect(restored.current?.state == .interrupted)
    let result = await StabilityRunner.run(.init(plan: plan), read: { labDevice($0) }, sleep: { _ in }, publish: { _, _ in })
    #expect(result.passed && result.roundsDone == 2)
    restored.publish(result, save: true)
    let url = files.folder.appendingPathComponent(PrivateLabFiles.FileName.stability.rawValue)
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    try Data("corrupt".utf8).write(to: url)
    var safe = StabilityHistory()
    safe.open(files)
    safe.publish(result, save: true)
    #expect(safe.warning != nil)
    #expect(try String(contentsOf: url, encoding: .utf8) == "corrupt")
}
