import Foundation
import Matter

struct EndpointSummary: Identifiable, Sendable {
    let id: UInt16
    let types: [UInt32]
    let clusters: [UInt32]
    var readings: [String: Reading] = [:]

    var specs: [MeasurementSpec] { MeasurementSpec.all.filter { clusters.contains($0.cluster) } }
    var isLight: Bool { types.contains { [0x0100, 0x0101, 0x010c, 0x010d].contains($0) } }
    var isContact: Bool { types.contains(0x0015) }

    var json: [String: Any] {
        var result = readings.mapValues(\.json)
        result["endpoint"] = id
        result["device_types"] = types
        result["device_type_names"] = types.map(MatterNames.device)
        result["clusters"] = clusters
        result["cluster_names"] = clusters.map(MatterNames.cluster)
        if let mireds = readings["color_temperature_mireds"]?.number, mireds > 0 {
            result["color_temperature_kelvin"] = Int((1_000_000 / mireds).rounded())
        }
        return result
    }

    mutating func apply(_ values: AttributeValues) {
        for spec in specs {
            readings[spec.key] = spec.decode(values.data[spec.path(id)])
        }
    }
}

struct DeviceSnapshot: Identifiable, Sendable {
    let record: DeviceRecord
    let vendor: String?
    let product: String?
    let nodeLabel: String?
    let firmware: String?
    let hardware: String?
    let localFabricLabel: String?
    let vendorID: UInt16?
    let productID: UInt16?
    var endpoints: [EndpointSummary]
    var warnings: [String]
    let date: Date
    let latencyMS: Int
    var readingsRequestedAt: Date? = nil
    var id: UInt64 { record.nodeID }
    var name: String { [record.name, nodeLabel, product].compactMap { $0 }.first { !$0.isEmpty } ?? "设备 #\(id)" }

    var json: [String: Any] {
        [
            "node_id": id, "name": name, "vendor_name": vendor as Any, "product_name": product as Any,
            "node_label": nodeLabel as Any, "firmware": firmware as Any, "hardware": hardware as Any,
            "vendor_id": vendorID as Any, "product_id": productID as Any, "room": record.room as Any,
            "reachable": true, "attestation": record.attestation ?? "unknown", "read_only": record.readOnly ?? false,
            "mcp_access": record.effectiveMCPAccess.rawValue,
            "local_fabric_label": localFabricLabel as Any, "read_ms": latencyMS, "read_at": date, "warnings": warnings, "endpoints": endpoints.map(\.json),
        ]
    }

    func resolve(_ cluster: UInt32, preferred: UInt16?) throws -> UInt16 {
        let matches = endpoints.filter { $0.clusters.contains(cluster) }.map(\.id)
        if preferred == nil && !warnings.isEmpty {
            throw MatterError.clusterUnavailable("端点信息不完整，无法安全自动选择。请刷新后重试或明确指定端点")
        }
        return try EndpointSelection.resolve(matches: matches, preferred: preferred, clusterID: cluster)
    }
}

extension AttributeValues {
    // Fabrics is always read with fabric filtering. Don't guess if the reply
    // contains more than our own record. No certificate, key or ID is exported.
    var localFabricLabel: String? {
        guard let fabrics = self[0, 0x3e, 1] as? [[String: Any]], fabrics.count == 1,
              let label = fabrics.first?["5"] as? String, !label.isEmpty else { return nil }
        return label
    }

    func topology() throws -> ([EndpointSummary], [String]) {
        let descriptor: UInt32 = 0x1d
        guard let servers = self[0, descriptor, 1] as? [NSNumber], !servers.isEmpty else {
            throw MatterError.underlying("未读到根端点的服务列表，无法确认设备可达")
        }
        var warnings = [String]()
        let advertised = self[0, descriptor, 3] as? [NSNumber]
        if advertised == nil { warnings.append("未完整读取根端点的 PartsList") }
        var ids = Set((advertised ?? []).map(\.uint16Value) + [0])
        for key in data.keys where key.cluster == descriptor && key.attribute == 1 { ids.insert(key.endpoint) }
        let endpoints = ids.sorted().map { id -> EndpointSummary in
            let clusters = (self[id, descriptor, 1] as? [NSNumber])?.map(\.uint32Value) ?? []
            let types = (self[id, descriptor, 0] as? [Any] ?? []).compactMap { item -> UInt32? in
                ((item as? [String: Any])?["0"] as? NSNumber ?? item as? NSNumber)?.uint32Value
            }
            if clusters.isEmpty || types.isEmpty { warnings.append("端点 \(id) 的描述信息不完整") }
            return EndpointSummary(id: id, types: types, clusters: clusters)
        }
        return (endpoints, warnings)
    }
}

extension MatterController {
    func snapshot(_ id: UInt64) async throws -> DeviceSnapshot {
        let start = DispatchTime.now().uptimeNanoseconds
        let device = try baseDevice(nodeID: id)
        // Pair wildcard Descriptor paths with BasicInformation fields, without requesting serial numbers or credentials.
        let desc = [0, 1, 3].map { MTRAttributeRequestPath(endpointID: nil, clusterID: 0x1d, attributeID: NSNumber(value: $0)) }
        let basic = [1, 2, 3, 4, 5, 10].map { AttributeKey(0, 0x28, $0).request }
        let values = try await attributes(device, desc + basic)
        var (endpoints, warnings) = try values.topology()
        var readings = AttributeValues()
        let paths = endpoints.flatMap { ep in ep.specs.map { $0.path(ep.id).request } }
        let requestDate = Date()
        do {
            readings = try await attributes(device, [AttributeKey(0, 0x28, 8).request, AttributeKey(0, 0x3e, 1).request] + paths)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            warnings.append("读取状态不完整，\(error.localizedDescription)")
        }
        for index in endpoints.indices { endpoints[index].apply(readings) }
        guard let record = try records().first(where: { $0.nodeID == id }) else { throw MatterError.deviceNotFound(id) }
        return DeviceSnapshot(
            record: record, vendor: values[0, 0x28, 1] as? String, product: values[0, 0x28, 3] as? String,
            nodeLabel: values[0, 0x28, 5] as? String, firmware: values[0, 0x28, 10] as? String,
            hardware: readings[0, 0x28, 8] as? String, localFabricLabel: readings.localFabricLabel,
            vendorID: (values[0, 0x28, 2] as? NSNumber)?.uint16Value,
            productID: (values[0, 0x28, 4] as? NSNumber)?.uint16Value, endpoints: endpoints, warnings: warnings,
            date: Date(), latencyMS: Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000),
            readingsRequestedAt: requestDate)
    }

    func inspectDeviceObject(nodeID: UInt64) async throws -> [String: Any] {
        let device = try await snapshot(nodeID)
        return device.json
    }

    func resolveEndpoint(nodeID: UInt64, preferred: UInt16?, clusterID: UInt32) async throws -> UInt16 {
        try authorizeWrite(nodeID)
        let device = try await snapshot(nodeID)
        let id = try device.resolve(clusterID, preferred: preferred)
        try authorizeWrite(nodeID)
        return id
    }
}
