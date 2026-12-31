import SwiftUI
import UniformTypeIdentifiers

struct ProfilePanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let node: UInt64
    @ViewState private var selected: UUID?
    @ViewState private var comparison: ProfileDiff?
    @ViewState private var imported = false
    @ViewState private var message: DeskMessage?
    @ViewState private var busy = false
    @ViewState private var removing: ProfileBaseline?

    private var records: [ProfileBaseline] { model.baselines.list(node) }
    private var item: ProfileBaseline? { records.first { $0.id == selected } ?? records.first }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do { try await operation() }
            catch { message = DeskMessage(error) }
        }
    }

    private func save() {
        perform {
            let saved = try await model.controller.addBaseline(node)
            await model.refreshBaselines()
            selected = saved.id
            comparison = nil
        }
    }

    private func export(_ profile: CapabilityProfile) throws {
        model.export(name: "matter-profile.json", text: try profile.text)
    }

    private func compare(_ before: CapabilityProfile) {
        comparison = nil
        perform {
            let now = try await model.controller.captureProfile(node)
            imported = false
            comparison = try ProfileDiff(before, now)
        }
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.title = ui.chooseProfile
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        comparison = nil
        perform {
            let before = try await Task.detached { try CapabilityProfile.load(url) }.value
            let now = try await model.controller.captureProfile(node)
            imported = true
            comparison = try ProfileDiff(before, now)
        }
    }

    var body: some View {
        Panel {
            HStack {
                Label(ui.baselineTitle, systemImage: "square.stack.3d.up").font(.headline)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Text(ui.baselineCount(records.count, BaselineLibrary.capacity)).foregroundStyle(.secondary)
            }
            Text(ui.baselineHelp)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let warning = model.baselines.warning { Text(ui.diagnostic(warning)).foregroundStyle(.orange) }
            if let message { Text(message.render(ui)).foregroundStyle(.orange).textSelection(.enabled) }
            HStack {
                Button(ui.saveBaseline, action: save).buttonStyle(.borderedProminent)
                    .disabled(records.count >= BaselineLibrary.capacity || model.baselines.warning != nil)
                Button(ui.importProfile, action: importProfile)
                Button(ui.exportProfile) {
                    perform { try export(try await model.controller.captureProfile(node)) }
                }
            }
            if let item {
                Divider()
                Picker(ui.savedBaselines, selection: Binding(get: { item.id }, set: { selected = $0; comparison = nil })) {
                    ForEach(records) { entry in
                        Text(ui.baselineDate(ui.date(entry.profile.captured, date: .abbreviated), entry.profile.firmware ?? ui.unknown))
                            .tag(entry.id)
                    }
                }
                let p = item.profile
                Text(ui.profileCounts(p.endpoints.count, p.clusters.count, p.attributeCount, p.commandCount))
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button(ui.compareDevice) { compare(item.profile) }
                    Button(ui.exportBaseline) { perform { try export(item.profile) } }
                    Spacer()
                    Button(ui.remove, role: .destructive) { removing = item }
                }
            }
        }
        .disabled(busy)
        .confirmationDialog(ui.removeQuestion, isPresented: .init(get: { removing != nil },
                set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { item in
            Button(ui.removeBaseline, role: .destructive) {
                perform {
                    try await model.controller.removeBaseline(item.id, node: node)
                    await model.refreshBaselines()
                    selected = nil
                    comparison = nil
                }
            }
        } message: { _ in Text(ui.removeHelp) }

        if let comparison {
            Panel {
                HStack {
                    Label(ui.profileSummary(comparison), systemImage: comparison.changes.isEmpty ? "checkmark.circle.fill" : "list.bullet.rectangle")
                        .font(.headline).foregroundStyle(comparison.changes.isEmpty ? Color.green : .primary)
                    Spacer()
                    Menu(ui.exportComparison) {
                        Button("Markdown…") { model.export(name: "matter-diff.md", text: comparison.markdown) }
                        Button("JSON…") {
                            do { model.export(name: "matter-diff.json", text: try MatterJSON.stringify(comparison.json)) }
                            catch { model.alert = DeskMessage(error) }
                        }
                    }.fixedSize()
                }
                Text("\(imported ? ui.importedProfile : ui.localBaseline)  \(ui.date(comparison.from, date: .abbreviated))  →  \(ui.date(comparison.to, date: .abbreviated))")
                    .font(.callout).foregroundStyle(.secondary)
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(comparison.changes) { entry in
                        Divider()
                        HStack {
                            Text(ui.changeName(entry.kind)).fontWeight(.medium)
                                .foregroundStyle(entry.kind == .added ? Color.green : entry.kind == .removed ? Color.red : .orange)
                            Text(ui.profileField(entry.path)).foregroundStyle(.secondary)
                            Text(ui.profileField(entry.subject))
                            Spacer()
                            Text("\(ui.profileValue(entry.before, for: entry)) → \(ui.profileValue(entry.after, for: entry))").monospacedDigit()
                        }.font(.callout).textSelection(.enabled)
                    }
                }
            }
        }
    }
}
