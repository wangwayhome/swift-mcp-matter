import SwiftUI
import Charts

struct LabView: View {
    @ObservedObject var model: DeskModel
    @ViewState private var rounds = 3
    @ViewState private var interval = 30
    @ViewState private var selection: Set<UInt64> = []
    @ViewState private var choosing = false
    @ViewState private var chosen: UUID?
    @ViewState private var confirmStop: UUID?
    private var tests: [StabilityReport] { model.stability.reports }
    private var current: StabilityReport? { tests.first }
    private var selected: StabilityReport? { tests.first { $0.id == chosen } ?? current }
    private var ids: [UInt64] { model.records.map(\.nodeID).filter(selection.contains) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("验收中心").font(.largeTitle.bold())
                    Spacer()
                    Button("对照 HA 诊断…", systemImage: "doc.text.magnifyingglass") { model.importDiagnostics() }
                }
                if let warning = model.stability.warning {
                    Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if let current, current.state == .running {
                    Panel {
                        HStack {
                            Label("稳定性测试进行中", systemImage: "waveform.path.ecg").font(.headline).foregroundStyle(.tint)
                            Spacer()
                            Text("\(current.roundsDone) / \(current.plan.rounds) 轮").monospacedDigit()
                            Button("停止…") { confirmStop = current.id }.disabled(model.labBusy)
                        }
                        ProgressView(value: Double(current.count), total: Double(current.target))
                        Text("\(current.plan.nodes.count) 台设备，每轮结束后等待 \(current.plan.interval) 秒。可切换页面或关闭窗口。退出应用将停止本次测试。")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                } else if model.records.isEmpty {
                    ContentUnavailableView("请先添加设备", systemImage: "sensor")
                } else { configuration }
                if let report = selected {
                    HStack {
                        Picker("历史报告", selection: Binding(get: { report.id }, set: { chosen = $0 })) {
                            ForEach(tests) { test in
                                Text("\(test.started.formatted(date: .numeric, time: .standard)) · \(test.plan.nodes.count) 台 · \(test.resultText)").tag(test.id)
                            }
                        }
                        Spacer()
                        Menu("导出报告") {
                            Button("Markdown…") { model.export(name: "matter-stability.md", text: report.markdown) }
                            Button("JSON…") {
                                do { model.export(name: "matter-stability.json", text: try MatterJSON.stringify(report.json())) }
                                catch { model.alert = error.localizedDescription }
                            }
                        }.fixedSize()
                    }
                    StabilitySummary(model: model, report: report).id(report.id)
                }
                Text("本机保留最近 \(StabilityHistory.capacity) 次测试，包括已停止的部分报告。导出使用序号，不包含设备名称、节点号或传感器原始值。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.padding(24)
        }
        .onAppear { selection = Set(model.records.prefix(32).map(\.id)) }
        .onChange(of: model.records.map(\.id)) { previous, updated in
            if previous.isEmpty { selection = Set(updated.prefix(32)) }
            else { selection.formIntersection(updated) }
        }
        .onChange(of: current?.id) { _, _ in chosen = nil }
        .confirmationDialog("停止稳定性测试并保留已完成的采样？",
            isPresented: .init(get: { confirmStop != nil }, set: { if !$0 { confirmStop = nil } }),
            titleVisibility: .visible, presenting: confirmStop) { id in
                Button("停止并保存") { model.stopLab(id) }
            }
    }

    private var configuration: some View {
        Panel {
            Label("只读稳定性测试", systemImage: "waveform.path.ecg").font(.headline)
            HStack(spacing: 12) {
                Button("选择设备 · \(ids.count) 台", systemImage: "checklist") { choosing = true }
                    .popover(isPresented: $choosing) { choices }
                Picker("轮次", selection: $rounds) {
                    ForEach([1, 3, 5, 10, 20, 40, 60, 120, 360], id: \.self) { Text("\($0)").tag($0) }
                }.frame(width: 106)
                Picker("间隔", selection: $interval) {
                    ForEach([5, 10, 30, 60, 120, 300, 600], id: \.self) { Text("\($0) 秒").tag($0) }
                }.frame(width: 126)
                Spacer(minLength: 0)
                Button("开始采样") { model.startLab(nodes: ids, rounds: rounds, interval: interval) }
                    .buttonStyle(.borderedProminent).disabled(model.labBusy || ids.isEmpty || (rounds - 1) * interval > 86400)
            }
            if (rounds - 1) * interval > 86400 {
                Text("等待时间超过 24 小时，请减少轮数或缩短间隔。").foregroundStyle(.orange)
            } else {
                Text("共 \(ids.count * rounds) 次读取。每轮结束后计时间隔，检查连接、端点和属性，不会切换设备。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("采样设备").font(.headline)
                Spacer()
                Button(model.records.count > 32 ? "前 32 台" : "全选") { selection = Set(model.records.prefix(32).map(\.id)) }
                Button("清空") { selection = [] }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.records) { record in
                        Toggle(model.title(record), isOn: Binding(get: { selection.contains(record.id) }, set: { checked in
                            if checked { selection.insert(record.id) } else { selection.remove(record.id) }
                        })).disabled(!selection.contains(record.id) && selection.count >= 32)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: min(280, CGFloat(model.records.count) * 30))
            Button("完成") { choosing = false }.frame(maxWidth: .infinity, alignment: .trailing)
        }.padding(17).frame(width: 305)
    }
}

private struct StabilitySummary: View {
    @ObservedObject var model: DeskModel
    let report: StabilityReport
    @ViewState private var selected = 0

    private func title(_ slot: Int) -> String {
        let node = report.plan.nodes[slot]
        return model.records.first(where: { $0.id == node }).map(model.title) ?? "设备 \(slot + 1)"
    }

    var body: some View {
        Panel {
            HStack {
                Text(report.resultText).font(.headline)
                Spacer()
                Text("\(report.good) 正常").foregroundStyle(.green)
                Text("\(report.count - report.good) 异常").foregroundStyle(report.count == report.good ? Color.secondary : .orange)
                Text("\(report.count) / \(report.target) 次").monospacedDigit()
            }
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text("设备").frame(maxWidth: .infinity, alignment: .leading)
                    Text("正常 / 已测")
                    Text("恢复")
                    Text("变化")
                    Text("P50")
                    Text("P95")
                    Text("最大")
                }.foregroundStyle(.secondary).font(.callout)
                ForEach(report.samples.indices, id: \.self) { slot in
                    let metrics = StabilityMetrics(report.samples[slot])
                    Divider()
                    GridRow {
                        Button {
                            selected = slot
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: selected == slot ? "chart.xyaxis.line" : "circle")
                                Text("\(slot + 1). \(title(slot))").lineLimit(1)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain).foregroundStyle(selected == slot ? Color.accentColor : .primary)
                        Text("\(metrics.successful) / \(metrics.samples.count)").foregroundStyle(metrics.exceptions > 0 ? Color.orange : .primary)
                        Text("\(metrics.recoveries)")
                        Text("\(metrics.changed)")
                        Text(metrics.p50.map(String.init) ?? "—")
                        Text(metrics.p95.map(String.init) ?? "—")
                        Text(metrics.peak.map(String.init) ?? "—")
                    }.monospacedDigit()
                }
            }
            Text("耗时单位为毫秒，仅统计有响应的读取。变化为相邻正常采样中改变的属性数量。").font(.caption).foregroundStyle(.secondary)
        }
        if report.samples.indices.contains(selected) {
            let points = report.samples[selected]
            Panel {
                HStack {
                    Label("读取耗时 · \(title(selected))", systemImage: "chart.xyaxis.line").font(.headline)
                    Spacer()
                    Text("选择上表设备切换曲线").font(.callout).foregroundStyle(.secondary)
                }
                if !points.isEmpty {
                    Chart(points) { sample in
                        BarMark(x: .value("轮次", String(sample.round)), y: .value("耗时（毫秒）", sample.elapsedMS))
                            .foregroundStyle(sample.outcome == .ok ? Color.accentColor : Color.orange)
                            .cornerRadius(3)
                    }.chartXAxis {
                        AxisMarks(values: points.indices.compactMap { index in
                            let step = max(1, (points.count + 11) / 12)
                            return index.isMultiple(of: step) ? String(points[index].round) : nil
                        })
                    }.frame(height: 132)
                    if points.contains(where: { $0.outcome != .ok }) {
                        ForEach(points.reversed().filter { $0.outcome != .ok }.prefix(8)) { sample in
                            Text("第 \(sample.round) 轮 · \(sample.finished.formatted(date: .omitted, time: .standard)) · \(sample.outcome.text) · \(sample.elapsedMS) ms")
                                .foregroundStyle(.orange).font(.callout)
                        }
                    }
                } else { Text("尚无已完成的采样").foregroundStyle(.secondary) }
            }
        }
    }
}
