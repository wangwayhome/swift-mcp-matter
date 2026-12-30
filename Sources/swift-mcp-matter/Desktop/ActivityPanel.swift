import SwiftUI
import Charts

struct ActivityPanel: View {
    @ObservedObject var model: DeskModel
    let id: UInt64
    @ViewState private var includeInitial = false
    @ViewState private var busy = false

    private var events: [WatchEvent] { model.events[id]?.events ?? [] }
    private var changes: [WatchEvent] { events.filter { includeInitial || $0.kind != "initial" } }

    var body: some View {
        Panel {
            HStack {
                Label(model.live(id) ? "正在订阅" : "已暂停", systemImage: "waveform.path.ecg")
                    .font(.headline)
                Spacer()
                Toggle("显示初始值", isOn: $includeInitial)
                Button("订阅回放") { model.freeze(id) }.disabled(!model.live(id))
                Button(model.live(id) ? "停止订阅" : "开始订阅") {
                    busy = true
                    Task { await model.toggleWatch(id); busy = false }
                }.disabled(busy)
            }
            Text("这里显示最近 \(EventBuffer.capacity) 条。要保留更早的记录，可在「订阅回放」中启动连续归档。暂停订阅会结束该设备的桌面归档。")
                .font(.callout).foregroundStyle(.secondary)
            if let device = model.devices[id] {
                ForEach(device.statusEndpoints) { ep in
                    ForEach(ep.specs.filter { ["temperature_c", "humidity_percent", "power_w", "level"].contains($0.key) }, id: \.key) { spec in
                        let history = events.filter { $0.path == spec.path(ep.id) && $0.value?.number != nil }
                        if history.count >= 2 {
                            Trend(history: history, title: "端点 \(ep.id) · \(spec.label)", unit: spec.unit)
                        }
                    }
                }
            }
        }
        Panel {
            HStack {
                Text("最新动态").font(.headline)
                Spacer()
                Text("\(changes.count) 条").foregroundStyle(.secondary)
            }
            if changes.isEmpty {
                Text(model.live(id) ? "等待设备上报变化…" : "开始订阅后可查看设备变化。").foregroundStyle(.secondary)
            }
            LazyVStack(spacing: 10) {
                ForEach(changes.reversed()) { event in
                    Divider()
                    HStack(alignment: .firstTextBaseline) {
                        Text(event.date.formatted(date: .omitted, time: .standard)).monospacedDigit()
                            .foregroundStyle(.secondary)
                        if let path = event.path {
                            Text("EP \(path.endpoint)").foregroundStyle(.secondary)
                        }
                        if event.kind == "availability" {
                            Text("连接状态")
                            Spacer()
                            Text(["reachable": "在线", "unreachable": "离线", "unknown": "未知"][event.detail ?? ""] ?? "未知")
                        } else if event.kind == "event" {
                            Text(event.label)
                            Spacer()
                            Text("事件 \(event.path?.attribute ?? 0)")
                        } else {
                            let spec = event.path.flatMap(MeasurementSpec.find)
                            Text(spec?.label ?? event.label)
                            if event.kind == "initial" { Text("初始").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Text(event.value.map { $0.text + (spec?.unit ?? "") } ?? "不可用")
                                .fontWeight(.medium).monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}

private struct Trend: View {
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
                Text((history.last?.value?.text ?? "—") + unit).font(.headline).monospacedDigit()
            }
            Chart(history) { sample in
                if let value = sample.value?.number {
                    LineMark(x: .value("时间", sample.date), y: .value(title, value))
                        .foregroundStyle(.teal).interpolationMethod(.linear)
                }
            }
            .chartYScale(domain: domain).frame(height: 105)
        }.padding(.vertical, 5)
    }
}
