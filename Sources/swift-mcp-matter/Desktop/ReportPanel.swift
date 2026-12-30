import SwiftUI

struct ReportPanel: View {
    @ObservedObject var model: DeskModel
    let record: DeviceRecord
    @ViewState private var confirm: UInt16?
    @ViewState private var chosen: UUID?
    private var id: UInt64 { record.id }
    private var list: [VerificationReport] { model.history.entries[id] ?? [] }
    private var report: VerificationReport? { list.first(where: { $0.id == chosen }) ?? list.first }

    var body: some View {
        Panel {
            Text("设备验收").font(.headline)
            Text("只读验收将连续读取三次，并核对设备的端点、读数和集群清单。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("开始只读验收") { model.audit(id) }.buttonStyle(.borderedProminent)
                if record.readOnly != true {
                    ForEach(model.devices[id]?.statusEndpoints.filter(\.isLight) ?? []) { ep in
                        Button("灯光实控测试 · 端点 \(ep.id)…") { confirm = ep.id }
                            .disabled(!model.reachable(id))
                    }
                }
                if model.busy.contains(id) { ProgressView().controlSize(.small); Text("正在执行…") }
            }.disabled(model.busy.contains(id))
        }
        .confirmationDialog("对 \(model.title(record)) 端点 \(confirm ?? 0) 执行实控测试？",
                            isPresented: .init(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { ep in
            Button("执行并尝试恢复") { model.audit(id, light: ep) }
        } message: { _ in
            Text("灯会实际开关，并按能力改变亮度和色温。测试后将尝试恢复原值并回读。请确保现场安全，等待结果后再退出。")
        }
        if let report {
            HStack {
                Picker("本次会话", selection: .init(get: { report.id }, set: { chosen = $0 })) {
                    ForEach(list) { entry in
                        let mode = entry.mode == "light" ? "灯光实控" : "只读验收"
                        Text("\(entry.started.formatted(date: .omitted, time: .standard))  ·  \(mode)  ·  \(entry.passed ? "通过" : "未通过")")
                            .tag(entry.id)
                    }
                }
                .onChange(of: list.first?.id) { _, _ in chosen = nil }
                Text("保留最近 \(VerificationHistory.capacity) 份，退出前可导出")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Panel {
                HStack {
                    Label(report.passed ? "验收通过" : "验收未通过",
                          systemImage: report.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.headline).foregroundStyle(report.passed ? Color.green : .red)
                    Text(report.started.formatted(date: .abbreviated, time: .standard)).foregroundStyle(.secondary)
                    Spacer()
                    Menu("导出报告") {
                        Button("Markdown…") { model.export(name: "matter-\(id).md", text: report.markdown) }
                        Button("JSON…") {
                            do { model.export(name: "matter-\(id).json", text: try MatterJSON.stringify(report.json)) }
                            catch { model.alert = error.localizedDescription }
                        }
                    }.fixedSize()
                }
                if let restored = report.restored {
                    Text(restored ? "最终回读与测试前一致" : "未确认恢复，请检查灯具")
                        .foregroundStyle(restored ? Color.green : .red)
                }
                ForEach(Array(report.steps.enumerated()), id: \.offset) { _, step in
                    Divider()
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: step.status == .passed ? "checkmark.circle" : step.status == .skipped ? "minus.circle" : "xmark.circle")
                            .foregroundStyle(step.status == .passed ? Color.green : step.status == .skipped ? .secondary : .red)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.name).font(.headline)
                            Text("预期  \(step.expected)").foregroundStyle(.secondary)
                            Text("实际  \(step.actual)")
                        }.textSelection(.enabled)
                        Spacer()
                        Text("\(step.elapsedMS) ms").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}
