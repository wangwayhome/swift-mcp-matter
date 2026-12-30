import SwiftUI
import UniformTypeIdentifiers

struct ProfilePanel: View {
    @ObservedObject var model: DeskModel
    let node: UInt64
    @ViewState private var selected: UUID?
    @ViewState private var comparison: ProfileDiff?
    @ViewState private var source = ""
    @ViewState private var message: String?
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
            catch { message = error.localizedDescription }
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

    private func compare(_ before: CapabilityProfile, origin: String) {
        comparison = nil
        perform {
            let now = try await model.controller.captureProfile(node)
            source = origin
            comparison = try ProfileDiff(before, now)
        }
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.title = "选取同型号设备的能力清单"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        comparison = nil
        perform {
            let before = try await Task.detached { try CapabilityProfile.load(url) }.value
            let now = try await model.controller.captureProfile(node)
            source = "导入清单"
            comparison = try ProfileDiff(before, now)
        }
    }

    var body: some View {
        Panel {
            HStack {
                Label("设备能力基线", systemImage: "square.stack.3d.up").font(.headline)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Text("\(records.count) / \(BaselineLibrary.capacity) 份").foregroundStyle(.secondary)
            }
            Text("升级前保存一次，升级后与实机对比。也可以导入同型号清单。只读取设备能力，不安装固件。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let warning = model.baselines.warning { Text(warning).foregroundStyle(.orange) }
            if let message { Text(message).foregroundStyle(.orange).textSelection(.enabled) }
            HStack {
                Button("保存当前基线", action: save).buttonStyle(.borderedProminent)
                    .disabled(records.count >= BaselineLibrary.capacity || model.baselines.warning != nil)
                Button("导入并对比…", action: importProfile)
                Button("导出当前清单…") {
                    perform { try export(try await model.controller.captureProfile(node)) }
                }
            }
            if let item {
                Divider()
                Picker("已存基线", selection: Binding(get: { item.id }, set: { selected = $0; comparison = nil })) {
                    ForEach(records) { entry in
                        Text("\(entry.profile.captured.formatted(date: .abbreviated, time: .standard)) · 固件 \(entry.profile.firmware ?? "未知")")
                            .tag(entry.id)
                    }
                }
                let p = item.profile
                Text("\(p.endpoints.count) 个端点  ·  \(p.clusters.count) 个集群  ·  \(p.attributeCount) 个属性  ·  \(p.commandCount) 个命令")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button("与当前设备对比") { compare(item.profile, origin: "本机基线") }
                    Button("导出这份基线…") { perform { try export(item.profile) } }
                    Spacer()
                    Button("移除…", role: .destructive) { removing = item }
                }
            }
        }
        .disabled(busy)
        .confirmationDialog("移除选中的本机基线？", isPresented: .init(get: { removing != nil },
                set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { item in
            Button("移除本机基线", role: .destructive) {
                perform {
                    try await model.controller.removeBaseline(item.id, node: node)
                    await model.refreshBaselines()
                    selected = nil
                    comparison = nil
                }
            }
        } message: { _ in Text("不会修改设备或配对关系。需要保留时，请先导出这份清单。") }

        if let comparison {
            Panel {
                HStack {
                    Label(comparison.summary, systemImage: comparison.changes.isEmpty ? "checkmark.circle.fill" : "list.bullet.rectangle")
                        .font(.headline).foregroundStyle(comparison.changes.isEmpty ? Color.green : .primary)
                    Spacer()
                    Menu("导出对比") {
                        Button("Markdown…") { model.export(name: "matter-diff.md", text: comparison.markdown) }
                        Button("JSON…") {
                            do { model.export(name: "matter-diff.json", text: try MatterJSON.stringify(comparison.json)) }
                            catch { model.alert = error.localizedDescription }
                        }
                    }.fixedSize()
                }
                Text("\(source)  \(comparison.from.formatted(date: .abbreviated, time: .standard))  →  \(comparison.to.formatted(date: .abbreviated, time: .standard))")
                    .font(.callout).foregroundStyle(.secondary)
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(comparison.changes) { entry in
                        Divider()
                        HStack {
                            Text(entry.kind.text).fontWeight(.medium)
                                .foregroundStyle(entry.kind == .added ? Color.green : entry.kind == .removed ? Color.red : .orange)
                            Text(entry.path).foregroundStyle(.secondary)
                            Text(entry.subject)
                            Spacer()
                            Text("\(entry.before ?? "—") → \(entry.after ?? "—")").monospacedDigit()
                        }.font(.callout).textSelection(.enabled)
                    }
                }
            }
        }
    }
}
