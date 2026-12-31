import SwiftUI

// Use the SwiftUI property wrapper on toolchains without the State macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

enum DeskPage: Hashable {
    case overview, lab, replay, archives, operations, device(UInt64)
}

final class DeskDelegate: NSObject, NSApplicationDelegate {
    weak var recording: ArchiveRecording?
    weak var archives: ArchiveCenter?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            await archives?.stop()
            await recording?.stop()
            await MatterController.shared.finish()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

struct DesktopApp: App {
    @NSApplicationDelegateAdaptor(DeskDelegate.self) private var delegate
    @StateObject private var model = DeskModel()
    @AppStorage(DeskLanguage.preferenceKey) private var language: DeskLanguage = .english

    var body: some Scene {
        Window("Matter Desk", id: "main") {
            Dashboard(ui: $language, model: model).deskLanguage(language).onAppear {
                delegate.recording = model.recording
                delegate.archives = model.archives
            }
        }
        .defaultSize(width: 1110, height: 755)
        .commands {
            CommandGroup(after: .appSettings) {
                DeskLanguagePicker(language: $language)
            }
        }
        MenuBarExtra("Matter Desk", systemImage: "dot.radiowaves.left.and.right") {
            DeskMenu(model: model, recording: model.recording, archives: model.archives)
                .deskLanguage(language)
        }
    }
}

private struct DeskMenu: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ObservedObject var recording: ArchiveRecording
    @ObservedObject var archives: ArchiveCenter
    @Environment(\.openWindow) private var openWindow

    private func show(_ page: DeskPage) {
        model.selected = page
        openWindow(id: "main")
        NSApp.activate()
    }

    var body: some View {
        Button(ui.openDesk) { show(.overview) }
        Button(model.stability.current?.state == .running ? ui.viewTestProgress : ui.lab) { show(DeskPage.lab) }
        Button(recording.active ? ui.viewRecording : ui.replay) { show(.replay) }
        Button(archives.active ? ui.recordingMenu(archives.runningCount) : ui.archives) { show(.archives) }
        Divider()
        ForEach(model.records) { record in
            Button {
                show(.device(record.id))
            } label: {
                let device = model.devices[record.id]
                let status = model.reachable(record.id) ? device?.summary(in: ui) ?? ui.online : ui.pending
                Label("\(model.title(record, in: ui))   \(status)", systemImage: device?.symbol ?? "sensor")
            }
        }
        Divider()
        Button(ui.quitDesk) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

private struct Dashboard: View {
    @Binding var ui: DeskLanguage
    @ObservedObject var model: DeskModel
    @ViewState private var search = ""

    private var filtered: [DeviceRecord] {
        model.records.filter { record in
            let fields = [model.title(record, in: ui), record.room, model.devices[record.id]?.product]
            return search.isEmpty || fields.compactMap { $0 }.joined(separator: " ").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selected) {
                Label(ui.overview, systemImage: "square.grid.2x2").tag(DeskPage.overview)
                HStack {
                    Label(ui.lab, systemImage: "waveform.path.ecg.rectangle")
                    if model.stability.current?.state == .running {
                        Spacer()
                        Text(ui.sampling).font(.caption).foregroundStyle(.secondary)
                    }
                }.tag(DeskPage.lab)
                Label(ui.replay, systemImage: "clock.arrow.circlepath").tag(DeskPage.replay)
                ArchiveCenterLabel(archives: model.archives).tag(DeskPage.archives)
                Label(ui.operations, systemImage: "list.bullet.rectangle").tag(DeskPage.operations)
                Section(ui.localDevices) {
                    ForEach(filtered) { record in
                        HStack {
                            Label(model.title(record, in: ui), systemImage: model.devices[record.id]?.symbol ?? "sensor")
                                .lineLimit(1)
                            Spacer()
                            StatusDot(online: model.reachable(record.id))
                        }.tag(DeskPage.device(record.id)).padding(.vertical, 3)
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: ui.searchPrompt)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    Divider()
                    DeskLanguagePicker(language: $ui)
                    Label(model.ready ? ui.mcpReady : ui.mcpConnecting,
                          systemImage: model.ready ? "checkmark.circle.fill" : "circle.dotted")
                        .foregroundStyle(.primary, model.ready ? Color.green : Color.secondary)
                        .font(.callout)
                }
                .padding([.horizontal, .bottom])
            }
            .navigationSplitViewColumnWidth(min: 195, ideal: 230, max: 310)
        } detail: {
            Group {
                if let failure = model.startupFailure {
                    ContentUnavailableView {
                        Label(ui.startupFailed, systemImage: "exclamationmark.triangle")
                    } description: { Text(failure.render(ui)) } actions: {
                        Button(ui.retry) { Task { await model.start() } }
                    }
                } else if !model.ready {
                    ProgressView(ui.starting)
                } else if model.selected == DeskPage.lab {
                    LabView(model: model)
                } else if model.selected == DeskPage.replay {
                    ReplayDashboard(model: model, workspace: model.replay)
                } else if model.selected == DeskPage.archives {
                    ArchiveCenterView(model: model, center: model.archives, workspace: model.replay)
                } else if model.selected == DeskPage.operations {
                    OperationsView(model: model)
                } else if case .device(let id) = model.selected, let record = model.records.first(where: { $0.id == id }) {
                    DeviceDetail(model: model, record: record).id(record.id)
                } else if model.records.isEmpty {
                    ContentUnavailableView {
                        Label(ui.firstDevice, systemImage: "sensor.tag.radiowaves.forward")
                    } description: {
                        Text(ui.sharingHelp)
                    } actions: {
                        Button(ui.addDevice) { model.pairing = true }.buttonStyle(.borderedProminent)
                    }
                } else {
                    Overview(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle("Matter Desk")
        }
        .frame(minWidth: 855, minHeight: 560)
        .toolbar {
            if !model.loading.isEmpty { ProgressView().controlSize(.small) }
            Button(ui.refresh, systemImage: "arrow.clockwise") {
                Task { await model.reload() }
            }.keyboardShortcut("r").disabled(!model.ready || !model.loading.isEmpty)
            Button(ui.inspectDiagnostics, systemImage: "doc.text.magnifyingglass") { model.importDiagnostics(in: ui) }
                .keyboardShortcut("o")
            Button(ui.addDevice, systemImage: "plus") { model.pairing = true }
                .keyboardShortcut("n").disabled(!model.ready)
        }
        // Keep the menu-bar model and MCP subscriptions current with the window closed.
        .onAppear { Task { await model.start() } }
        .sheet(isPresented: $model.pairing) {
            PairingSheet { id in
                Task { await model.reload(); model.selected = .device(id) }
            }
        }
        .sheet(item: $model.offline) { snapshot in OfflinePanel(model: model, snapshot: snapshot) }
        .sheet(item: $model.editing) { record in
            DevicePreferences(model: model, record: record)
        }
        .alert("Matter Desk", isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })) {
            Button(ui.ok) { model.alert = nil }
        } message: { Text(model.alert?.render(ui) ?? "") }
    }
}
