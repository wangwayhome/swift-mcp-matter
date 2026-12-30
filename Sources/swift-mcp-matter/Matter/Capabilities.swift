import Foundation
import Matter

struct Capability: Identifiable, Sendable {
    let endpoint: UInt16
    let cluster: UInt32
    let attributes: [UInt32]?
    let commands: [UInt32]?
    let featureMap: UInt32?
    let revision: UInt16?

    var id: String { "\(endpoint)/\(cluster)" }
    var name: String { MatterNames.cluster(cluster) }

    init(endpoint: UInt16, cluster: UInt32, values: AttributeValues) {
        self.endpoint = endpoint
        self.cluster = cluster
        attributes = (values[endpoint, cluster, 0xfffb] as? [NSNumber])?.map(\.uint32Value).sorted()
        commands = (values[endpoint, cluster, 0xfff9] as? [NSNumber])?.map(\.uint32Value).sorted()
        featureMap = (values[endpoint, cluster, 0xfffc] as? NSNumber)?.uint32Value
        revision = (values[endpoint, cluster, 0xfffd] as? NSNumber)?.uint16Value
    }

    var json: [String: Any] {
        let fields = attributes?.map { attribute in
            ["id": attribute, "name": MatterNames.field(attribute, in: cluster)] as [String: Any]
        }
        let actions = commands?.map { command in
            ["id": command, "name": MatterNames.field(command, in: cluster, command: true)] as [String: Any]
        }
        return [
            "endpoint": endpoint, "cluster_id": cluster, "name": name, "revision": revision as Any,
            "feature_map": featureMap as Any, "attributes": fields as Any, "accepted_commands": actions as Any,
        ]
    }
}

extension MatterController {
    func capabilities(_ id: UInt64, endpoint: UInt16? = nil, cluster: UInt32? = nil) async throws -> [Capability] {
        let device = try baseDevice(nodeID: id)
        let ep = endpoint.map { NSNumber(value: $0) }
        let cid = cluster.map { NSNumber(value: $0) }
        let globals: [UInt32] = [0xfffb, 0xfff9, 0xfffc, 0xfffd]
        let paths = globals.map { MTRAttributeRequestPath(endpointID: ep, clusterID: cid, attributeID: NSNumber(value: $0)) }
        let values = try await attributes(device, paths, timeout: 25)
        let clusters = Set(values.data.keys.map { AttributeKey($0.endpoint, $0.cluster, 0) })
        guard !clusters.isEmpty else { throw MatterError.clusterUnavailable("未读到指定端点或集群的全局属性") }
        return clusters.sorted { ($0.endpoint, $0.cluster) < ($1.endpoint, $1.cluster) }.map {
            Capability(endpoint: $0.endpoint, cluster: $0.cluster, values: values)
        }
    }

    func inspectCapabilities(_ id: UInt64, endpoint: UInt16?, cluster: UInt32?) async throws -> String {
        let result = try await capabilities(id, endpoint: endpoint, cluster: cluster)
        return try MatterJSON.stringify([
            "node_id": id, "clusters": result.map(\.json),
            "note": "由设备报告的属性和命令清单。未执行写入探测，属性存在不代表可以写入。"
        ] as [String: Any])
    }

    func diagnostics(_ id: UInt64, includeControllers: Bool = false) async throws -> String {
        let s = try await snapshot(id)
        let root = s.endpoints.first { $0.id == 0 }
        let readings = root?.readings ?? [:]
        var info: [String: Any] = [
            "node_id": id, "firmware": s.firmware as Any, "read_at": s.date, "read_ms": s.latencyMS,
            "local_fabric_label": s.localFabricLabel as Any,
            "warnings": s.warnings, "diagnostic_clusters": (root?.clusters ?? []).filter { (0x35...0x37).contains($0) }.map(MatterNames.cluster),
        ]
        for spec in MeasurementSpec.all where [0x33, 0x35, 0x36, 0x3e].contains(spec.cluster) {
            info[spec.key] = readings[spec.key]?.json
        }
        let used = readings["commissioned_fabrics"]?.number.flatMap(Int.init(exactly:))
        let total = readings["supported_fabrics"]?.number.flatMap(Int.init(exactly:))
        if includeControllers {
            let groups = try await controllerGroups(id)
            info["controllers"] = groups.map(\.json)
            if let checked = try? ControllerInventory(groups: groups, used: used, capacity: total) {
                info["controller_count_matches"] = true
                info["remaining_fabrics"] = checked.free
            } else {
                info["controller_count_matches"] = false
                info["warnings"] = s.warnings + ["授权列表和名额未能核实，请重新读取"]
            }
        } else if let used, let total, (1...254).contains(total), (1...total).contains(used) {
            info["remaining_fabrics"] = total - used
        }
        return try MatterJSON.stringify(info)
    }

    func preview(_ id: UInt64, endpoint: UInt16?, cluster: UInt32) async throws -> String {
        let s = try await snapshot(id)
        let matches = s.endpoints.filter { $0.clusters.contains(cluster) }.map(\.id)
        let selected = try? s.resolve(cluster, preferred: endpoint)
        var reasons: [String] = []
        if let reason = s.record.previewBlocker(cluster) { reasons.append(reason) }
        do { _ = try s.resolve(cluster, preferred: endpoint) } catch { reasons.append(error.localizedDescription) }
        return try MatterJSON.stringify([
            "node_id": id, "cluster_id": cluster, "name": MatterNames.cluster(cluster),
            "matching_endpoints": matches, "selected_endpoint": selected as Any, "blockers": reasons,
            "sent": false, "mcp_access": s.record.effectiveMCPAccess.rawValue,
        ] as [String: Any])
    }
}
