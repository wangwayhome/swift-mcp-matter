import Foundation
import Matter

/// A successful command callback and a matching attribute report are distinct facts.
/// Never re-send a command when the response or the read-back is delayed.
struct ControlReadback: Sendable {
    var actual: [String: Reading] = [:]
    var verified = false
    var error: String?

    static func observe(expected: [String: Reading], transition: UInt16 = 0,
                        attempts: Int = 9, interval: Duration = .milliseconds(220),
                        read: () async throws -> [String: Reading]) async -> Self {
        var result = Self()
        do {
            // Wait for ordinary fades. For long transitions return a live sample promptly.
            if transition > 0 {
                try await Task.sleep(for: .milliseconds(min(3000, Int(transition) * 100)))
            }
            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(3)
            for index in 0..<max(1, attempts) {
                if index > 0 {
                    guard clock.now < deadline else { break }
                    try await Task.sleep(for: interval)
                }
                try Task.checkCancellation()
                result.actual = try await read()
                result.verified = !expected.isEmpty && expected.allSatisfy { result.actual[$0.key] == $0.value }
                if result.verified { break }
            }
        } catch {
            result.error = error.localizedDescription
        }
        return result
    }

    func json(id: UInt64, endpoint: UInt16, expected: [String: Reading]) -> [String: Any] {
        var result = actual.mapValues(\.json)
        result["node_id"] = id
        result["endpoint"] = endpoint
        result["acknowledged"] = true
        result["verified"] = verified
        result["requested"] = expected.mapValues(\.json)
        result["readback_error"] = error
        return result
    }
}

extension MatterController {
    func confirmControl(_ id: UInt64, endpoint: UInt16, device: MTRBaseDevice,
                        expected: [String: Reading], transition: UInt16 = 0) async throws -> String {
        let specs = MeasurementSpec.all.filter { expected[$0.key] != nil }
        let paths = specs.map { $0.path(endpoint).request }
        let result = await ControlReadback.observe(expected: expected, transition: transition) {
            let values = try await self.attributes(device, paths, timeout: 6)
            var actual: [String: Reading] = [:]
            for spec in specs { actual[spec.key] = spec.decode(values.data[spec.path(endpoint)]) }
            return actual
        }
        return try MatterJSON.stringify(result.json(id: id, endpoint: endpoint, expected: expected))
    }

    func sendPower(_ value: Bool?, device: MTRBaseDevice, endpoint: UInt16) async throws {
        guard let cluster = MTRBaseClusterOnOff(device: device, endpointID: NSNumber(value: endpoint), queue: queue) else {
            throw MatterError.clusterUnavailable("端点 \(endpoint) 不支持开关")
        }
        switch value {
        case true: try await invoke { cluster.on(completion: $0) }
        case false: try await invoke { cluster.off(completion: $0) }
        case nil: try await invoke { cluster.toggle(completion: $0) }
        }
    }

    func sendLevel(_ level: UInt8, transition: UInt16, device: MTRBaseDevice, endpoint: UInt16) async throws {
        guard let cluster = MTRBaseClusterLevelControl(device: device, endpointID: NSNumber(value: endpoint), queue: queue) else {
            throw MatterError.clusterUnavailable("端点 \(endpoint) 不支持调光")
        }
        let params = MTRLevelControlClusterMoveToLevelParams()
        params.level = NSNumber(value: level)
        params.transitionTime = NSNumber(value: transition)
        params.optionsMask = 0
        params.optionsOverride = 0
        try await invoke { cluster.moveToLevel(with: params, completion: $0) }
    }

    func sendTemperature(_ mireds: UInt16, device: MTRBaseDevice, endpoint: UInt16) async throws {
        guard let cluster = MTRBaseClusterColorControl(device: device, endpointID: NSNumber(value: endpoint), queue: queue) else {
            throw MatterError.clusterUnavailable("端点 \(endpoint) 不支持调色温")
        }
        let params = MTRColorControlClusterMoveToColorTemperatureParams()
        params.colorTemperatureMireds = NSNumber(value: mireds)
        params.transitionTime = 0
        params.optionsMask = 0
        params.optionsOverride = 0
        try await invoke { cluster.moveToColorTemperature(with: params, completion: $0) }
    }
}
