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
                    if !model.records.isEmpty { subscriptions }
                    if let snapshot = workspace.snapshot {
                        ReplayInspector(model: model, workspace: workspace, snapshot: snapshot)
                    } else {
                        ContentUnavailableView("选择设备或打开回放", systemImage: "clock.arrow.circlepath",
                            description: Text("本机订阅在内存中保留，只有导出后才能在退出应用后继续查看。"))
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
            Menu("导出", systemImage: "square.and.arrow.up") {
                if let snapshot = workspace.snapshot {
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
            }.fixedSize().disabled(workspace.busy || workspace.snapshot == nil)
        }
    }

    private func export(_ name: String, text: () throws -> String) {
        do { model.export(name: name, text: try text()) }
        catch { model.alert = error.localizedDescription }
    }

    private var subscriptions: some View {
        Panel {
            HStack {
                Label("本机订阅", systemImage: "waveform.path.ecg").font(.headline)
                Spacer()
                Text("选择设备以固定当前记录").foregroundStyle(.secondary).font(.callout)
            }
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 3) {
                    watchRow(nil, nil).foregroundStyle(.secondary).font(.callout)
                    ForEach(model.records) { record in
                        let stats = model.health(record.id)
                        let chosen = record.id == workspace.snapshot?.node
                        Button {
                            model.freeze(record.id)
                        } label: {
                            watchRow(record, stats)
                                .background(chosen ? Color.accentColor.opacity(0.10) : .clear,
                                            in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(stats?.retained == 0 || stats == nil || workspace.busy)
                        .help("查看\(model.title(record))的订阅回放")
                    }
                }
            }
            Text("报告按收到的批次计数，值不变也可能上报。离线和恢复只按本机收到的连接状态统计。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func watchRow(_ record: DeviceRecord?, _ stats: WatchHealth?) -> some View {
        func count(_ key: KeyPath<WatchHealth, Int>, _ heading: String) -> String {
            stats.map { String($0[keyPath: key]) } ?? (record == nil ? heading : "—")
        }
        let recoveries = stats.map { "\($0.offlineEvents) / \($0.recoveries)" } ?? (record == nil ? "离线 / 恢复" : "—")
        let last = stats?.lastReportMS.map { Date(epochMS: $0).formatted(date: .omitted, time: .standard) }
        return HStack(spacing: 8) {
            HStack(spacing: 7) {
                if let record {
                    Circle().fill(stats?.state == "reachable" ? .green : (stats?.state == "unreachable" ? .orange : Color.secondary))
                        .frame(width: 8, height: 8)
                        .accessibilityLabel(stats?.state == "reachable" ? "订阅在线" : (stats?.state == "unreachable" ? "离线" : "待确认"))
                    Text(model.title(record)).fontWeight(record.id == workspace.snapshot?.node ? .semibold : .regular)
                } else { Text("设备") }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(count(\.reports, "报告")).frame(width: 60, alignment: .trailing)
            Text(count(\.changes, "值变化")).frame(width: 58, alignment: .trailing)
            Text(recoveries).frame(width: 82, alignment: .trailing)
            Text(count(\.retained, "保留")).frame(width: 58, alignment: .trailing)
            Text(last ?? (record == nil ? "最近报告" : (stats == nil ? "已暂停" : "等待上报")))
                .frame(width: 95, alignment: .trailing)
        }.monospacedDigit().lineLimit(1).padding(.horizontal, 9).padding(.vertical, 5)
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
            Text("固定于 \(ReplayClock.full(snapshot.trace.capturedMS))  ·  回放 JSON 含时间与读数，仅在导出时写入文件。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if snapshot.trace.evicted > 0 {
                Label("已覆盖 \(snapshot.trace.evicted) 条早期记录。仅分析当前保留部分。", systemImage: "info.circle")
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
                ReplaySignals(events: snapshot.signals)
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
    let events: [TraceEntry]
    var body: some View {
        if events.isEmpty {
            Text("本段未收到连接状态、设备事件或属性不可用报告。").foregroundStyle(.secondary)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(events.reversed()) { item in
                        HStack {
                            Text("#\(item.sequence)").frame(width: 60, alignment: .leading).foregroundStyle(.secondary)
                            Text(ReplayClock.full(item.timeMS)).foregroundStyle(.secondary)
                            Spacer()
                            if let state = item.state {
                                Text(["reachable": "在线", "unreachable": "离线"][state] ?? "连接未知")
                                    .foregroundStyle(state == "reachable" ? Color.green : .orange)
                            } else if let ch = item.channel {
                                Text("\(ch.label) 不可用").foregroundStyle(.orange)
                            } else if let ep = item.endpoint, let cluster = item.cluster, let event = item.event {
                                Text("EP \(ep) · 集群 \(cluster) · 事件 \(event)")
                            }
                        }.monospacedDigit().accessibilityElement(children: .combine)
                    }
                }
            }.frame(height: min(260, CGFloat(events.count) * 30))
        }
    }
}
