import Foundation

/// A deliberately separate model. An imported HA node number can never select a local device.
struct HomeAssistantSnapshot: Identifiable, Sendable {
    let id = UUID()
    let available: Bool?
    let endpoints: [EndpointSummary]
    let warnings: [String]

    static let note = "这是 HA 导出时的缓存。配对前请在 HA「管理结构」中核对实时名额。"
    static let maxBytes = 16 * 1024 * 1024

    static func load(_ file: URL) throws -> Self {
        let resource = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard resource.isRegularFile == true, let bytes = resource.fileSize, bytes <= maxBytes else {
            throw MatterError.invalidArgument("请选择不超过 16 MB 的 HA 设备诊断 JSON 文件")
        }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        return try Self(data: handle.read(upToCount: maxBytes + 1) ?? Data())
    }

    init(data: Data) throws {
        guard data.count <= Self.maxBytes,
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = body["data"] as? [String: Any],
              let node = payload["node"] as? [String: Any],
              let attributes = node["attributes"] as? [String: Any] else {
            throw MatterError.invalidArgument("未找到 HA Matter 设备的诊断属性。请从单个设备页下载诊断信息。")
        }
        // Keep only numeric descriptors and normalized readings. Do not retain the file,
        // names, fabric data, serial numbers, addresses, network credentials or logs.
        var values = AttributeValues()
        for (path, value) in attributes {
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 3, let ep = UInt16(parts[0]), ep != UInt16.max,
                  let cluster = UInt32(parts[1]), let attr = UInt32(parts[2]) else { continue }
            let key = AttributeKey(ep, cluster, attr)
            if cluster == 0x1d && [0, 1, 3].contains(attr) {
                guard let list = value as? [Any], list.count <= 4096 else {
                    throw MatterError.invalidArgument("设备描述列表无效")
                }
                let numbers = try list.map { item -> NSNumber in
                    let number = attr == 0 ? (item as? [String: Any])?["0"] ?? item : item
                    guard let n = number as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                          UInt32(exactly: n) != nil, attr != 3 || n.uint64Value < 65535 else {
                        throw MatterError.invalidArgument("设备描述编号超出范围")
                    }
                    return n
                }
                values.data[key] = numbers
            } else if MeasurementSpec.find(key) != nil {
                values.data[key] = value
            }
        }
        let (layout, warnings) = try values.topology()
        guard layout.count <= 1024 else { throw MatterError.invalidArgument("诊断文件包含过多端点") }
        self.endpoints = layout.map { ep in
            var result = ep
            result.apply(values)
            return result
        }
        self.warnings = warnings
        if let status = node["available"] as? NSNumber, CFGetTypeID(status) == CFBooleanGetTypeID() {
            available = status.boolValue
        } else { available = nil }
    }

    var json: [String: Any] {
        ["source": "home_assistant_diagnostics", "live": false, "available_at_export": available as Any,
         "endpoints": endpoints.map(\.json), "warnings": warnings, "note": Self.note]
    }
}
