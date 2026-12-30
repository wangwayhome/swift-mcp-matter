import Foundation

enum LabText {
    static func cell(_ value: String) -> String {
        var result = value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        for character in ["|", "[", "]", "*", "_", "`"] {
            result = result.replacingOccurrences(of: character, with: "\\" + character)
        }
        return result
    }
}

struct ProfileChange: Sendable, Identifiable {
    enum Kind: String, Sendable {
        case added, removed, changed, unknown
        var text: String {
            switch self {
            case .added: return "新增"
            case .removed: return "移除"
            case .changed: return "变更"
            case .unknown: return "待核实"
            }
        }
    }
    let kind: Kind
    let path: String
    let subject: String
    let before: String?
    let after: String?
    var id: String { path + "/" + subject + "/" + kind.rawValue }
    var json: [String: Any] {
        ["kind": kind.rawValue, "path": path, "field": subject, "before": before as Any, "after": after as Any]
    }
}

struct ProfileDiff: Sendable {
    let from: Date
    let to: Date
    let changes: [ProfileChange]
    var unknown: Int { changes.filter { $0.kind == .unknown }.count }
    var differences: Int { changes.count - unknown }
    var summary: String {
        if changes.isEmpty { return "能力清单一致" }
        return "\(differences) 项差异 · \(unknown) 项待核实"
    }

    init(_ left: CapabilityProfile, _ right: CapabilityProfile) throws {
        try left.validate()
        try right.validate()
        guard let vendor = left.vendorID, let product = left.productID, vendor == right.vendorID, product == right.productID else {
            throw MatterError.invalidArgument("厂商或产品编号不同或缺失，已取消对比")
        }
        from = left.captured
        to = right.captured
        var list: [ProfileChange] = []
        func compare(_ path: String, _ field: String, _ a: String?, _ b: String?) {
            guard a == nil || b == nil || a != b else { return }
            list.append(.init(kind: a == nil || b == nil ? .unknown : .changed,
                              path: path, subject: field, before: a, after: b))
        }
        func members(_ path: String, _ label: String, _ a: [UInt32]?, _ b: [UInt32]?) {
            guard let a, let b else {
                compare(path, label + "清单", a.map { "\($0.count) 项" }, b.map { "\($0.count) 项" })
                return
            }
            let old = Set(a)
            let new = Set(b)
            for value in old.symmetricDifference(new).sorted() {
                let hex = String(format: "0x%04X", value)
                let added = new.contains(value)
                list.append(.init(kind: added ? .added : .removed, path: path, subject: "\(label) \(hex)",
                                  before: added ? nil : hex, after: added ? hex : nil))
            }
        }

        compare("设备", "固件", left.firmware, right.firmware)
        let oldEndpoints = Dictionary(uniqueKeysWithValues: left.endpoints.map { ($0.id, $0) })
        let newEndpoints = Dictionary(uniqueKeysWithValues: right.endpoints.map { ($0.id, $0) })
        let common = Set(oldEndpoints.keys).intersection(newEndpoints.keys)
        for ep in Set(oldEndpoints.keys).union(newEndpoints.keys).sorted() {
            let path = "EP \(ep)"
            if let a = oldEndpoints[ep], let b = newEndpoints[ep] {
                members(path, "设备类型", a.types, b.types)
            } else {
                let added = oldEndpoints[ep] == nil
                list.append(.init(kind: added ? .added : .removed, path: path, subject: "端点",
                                  before: added ? nil : path, after: added ? path : nil))
            }
        }
        let old = Dictionary(uniqueKeysWithValues: left.clusters.map { ($0.path, $0) })
        let new = Dictionary(uniqueKeysWithValues: right.clusters.map { ($0.path, $0) })
        // A removed endpoint is one change. Do not count its entire subtree again.
        for key in Set(old.keys).union(new.keys).sorted() {
            guard let c = new[key] ?? old[key], common.contains(c.endpoint) else { continue }
            let path = "EP \(c.endpoint) / " + String(format: "0x%04X", c.cluster)
            guard let a = old[key], let b = new[key] else {
                let name = MatterNames.cluster(c.cluster)
                let added = old[key] == nil
                list.append(.init(kind: added ? .added : .removed, path: path, subject: "集群",
                                  before: added ? nil : name, after: added ? name : nil))
                continue
            }
            compare(path, "集群版本", a.revision.map(String.init), b.revision.map(String.init))
            compare(path, "功能位", a.featureMap.map { String(format: "0x%08X", $0) }, b.featureMap.map { String(format: "0x%08X", $0) })
            members(path, "属性", a.attributes, b.attributes)
            members(path, "命令", a.commands, b.commands)
        }
        changes = list
    }

    var json: [String: Any] {
        ["baseline_at": from, "compared_at": to, "differences": differences, "unknown": unknown,
         "identical": changes.isEmpty, "changes": changes.map(\.json)]
    }

    var markdown: String {
        let iso = ISO8601DateFormatter()
        var lines = ["# Matter 能力对比", "", summary, "", "基线　\(iso.string(from: from))",
                     "对照　\(iso.string(from: to))", "",
                     "同型号对比。仅统计设备声明的能力，无法据此确认属性是否可写。未返回的清单标为待核实。"]
        if !changes.isEmpty {
            lines += ["", "| 类型 | 路径 | 字段 | 基线 | 对照 |", "| --- | --- | --- | --- | --- |"]
            for entry in changes {
                let cells = [entry.kind.text, entry.path, entry.subject, entry.before ?? "—", entry.after ?? "—"]
                lines.append("| " + cells.map(LabText.cell).joined(separator: " | ") + " |")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
