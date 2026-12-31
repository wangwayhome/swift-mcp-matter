import SwiftUI
import Charts

struct ActivityPanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let id: UInt64
    @ViewState private var includeInitial = false
    @ViewState private var busy = false

    private var events: [WatchEvent] { model.events[id]?.events ?? [] }
    private var changes: [WatchEvent] { events.filter { includeInitial || $0.kind != "initial" } }

    var body: some View {
        Panel {
            HStack {
                Label(model.live(id) ? ui.subscribed : ui.paused, systemImage: "waveform.path.ecg")
                    .font(.headline)
                Spacer()
                Toggle(ui.showInitial, isOn: $includeInitial)
                Button(ui.replay) { model.freeze(id) }.disabled(!model.live(id))
                Button(model.live(id) ? ui.stopWatch : ui.startWatch) {
                    busy = true
                    Task { await model.toggleWatch(id); busy = false }
                }.disabled(busy)
            }
            Text(ui.recentActivityHelp(EventBuffer.capacity))
                .font(.callout).foregroundStyle(.secondary)
            if let device = model.devices[id] {
                ForEach(device.statusEndpoints) { ep in
                    ForEach(ep.specs.filter { ["temperature_c", "humidity_percent", "power_w", "level"].contains($0.key) }, id: \.key) { spec in
                        let history = events.filter { $0.path == spec.path(ep.id) && $0.value?.number != nil }
                        if history.count >= 2 {
                            Trend(history: history, title: ui.endpointTitle(ep.id, ui.measurementLabel(spec)), unit: ui.unit(spec))
                        }
                    }
                }
            }
        }
        Panel {
            HStack {
                Text(ui.recentActivity).font(.headline)
                Spacer()
                Text(ui.entries(changes.count)).foregroundStyle(.secondary)
            }
            if changes.isEmpty {
                Text(model.live(id) ? ui.waitingForChanges : ui.subscribeHint).foregroundStyle(.secondary)
            }
            LazyVStack(spacing: 10) {
                ForEach(changes.reversed()) { event in
                    Divider()
                    HStack(alignment: .firstTextBaseline) {
                        Text(ui.date(event.date)).monospacedDigit()
                            .foregroundStyle(.secondary)
                        if let path = event.path {
                            Text("EP \(path.endpoint)").foregroundStyle(.secondary)
                        }
                        if event.kind == "availability" {
                            Text(ui.connectionStatus)
                            Spacer()
                            Text(["reachable": ui.online, "unreachable": ui.offline, "unknown": ui.unknown][event.detail ?? ""] ?? ui.unknown)
                        } else if event.kind == "event" {
                            Text(event.label)
                            Spacer()
                            Text(ui.eventNumber(event.path?.attribute ?? 0))
                        } else {
                            let spec = event.path.flatMap(MeasurementSpec.find)
                            Text(spec.map(ui.measurementLabel) ?? event.label)
                            if event.kind == "initial" { Text(ui.initial).font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Text(event.value.map { ui.readingValue($0, spec: spec) } ?? ui.unavailable)
                                .fontWeight(.medium).monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}

private struct Trend: View {
    @Environment(\.deskLanguage) private var ui
    let history: [WatchEvent]
    let title: String
    let unit: String

    private var domain: ClosedRange<Double> {
        let numbers = history.compactMap { $0.value?.number }
        let low = numbers.min() ?? 0
        let high = numbers.max() ?? 1
        let pad = max(0.05, (high - low) * 0.12)
        return (low - pad)...(high + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title).foregroundStyle(.secondary)
                Spacer()
                Text((history.last?.value.map { ui.readingValue($0) } ?? "—") + unit).font(.headline).monospacedDigit()
            }
            Chart(history) { sample in
                if let value = sample.value?.number {
                    LineMark(x: .value(ui.time, sample.date), y: .value(title, value))
                        .foregroundStyle(.teal).interpolationMethod(.linear)
                }
            }
            .chartYScale(domain: domain).frame(height: 105)
        }.padding(.vertical, 5)
    }
}
