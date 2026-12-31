import SwiftUI

struct ReplayDashboard: View {
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let problem = workspace.problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !model.records.isEmpty { WatchOverviewPanel(model: model, workspace: workspace) }
                    RecordingPanel(model: model, workspace: workspace, recording: model.recording)
                    if let snapshot = workspace.snapshot {
                        ReplayInspector(model: model, workspace: workspace, snapshot: snapshot)
                    } else {
                        ContentUnavailableView("选择设备或打开回放", systemImage: "clock.arrow.circlepath",
                            description: Text("本机订阅默认仅保留在内存。可导出回放 JSON，或主动开始连续归档。"))
                    }
                }
                .padding(22)
                .frame(width: geometry.size.width, alignment: .topLeading)
            }
        }.onAppear {
            if workspace.snapshot == nil, !workspace.busy,
               let device = model.records.first(where: { (model.health($0.id)?.retained ?? 0) > 0 }) {
                model.freeze(device.id)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("订阅回放").font(.largeTitle.bold())
            if workspace.busy { ProgressView().controlSize(.small) }
            Spacer()
            Button("打开回放…", systemImage: "folder") { workspace.importTrace() }.disabled(workspace.busy)
            Button("打开归档…", systemImage: "archivebox") { workspace.importArchive() }.disabled(workspace.busy)
            Menu("导出", systemImage: "square.and.arrow.up") {
                if !model.records.isEmpty {
                    Button("订阅统计 JSON…") {
                        export("matter-watches.json") { try MatterJSON.stringify(model.overview().json()) }
                    }
                }
                if let snapshot = workspace.snapshot {
                    Button(workspace.archive == nil ? "活动报告 HTML…" : "整份归档的活动报告 HTML…") {
                        workspace.exportActivity { model.export(name: "matter-activity.html", text: $0) }
                    }
                    Button("回放 JSON（含实际读数）…") {
                        export("matter-trace.json") { try snapshot.trace.text }
                    }
                    Button("回放摘要 JSON…") {
                        export("matter-trace-summary.json") { try MatterJSON.stringify(snapshot.trace.summary) }
                    }
                }
                if !workspace.selections.isEmpty {
                    Divider()
                    Button("联合报告 HTML（\(workspace.selections.count) 项）…") {
                        workspace.exportHTML(combined: true) { model.export(name: "matter-combined.html", text: $0) }
                    }
                }
                if let comparison = workspace.comparison {
                    Divider()
                    Button("离线交互报告 HTML…") {
                        workspace.exportHTML { model.export(name: "matter-history.html", text: $0) }
                    }
                    Button("对照摘要 Markdown…") { export("matter-history.md") { comparison.markdown } }
                    Button("对照摘要 JSON…") {
                        export("matter-history.json") { try MatterJSON.stringify(comparison.summary) }
                    }
                    Button("对照明细 JSON（含实际读数）…") {
                        export("matter-history-details.json") {
                            var data = comparison.summary
                            data["records"] = comparison.rows.map(\.json)
                            return try MatterJSON.stringify(data)
                        }
                    }
                }
            }.fixedSize().disabled(workspace.busy || (workspace.snapshot == nil && model.records.isEmpty))
        }
    }

    private func export(_ name: String, text: () throws -> String) {
        do { model.export(name: name, text: try text()) }
        catch { model.alert = error.localizedDescription }
    }

}

struct ReplayClock {
    static func short(_ ms: Int) -> String {
        let base = Date(epochMS: ms).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
        return "\(base).\(String(format: "%03d", ms % 1000))"
    }

    static func full(_ ms: Int) -> String { Date(epochMS: ms).formatted(date: .numeric, time: .omitted) + " " + short(ms) }
}

private struct ReplayInspector: View {
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace
    let snapshot: ReplayWorkspace.Snapshot

    var body: some View {
        Panel {
            HStack(spacing: 10) {
                Text(snapshot.title).font(.headline).lineLimit(1)
                Text("\(snapshot.trace.events.count) 条记录").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let node = snapshot.node {
                    Button("取最新", systemImage: "arrow.clockwise") { model.freeze(node) }
                        .disabled(!model.live(node) || workspace.busy)
                }
                Button("清除视图") { workspace.clear() }.disabled(workspace.busy)
            }
            if let archive = workspace.archive {
                ArchiveNavigator(workspace: workspace, archive: archive, first: snapshot.trace.evicted + 1)
                    .disabled(workspace.busy)
            } else {
                Text("固定于 \(ReplayClock.full(snapshot.trace.capturedMS))  ·  回放 JSON 含时间与实际读数。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if snapshot.trace.archiveRange != nil {
                    Text("归档片段 #\(snapshot.trace.evicted + 1) – #\(snapshot.trace.evicted + snapshot.trace.events.count)")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            if snapshot.trace.unavailablePrefix > 0 && workspace.archive?.stats.volume == nil {
                Label("订阅早期有 \(snapshot.trace.unavailablePrefix) 条记录已被覆盖，无法回放。", systemImage: "info.circle")
                    .foregroundStyle(.orange)
            }
            if snapshot.reversed {
                Label("记录中有时间倒退。可按序号查看事件，暂不可绘图或对照 HA。", systemImage: "clock.badge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            HStack {
                Picker("回放内容", selection: $workspace.tab) {
                    Text("读数曲线").tag(0)
                    Text("HA 历史对照").tag(1)
                    Text("连接与事件").tag(2)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                Spacer(minLength: 8)
                if workspace.tab != 2, let channel = workspace.channel {
                    Picker("测量项", selection: Binding(get: { channel }, set: { workspace.select($0) })) {
                        ForEach(snapshot.channels) { item in Text(item.label).tag(item) }
                    }.labelsHidden().frame(maxWidth: 212).disabled(workspace.busy)
                }
            }
            if workspace.tab == 2 {
                ReplaySignals(activity: snapshot.activity).id(snapshot.id)
            } else if let channel = workspace.channel, let plot = workspace.plot, !snapshot.reversed {
                if workspace.tab == 1 {
                    ReplayHistoryPanel(workspace: workspace, channel: channel)
                } else {
                    TraceChart(plot: plot, channel: channel).id("\(snapshot.id)/\(channel.id)")
                }
            } else {
                Text("暂无可用的读数。可切换到「连接与事件」查看状态。").foregroundStyle(.secondary)
            }
        }
    }
}

private struct ReplaySignals: View {
    let activity: TraceActivity
    @ViewState private var filter = 0

    private var events: [ActivitySignal] {
        switch filter {
        case 1: return activity.signals.filter { [.online, .offline, .unknown].contains($0.kind) }
        case 2: return activity.signals.filter { [.rise, .fall, .uptime].contains($0.kind) }
        case 3: return activity.signals.filter { $0.kind == .power }
        case 4: return activity.signals.filter { [.event, .invalid].contains($0.kind) }
        default: return activity.signals
        }
    }

    var body: some View {
        let counts = activity.counts
        let events = self.events
        HStack {
            Picker("筛选", selection: $filter) {
                Text("全部").tag(0)
                Text("连接").tag(1)
                Text("重启与运行时长").tag(2)
                Text("开关").tag(3)
                Text("事件与失效").tag(4)
            }.fixedSize()
            Spacer()
            Text("\(events.count) 条").foregroundStyle(.secondary)
        }
        Text("重启计数增加 \(counts.counterRises) 次 · 运行时长回退 \(counts.uptimeDrops) 次 · 开关变化 \(counts.switches) 次")
            .font(.callout).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        if counts.counterRises + counts.counterFalls + counts.uptimeDrops > 0 {
            Label("这里按本机收到的变化分别计数。多条记录可能指向同一次重启，上报时间可能晚于实际发生时间。", systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if events.isEmpty {
            Text("当前片段没有符合条件的记录。").foregroundStyle(.secondary)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(events.reversed()) { signal in
                        let item = signal.item
                        HStack {
                            Text("#\(item.sequence)").frame(width: 60, alignment: .leading).foregroundStyle(.secondary)
                            Text(ReplayClock.full(item.timeMS)).foregroundStyle(.secondary)
                            Spacer()
                            Text(signal.description)
                                .foregroundStyle(signal.kind == .online ? Color.green :
                                    ([.event, .power].contains(signal.kind) ? .primary : .orange))
                        }.monospacedDigit().accessibilityElement(children: .combine)
                    }
                }
            }.frame(height: min(260, CGFloat(events.count) * 30))
        }
    }
}
