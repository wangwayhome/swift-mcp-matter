import Foundation

struct StabilityPlan: Codable, Sendable {
    let nodes: [UInt64]
    let rounds: Int
    let interval: Int

    init(nodes: [UInt64], rounds: Int, interval: Int) throws {
        self.nodes = nodes
        self.rounds = rounds
        self.interval = interval
        guard valid else { throw MatterError.invalidArgument("请选择 1–32 台不同设备、1–600 轮、5–3600 秒间隔，计划等待总时长不能超过 24 小时") }
    }

    var valid: Bool {
        (1...32).contains(nodes.count) && !nodes.contains(0) && Set(nodes).count == nodes.count &&
        (1...600).contains(rounds) && (5...3600).contains(interval) && (rounds - 1) * interval <= 86_400
    }
}

struct StabilitySample: Codable, Identifiable, Sendable {
    enum Outcome: String, Codable, Sendable {
        case ok, incomplete, topologyChanged, timeout, readFailed

        var text: String {
            switch self {
            case .ok: return "正常"
            case .incomplete: return "数据不全"
            case .topologyChanged: return "端点或集群变更"
            case .timeout: return "超时"
            case .readFailed: return "读取失败"
            }
        }
    }

    let round: Int
    let finished: Date
    let elapsedMS: Int
    let outcome: Outcome
    let changes: Int
    var id: Int { round }
    var reachable: Bool { outcome != .timeout && outcome != .readFailed }
    var json: [String: Any] {
        ["round": round, "finished": finished, "elapsed_ms": elapsedMS, "outcome": outcome.rawValue, "changed_values": changes]
    }
}

/// Raw readings and device descriptions live only in the running sampler.
/// Compare only comparable snapshots, with a gap after any failed check.
struct ObservationWindow: Sendable {
    private var initial: DeviceSnapshot?
    private var previous: [String: Reading]?
    private var observedKeys = Set<String>()

    mutating func evaluate(_ snapshot: DeviceSnapshot?, round: Int, elapsedMS: Int, timedOut: Bool = false) -> StabilitySample {
        func sample(_ status: StabilitySample.Outcome, _ changes: Int = 0) -> StabilitySample {
            .init(round: round, finished: Date(), elapsedMS: elapsedMS, outcome: status, changes: changes)
        }
        let last = previous
        previous = nil
        guard let snapshot else { return sample(timedOut ? .timeout : .readFailed) }
        guard snapshot.warnings.isEmpty, !snapshot.endpoints.isEmpty else { return sample(.incomplete) }
        if let initial, !snapshot.sameTopology(as: initial) { return sample(.topologyChanged) }
        var values = [String: Reading]()
        for endpoint in snapshot.endpoints {
            for spec in endpoint.specs where spec.isAuditReading(for: endpoint) {
                guard let value = endpoint.readings[spec.key] else { return sample(.incomplete) }
                values["\(endpoint.id)/\(spec.key)"] = value
            }
        }
        // Optional readings cannot be required on the first pass. If a sensor did
        // report one earlier, its disappearance must not produce a silent pass.
        guard observedKeys.isSubset(of: values.keys) else { return sample(.incomplete) }
        observedKeys.formUnion(values.keys)
        if initial == nil { initial = snapshot }
        previous = values
        let changes = values.filter { key, value in last?[key].map { $0 != value } ?? false }.count
        return sample(.ok, changes)
    }
}

struct StabilityMetrics {
    let samples: [StabilitySample]
    let latencies: [Int]
    let successful: Int
    let recoveries: Int
    let changed: Int

    init(_ samples: [StabilitySample]) {
        self.samples = samples
        latencies = samples.filter(\.reachable).map(\.elapsedMS).sorted()
        successful = samples.filter { $0.outcome == .ok }.count
        recoveries = zip(samples, samples.dropFirst()).filter { !$0.reachable && $1.reachable }.count
        changed = samples.reduce(0) { $0 + $1.changes }
    }

    /// Nearest rank; failed requests are counted separately, never as 0 ms.
    private func percentile(_ rank: Int) -> Int? {
        guard !latencies.isEmpty else { return nil }
        return latencies[(latencies.count * rank + 99) / 100 - 1]
    }

    var p50: Int? { percentile(50) }
    var p95: Int? { percentile(95) }
    var peak: Int? { latencies.last }
    var failed: Int { samples.count - latencies.count }
    var exceptions: Int { samples.count - successful }
    var json: [String: Any] {
        ["checked": samples.count, "reachable": latencies.count, "ok": successful, "failed_reads": failed,
         "incomplete": samples.filter { $0.outcome == .incomplete }.count,
         "topology_changes": samples.filter { $0.outcome == .topologyChanged }.count,
         "timeouts": samples.filter { $0.outcome == .timeout }.count,
         "recoveries": recoveries, "changed_values": changed, "p50_ms": p50 as Any,
         "p95_ms": p95 as Any, "max_ms": peak as Any]
    }
}

struct StabilityReport: Codable, Identifiable, Sendable {
    enum State: String, Codable, Sendable {
        case running, completed, cancelled, interrupted
        var text: String {
            switch self {
            case .running: return "采样中"
            case .completed: return "已完成"
            case .cancelled: return "已停止"
            case .interrupted: return "已中断"
            }
        }
    }

    let id: UUID
    let plan: StabilityPlan
    let started: Date
    var ended: Date?
    var state: State
    var samples: [[StabilitySample]]

    init(plan: StabilityPlan) {
        self.plan = plan
        id = UUID()
        started = Date()
        state = .running
        samples = Array(repeating: [], count: plan.nodes.count)
    }

    var valid: Bool {
        guard plan.valid, plan.nodes.count == samples.count else { return false }
        if state == .completed && (ended == nil || count != target) { return false }
        if state == .running && ended != nil { return false }
        guard (samples.map(\.count).max() ?? 0) - roundsDone <= 1 else { return false }
        return samples.allSatisfy { list in
            list.count <= plan.rounds && list.enumerated().allSatisfy { i, point in
                point.round == i + 1 && (0...Int(Int32.max)).contains(point.elapsedMS) && (0...1_000_000).contains(point.changes)
            }
        }
    }
    var roundsDone: Int { samples.map(\.count).min() ?? 0 }
    var target: Int { plan.rounds * plan.nodes.count }
    var count: Int { samples.reduce(0) { $0 + $1.count } }
    var good: Int { samples.reduce(0) { $0 + $1.filter { $0.outcome == .ok }.count } }
    var passed: Bool { state == .completed && count == target && good == target }
    var resultText: String { state == .completed ? (passed ? "全部通过" : "存在异常") : state.text }

    func json(details: Bool = true, includeNodes: Bool = false) -> [String: Any] {
        let devices: [[String: Any]] = samples.enumerated().map { i, list in
            var row = StabilityMetrics(list).json
            row["sample"] = i + 1
            if includeNodes { row["node_id"] = plan.nodes[i] }
            if details { row["samples"] = list.map(\.json) }
            return row
        }
        return ["test_id": id.uuidString, "started": started, "ended": ended as Any, "state": state.rawValue,
                "rounds": plan.rounds, "interval_seconds": plan.interval, "rounds_done": roundsDone,
                "total_checks": target, "checks_done": count, "ok": good, "passed": passed, "devices": devices]
    }

    var markdown: String {
        let iso = ISO8601DateFormatter()
        func ms(_ value: Int?) -> String { value.map(String.init) ?? "—" }
        var lines = ["# Matter 稳定性验收", "", "\(resultText)　正常 \(good) / 已采样 \(count) / 计划 \(target)", "",
                     "开始于 \(iso.string(from: started))，每轮结束后等待 \(plan.interval) 秒，计划 \(plan.rounds) 轮。"]
        if let ended { lines.append("结束于 \(iso.string(from: ended))。") }
        lines += ["", "| 序号 | 正常 / 已测 | 读取失败 | 恢复 | 属性变化 | P50 (ms) | P95 (ms) | 最大 (ms) |",
                  "| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
        var failures = [String]()
        for (i, list) in samples.enumerated() {
            let m = StabilityMetrics(list)
            lines.append("| \(i + 1) | \(m.successful) / \(list.count) | \(m.failed) | \(m.recoveries) | \(m.changed) | \(ms(m.p50)) | \(ms(m.p95)) | \(ms(m.peak)) |")
            for point in list where point.outcome != .ok {
                failures.append("- \(iso.string(from: point.finished))　设备 \(i + 1) 第 \(point.round) 轮　\(point.outcome.text)　\(point.elapsedMS) ms")
            }
        }
        lines += ["", "耗时为从本机发起到读取完成的总时间，只统计收到有效设备响应的采样。恢复按读取失败后重新收到响应统计。属性变化只比较相邻正常采样。"]
        if !failures.isEmpty { lines += ["", "## 异常明细", ""] + failures }
        return lines.joined(separator: "\n") + "\n"
    }
}
