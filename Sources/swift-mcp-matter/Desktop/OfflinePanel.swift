import SwiftUI
import UniformTypeIdentifiers

extension DeskModel {
    func importDiagnostics() {
        let panel = NSOpenPanel()
        panel.title = "选择 Home Assistant 的 Matter 设备诊断文件"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                offline = try await Task.detached(priority: .userInitiated) {
                    try HomeAssistantSnapshot.load(url)
                }.value
            } catch { alert = error.localizedDescription }
        }
    }
}

struct OfflinePanel: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: DeskModel
    let snapshot: HomeAssistantSnapshot
    @ViewState private var node: UInt64?
    @ViewState private var comparing = false
    @ViewState private var comparison: HAComparison?
    @ViewState private var problem: String?
    @ViewState private var showAll = false

    private func compare() {
        guard let node, !comparing else { return }
        problem = nil
        comparison = nil
        comparing = true
        Task {
            defer { comparing = false }
            do {
                let reference = try HAReference(snapshot)
                let current = try await model.controller.snapshot(node)
                comparison = try HAComparison(reference, current)
                showAll = comparison?.different == 0 && comparison?.unknown == 0
            } catch { problem = error.localizedDescription }
        }
    }

    private func export(_ name: String, text: () throws -> String) {
        do { model.export(name: name, text: try text()) }
        catch { problem = error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("HA 诊断对照", systemImage: "doc.text.magnifyingglass").font(.title2.bold())
                Spacer()
                if let available = snapshot.available {
                    Text(available ? "缓存标记为在线" : "缓存标记为离线").foregroundStyle(.secondary)
                }
            }
            Text(HAComparison.note).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if snapshot.productID != nil && snapshot.vendorID != nil && !model.records.isEmpty {
                HStack {
                    Picker("本机设备", selection: $node) {
                        Text("请确认并选择同一台设备").tag(UInt64?.none)
                        ForEach(model.records) { record in
                            Text([model.title(record), record.room, "#\(record.id)"].compactMap { $0 }
                                .joined(separator: " · ")).lineLimit(1).tag(Optional(record.id))
                        }
                    }.disabled(comparing).frame(maxWidth: .infinity)
                        .onChange(of: node) { _, _ in comparison = nil; problem = nil }
                    if comparing { ProgressView().controlSize(.small) }
                    Button("比对实时读数", action: compare).buttonStyle(.borderedProminent)
                        .disabled(node == nil || comparing)
                }
            } else { Text(HomeAssistantSnapshot.note).font(.callout).foregroundStyle(.secondary) }
            if let problem { Text(problem).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            if let comparison {
                HStack {
                    Text(comparison.summary).font(.headline)
                    Spacer()
                    Text(comparison.captured.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary)
                    Toggle("显示全部", isOn: $showAll)
                }
                if comparison.haPartial || comparison.livePartial {
                    Text("存在未完整读取的字段，请重新读取确认。").foregroundStyle(.orange)
                }
                comparisonTable(comparison)
            } else { offlineDetails }
            HStack {
                Menu("导出") {
                    Button("离线摘要 JSON…") {
                        export("matter-offline.json") { try MatterJSON.stringify(snapshot.json) }
                    }
                    Button("MCP 对照数据 JSON…") {
                        export("matter-ha-reference.json") { try HAReference(snapshot).text }
                    }.disabled(snapshot.productID == nil || snapshot.vendorID == nil)
                    if let comparison {
                        Divider()
                        Button("对比报告 Markdown…") { export("matter-ha-comparison.md") { comparison.markdown } }
                        Button("对比报告 JSON…") {
                            export("matter-ha-comparison.json") { try MatterJSON.stringify(comparison.json) }
                        }
                    }
                }.fixedSize()
                if comparison != nil { Button("返回缓存详情") { comparison = nil } }
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 670, height: 560)
    }

    private var offlineDetails: some View {
        ScrollView {
                LazyVStack(alignment: .leading, spacing: 13) {
                    ForEach(snapshot.warnings, id: \.self) { Text($0).foregroundStyle(.orange) }
                    ForEach(snapshot.endpoints) { ep in
                        Panel {
                            Text("端点 \(ep.id) · \(ep.types.map(MatterNames.device).joined(separator: " / "))").font(.headline)
                            ReadingGrid(ep: ep)
                            DisclosureGroup("\(ep.clusters.count) 个集群") {
                                Text(ep.clusters.map(MatterNames.cluster).joined(separator: "  ·  "))
                                    .foregroundStyle(.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
        }
    }

    private func comparisonTable(_ result: HAComparison) -> some View {
        ScrollView {
            Panel {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                    GridRow {
                        Text("端点")
                        Text("字段")
                        Text("HA 缓存").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Matter 实时").frame(maxWidth: .infinity, alignment: .leading)
                        Text("结果")
                    }.foregroundStyle(.secondary)
                    ForEach(result.rows.filter { showAll || $0.state != .same }) { row in
                        Divider()
                        GridRow {
                            Text(row.path)
                            Text(row.label)
                            Text(row.cached ?? "—").textSelection(.enabled)
                            Text(row.current ?? "—").textSelection(.enabled)
                            Text(row.state.title).foregroundStyle(row.state == .same ? Color.secondary :
                                (row.state == .unknown ? .orange : .accentColor))
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
