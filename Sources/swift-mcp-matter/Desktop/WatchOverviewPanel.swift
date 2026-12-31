import SwiftUI

struct WatchOverviewPanel: View {
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let counts = model.overview()
            let health = Dictionary(uniqueKeysWithValues: counts.rows.map { ($0.node, $0.health) })
            Panel {
                HStack {
                    Label("本机订阅", systemImage: "waveform.path.ecg").font(.headline)
                    Text("\(counts.rows.count) / \(model.records.count) 台").foregroundStyle(.secondary)
                    Spacer()
                    Text("每台保留最近 \(WatchTrace.capacity) 条").font(.callout).foregroundStyle(.secondary)
                    Button("归档中心", systemImage: "archivebox") { model.selected = .archives }
                        .help("多设备录制、打开归档目录或核对重叠文件")
                }
                HStack(spacing: 16) {
                    metric("累计记录", counts.total, .primary)
                    Divider()
                    metric("当前保留", counts.retained, .accentColor)
                    Divider()
                    metric("已覆盖", counts.evicted, counts.evicted > 0 ? .orange : .secondary)
                }.fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 2) {
                    row(nil, nil).foregroundStyle(.secondary).font(.callout)
                    ForEach(model.records) { record in
                        let stats = health[record.id]
                        let chosen = record.id == workspace.snapshot?.node
                        Button { model.freeze(record.id) } label: {
                            row(record, stats)
                                .background(chosen ? Color.accentColor.opacity(0.10) : .clear,
                                            in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(stats?.retained == 0 || stats == nil || workspace.busy)
                        .help("查看\(model.title(record))的订阅回放")
                    }
                }
                if let id = workspace.snapshot?.node, let item = health[id] {
                    HStack(spacing: 12) {
                        if let last = item.lastReportMS {
                            Text("最近报告 \(ReplayClock.short(last))")
                        }
                        Text("离线 \(item.offlineEvents) 次 · 恢复 \(item.recoveries) 次")
                        Spacer(minLength: 0)
                        if item.retained == WatchTrace.capacity {
                            Label("已写满", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                        } else if let eta = item.estimatedFullMS(at: counts.observedMS) {
                            Text("按平均变化频率，预计 \(Date(epochMS: eta).formatted(date: .abbreviated, time: .shortened)) 写满")
                        }
                    }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Text("点击设备固定回放。累计记录包括初始值、值变化、连接状态和事件。报告按批次计数，安静的设备可能长时间没有变化。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func metric(_ name: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.callout).foregroundStyle(.secondary)
            Text(value, format: .number).font(.title2.weight(.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func row(_ record: DeviceRecord?, _ stats: WatchHealth?) -> some View {
        func count(_ key: KeyPath<WatchHealth, Int>, _ heading: String) -> String {
            stats.map { String($0[keyPath: key]) } ?? (record == nil ? heading : "—")
        }
        return HStack(spacing: 8) {
            HStack(spacing: 7) {
                if let record {
                    Circle().fill(stats?.state == "reachable" ? .green : (stats?.state == "unreachable" ? .orange : Color.secondary))
                        .frame(width: 8, height: 8)
                        .accessibilityLabel(stats?.state == "reachable" ? "订阅在线" : (stats?.state == "unreachable" ? "离线" : "待确认"))
                    Text(model.title(record)).fontWeight(record.id == workspace.snapshot?.node ? .semibold : .regular)
                    if stats == nil { Text("已暂停").font(.caption).foregroundStyle(.secondary) }
                } else { Text("设备") }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(count(\.reports, "报告")).frame(width: 64, alignment: .trailing)
            Text(count(\.changes, "值变化")).frame(width: 64, alignment: .trailing)
            Text(count(\.latest, "累计")).frame(width: 64, alignment: .trailing)
            HStack(spacing: 6) {
                if let stats {
                    ProgressView(value: Double(stats.retained), total: Double(WatchTrace.capacity))
                        .tint(stats.evicted > 0 ? .orange : .accentColor).frame(width: 46)
                        .accessibilityHidden(true)
                }
                Text(count(\.retained, "保留")).frame(width: 45, alignment: .trailing)
            }.frame(width: 98, alignment: .trailing)
            Text(count(\.evicted, "已覆盖")).frame(width: 64, alignment: .trailing)
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 9).padding(.vertical, 5)
    }
}
