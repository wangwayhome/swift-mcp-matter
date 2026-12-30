import Foundation

/// Portable hardware features, independent of fabric, names, rooms and current attribute values.
struct CapabilityProfile: Codable, Sendable {
    struct Endpoint: Codable, Sendable {
        let id: UInt16
        let types: [UInt32]
    }

    struct Cluster: Codable, Sendable {
        let endpoint: UInt16
        let cluster: UInt32
        let revision: UInt16?
        let featureMap: UInt32?
        let attributes: [UInt32]?
        let commands: [UInt32]?
        var path: String { "\(endpoint)/\(cluster)" }
    }

    let format: Int
    let captured: Date
    let vendorID: UInt16?
    let productID: UInt16?
    let firmware: String?
    let endpoints: [Endpoint]
    let clusters: [Cluster]

    init(snapshot: DeviceSnapshot, capabilities: [Capability]) throws {
        guard snapshot.warnings.isEmpty else {
            throw MatterError.underlying("读取不完整，无法确认拓扑，未保存或比较。请刷新后重试")
        }
        let paths = snapshot.endpoints.flatMap { ep in ep.clusters.map { "\(ep.id)/\($0)" } }
        guard Set(paths) == Set(capabilities.map(\.id)) else {
            throw MatterError.underlying("端点清单与能力读取结果不同。请重新读取，避免误报能力移除")
        }
        format = 1
        captured = snapshot.date
        vendorID = snapshot.vendorID
        productID = snapshot.productID
        firmware = snapshot.firmware
        endpoints = snapshot.endpoints.map { Endpoint(id: $0.id, types: $0.types.sorted()) }.sorted { $0.id < $1.id }
        clusters = capabilities.map {
            Cluster(endpoint: $0.endpoint, cluster: $0.cluster, revision: $0.revision, featureMap: $0.featureMap,
                    attributes: $0.attributes, commands: $0.commands)
        }.sorted { ($0.endpoint, $0.cluster) < ($1.endpoint, $1.cluster) }
        try validate()
    }

    var complete: Bool {
        vendorID != nil && productID != nil &&
        clusters.allSatisfy { $0.attributes != nil && $0.commands != nil && $0.featureMap != nil && $0.revision != nil }
    }
    var attributeCount: Int { clusters.reduce(0) { $0 + ($1.attributes?.count ?? 0) } }
    var commandCount: Int { clusters.reduce(0) { $0 + ($1.commands?.count ?? 0) } }

    func validate() throws {
        let invalid = MatterError.invalidArgument("清单版本不支持、路径重复或字段无效")
        let endpointsSet = Set(endpoints.map(\.id))
        guard format == 1, (1...1024).contains(endpoints.count), endpointsSet.count == endpoints.count,
              endpointsSet.contains(0), !endpointsSet.contains(65535),
              (1...32768).contains(clusters.count), Set(clusters.map(\.path)).count == clusters.count,
              attributeCount + commandCount <= 120_000,
              Set(clusters.map(\.endpoint)) == endpointsSet,
              (firmware?.utf8.count ?? 0) <= 128,
              firmware?.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) != true
        else { throw invalid }
        for ep in endpoints {
            guard (1...256).contains(ep.types.count), !ep.types.contains(UInt32.max),
                  Set(ep.types).count == ep.types.count else { throw invalid }
        }
        for cluster in clusters {
            guard cluster.cluster != UInt32.max else { throw invalid }
            for list in [cluster.attributes, cluster.commands].compactMap({ $0 }) {
                guard list.count <= 65536, !list.contains(UInt32.max), list.count == Set(list).count else { throw invalid }
            }
        }
    }

    static func load(_ url: URL) throws -> Self {
        let profile = try PrivateLabFiles.read(Self.self, at: url, limit: 8 * 1024 * 1024)
        try profile.validate()
        return profile
    }

    var text: String {
        get throws {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return String(decoding: try encoder.encode(self), as: UTF8.self)
        }
    }
}

struct ProfileBaseline: Identifiable, Codable, Sendable {
    let id: UUID
    let profile: CapabilityProfile
    var summary: [String: Any] {
        ["baseline_id": id.uuidString, "captured": profile.captured, "firmware": profile.firmware as Any,
         "endpoints": profile.endpoints.count, "clusters": profile.clusters.count, "attributes": profile.attributeCount,
         "accepted_commands": profile.commandCount]
    }
}

struct BaselineLibrary: Sendable {
    static let capacity = 6
    private var entries = [String: [ProfileBaseline]]()
    private var files: PrivateLabFiles?
    private(set) var revision: UInt64 = 0
    private(set) var warning: String?

    mutating func open(_ storage: PrivateLabFiles) {
        guard revision == 0 else { return }
        revision = 1
        do {
            let saved = try storage.load([String: [ProfileBaseline]].self, from: .baselines) ?? [:]
            for (key, list) in saved {
                guard let node = UInt64(key), node > 0, String(node) == key, list.count <= Self.capacity,
                      Set(list.map(\.id)).count == list.count else { throw MatterError.storage("基线索引无效") }
                for record in list {
                    try record.profile.validate()
                    guard record.profile.complete else { throw MatterError.storage("基线数据不完整") }
                }
            }
            entries = saved
            files = storage
        } catch {
            warning = "本机基线文件不可用。已停止写入以保留原始记录。"
        }
    }

    func list(_ node: UInt64) -> [ProfileBaseline] { entries[String(node)] ?? [] }

    mutating func add(_ profile: CapabilityProfile, node: UInt64) throws -> ProfileBaseline {
        try profile.validate()
        guard profile.complete else { throw MatterError.underlying("型号或集群信息不全，未保存基线") }
        var list = list(node)
        guard list.count < Self.capacity else {
            throw MatterError.underlying("每台设备最多保存 \(Self.capacity) 份基线，请在桌面端导出并移除不再需要的基线。")
        }
        let record = ProfileBaseline(id: UUID(), profile: profile)
        list.insert(record, at: 0)
        try replace(node: node, list: list)
        return record
    }

    mutating func remove(_ id: UUID?, node: UInt64) throws {
        var list = list(node)
        if list.isEmpty { return }
        list.removeAll { id == nil || id == $0.id }
        try replace(node: node, list: list)
    }

    private mutating func replace(node: UInt64, list: [ProfileBaseline]) throws {
        guard node != 0, let files else { throw MatterError.storage(warning ?? "未打开基线目录") }
        var changed = entries
        changed[String(node)] = list.isEmpty ? nil : list
        try files.save(changed, to: .baselines)
        entries = changed
        revision &+= 1
    }
}

extension MatterController {
    func captureProfile(_ node: UInt64) async throws -> CapabilityProfile {
        let before = try await snapshot(node)
        let caps = try await capabilities(node)
        let after = try await snapshot(node)
        guard before.vendorID == after.vendorID, before.productID == after.productID,
              before.firmware == after.firmware, before.sameTopology(as: after),
              before.warnings.isEmpty else {
            throw MatterError.underlying("读取期间设备版本、端点发生变化或信息不全，请稍后重试")
        }
        return try CapabilityProfile(snapshot: after, capabilities: caps)
    }

    func addBaseline(_ node: UInt64) async throws -> ProfileBaseline {
        let current = try await captureProfile(node)
        try Task.checkCancellation()
        guard !closing, try records().contains(where: { $0.id == node }) else { throw MatterError.deviceNotFound(node) }
        return try baselines.add(current, node: node)
    }

    func removeBaseline(_ id: UUID, node: UInt64) throws {
        try baselines.remove(id, node: node)
    }

    func baselineList(_ node: UInt64) throws -> [ProfileBaseline] {
        guard try records().contains(where: { $0.id == node }) else { throw MatterError.deviceNotFound(node) }
        if let warning = baselines.warning { throw MatterError.storage(warning) }
        return baselines.list(node)
    }

    func baselineUpdates(after revision: UInt64) -> BaselineLibrary? {
        baselines.revision == revision ? nil : baselines
    }
}
