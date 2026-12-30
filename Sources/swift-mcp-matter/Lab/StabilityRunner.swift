import Foundation

struct StabilityHistory: Sendable {
    static let capacity = 8
    private(set) var reports: [StabilityReport] = []
    private(set) var revision: UInt64 = 0
    private(set) var warning: String?
    private var files: PrivateLabFiles?
    var current: StabilityReport? { reports.first }

    mutating func open(_ storage: PrivateLabFiles) {
        guard revision == 0 else { return }
        revision = 1
        do {
            let stored = try storage.load([StabilityReport].self, from: .stability) ?? []
            guard stored.count <= Self.capacity, Set(stored.map(\.id)).count == stored.count,
                  stored.allSatisfy(\.valid) else { throw MatterError.storage("本机稳定性记录不完整") }
            files = storage
            reports = stored.map { original in
                var value = original
                if value.state == .running { value.state = .interrupted }
                return value
            }
        } catch {
            warning = "无法读取已有稳定性记录。本次测试仅留在内存，不覆盖原文件。"
        }
    }

    mutating func publish(_ report: StabilityReport, save: Bool) {
        reports.removeAll { $0.id == report.id }
        reports.insert(report, at: 0)
        if reports.count > Self.capacity { reports.removeLast() }
        revision &+= 1
        if save { persist() }
    }

    mutating func remove(node: UInt64) {
        reports.removeAll { $0.plan.nodes.contains(node) }
        revision &+= 1
        persist()
    }

    private mutating func persist() {
        guard let files else { return }
        do {
            try files.save(reports, to: .stability)
            warning = nil
        } catch {
            warning = "本轮未能保存到本机，请在退出前导出报告。"
        }
    }
}

/// A bounded, user-initiated test. No timers survive the controller's lifetime.
enum StabilityRunner {
    typealias Reader = @Sendable (UInt64) async throws -> DeviceSnapshot
    typealias Progress = @Sendable (StabilityReport, Bool) async -> Void

    private struct Observation: Sendable {
        let slot: Int
        let snapshot: DeviceSnapshot?
        let elapsed: Int
        let timeout: Bool
    }

    static func run(_ initial: StabilityReport, read: @escaping Reader,
                    sleep: @Sendable (Int) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
                    publish: Progress) async -> StabilityReport {
        var report = initial
        let plan = report.plan
        var windows = Array(repeating: ObservationWindow(), count: plan.nodes.count)
        do {
            for round in 1...plan.rounds {
                if round > 1 { try await sleep(plan.interval) }
                for start in stride(from: 0, to: plan.nodes.count, by: 3) {
                    try Task.checkCancellation()
                    let end = min(start + 3, plan.nodes.count)
                    await withTaskGroup(of: Observation?.self) { group in
                        for slot in start..<end {
                            group.addTask {
                                let began = DispatchTime.now().uptimeNanoseconds
                                do {
                                    try Task.checkCancellation()
                                    let device = try await read(plan.nodes[slot])
                                    return Observation(slot: slot, snapshot: device, elapsed: milliseconds(since: began), timeout: false)
                                } catch is CancellationError {
                                    return nil
                                } catch MatterError.timeout {
                                    return Observation(slot: slot, snapshot: nil, elapsed: milliseconds(since: began), timeout: true)
                                } catch {
                                    return Observation(slot: slot, snapshot: nil, elapsed: milliseconds(since: began), timeout: false)
                                }
                            }
                        }
                        for await result in group {
                            guard let value = result else { continue }
                            let slot = value.slot
                            let point = windows[slot].evaluate(value.snapshot, round: round, elapsedMS: value.elapsed, timedOut: value.timeout)
                            report.samples[slot].append(point)
                        }
                    }
                    try Task.checkCancellation()
                    guard report.samples[start..<end].allSatisfy({ $0.count == round }) else { throw CancellationError() }
                    if round < plan.rounds || end < plan.nodes.count { await publish(report, end == plan.nodes.count) }
                }
            }
            report.state = .completed
        } catch {
            report.state = Task.isCancelled || error is CancellationError ? .cancelled : .interrupted
        }
        report.ended = Date()
        return report
    }
}

extension MatterController {
    func stabilityUpdates(after revision: UInt64) -> StabilityHistory? {
        stability.revision == revision ? nil : stability
    }

    func startStability(nodes: [UInt64], rounds: Int, interval: Int, owner: UUID? = nil) throws -> StabilityReport {
        try startIfNeeded()
        try Task.checkCancellation()
        guard !closing else { throw MatterError.notStarted }
        guard stabilityTask == nil else { throw MatterError.underlying("已有稳定性测试在运行，请查看当前报告") }
        let plan = try StabilityPlan(nodes: nodes, rounds: rounds, interval: interval)
        let existing = try Set(records().map(\.id))
        guard existing.isSuperset(of: nodes) else { throw MatterError.invalidArgument("清单包含未配对设备") }
        let report = StabilityReport(plan: plan)
        stabilityOwner = owner
        stability.publish(report, save: true)
        stabilityTask = Task {
            let result = await StabilityRunner.run(report, read: { try await self.snapshot($0) }) { progress, save in
                await self.publishStability(progress, save: save)
            }
            self.publishStability(result, save: true)
            self.stabilityOwner = nil
            self.stabilityTask = nil
        }
        return report
    }

    private func publishStability(_ report: StabilityReport, save: Bool) {
        guard stability.current?.id == report.id else { return }
        stability.publish(report, save: save)
    }

    func stopStability(id: UUID, owner: UUID? = nil) async throws -> StabilityReport {
        guard let task = stabilityTask, stability.current?.id == id,
              owner == nil || owner == stabilityOwner else {
            throw MatterError.invalidArgument("只能停止本会话发起且编号一致的运行中测试。也可在 Matter Desk 中停止。")
        }
        task.cancel()
        await task.value
        guard let report = stability.reports.first(where: { $0.id == id }) else {
            throw MatterError.underlying("测试报告不可用")
        }
        return report
    }

    func stabilityResult(id: UUID?, details: Bool) throws -> String {
        try startIfNeeded()
        guard let report = stability.reports.first(where: { id == nil || $0.id == id }) else {
            throw MatterError.invalidArgument("没有对应的稳定性测试")
        }
        var result = report.json(details: details, includeNodes: true)
        result["storage_warning"] = stability.warning
        result["recent_test_ids"] = stability.reports.map { $0.id.uuidString }
        return try MatterJSON.stringify(result)
    }
}
