import Foundation

enum CheckStatus: String, Codable, Sendable { case passed, failed, skipped }

struct CheckStep: Codable, Sendable, Identifiable {
    let name: String
    let expected: String
    let actual: String
    let status: CheckStatus
    let elapsedMS: Int
    let finished: Date
    var id: String { name }

    init(_ name: String, _ expected: String, _ actual: String, _ status: CheckStatus, _ ms: Int) {
        self.name = name
        self.expected = expected
        self.actual = actual
        self.status = status
        elapsedMS = ms
        finished = Date()
    }
}

struct VerificationReport: Identifiable, Sendable {
    let id = UUID()
    let started = Date()
    let name: String
    let nodeID: UInt64
    let endpoint: UInt16?
    let mode: String
    var steps: [CheckStep] = []
    var restored: Bool?
    var passed: Bool { steps.contains { $0.status == .passed } && !steps.contains { $0.status == .failed } && restored != false }

    var json: [String: Any] {
        var result: [String: Any] = [
            "report_id": id.uuidString, "started": started, "name": name, "node_id": nodeID, "mode": mode,
            "passed": passed, "steps": steps.map { step in
                ["name": step.name, "expected": step.expected, "actual": step.actual, "status": step.status.rawValue,
                 "elapsed_ms": step.elapsedMS, "finished": step.finished] as [String: Any]
            },
        ]
        if let restored { result["restored"] = restored }
        if let endpoint { result["endpoint"] = endpoint }
        return result
    }

    var markdown: String {
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "<", with: "&lt;")
        }
        var lines = ["# Matter 验收报告", "", "设备　\(escape(name))", "",
                     "时间　\(ISO8601DateFormatter().string(from: started))", "",
                     "模式　\(mode == "light" ? "灯光实控" : "只读检查")", "", "结论　\(passed ? "通过" : "未通过")", ""]
        if let endpoint { lines += ["端点　\(endpoint)", ""] }
        if let restored { lines += ["原始状态　\(restored ? "已回读确认恢复" : "恢复未确认，请检查设备")", ""] }
        lines += ["| 检查项目 | 预期 | 实际 | 耗时（ms） | 结果 |", "| --- | --- | --- | ---: | --- |"]
        for s in steps {
            let status = s.status == .passed ? "通过" : s.status == .skipped ? "跳过" : "未通过"
            lines.append("| \(escape(s.name)) | \(escape(s.expected)) | \(escape(s.actual)) | \(s.elapsedMS) | \(status) |")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

func milliseconds(since start: UInt64) -> Int {
    Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
}

extension MatterController {
    func audit(_ id: UInt64, samples: Int = 2) async throws -> VerificationReport {
        guard (1...10).contains(samples) else { throw MatterError.invalidArgument("samples 范围为 1–10") }
        guard let record = try records().first(where: { $0.nodeID == id }) else { throw MatterError.deviceNotFound(id) }
        var report = VerificationReport(name: record.name ?? "设备 #\(id)", nodeID: id, endpoint: nil, mode: "read")
        defer {
            if (try? records().contains { $0.id == id }) == true { history.add(report) }
        }
        var baseline: DeviceSnapshot?
        for i in 1...samples {
            try Task.checkCancellation()
            let start = DispatchTime.now().uptimeNanoseconds
            do {
                let device = try await snapshot(id)
                let count = device.endpoints.count
                let consistent = baseline?.sameTopology(as: device) ?? true
                let ok = device.warnings.isEmpty && consistent
                let notes = device.warnings + (consistent ? [] : ["端点、设备类型或集群发生变化"])
                report.steps.append(.init("读取 #\(i)", "可达，端点完整且一致",
                                           (["\(count) 个端点"] + notes).joined(separator: "，"),
                                           ok ? .passed : .failed, milliseconds(since: start)))
                if baseline == nil { baseline = device }
            } catch is CancellationError { throw CancellationError() }
            catch {
                report.steps.append(.init("读取 #\(i)", "设备可达", error.localizedDescription, .failed, milliseconds(since: start)))
                break
            }
        }
        guard let baseline else { return report }
        let start = DispatchTime.now().uptimeNanoseconds
        do {
            let caps = try await capabilities(id)
            let expected = Set(baseline.endpoints.flatMap { ep in ep.clusters.map { "\(ep.id)/\($0)" } })
            let actual = Set(caps.filter { $0.attributes != nil && $0.commands != nil }.map(\.id))
            report.steps.append(.init("能力清单", "\(expected.count) 个集群",
                                       "\(actual.count) 个集群，\(caps.reduce(0) { $0 + ($1.attributes?.count ?? 0) }) 条属性",
                                       actual == expected ? .passed : .failed, milliseconds(since: start)))
        } catch is CancellationError { throw CancellationError() }
        catch {
            report.steps.append(.init("能力清单", "读取全局属性", error.localizedDescription, .failed, milliseconds(since: start)))
        }
        for ep in baseline.endpoints {
            for spec in ep.specs where spec.isAuditReading(for: ep) {
                let reading = ep.readings[spec.key]
                report.steps.append(.init("端点 \(ep.id) · \(spec.label)", "有效属性值", reading.map { $0.text + spec.unit } ?? "未返回",
                                           reading == nil ? .failed : .passed, baseline.latencyMS))
            }
        }
        return report
    }
}


extension DeviceSnapshot {
    func sameTopology(as other: DeviceSnapshot) -> Bool {
        guard endpoints.count == other.endpoints.count else { return false }
        return zip(endpoints, other.endpoints).allSatisfy { a, b in
            a.id == b.id && Set(a.clusters) == Set(b.clusters) && Set(a.types) == Set(b.types)
        }
    }
}

extension MeasurementSpec {
    func isAuditReading(for endpoint: EndpointSummary) -> Bool {
        switch key {
        case "on", "level", "temperature_c", "humidity_percent", "state", "occupied", "fan_mode":
            return true
        case "color_temperature_mireds":
            return endpoint.types.contains(0x010c) || (Int(endpoint.readings["color_capabilities"]?.number ?? 0) & 16) != 0
        case "local_temperature_c", "lift_closed_percent", "battery_percent", "power_w", "energy_kwh":
            return endpoint.readings[key] != nil
        default: return false
        }
    }
}
