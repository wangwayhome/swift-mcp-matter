import Foundation
import Matter

struct LightState: Equatable, Sendable, CustomStringConvertible {
    var on: Bool
    var level: Int?
    var mireds: Int?
    var description: String {
        var parts = [on ? "开" : "关"]
        if let level { parts.append("亮度 \(level)") }
        if let mireds { parts.append("\(mireds) mired") }
        return parts.joined(separator: " · ")
    }

    /// Ignore unavailable fields. A contradictory reading is evidence to stop
    /// further writes, but a missing reading alone should not suppress recovery.
    func conflicts(with confirmed: LightState) -> Bool {
        if on != confirmed.on { return true }
        if let level, let previous = confirmed.level, level != previous { return true }
        if let mireds, let previous = confirmed.mireds, mireds != previous { return true }
        return false
    }

    func matches(_ original: LightState) -> Bool {
        on == original.on && (original.level == nil || level == original.level) &&
            (original.mireds == nil || mireds == original.mireds)
    }
}

enum LightAction: Equatable, Sendable {
    case power(Bool)
    case level(Int)
    case temperature(Int)

    var label: String {
        switch self {
        case .power(let on): return on ? "开灯" : "关灯"
        case .level: return "亮度"
        case .temperature: return "色温"
        }
    }

    var target: String {
        switch self {
        case .power(let on): return on ? "开" : "关"
        case .level(let level): return "\(level)"
        case .temperature(let mireds): return "\(mireds) mired"
        }
    }

    func matches(_ s: LightState) -> Bool {
        switch self {
        case .power(let on): return s.on == on
        case .level(let level): return s.level == level
        case .temperature(let mireds): return s.mireds == mireds
        }
    }

    func targetState(from previous: LightState) -> LightState {
        var target = previous
        switch self {
        case .power(let on): target.on = on
        case .level(let value): target.level = value
        case .temperature(let value): target.mireds = value
        }
        return target
    }
}

/// A timeout leaves two possible states: the command took effect, or it
/// did not. Neither outcome permits an unrelated change to another field.
private struct LightCheckpoint: Sendable {
    var expected: LightState
    var beforeUnconfirmedWrite: LightState?

    mutating func begin(_ action: LightAction) {
        beforeUnconfirmedWrite = expected
        expected = action.targetState(from: expected)
    }

    mutating func accepts(_ reading: LightState) -> Bool {
        if reading.conflicts(with: expected) {
            guard let prior = beforeUnconfirmedWrite, !reading.conflicts(with: prior) else { return false }
            expected = prior
        }
        beforeUnconfirmedWrite = nil
        return true
    }
}

struct LightPlan: Sendable {
    let endpoint: UInt16
    let original: LightState
    let actions: [LightAction]

    init(_ ep: EndpointSummary) throws {
        guard ep.isLight, ep.clusters.contains(6), let on = ep.readings["on"]?.flag else {
            throw MatterError.invalidArgument("仅支持能读回开关状态的灯具端点，禁止在开关、插座或其他设备上运行")
        }
        let values = ep.readings
        let level = values["level"]?.number.map(Int.init)
        let temperature = values["color_temperature_mireds"]?.number.map(Int.init)
        if ep.clusters.contains(8) && level == nil {
            throw MatterError.invalidArgument("未获得灯具原始亮度，不能保证恢复")
        }
        if ep.clusters.contains(0x300) && (values["color_capabilities"]?.number.map(Int.init) ?? 0) & 16 != 0 && temperature == nil {
            throw MatterError.invalidArgument("未获得原始色温，不能保证恢复")
        }
        endpoint = ep.id
        original = LightState(on: on, level: level, mireds: temperature)
        var steps: [LightAction] = on ? [.power(false), .power(true)] : [.power(true)]
        if let level {
            let lower = max(1, Int(values["min_level"]?.number ?? 1))
            let upper = min(254, Int(values["max_level"]?.number ?? 254))
            guard lower <= level, level <= upper else { throw MatterError.invalidArgument("原始亮度超出可恢复范围") }
            let target = min(upper, max(lower, level == 127 ? 153 : 127))
            if target != level { steps.append(.level(target)) }
        }
        // Changing color temperature on an RGB light in hue or XY mode would lose the original color.
        if let temperature, values["color_mode"]?.number == 2,
           let low = values["min_mireds"]?.number, let high = values["max_mireds"]?.number,
           low >= 1, high < 65535, low <= Double(temperature), Double(temperature) <= high {
            let target = min(Int(high), max(Int(low), temperature == 250 ? 300 : 250))
            if target != temperature { steps.append(.temperature(target)) }
        }
        actions = steps
    }
}

/// The driver deals only with one explicitly selected light. Tests can inject
/// command failures, late values, cancellation and failed recovery without hardware.
struct LightDriver: Sendable {
    let read: @Sendable () async throws -> LightState
    let send: @Sendable (LightAction) async throws -> Void
}

struct LightVerification: Sendable {
    let driver: LightDriver
    let plan: LightPlan
    let attempts: Int

    init(driver: LightDriver, plan: LightPlan, attempts: Int = 16) {
        self.driver = driver
        self.plan = plan
        self.attempts = max(1, attempts)
    }

    private func apply(_ action: LightAction, restore: Bool) async -> (CheckStep, LightState?) {
        let name = (restore ? "恢复 · " : "") + action.label
        let start = DispatchTime.now().uptimeNanoseconds
        do {
            try await driver.send(action)
            var current = try await driver.read()
            for _ in 1..<attempts where !action.matches(current) {
                try await Task.sleep(for: .milliseconds(200))
                current = try await driver.read()
            }
            let matched = action.matches(current)
            return (.init(name, action.target, current.description, matched ? .passed : .failed, milliseconds(since: start)),
                    current)
        } catch {
            return (.init(name, action.target, error.localizedDescription, .failed, milliseconds(since: start)), nil)
        }
    }

    private func conflict(_ input: VerificationReport, last: LightState, current: LightState) -> VerificationReport {
        var report = input
        report.restored = current.matches(plan.original)
        report.steps.append(.init("状态冲突", last.description,
                                   current.description + "。检测到预期以外的变化，已停止写入，请现场核对。", .failed, 0))
        return report
    }

    func run(name: String, id: UInt64) async throws -> VerificationReport {
        var report = VerificationReport(name: name, nodeID: id, endpoint: plan.endpoint, mode: "light")
        let start = DispatchTime.now().uptimeNanoseconds
        guard try await driver.read() == plan.original else {
            throw MatterError.underlying("预检后灯具状态发生变化，未执行测试")
        }
        report.steps.append(.init("初始状态", "回读一致", plan.original.description, .passed, milliseconds(since: start)))
        try Task.checkCancellation()
        var started = [LightAction]()
        var checkpoint = LightCheckpoint(expected: plan.original)
        for action in plan.actions {
            if Task.isCancelled {
                report.steps.append(.init("中止", "执行完毕", "任务取消，转入恢复", .failed, 0))
                break
            }
            if !started.isEmpty {
                do {
                    let current = try await driver.read()
                    if !checkpoint.accepts(current) {
                        return conflict(report, last: checkpoint.expected, current: current)
                    }
                } catch {
                    report.steps.append(.init("操作前复核", checkpoint.expected.description, error.localizedDescription, .failed, 0))
                    break
                }
            }
            started.append(action)
            checkpoint.begin(action)
            let (step, observed) = await apply(action, restore: false)
            report.steps.append(step)
            if let observed, !checkpoint.accepts(observed) {
                return conflict(report, last: checkpoint.expected, current: observed)
            }
            if step.status != .passed { break }
        }
        // Cancellation of the invoking MCP request must not cancel restoration.
        return await Task { await restore(report, started: started, checkpoint: checkpoint) }.value
    }

    private func restore(_ input: VerificationReport, started: [LightAction],
                         checkpoint initial: LightCheckpoint) async -> VerificationReport {
        var report = input
        let old = plan.original
        var checkpoint = initial
        if !started.isEmpty {
            var recovery = [LightAction]()
            if let value = old.mireds, started.contains(where: { if case .temperature = $0 { return true }; return false }) {
                recovery.append(.temperature(value))
            }
            if let value = old.level { recovery.append(.level(value)) }
            recovery.append(.power(old.on))
            for action in recovery {
                let current = try? await driver.read()
                if let current, !checkpoint.accepts(current) {
                    return conflict(report, last: checkpoint.expected, current: current)
                }
                let retryPower = action == .power(old.on) && report.steps.contains { $0.status == .failed }
                if let current, action.matches(current), !retryPower { continue }
                checkpoint.begin(action)
                let (step, result) = await apply(action, restore: true)
                report.steps.append(step)
                if let result, !checkpoint.accepts(result) {
                    return conflict(report, last: checkpoint.expected, current: result)
                }
            }
        }
        let start = DispatchTime.now().uptimeNanoseconds
        do {
            var final = try await driver.read()
            for _ in 1..<attempts where !final.matches(old) {
                try await Task.sleep(for: .milliseconds(200))
                final = try await driver.read()
            }
            let restored = final.matches(old)
            report.restored = restored
            report.steps.append(.init("最终回读", old.description, final.description,
                                       restored ? .passed : .failed, milliseconds(since: start)))
        } catch {
            report.restored = false
            report.steps.append(.init("最终回读", old.description, error.localizedDescription, .failed, milliseconds(since: start)))
        }
        return report
    }
}
