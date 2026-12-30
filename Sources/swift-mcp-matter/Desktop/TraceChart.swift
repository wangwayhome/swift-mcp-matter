import SwiftUI
import Charts

struct TraceChart: View {
    let plot: TracePlot
    let channel: TraceChannel
    @ViewState private var chosen: Int?
    @ViewState private var cursor: Date?

    private var index: Int {
        min(max(0, chosen ?? (plot.samples.count - 1)), max(0, plot.samples.count - 1))
    }
    private var color: Color { plot.deltas ? .indigo : .teal }
    private var label: String { plot.deltas ? "记录时间差" : channel.label }

    var body: some View {
        if !plot.samples.isEmpty {
            selected(plot.samples[index])
        } else {
            Text(plot.deltas ? "没有唯一匹配的变化，无法计算时间差。" : "本段没有有效读数。")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func selected(_ point: TracePlot.Sample) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(plot.deltas ? "\(Int(point.value)) ms" : channel.text(point.value))
                    .font(.title2.weight(.semibold)).foregroundStyle(color)
                Text(ReplayClock.full(point.ms)).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Text("\(index + 1) / \(plot.samples.count)").foregroundStyle(.secondary)
                Button(plot.deltas ? "最大绝对值" : "最大值") { chosen = plot.peak }.controlSize(.small)
            }.monospacedDigit()
            if plot.samples.count > 1 {
                graph(point)
                HStack {
                    Button { chosen = index - 1 } label: { Image(systemName: "chevron.left") }
                        .disabled(index == 0).accessibilityLabel("上一个点")
                    Slider(value: Binding(get: { Double(index) }, set: { chosen = Int($0.rounded()) }),
                           in: 0...Double(plot.samples.count - 1))
                        .accessibilityLabel("按时间选择记录")
                    Button { chosen = index + 1 } label: { Image(systemName: "chevron.right") }
                        .disabled(index == plot.samples.count - 1).accessibilityLabel("下一个点")
                }.controlSize(.small)
                if plot.samples.count > plot.visible.count {
                    Text("曲线按段保留首尾和极值，拖动滑杆可查看全部 \(plot.samples.count) 个点。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else { Text("只有一条有效记录。").foregroundStyle(.secondary) }
        }
    }

    private func graph(_ point: TracePlot.Sample) -> some View {
        Chart {
            ForEach(plot.visible) { p in
                if plot.deltas {
                    PointMark(x: .value("本机接收时间", p.date), y: .value("毫秒", p.value))
                        .foregroundStyle(color.opacity(0.72)).symbolSize(16)
                } else {
                    LineMark(x: .value("时间", p.date), y: .value(label, p.value), series: .value("段", p.segment))
                        .interpolationMethod(.stepEnd)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .foregroundStyle(color)
                    if plot.samples.count <= 100 {
                        PointMark(x: .value("时间", p.date), y: .value(label, p.value))
                            .foregroundStyle(color).symbolSize(10)
                    }
                }
            }
            RuleMark(x: .value("选中", point.date))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3])).foregroundStyle(.secondary)
            PointMark(x: .value("时间", point.date), y: .value(label, point.value))
                .foregroundStyle(.orange).symbolSize(54)
        }
        .chartYScale(domain: plot.domain)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in
            AxisGridLine()
            AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
        } }
        .chartXSelection(value: $cursor)
        .onChange(of: cursor) { _, date in
            if let date { chosen = plot.closest(to: date.epochMS) }
        }
        .frame(height: 144)
        .accessibilityLabel(label)
    }
}
