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

    var body: some Scene {
        Window("Matter Desk", id: "main") {
            Dashboard(model: model).onAppear {
                delegate.recording = model.recording
                delegate.archives = model.archives
            }
        }
            .defaultSize(width: 1110, height: 755)
        MenuBarExtra("Matter Desk", systemImage: "dot.radiowaves.left.and.right") {
            DeskMenu(model: model, recording: model.recording, archives: model.archives)
        }
    }
}

private struct DeskMenu: View {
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
        Button("打开 Matter Desk") { show(.overview) }
        Button(model.stability.current?.state == .running ? "查看稳定性进度" : "验收中心") { show(DeskPage.lab) }
        Button(recording.active ? "查看正在进行的归档" : "订阅回放") { show(.replay) }
        Button(archives.active ? "归档中心 · \(archives.runningCount) 台录制中" : "归档中心") { show(.archives) }
        Divider()
        ForEach(model.records) { record in
            Button {
                show(.device(record.id))
            } label: {
                let device = model.devices[record.id]
                let status = model.reachable(record.id) ? device?.summary ?? "在线" : "待确认"
                Label("\(model.title(record))   \(status)", systemImage: device?.symbol ?? "sensor")
            }
        }
        Divider()
        Button("退出 Matter Desk") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

private struct Dashboard: View {
    @ObservedObject var model: DeskModel
    @ViewState private var search = ""

    private var filtered: [DeviceRecord] {
        model.records.filter { record in
            let fields = [model.title(record), record.room, model.devices[record.id]?.product]
            return search.isEmpty || fields.compactMap { $0 }.joined(separator: " ").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selected) {
                Label("设备总览", systemImage: "square.grid.2x2").tag(DeskPage.overview)
                HStack {
                    Label("验收中心", systemImage: "waveform.path.ecg.rectangle")
                    if model.stability.current?.state == .running {
                        Spacer()
                        Text("采样中").font(.caption).foregroundStyle(.secondary)
                    }
                }.tag(DeskPage.lab)
                Label("订阅回放", systemImage: "clock.arrow.circlepath").tag(DeskPage.replay)
                ArchiveCenterLabel(archives: model.archives).tag(DeskPage.archives)
                Label("MCP 调用记录", systemImage: "list.bullet.rectangle").tag(DeskPage.operations)
                Section("本机设备") {
                    ForEach(filtered) { record in
                        HStack {
                            Label(model.title(record), systemImage: model.devices[record.id]?.symbol ?? "sensor")
                                .lineLimit(1)
                            Spacer()
                            StatusDot(online: model.reachable(record.id))
                        }.tag(DeskPage.device(record.id)).padding(.vertical, 3)
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "搜索名称、房间或型号")
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Image(systemName: model.ready ? "checkmark.circle.fill" : "circle.dotted")
                        .foregroundStyle(model.ready ? Color.green : Color.secondary)
                    Text(model.ready ? "本机 MCP 已就绪" : "正在连接本机控制器").font(.callout)
                    Spacer()
                }.padding()
            }
            .navigationSplitViewColumnWidth(min: 195, ideal: 230, max: 310)
        } detail: {
            Group {
                if let failure = model.startupFailure {
                    ContentUnavailableView {
                        Label("无法启动控制器", systemImage: "exclamationmark.triangle")
                    } description: { Text(failure) } actions: {
                        Button("重试") { Task { await model.start() } }
                    }
                } else if !model.ready {
                    ProgressView("正在启动 Matter…")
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
                        Label("连接第一台设备", systemImage: "sensor.tag.radiowaves.forward")
                    } description: {
                        Text("在 Home Assistant 打开设备页，选择「共享设备」，然后输入临时配对码。")
                    } actions: {
                        Button("添加设备") { model.pairing = true }.buttonStyle(.borderedProminent)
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
            Button("刷新设备", systemImage: "arrow.clockwise") {
                Task { await model.reload() }
            }.keyboardShortcut("r").disabled(!model.ready || !model.loading.isEmpty)
            Button("分析 HA 诊断文件", systemImage: "doc.text.magnifyingglass") { model.importDiagnostics() }
                .keyboardShortcut("o")
            Button("添加设备", systemImage: "plus") { model.pairing = true }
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
            Button("好") { model.alert = nil }
        } message: { Text(model.alert ?? "") }
    }
}
