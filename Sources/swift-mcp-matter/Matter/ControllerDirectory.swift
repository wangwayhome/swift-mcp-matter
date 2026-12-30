import Foundation
import Matter

/// Display a vendor summary without exposing other administrators' labels,
/// fabric IDs, node IDs, public keys or fabric indices.
struct ControllerGroup: Identifiable, Sendable {
    let vendor: UInt16
    let count: Int
    let includesLocal: Bool
    var id: UInt16 { vendor }

    // Names checked against https://on.dcl.csa-iot.org/dcl/vendorinfo/vendors/{VID}.
    // A vendor registration does not prove that an app is currently active.
    var name: String {
        switch vendor {
        case 4447: return "Aqara"
        case 4631: return "Alexa Elements"
        case 4937: return "Apple Home"
        case 4996: return "Apple Keychain"
        case 24582: return "Google LLC"
        case 0xfff1...0xfff4: return "Test"
        default: return "Vendor \(vendor)"
        }
    }

    var json: [String: Any] {
        ["vendor_id": vendor, "vendor": name, "count": count, "includes_local": includesLocal]
    }

    var displayCount: String {
        let suffix = count == 1 ? "" : " × \(count)"
        return name + suffix + (includesLocal ? "（含本机）" : "")
    }

    static func summarize(_ rows: [(vendor: UInt16, index: UInt8)], local: UInt8) throws -> [Self] {
        guard (1...254).contains(local), !rows.isEmpty,
              rows.allSatisfy({ (1...254).contains($0.index) }),
              Set(rows.map(\.index)).count == rows.count,
              let here = rows.first(where: { $0.index == local }) else {
            throw MatterError.underlying("无法确认本机在结构列表中的位置。请刷新后重试")
        }
        return Dictionary(grouping: rows, by: \.vendor).map { vendor, fabrics in
            Self(vendor: vendor, count: fabrics.count, includesLocal: here.vendor == vendor)
        }.sorted { $0.vendor < $1.vendor }
    }
}

/// Never infer free slots from a filtered or stale list. The device-reported
/// count must agree with both the complete list and the device capacity.
struct ControllerInventory: Sendable {
    let groups: [ControllerGroup]
    let used: Int
    let capacity: Int
    var free: Int { capacity - used }
    var summary: String { groups.map(\.displayCount).joined(separator: "  ·  ") }

    init(groups: [ControllerGroup], used: Int?, capacity: Int?) throws {
        guard let used, let capacity, (1...254).contains(capacity), (1...capacity).contains(used),
              groups.filter(\.includesLocal).count == 1,
              groups.reduce(0, { $0 + $1.count }) == used else {
            throw MatterError.underlying("控制器列表与设备报告的名额不一致或不完整，请重新核对")
        }
        self.groups = groups
        self.used = used
        self.capacity = capacity
    }

    // Use only the row order and registered vendor names. User-provided
    // device names, identifiers and raw read errors never enter this export.
    static func markdown(_ entries: [Self?], at date: Date) -> String {
        var lines = ["# Matter 控制器核对", "", ISO8601DateFormatter().string(from: date), "",
                     "共 \(entries.count) 台，已核实 \(entries.compactMap { $0 }.count) 台。编号按本次核对的设备顺序生成。",
                     "授权数量不代表正在使用的平台数量。同名 Test 可能来自不同平台。", "",
                     "| 序号 | 已用 / 容量 | 剩余 | 厂商统计 |", "| ---: | ---: | ---: | --- |"]
        for (index, entry) in entries.enumerated() {
            guard let entry else {
                lines.append("| \(index + 1) | — | — | 未能核实 |")
                continue
            }
            lines.append("| \(index + 1) | \(entry.used) / \(entry.capacity) | \(entry.free) | \(entry.summary) |")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// A completed batch carries its own device keys. Collect into a local
/// value before publishing it to SwiftUI, even when reads finish out of order.
struct ControllerCheck: Sendable {
    let node: UInt64
    let inventory: ControllerInventory?
    let problem: String?

    static func batch(_ ids: [UInt64], read: @Sendable @escaping (UInt64) async throws -> ControllerInventory)
        async -> [UInt64: Self] {
        await withTaskGroup(of: Self.self) { group in
            for node in ids {
                group.addTask { [node] in
                    do {
                        let inventory = try await read(node)
                        return Self(node: node, inventory: inventory, problem: nil)
                    } catch {
                        return Self(node: node, inventory: nil, problem: error.localizedDescription)
                    }
                }
            }
            var results: [UInt64: Self] = [:]
            for await value in group { results[value.node] = value }
            return results
        }
    }
}

extension MatterController {
    func controllerInventory(_ id: UInt64) async throws -> ControllerInventory {
        let groups = try await controllerGroups(id)
        let device = try baseDevice(nodeID: id)
        let counts = try await attributes(device, [AttributeKey(0, 0x3e, 2).request, AttributeKey(0, 0x3e, 3).request])
        return try ControllerInventory(groups: groups,
                                       used: (counts[0, 0x3e, 3] as? NSNumber).flatMap { Int(exactly: $0) },
                                       capacity: (counts[0, 0x3e, 2] as? NSNumber).flatMap { Int(exactly: $0) })
    }

    /// Only this opt-in diagnostic asks for all Fabric descriptors. Reduce
    /// the typed response to vendor counts before returning from the callback.
    func controllerGroups(_ id: UInt64) async throws -> [ControllerGroup] {
        let device = try baseDevice(nodeID: id)
        guard let credentials = MTRBaseClusterOperationalCredentials(device: device, endpointID: 0, queue: queue) else {
            throw MatterError.clusterUnavailable("无法读取此设备的控制器信息")
        }
        let current = PendingResult<UInt8>()
        credentials.readAttributeCurrentFabricIndex { index, error in
            if let error { current.finish(.failure(error)) }
            else if let index, let value = UInt8(exactly: index) { current.finish(.success(value)) }
            else { current.finish(.failure(MatterError.underlying("未返回本机结构位置"))) }
        }
        let local = try await current.wait(seconds: 12, operation: "核对本机控制器")
        try Task.checkCancellation()
        let vendorCounts = PendingResult<[ControllerGroup]>()
        let params = MTRReadParams()
        params.shouldFilterByFabric = false
        credentials.readAttributeFabrics(with: params) { values, error in
            if let error { vendorCounts.finish(.failure(error)); return }
            let rows = (values ?? []).compactMap { item -> (vendor: UInt16, index: UInt8)? in
                guard let record = item as? MTROperationalCredentialsClusterFabricDescriptorStruct,
                      let vendor = UInt16(exactly: record.vendorID), let index = UInt8(exactly: record.fabricIndex) else {
                    return nil
                }
                return (vendor, index)
            }
            guard rows.count == values?.count else {
                vendorCounts.finish(.failure(MatterError.underlying("设备返回的结构列表不完整")))
                return
            }
            vendorCounts.finish(Result { try ControllerGroup.summarize(rows, local: local) })
        }
        return try await vendorCounts.wait(seconds: 12, operation: "读取控制器厂商统计")
    }
}
