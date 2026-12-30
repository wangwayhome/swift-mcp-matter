import Foundation

struct HAComparison: Sendable {
    static let note = "HA 侧仅为诊断缓存，可能早于下载时间。型号相同无法证明是同一台设备，差异不能证明当前异常或同步延迟。"
    struct Row: Identifiable, Sendable {
        enum State: String, Sendable {
            case same, different, unknown
            var title: String {
                switch self {
                case .same: return "一致"
                case .different: return "缓存差异"
                case .unknown: return "待核实"
                }
            }
        }
        let endpoint: UInt16?
        let key: String
        let label: String
        let cached: String?
        let current: String?
        let state: State
        var id: String { "\(endpoint.map(String.init) ?? "-")/\(key)" }
        var path: String { endpoint.map { "EP \($0)" } ?? "设备" }
        var json: [String: Any] {
            ["endpoint": endpoint as Any, "key": key, "label": label, "ha_cache": cached as Any,
             "matter_now": current as Any, "result": state.rawValue]
        }
    }

    let captured: Date
    let available: Bool?
    let haPartial: Bool
    let livePartial: Bool
    let rows: [Row]
    var different: Int { rows.filter { $0.state == .different }.count }
    var unknown: Int { rows.filter { $0.state == .unknown }.count }
    var same: Int { rows.count - unknown - different }
    var summary: String { "\(same) 项一致 · \(different) 项缓存差异 · \(unknown) 项待核实" }

    init(_ cached: HAReference, _ live: DeviceSnapshot) throws {
        guard live.vendorID == cached.vendorID, live.productID == cached.productID else {
            throw MatterError.invalidArgument("厂商或产品编号不一致或缺失，不能比对。请核对所选设备")
        }
        captured = live.date
        available = cached.available
        haPartial = cached.partial
        livePartial = !live.warnings.isEmpty
        var result: [Row] = []
        func add(_ ep: UInt16?, _ key: String, _ label: String, _ a: String?, _ b: String?, equal: Bool? = nil) {
            let state: Row.State = a == nil || b == nil ? .unknown : ((equal ?? (a == b)) ? .same : .different)
            result.append(Row(endpoint: ep, key: key, label: label, cached: a, current: b, state: state))
        }
        add(nil, "firmware", "固件", cached.firmware, HAReference.version(live.firmware))
        let a = Dictionary(uniqueKeysWithValues: cached.endpoints.map { ($0.id, $0) })
        let b = Dictionary(uniqueKeysWithValues: live.endpoints.map { ($0.id, HAReference.Endpoint($0)) })
        func describe(_ ids: [UInt32]?) -> String? {
            guard let ids, !ids.isEmpty else { return nil }
            return ids.map { String(format: "0x%04X", $0) }.joined(separator: ", ")
        }
        for ep in Set(a.keys).union(b.keys).sorted() {
            let old = a[ep], new = b[ep]
            add(ep, "device_types", "设备类型", describe(old?.types), describe(new?.types))
            if let first = old?.clusters, let second = new?.clusters, !first.isEmpty, !second.isEmpty {
                let shared = Set(first).intersection(second)
                func summary(_ all: [UInt32]) -> String {
                    let extra = all.filter { !shared.contains($0) }
                    return "\(all.count) 项" + (describe(extra).map { "，仅此侧 \($0)" } ?? "")
                }
                add(ep, "clusters", "服务集群", summary(first), summary(second), equal: first == second)
            } else {
                add(ep, "clusters", "服务集群", describe(old?.clusters), describe(new?.clusters))
            }
            for spec in MeasurementSpec.comparable {
                let left = old?.readings[spec.key], right = new?.readings[spec.key]
                guard left != nil || right != nil else { continue }
                func display(_ value: Reading?) -> String? {
                    guard let value else { return nil }
                    if let flag = value.flag {
                        if spec.key == "occupied" { return flag ? "有人" : "无人" }
                        if spec.key == "bridged_reachable" { return flag ? "可达" : "不可达" }
                        return flag ? "开" : "关"
                    }
                    guard let number = value.number else { return nil }
                    return number.formatted(.number.locale(Locale(identifier: "en_US_POSIX"))
                        .grouping(.never).precision(.fractionLength(0...6))) + spec.unit
                }
                add(ep, spec.key, spec.label, display(left), display(right), equal: left == right)
            }
        }
        rows = result
    }

    var json: [String: Any] {
        ["matter_read_at": captured, "ha_live": false, "ha_available_flag": available as Any,
         "ha_partial": haPartial, "matter_partial": livePartial, "same": same, "cache_differences": different,
         "unknown": unknown, "rows": rows.map(\.json), "note": Self.note]
    }

    var markdown: String {
        var lines = ["# HA 诊断与 Matter 实时读数", "", summary, "",
                     "本机读取时间　\(ISO8601DateFormatter().string(from: captured))", "", Self.note]
        if haPartial || livePartial { lines += ["", "存在未完整读取的字段，请重新读取确认。"] }
        lines += ["", "| 端点 | 字段 | HA 缓存 | Matter 实时 | 结果 |", "| --- | --- | --- | --- | --- |"]
        for row in rows {
            let cells = [row.path, row.label, row.cached ?? "—", row.current ?? "—", row.state.title]
            lines.append("| " + cells.map(LabText.cell).joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
