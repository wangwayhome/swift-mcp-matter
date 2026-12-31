import SwiftUI

struct ReportPanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let record: DeviceRecord
    @ViewState private var confirm: UInt16?
    @ViewState private var chosen: UUID?
    private var id: UInt64 { record.id }
    private var list: [VerificationReport] { model.history.entries[id] ?? [] }
    private var report: VerificationReport? { list.first(where: { $0.id == chosen }) ?? list.first }

    var body: some View {
        Panel {
            Text(ui.deviceTests).font(.headline)
            Text(ui.auditHelp)
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(ui.audit) { model.audit(id) }.buttonStyle(.borderedProminent)
                if record.readOnly != true {
                    ForEach(model.devices[id]?.statusEndpoints.filter(\.isLight) ?? []) { ep in
                        Button(ui.lightTest(ep.id)) { confirm = ep.id }
                            .disabled(!model.reachable(id))
                    }
                }
                if model.busy.contains(id) { ProgressView().controlSize(.small); Text(ui.running) }
            }.disabled(model.busy.contains(id))
        }
        .confirmationDialog(ui.confirmLightTest(model.title(record, in: ui), confirm ?? 0),
                            isPresented: .init(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { ep in
            Button(ui.runAndRestore) { model.audit(id, light: ep) }
        } message: { _ in
            Text(ui.lightWarning)
        }
        if let report {
            HStack {
                Picker(ui.session, selection: .init(get: { report.id }, set: { chosen = $0 })) {
                    ForEach(list) { entry in
                        let mode = entry.mode == "light" ? ui.lightControlTest : ui.readOnlyTest
                        Text(ui.reportTitle(ui.date(entry.started), mode, entry.passed ? ui.passed : ui.failed))
                            .tag(entry.id)
                    }
                }
                .onChange(of: list.first?.id) { _, _ in chosen = nil }
                Text(ui.reportLimit(VerificationHistory.capacity))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Panel {
                HStack {
                    Label(report.passed ? ui.testPassed : ui.testFailed,
                          systemImage: report.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.headline).foregroundStyle(report.passed ? Color.green : .red)
                    Text(ui.date(report.started, date: .abbreviated)).foregroundStyle(.secondary)
                    Spacer()
                    Menu(ui.exportReport) {
                        Button("Markdown…") { model.export(name: "matter-\(id).md", text: report.markdown) }
                        Button("JSON…") {
                            do { model.export(name: "matter-\(id).json", text: try MatterJSON.stringify(report.json)) }
                            catch { model.alert = DeskMessage(error) }
                        }
                    }.fixedSize()
                }
                if let restored = report.restored {
                    Text(restored ? ui.restored : ui.notRestored)
                        .foregroundStyle(restored ? Color.green : .red)
                }
                ForEach(Array(report.steps.enumerated()), id: \.offset) { _, step in
                    Divider()
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: step.status == .passed ? "checkmark.circle" : step.status == .skipped ? "minus.circle" : "xmark.circle")
                            .foregroundStyle(step.status == .passed ? Color.green : step.status == .skipped ? .secondary : .red)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ui.checkText(step.name)).font(.headline)
                            Text(ui.expected(ui.checkText(step.expected))).foregroundStyle(.secondary)
                            Text(ui.actual(ui.checkResult(step)))
                        }.textSelection(.enabled)
                        Spacer()
                        Text("\(step.elapsedMS) ms").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}
