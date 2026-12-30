import Foundation
import Matter

extension MatterController {
    func lightTest(_ id: UInt64, endpoint: UInt16) async throws -> VerificationReport {
        try beginWrite(id, .lightTest)
        defer { writes.remove(id) }
        let device = try await snapshot(id)
        guard let ep = device.endpoints.first(where: { $0.id == endpoint }) else {
            throw MatterError.invalidArgument("指定的灯具端点不存在")
        }
        let plan = try LightPlan(ep)
        let io = LightDriver(
            read: { try await self.lightState(id, plan: plan) },
            send: { try await self.sendLightAction($0, id: id, endpoint: endpoint) })
        let report = try await LightVerification(driver: io, plan: plan).run(name: device.name, id: id)
        history.add(report)
        return report
    }

    private func lightState(_ id: UInt64, plan: LightPlan) async throws -> LightState {
        let ep = plan.endpoint
        let remote = try baseDevice(nodeID: id)
        var paths = [AttributeKey(ep, 6, 0)]
        if plan.original.level != nil { paths.append(.init(ep, 8, 0)) }
        if plan.original.mireds != nil { paths.append(.init(ep, 0x300, 7)) }
        let response = try await attributes(remote, paths.map(\.request))
        guard let on = response[ep, 6, 0] as? NSNumber else { throw MatterError.underlying("未收到开关回读") }
        return LightState(on: on.boolValue, level: (response[ep, 8, 0] as? NSNumber)?.intValue,
                          mireds: (response[ep, 0x300, 7] as? NSNumber)?.intValue)
    }

    private func sendLightAction(_ action: LightAction, id: UInt64, endpoint: UInt16) async throws {
        try authorizeWrite(id)
        let device = try baseDevice(nodeID: id)
        switch action {
        case .power(let on):
            try await sendPower(on, device: device, endpoint: endpoint)
            // OnOff may report immediately while the actual brightness is still fading.
            try await Task.sleep(for: .milliseconds(1800))
        case .level(let level):
            try await sendLevel(UInt8(level), transition: 0, device: device, endpoint: endpoint)
        case .temperature(let mireds):
            try await sendTemperature(UInt16(mireds), device: device, endpoint: endpoint)
        }
    }
}
