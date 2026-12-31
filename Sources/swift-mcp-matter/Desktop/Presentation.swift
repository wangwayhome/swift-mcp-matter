import SwiftUI

extension DeviceSnapshot {
    var mainEndpoint: EndpointSummary? { endpoints.first { $0.id != 0 } }
    var statusEndpoints: [EndpointSummary] { endpoints.filter { $0.id != 0 } }
    var symbol: String {
        if statusEndpoints.contains(where: \.isLight) { return "lightbulb.fill" }
        if statusEndpoints.contains(where: { $0.clusters.contains(0x402) }) { return "thermometer.medium" }
        if let e = mainEndpoint {
            if e.types.contains(14) { return "network" }
            if e.types.contains(266) { return "powerplug.fill" }
            if e.clusters.contains(0x102) { return "blinds.vertical.closed" }
            if e.clusters.contains(0x202) { return "fan.fill" }
            if e.clusters.contains(0x201) { return "thermometer.low" }
            if e.isContact { return "door.left.hand.closed" }
            if e.clusters.contains(6) { return "switch.2" }
        }
        return "sensor.fill"
    }

    var tint: Color {
        switch symbol {
        case "lightbulb.fill": return .orange
        case "network": return .indigo
        case "thermometer.medium": return .teal
        case "powerplug.fill": return .blue
        default: return .purple
        }
    }

    func networkName(in ui: DeskLanguage) -> String {
        guard let root = endpoints.first(where: { $0.id == 0 }) else { return "Matter" }
        if root.readings["thread_channel"] != nil { return "Thread" }
        if root.readings["wifi_rssi_dbm"] != nil || root.readings["wifi_channel"] != nil { return "Wi-Fi" }
        if root.clusters.contains(0x35) && !root.clusters.contains(0x36) { return "Thread" }
        if root.clusters.contains(0x36) && !root.clusters.contains(0x35) { return "Wi-Fi" }
        if root.clusters.contains(0x37) { return ui.ethernet }
        return "Matter"
    }

    func summary(in ui: DeskLanguage) -> String {
        if let e = mainEndpoint, e.isLight, let on = e.readings["on"]?.flag {
            var parts = [ui.powerState(on)]
            if let level = e.readings["level"]?.number { parts.append("\(Int((level / 2.54).rounded()))%") }
            if let temp = e.readings["color_temperature_mireds"]?.number { parts.append("\(Int((1_000_000 / temp).rounded())) K") }
            return parts.joined(separator: "  ·  ")
        }
        let states = statusEndpoints.compactMap { $0.readings["on"]?.flag }
        if states.count > 1 {
            return statusEndpoints.compactMap { ep in ep.readings["on"]?.flag.map { ui.channelState(ep.id, ui.powerState($0)) } }.joined(separator: "  ·  ")
        }
        if let on = states.first { return on ? ui.on : ui.off }
        let metrics = statusEndpoints.flatMap { e in
            e.specs.compactMap { s -> String? in
                guard let reading = e.readings[s.key] else { return nil }
                return ui.readingValue(reading, spec: s)
            }
        }
        if !metrics.isEmpty { return metrics.prefix(2).joined(separator: "  ·  ") }
        if mainEndpoint?.types.contains(14) == true { return ui.bridge }
        return product ?? ui.connected
    }

    var full: Bool {
        guard let root = endpoints.first(where: { $0.id == 0 }),
              let used = root.readings["commissioned_fabrics"]?.number,
              let total = root.readings["supported_fabrics"]?.number else { return false }
        return total > 0 && used >= total
    }

    var fabricUse: String? {
        guard let root = endpoints.first(where: { $0.id == 0 }),
              let used = root.readings["commissioned_fabrics"]?.text,
              let total = root.readings["supported_fabrics"]?.text else { return nil }
        return "\(used) / \(total)"
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.08), lineWidth: 1) }
    }
}

struct StatusDot: View {
    @Environment(\.deskLanguage) private var ui
    let online: Bool
    var body: some View {
        Circle().fill(online ? Color.green : Color.secondary).frame(width: 8, height: 8)
            .accessibilityLabel(online ? ui.online : ui.unconfirmed)
    }
}
