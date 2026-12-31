import SwiftUI

struct EndpointControls: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let id: UInt64
    let ep: EndpointSummary
    @ViewState private var confirmPower = false

    private var controller: MatterController { model.controller }
    private var on: Bool? { ep.readings["on"]?.flag }

    private func setPower(_ value: Bool) {
        model.control(id) {
            try await controller.setOnOff(nodeID: id, endpoint: ep.id, action: value ? "on" : "off")
        }
    }

    var body: some View {
        if let on {
            Button(on ? ui.turnOff : ui.turnOn, systemImage: "power") {
                if ep.isLight { setPower(!on) } else { confirmPower = true }
            }
            .confirmationDialog(ui.confirmPower(turnOn: !on, endpoint: ep.id), isPresented: $confirmPower, titleVisibility: .visible) {
                Button(on ? ui.turnOff : ui.turnOn) { setPower(!on) }
            } message: { Text(ui.loadWarning) }
        }
        if ep.isLight {
            lighting.disabled(on == false).help(on == false ? ui.lightOffHelp : ui.lightApplyHelp)
        }
        if ep.clusters.contains(0x102) {
            HStack {
                ForEach(["open", "stop", "close"], id: \.self) { action in
                    Button(["open": ui.openCover, "stop": ui.stop, "close": ui.closeCover][action] ?? action) {
                        model.control(id) {
                            try await controller.setCover(nodeID: id, endpoint: ep.id, action: action, openPercent: nil)
                        }
                    }
                }
            }
            if let closed = ep.readings["lift_closed_percent"]?.number {
                ValueAdjustment(title: ui.openPercent, unit: "%", value: 100 - closed, bounds: 0...100) { value in
                    model.control(id) {
                        try await controller.setCover(nodeID: id, endpoint: ep.id, action: "position", openPercent: Int(value))
                    }
                }
            }
        }
        if let speed = ep.readings["fan_setting_percent"]?.number {
            ValueAdjustment(title: ui.fanSpeed, unit: "%", value: speed, bounds: 0...100) { value in
                model.control(id) { try await controller.setFan(nodeID: id, endpoint: ep.id, percent: Int(value)) }
            }
        }
        ForEach(["heating", "cooling"], id: \.self) { kind in
            if let setpoint = ep.readings[kind + "_c"]?.number {
                ValueAdjustment(title: kind == "heating" ? ui.heating : ui.cooling, unit: "°C", value: setpoint,
                                bounds: min(5, setpoint)...max(35, setpoint), step: 0.5) { value in
                    model.control(id) {
                        try await controller.setThermostat(nodeID: id, endpoint: ep.id, kind: kind, celsius: value)
                    }
                }
            }
        }
    }

    @ViewBuilder private var lighting: some View {
        let fields = ep.readings
        let low = max(1, fields["min_level"]?.number ?? 1)
        let high = min(254, fields["max_level"]?.number ?? 254)
        if let level = fields["level"]?.number, low < high {
            ValueAdjustment(title: ui.brightness, unit: "", value: level, bounds: low...high) { value in
                model.control(id) {
                    try await controller.setLevel(nodeID: id, endpoint: ep.id, level: UInt8(value), transitionTime: 2)
                }
            }
        }
        if let temperature = fields["color_temperature_mireds"]?.number,
           let minimum = fields["min_mireds"]?.number, let maximum = fields["max_mireds"]?.number,
           minimum >= 1, maximum < 65535, minimum < maximum {
            ValueAdjustment(title: ui.colorTemperature, unit: " mired", value: temperature, bounds: minimum...maximum) { value in
                model.control(id) {
                    try await controller.setColor(nodeID: id, endpoint: ep.id, hue: nil, saturation: nil,
                                                  colorTemperatureMireds: UInt16(value))
                }
            }
        }
    }
}

private struct ValueAdjustment: View {
    @Environment(\.deskLanguage) private var ui
    let title: String
    let unit: String
    let value: Double
    let bounds: ClosedRange<Double>
    var step: Double = 1
    let apply: (Double) -> Void
    @ViewState private var draft: Double?

    var body: some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 122, alignment: .leading)
            Slider(value: .init(get: { draft ?? min(bounds.upperBound, max(bounds.lowerBound, value)) },
                                set: { draft = min(bounds.upperBound, max(bounds.lowerBound, ($0 / step).rounded() * step)) }), in: bounds) { Text(title) }.labelsHidden()
            Text((draft ?? value).formatted(.number.locale(ui.locale).precision(.fractionLength(0...2))) + unit)
                .monospacedDigit().frame(minWidth: 79, alignment: .trailing)
            Button(ui.apply) {
                if let draft { apply(draft) }
                draft = nil
            }.disabled(draft == nil || draft == value).accessibilityLabel(ui.applyValue(title))
        }
    }
}
