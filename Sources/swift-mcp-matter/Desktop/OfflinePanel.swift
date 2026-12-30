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

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("HA 离线诊断", systemImage: "doc.text.magnifyingglass").font(.title2.bold())
            Text(HomeAssistantSnapshot.note).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let available = snapshot.available {
                Text(available ? "导出时标记为在线" : "导出时标记为离线")
            }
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
            HStack {
                Button("导出脱敏摘要…") {
                    do { model.export(name: "matter-offline.json", text: try MatterJSON.stringify(snapshot.json)) }
                    catch { model.alert = error.localizedDescription }
                }
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 595, height: 555)
    }
}
