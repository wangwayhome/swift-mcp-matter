import Foundation
import Matter

struct AttributeKey: Hashable, Sendable {
    let endpoint: UInt16
    let cluster: UInt32
    let attribute: UInt32

    init(_ endpoint: UInt16, _ cluster: UInt32, _ attribute: UInt32) {
        self.endpoint = endpoint
        self.cluster = cluster
        self.attribute = attribute
    }

    init(_ path: MTRAttributePath) {
        self.init(path.endpoint.uint16Value, path.cluster.uint32Value, path.attribute.uint32Value)
    }

    var request: MTRAttributeRequestPath {
        MTRAttributeRequestPath(endpointID: NSNumber(value: endpoint), clusterID: NSNumber(value: cluster),
                                attributeID: NSNumber(value: attribute))
    }
}

struct AttributeValues {
    var data: [AttributeKey: Any] = [:]
    var failures: [AttributeKey: String] = [:]

    init(_ reports: [[String: Any]] = []) {
        for report in reports {
            guard let path = report[MTRAttributePathKey] as? MTRAttributePath else { continue }
            let key = AttributeKey(path)
            if let error = report[MTRErrorKey] as? NSError {
                failures[key] = error.localizedDescription
            } else if let value = report[MTRDataKey] as? [String: Any] {
                data[key] = MatterJSON.decodeAttributeValue(value)
            }
        }
    }

    subscript(_ endpoint: UInt16, _ cluster: UInt32, _ attribute: UInt32) -> Any? {
        data[AttributeKey(endpoint, cluster, attribute)]
    }

    mutating func merge(_ other: AttributeValues) {
        data.merge(other.data, uniquingKeysWith: { _, new in new })
        failures.merge(other.failures, uniquingKeysWith: { _, new in new })
    }
}

enum MatterNames {
    static func device(_ id: UInt32) -> String {
        MTRDeviceType(forID: NSNumber(value: id))?.name ?? String(format: "Device 0x%04X", id)
    }

    static func cluster(_ id: UInt32) -> String {
        if let type = MTRClusterIDType(rawValue: id), let name = MTRClusterNameForID(type), !name.hasPrefix("<") { return name }
        return String(format: "Cluster 0x%04X", id)
    }

    static func field(_ id: UInt32, in cluster: UInt32, command: Bool = false) -> String {
        guard let type = MTRClusterIDType(rawValue: cluster) else { return String(format: "0x%04X", id) }
        let name: String?
        if command {
            name = MTRCommandIDType(rawValue: id).flatMap { MTRRequestCommandNameForID(type, $0) }
        } else {
            name = MTRAttributeIDType(rawValue: id).flatMap { MTRAttributeNameForID(type, $0) }
        }
        if let name, !name.hasPrefix("<") { return name }
        return String(format: "0x%04X", id)
    }
}

extension MatterController {
    /// Keep requests bounded to the minimum number of paths supported by a Matter server.
    func attributes(_ device: MTRBaseDevice, _ paths: [MTRAttributeRequestPath],
                    timeout: Double = 12) async throws -> AttributeValues {
        var result = AttributeValues()
        for index in stride(from: 0, to: paths.count, by: 9) {
            try Task.checkCancellation()
            let batch = Array(paths[index..<min(index + 9, paths.count)])
            let pending = PendingResult<AttributeValues>()
            let params = MTRReadParams()
            params.shouldFilterByFabric = true
            device.readAttributePaths(batch, eventPaths: nil, params: params, queue: queue) { values, error in
                if let error { pending.finish(.failure(error)) }
                else { pending.finish(.success(AttributeValues(values ?? []))) }
            }
            result.merge(try await pending.wait(seconds: timeout, operation: "读取 Matter 属性"))
        }
        return result
    }
}
