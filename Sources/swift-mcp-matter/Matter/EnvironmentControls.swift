import Foundation
import Matter

enum CoverAction: Equatable {
    case open, close, stop, position(UInt16)

    init(action: String, openPercent: Int?) throws {
        switch (action, openPercent) {
        case ("open", nil): self = .open
        case ("close", nil): self = .close
        case ("stop", nil): self = .stop
        case ("position", let percent?) where (0...100).contains(percent):
            // Matter lift is percent closed in hundredths of a percent.
            self = .position(UInt16((100 - percent) * 100))
        default: throw MatterError.invalidArgument("仅 position 需要提供 open_percent (0–100)")
        }
    }
}

struct ClimateSetpoint {
    let attribute: UInt32
    let hundredths: Int
    let heating: Bool

    init(kind: String, celsius: Double) throws {
        guard ["heating", "cooling"].contains(kind), celsius.isFinite, (-273.15...327.67).contains(celsius),
              abs((celsius * 100).rounded() - celsius * 100) < 0.00001 else {
            throw MatterError.invalidArgument("指定 heating 或 cooling，以及最多两位小数的摄氏温度")
        }
        heating = kind == "heating"
        attribute = heating ? 0x12 : 0x11
        hundredths = Int((celsius * 100).rounded())
    }

    var attributes: [UInt32] {
        [0xfffc, attribute, heating ? 0x15 : 0x17, heating ? 0x16 : 0x18,
         heating ? 3 : 5, heating ? 4 : 6, 0x19, heating ? 0x11 : 0x12]
    }

    func validate(_ values: [UInt32: Int]) throws {
        guard let feature = values[0xfffc], feature & (heating ? 1 : 2) != 0, values[attribute] != nil,
              let minimum = values[heating ? 0x15 : 0x17] ?? values[heating ? 3 : 5],
              let maximum = values[heating ? 0x16 : 0x18] ?? values[heating ? 4 : 6],
              minimum <= hundredths, hundredths <= maximum else {
            throw MatterError.invalidArgument("温控器不支持此设定或不在设备允许的温度范围")
        }
        if feature & 0x20 != 0 {
            guard let deadBand = values[0x19], (0...25).contains(deadBand),
                  let other = values[heating ? 0x11 : 0x12],
                  (heating ? other - hundredths : hundredths - other) >= deadBand * 10 else {
                throw MatterError.invalidArgument("无法满足设备要求的制冷与制热最小温差")
            }
        }
    }
}

extension MatterController {
    func setCover(nodeID: UInt64, endpoint: UInt16?, action: String, openPercent: Int?) async throws -> String {
        let target = try CoverAction(action: action, openPercent: openPercent)
        try beginWrite(nodeID, .cover)
        defer { writes.remove(nodeID) }
        let ep = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: 0x102)
        let device = try baseDevice(nodeID: nodeID)
        guard let cluster = MTRBaseClusterWindowCovering(device: device, endpointID: NSNumber(value: ep), queue: queue) else {
            throw MatterError.clusterUnavailable("此端点不支持窗帘")
        }
        switch target {
        case .open: try await invoke { cluster.upOrOpen(completion: $0) }
        case .close: try await invoke { cluster.downOrClose(completion: $0) }
        case .stop: try await invoke { cluster.stopMotion(completion: $0) }
        case .position(let closed):
            let params = MTRWindowCoveringClusterGoToLiftPercentageParams()
            params.liftPercent100thsValue = NSNumber(value: closed)
            try await invoke { cluster.goToLiftPercentage(with: params, completion: $0) }
        }
        var info: [String: Any] = ["node_id": nodeID, "endpoint": ep, "acknowledged": true, "action": action]
        // Motion may still be in progress. A successful command is not proof of arrival.
        if let values = try? await attributes(device, [AttributeKey(ep, 0x102, 14).request]),
           let current = values[ep, 0x102, 14] as? NSNumber, current.uint32Value <= 10000 {
            info["current_open_percent"] = 100 - current.doubleValue / 100
            switch target {
            case .open: info["reached"] = current.intValue == 0
            case .close: info["reached"] = current.intValue == 10_000
            case .position(let goal): info["reached"] = current.intValue == Int(goal)
            case .stop: break
            }
        }
        return try MatterJSON.stringify(info)
    }

    func setThermostat(nodeID: UInt64, endpoint: UInt16?, kind: String, celsius: Double) async throws -> String {
        let setting = try ClimateSetpoint(kind: kind, celsius: celsius)
        try beginWrite(nodeID, .thermostat)
        defer { writes.remove(nodeID) }
        let ep = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: 0x201)
        let device = try baseDevice(nodeID: nodeID)
        let values = try await attributes(device, setting.attributes.map { AttributeKey(ep, 0x201, $0).request })
        var settings: [UInt32: Int] = [:]
        for id in setting.attributes { settings[id] = (values[ep, 0x201, id] as? NSNumber)?.intValue }
        try setting.validate(settings)
        return try await writeSetting(nodeID, .init(ep, 0x201, setting.attribute), setting.hundredths, signed: true)
    }

    func setFan(nodeID: UInt64, endpoint: UInt16?, percent: Int) async throws -> String {
        guard (0...100).contains(percent) else { throw MatterError.invalidArgument("风速百分比必须为 0–100") }
        try beginWrite(nodeID, .fan)
        defer { writes.remove(nodeID) }
        let ep = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: 0x202)
        return try await writeSetting(nodeID, .init(ep, 0x202, 2), percent, signed: false)
    }

    private func writeSetting(_ id: UInt64, _ key: AttributeKey, _ value: Int, signed: Bool) async throws -> String {
        try authorizeWrite(id)
        let device = try baseDevice(nodeID: id)
        let pending = PendingResult<Void>()
        let encoded: [String: Any] = [MTRTypeKey: signed ? MTRSignedIntegerValueType : MTRUnsignedIntegerValueType,
                                      MTRValueKey: NSNumber(value: value)]
        try Task.checkCancellation()
        device.writeAttribute(withEndpointID: NSNumber(value: key.endpoint), clusterID: NSNumber(value: key.cluster),
                              attributeID: NSNumber(value: key.attribute), value: encoded, timedWriteTimeout: nil, queue: queue) { _, error in
            if let error { pending.finish(.failure(error)) }
            else { pending.finish(.success(())) }
        }
        try await pending.wait(seconds: 18, operation: "等待属性写入回执")
        guard let spec = MeasurementSpec.find(key), let requested = spec.decode(value) else {
            throw MatterError.underlying("属性缺少已知的读数单位")
        }
        let check = await ControlReadback.observe(expected: [spec.key: requested]) {
            let values = try await self.attributes(device, [key.request], timeout: 6)
            guard let current = spec.decode(values.data[key]) else { return [:] }
            return [spec.key: current]
        }
        return try MatterJSON.stringify([
            "node_id": id, "endpoint": key.endpoint, "key": spec.key, "acknowledged": true,
            "requested": requested.json, "actual": check.actual[spec.key]?.json as Any,
            "verified": check.verified, "readback_error": check.error as Any,
        ] as [String: Any])
    }
}
