import Foundation

extension MeasurementSpec {
    var isBoolean: Bool { ["on", "state", "bridged_reachable", "occupied"].contains(key) }

    // Avoid noisy counters and network diagnostics. They change even for an idle device.
    static let comparable = all.filter { ![0x33, 0x35, 0x36].contains($0.cluster) }
}

extension Reading: Codable {
    init(from decoder: Decoder) throws {
        let single = try decoder.singleValueContainer()
        if let flag = try? single.decode(Bool.self) { self = .flag(flag) }
        else { self = .number(try single.decode(Double.self)) }
    }

    func encode(to encoder: Encoder) throws {
        var single = encoder.singleValueContainer()
        switch self {
        case .flag(let value): try single.encode(value)
        case .number(let value): try single.encode(value)
        }
    }
}

/// The only HA interchange accepted over MCP. No path, HA node, free-form metadata or fabric list.
struct HAReference: Codable, Sendable {
    struct Endpoint: Codable, Sendable {
        let id: UInt16
        let types: [UInt32]
        let clusters: [UInt32]
        let readings: [String: Reading]

        init(_ ep: EndpointSummary) {
            id = ep.id
            types = ep.types.sorted()
            clusters = ep.clusters.sorted()
            let keys = Set(MeasurementSpec.comparable.map(\.key))
            readings = ep.readings.filter { keys.contains($0.key) }
        }
    }

    static let maxBytes = 262_144
    let source: String
    let vendorID: UInt16
    let productID: UInt16
    let firmware: String?
    let available: Bool?
    let partial: Bool
    let endpoints: [Endpoint]

    static func version(_ value: String?) -> String? {
        guard let value, (1...64).contains(value.utf8.count),
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                  (97...122).contains($0) || " ._-+".utf8.contains($0) }) else { return nil }
        return value
    }

    init(_ snapshot: HomeAssistantSnapshot) throws {
        guard let vendor = snapshot.vendorID, let product = snapshot.productID else {
            throw MatterError.invalidArgument("HA 文件缺少厂商或产品编号，仍可离线查看，无法与本机对比")
        }
        source = "ha_matter_cache_v1"
        vendorID = vendor
        productID = product
        firmware = snapshot.firmware
        available = snapshot.available
        partial = !snapshot.warnings.isEmpty
        endpoints = snapshot.endpoints.map(Endpoint.init)
        try validate()
    }

    private func validate() throws {
        let invalid = MatterError.invalidArgument("HA 对照摘要字段无效，请重新导出")
        let ids = Set(endpoints.map(\.id))
        guard source == "ha_matter_cache_v1", firmware == Self.version(firmware),
              ids.contains(0), !ids.contains(UInt16.max), ids.count == endpoints.count, ids.count <= 1024
        else { throw invalid }
        let specs = Dictionary(uniqueKeysWithValues: MeasurementSpec.comparable.map { ($0.key, $0) })
        for ep in endpoints {
            guard ep.types.count <= 256, ep.clusters.count <= 4096,
                  Set(ep.types).count == ep.types.count, Set(ep.clusters).count == ep.clusters.count,
                  !ep.clusters.contains(UInt32.max), !ep.types.contains(UInt32.max),
                  partial || (!ep.clusters.isEmpty && !ep.types.isEmpty) else { throw invalid }
            for (key, reading) in ep.readings {
                guard let spec = specs[key], ep.clusters.contains(spec.cluster),
                      spec.isBoolean == (reading.flag != nil) else { throw invalid }
                if let number = reading.number {
                    let scaled = number * spec.divisor
                    guard scaled.isFinite, abs(scaled) <= Double(UInt64.max),
                          abs(scaled.rounded() - scaled) < 0.000_001 else { throw invalid }
                    let raw: Any = spec.cluster == 0x91 ? ["0": scaled.rounded()] : scaled.rounded()
                    guard spec.decode(raw) != nil else { throw invalid }
                }
            }
        }
    }

    var text: String {
        get throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(self)
            guard data.count <= Self.maxBytes else {
                throw MatterError.invalidArgument("超出 MCP 摘要大小上限，请在桌面端对比")
            }
            return String(decoding: data, as: UTF8.self)
        }
    }

    static func parse(_ text: String) throws -> Self {
        let invalid = MatterError.invalidArgument("只接受 --ha-reference 生成的精简 JSON，请勿发送原始 HA 文件或路径")
        guard text.utf8.count <= maxBytes else { throw invalid }
        let data = Data(text.utf8)
        // Codable ignores unknown keys. Explicitly reject them, including on endpoints.
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(root.keys).isSubset(of: ["source", "vendorID", "productID", "firmware", "available", "partial", "endpoints"]),
              let endpoints = root["endpoints"] as? [[String: Any]],
              endpoints.allSatisfy({ Set($0.keys) == ["id", "types", "clusters", "readings"] }),
              let ref = try? JSONDecoder().decode(Self.self, from: data) else { throw invalid }
        try ref.validate()
        return ref
    }
}
