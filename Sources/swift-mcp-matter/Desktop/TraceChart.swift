import SwiftUI
import Charts

struct TraceChart: View {
    @Environment(\.deskLanguage) private var ui
    let plot: TracePlot
    let channel: TraceChannel
    @ViewState private var chosen: Int?
    @ViewState private var cursor: Date?

    private var index: Int {
        min(max(0, chosen ?? (plot.samples.count - 1)), max(0, plot.samples.count - 1))
    }
    private var color: Color { plot.deltas ? .indigo : .teal }
    private var label: String { plot.deltas ? ui.timestampOffset : ui.channelLabel(channel) }

    var body: some View {
        if !plot.samples.isEmpty {
            selected(plot.samples[index])
        } else {
            Text(plot.deltas ? ui.noUniqueMatch : ui.noValidReadings)
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func selected(_ point: TracePlot.Sample) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(plot.deltas ? "\(Int(point.value)) ms" : ui.traceValue(channel, point.value))
                    .font(.title2.weight(.semibold)).foregroundStyle(color)
                Text(ui.timestamp(point.ms)).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Text("\(index + 1) / \(plot.samples.count)").foregroundStyle(.secondary)
                Button(plot.deltas ? ui.largestOffset : ui.maximum) { chosen = plot.peak }.controlSize(.small)
            }.monospacedDigit()
            if plot.samples.count > 1 {
                graph(point)
                HStack {
                    Button { chosen = index - 1 } label: { Image(systemName: "chevron.left") }
                        .disabled(index == 0).accessibilityLabel(ui.previousPoint)
                    Slider(value: Binding(get: { Double(index) }, set: { chosen = Int($0.rounded()) }),
                           in: 0...Double(plot.samples.count - 1))
                        .accessibilityLabel(ui.timeSelection)
                    Button { chosen = index + 1 } label: { Image(systemName: "chevron.right") }
                        .disabled(index == plot.samples.count - 1).accessibilityLabel(ui.nextPoint)
                }.controlSize(.small)
                if plot.samples.count > plot.visible.count {
                    Text(ui.chartHelp(plot.samples.count))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else { Text(ui.onePoint).foregroundStyle(.secondary) }
        }
    }

    private func graph(_ point: TracePlot.Sample) -> some View {
        Chart {
            ForEach(plot.visible) { p in
                if plot.deltas {
                    PointMark(x: .value(ui.receiptTime, p.date), y: .value(ui.milliseconds, p.value))
                        .foregroundStyle(color.opacity(0.72)).symbolSize(16)
                } else {
                    LineMark(x: .value(ui.time, p.date), y: .value(label, p.value), series: .value(ui.segment, p.segment))
                        .interpolationMethod(.stepEnd)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .foregroundStyle(color)
                    if plot.samples.count <= 100 {
                        PointMark(x: .value(ui.time, p.date), y: .value(label, p.value))
                            .foregroundStyle(color).symbolSize(10)
                    }
                }
            }
            RuleMark(x: .value(ui.selected, point.date))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3])).foregroundStyle(.secondary)
            PointMark(x: .value(ui.time, point.date), y: .value(label, point.value))
                .foregroundStyle(.orange).symbolSize(54)
        }
        .chartYScale(domain: plot.domain)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in
            AxisGridLine()
            AxisValueLabel(format: ui.replayClock)
        } }
        .chartXSelection(value: $cursor)
        .onChange(of: cursor) { _, date in
            if let date { chosen = plot.closest(to: date.epochMS) }
        }
        .frame(height: 144)
        .accessibilityLabel(label)
    }
}
