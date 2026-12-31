import SwiftUI
import UniformTypeIdentifiers

extension DeskModel {
    func importDiagnostics(in ui: DeskLanguage) {
        let panel = NSOpenPanel()
        panel.title = ui.chooseDiagnostics
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                offline = try await Task.detached(priority: .userInitiated) {
                    try HomeAssistantSnapshot.load(url)
                }.value
            } catch { alert = DeskMessage(error) }
        }
    }
}

struct OfflinePanel: View {
    @Environment(\.deskLanguage) private var ui
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: DeskModel
    let snapshot: HomeAssistantSnapshot
    @ViewState private var node: UInt64?
    @ViewState private var comparing = false
    @ViewState private var comparison: HAComparison?
    @ViewState private var problem: DeskMessage?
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
            } catch { problem = DeskMessage(error) }
        }
    }

    private func export(_ name: String, text: () throws -> String) {
        do { model.export(name: name, text: try text()) }
        catch { problem = DeskMessage(error) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(ui.haDiagnostics, systemImage: "doc.text.magnifyingglass").font(.title2.bold())
                Spacer()
                if let available = snapshot.available {
                    Text(available ? ui.cachedOnline : ui.cachedOffline).foregroundStyle(.secondary)
                }
            }
            Text(ui.haComparisonNote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if snapshot.productID != nil && snapshot.vendorID != nil && !model.records.isEmpty {
                HStack {
                    Picker(ui.localDevices, selection: $node) {
                        Text(ui.confirmSameDevice).tag(UInt64?.none)
                        ForEach(model.records) { record in
                            Text([model.title(record, in: ui), record.room, "#\(record.id)"].compactMap { $0 }
                                .joined(separator: " · ")).lineLimit(1).tag(Optional(record.id))
                        }
                    }.disabled(comparing).frame(maxWidth: .infinity)
                        .onChange(of: node) { _, _ in comparison = nil; problem = nil }
                    if comparing { ProgressView().controlSize(.small) }
                    Button(ui.compareLive, action: compare).buttonStyle(.borderedProminent)
                        .disabled(node == nil || comparing)
                }
            } else { Text(ui.haCacheNote).font(.callout).foregroundStyle(.secondary) }
            if let problem { Text(problem.render(ui)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            if let comparison {
                HStack {
                    Text(ui.haSummary(comparison)).font(.headline)
                    Spacer()
                    Text(ui.date(comparison.captured)).foregroundStyle(.secondary)
                    Toggle(ui.showAll, isOn: $showAll)
                }
                if comparison.haPartial || comparison.livePartial {
                    Text(ui.incompleteFields).foregroundStyle(.orange)
                }
                comparisonTable(comparison)
            } else { offlineDetails }
            HStack {
                Menu(ui.export) {
                    Button(ui.exportOffline) {
                        export("matter-offline.json") { try MatterJSON.stringify(snapshot.json) }
                    }
                    Button(ui.exportReference) {
                        export("matter-ha-reference.json") { try HAReference(snapshot).text }
                    }.disabled(snapshot.productID == nil || snapshot.vendorID == nil)
                    if let comparison {
                        Divider()
                        Button(ui.compareMarkdown) { export("matter-ha-comparison.md") { comparison.markdown } }
                        Button(ui.compareJSON) {
                            export("matter-ha-comparison.json") { try MatterJSON.stringify(comparison.json) }
                        }
                    }
                }.fixedSize()
                if comparison != nil { Button(ui.backToCache) { comparison = nil } }
                Spacer()
                Button(ui.done) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 670, height: 560)
    }

    private var offlineDetails: some View {
        ScrollView {
                LazyVStack(alignment: .leading, spacing: 13) {
                    ForEach(snapshot.warnings, id: \.self) { Text(ui.diagnostic($0)).foregroundStyle(.orange) }
                    ForEach(snapshot.endpoints) { ep in
                        Panel {
                            Text(ui.endpointTitle(ep.id, ep.types.map(MatterNames.device).joined(separator: " / "))).font(.headline)
                            ReadingGrid(ep: ep)
                            DisclosureGroup(ui.clusters(ep.clusters.count)) {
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
                        Text(ui.endpoint)
                        Text(ui.field)
                        Text(ui.haCache).frame(maxWidth: .infinity, alignment: .leading)
                        Text(ui.matterLive).frame(maxWidth: .infinity, alignment: .leading)
                        Text(ui.result)
                    }.foregroundStyle(.secondary)
                    ForEach(result.rows.filter { showAll || $0.state != .same }) { row in
                        Divider()
                        GridRow {
                            Text(row.endpoint == nil ? ui.device : row.path)
                            Text(ui.haField(row))
                            Text(ui.haValue(row.cached, key: row.key)).textSelection(.enabled)
                            Text(ui.haValue(row.current, key: row.key)).textSelection(.enabled)
                            Text(ui.haState(row.state)).foregroundStyle(row.state == .same ? Color.secondary :
                                (row.state == .unknown ? .orange : .accentColor))
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
