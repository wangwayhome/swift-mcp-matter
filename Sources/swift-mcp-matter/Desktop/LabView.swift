import SwiftUI
import Charts

struct LabView: View {
    @Environment(\.deskLanguage) private var ui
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
                    Text(ui.lab).font(.largeTitle.bold())
                    Spacer()
                    Button(ui.compareHA, systemImage: "doc.text.magnifyingglass") { model.importDiagnostics(in: ui) }
                }
                if let warning = model.stability.warning {
                    Label(ui.diagnostic(warning), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if let current, current.state == .running {
                    Panel {
                        HStack {
                            Label(ui.testing, systemImage: "waveform.path.ecg").font(.headline).foregroundStyle(.tint)
                            Spacer()
                            Text(ui.roundCount(current.roundsDone, current.plan.rounds)).monospacedDigit()
                            Button(ui.stopTest) { confirmStop = current.id }.disabled(model.labBusy)
                        }
                        ProgressView(value: Double(current.count), total: Double(current.target))
                        Text(ui.testProgress(current.plan.nodes.count, current.plan.interval))
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                } else if model.records.isEmpty {
                    ContentUnavailableView(ui.addFirst, systemImage: "sensor")
                } else { configuration }
                if let report = selected {
                    HStack {
                        Picker(ui.previousReports, selection: Binding(get: { report.id }, set: { chosen = $0 })) {
                            ForEach(tests) { test in
                                Text(ui.historyTitle(ui.date(test.started, date: .numeric), test.plan.nodes.count, ui.testResult(test))).tag(test.id)
                            }
                        }
                        Spacer()
                        Menu(ui.exportReport) {
                            Button("Markdown…") { model.export(name: "matter-stability.md", text: report.markdown) }
                            Button("JSON…") {
                                do { model.export(name: "matter-stability.json", text: try MatterJSON.stringify(report.json())) }
                                catch { model.alert = DeskMessage(error) }
                            }
                        }.fixedSize()
                    }
                    StabilitySummary(model: model, report: report).id(report.id)
                }
                Text(ui.historyLimit(StabilityHistory.capacity))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.padding(24)
        }
        .onAppear { selection = Set(model.records.prefix(32).map(\.id)) }
        .onChange(of: model.records.map(\.id)) { previous, updated in
            if previous.isEmpty { selection = Set(updated.prefix(32)) }
            else { selection.formIntersection(updated) }
        }
        .onChange(of: current?.id) { _, _ in chosen = nil }
        .confirmationDialog(ui.stopQuestion,
            isPresented: .init(get: { confirmStop != nil }, set: { if !$0 { confirmStop = nil } }),
            titleVisibility: .visible, presenting: confirmStop) { id in
                Button(ui.stopAndSave) { model.stopLab(id) }
            }
    }

    private var configuration: some View {
        Panel {
            Label(ui.stabilityTest, systemImage: "waveform.path.ecg").font(.headline)
            HStack(spacing: 12) {
                Button(ui.chooseDevices(ids.count), systemImage: "checklist") { choosing = true }
                    .fixedSize().popover(isPresented: $choosing) { choices }
                Picker(ui.rounds, selection: $rounds) {
                    ForEach([1, 3, 5, 10, 20, 40, 60, 120, 360], id: \.self) { Text("\($0)").tag($0) }
                }.fixedSize()
                Picker(ui.interval, selection: $interval) {
                    ForEach([5, 10, 30, 60, 120, 300, 600], id: \.self) { Text(ui.seconds($0)).tag($0) }
                }.fixedSize()
                Spacer(minLength: 0)
                Button(ui.startSampling) { model.startLab(nodes: ids, rounds: rounds, interval: interval) }
                    .buttonStyle(.borderedProminent).disabled(model.labBusy || ids.isEmpty || (rounds - 1) * interval > 86400)
            }
            if (rounds - 1) * interval > 86400 {
                Text(ui.waitingLimit).foregroundStyle(.orange)
            } else {
                Text(ui.planSummary(ids.count * rounds))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ui.sampleDevices).font(.headline)
                Spacer()
                Button(model.records.count > 32 ? ui.first32 : ui.selectAll) { selection = Set(model.records.prefix(32).map(\.id)) }
                Button(ui.clear) { selection = [] }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.records) { record in
                        Toggle(model.title(record, in: ui), isOn: Binding(get: { selection.contains(record.id) }, set: { checked in
                            if checked { selection.insert(record.id) } else { selection.remove(record.id) }
                        })).disabled(!selection.contains(record.id) && selection.count >= 32)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: min(280, CGFloat(model.records.count) * 30))
            Button(ui.done) { choosing = false }.frame(maxWidth: .infinity, alignment: .trailing)
        }.padding(17).frame(width: 305)
    }
}

private struct StabilitySummary: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let report: StabilityReport
    @ViewState private var selected = 0

    private func title(_ slot: Int) -> String {
        let node = report.plan.nodes[slot]
        return model.records.first(where: { $0.id == node }).map { model.title($0, in: ui) } ?? ui.deviceNumber(slot + 1)
    }

    var body: some View {
        Panel {
            HStack {
                Text(ui.testResult(report)).font(.headline)
                Spacer()
                Text(ui.normalCount(report.good)).foregroundStyle(.green)
                Text(ui.issueCount(report.count - report.good)).foregroundStyle(report.count == report.good ? Color.secondary : .orange)
                Text(ui.sampleCount(report.count, report.target)).monospacedDigit()
            }
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text(ui.device).frame(maxWidth: .infinity, alignment: .leading)
                    Text(ui.successRatio)
                    Text(ui.recoveries)
                    Text(ui.changes)
                    Text("P50")
                    Text("P95")
                    Text(ui.peak)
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
            Text(ui.latencyHelp).font(.caption).foregroundStyle(.secondary)
        }
        if report.samples.indices.contains(selected) {
            let points = report.samples[selected]
            Panel {
                HStack {
                    Label(ui.latencyChart(title(selected)), systemImage: "chart.xyaxis.line").font(.headline)
                    Spacer()
                    Text(ui.selectChartHint).font(.callout).foregroundStyle(.secondary)
                }
                if !points.isEmpty {
                    Chart(points) { sample in
                        BarMark(x: .value(ui.rounds, String(sample.round)), y: .value(ui.elapsedMS, sample.elapsedMS))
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
                            Text(ui.sampleResult(sample.round, ui.date(sample.finished), ui.outcome(sample.outcome), sample.elapsedMS))
                                .foregroundStyle(.orange).font(.callout)
                        }
                    }
                } else { Text(ui.noSamples).foregroundStyle(.secondary) }
            }
        }
    }
}
