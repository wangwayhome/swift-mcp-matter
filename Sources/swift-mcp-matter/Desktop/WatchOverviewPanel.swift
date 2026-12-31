import SwiftUI

struct WatchOverviewPanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let counts = model.overview()
            let health = Dictionary(uniqueKeysWithValues: counts.rows.map { ($0.node, $0.health) })
            Panel {
                HStack {
                    Label(ui.localSubscriptions, systemImage: "waveform.path.ecg").font(.headline)
                    Text(ui.subscribedDevices(counts.rows.count, model.records.count)).foregroundStyle(.secondary)
                    Spacer()
                    Text(ui.retention(WatchTrace.capacity)).font(.callout).foregroundStyle(.secondary)
                    Button(ui.archives, systemImage: "archivebox") { model.selected = .archives }
                        .help(ui.archivesHelp)
                }
                HStack(spacing: 16) {
                    metric(ui.totalEntries, counts.total, .primary)
                    Divider()
                    metric(ui.retainedEntries, counts.retained, .accentColor)
                    Divider()
                    metric(ui.overwritten, counts.evicted, counts.evicted > 0 ? .orange : .secondary)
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
                        .help(ui.replayDevice(model.title(record, in: ui)))
                    }
                }
                if let id = workspace.snapshot?.node, let item = health[id] {
                    HStack(spacing: 12) {
                        if let last = item.lastReportMS {
                            Text(ui.lastReport(ui.clock(last)))
                        }
                        Text(ui.outages(item.offlineEvents, item.recoveries))
                        Spacer(minLength: 0)
                        if item.retained == WatchTrace.capacity {
                            Label(ui.bufferFull, systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                        } else if let eta = item.estimatedFullMS(at: counts.observedMS) {
                            Text(ui.estimatedFull(ui.date(Date(epochMS: eta), date: .abbreviated, time: .shortened)))
                        }
                    }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Text(ui.subscriptionsNote)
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
                        .accessibilityLabel(stats?.state == "reachable" ? ui.watchOnline : (stats?.state == "unreachable" ? ui.offline : ui.pending))
                    Text(model.title(record, in: ui)).fontWeight(record.id == workspace.snapshot?.node ? .semibold : .regular)
                    if stats == nil { Text(ui.paused).font(.caption).foregroundStyle(.secondary) }
                } else { Text(ui.device) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(count(\.reports, ui.reports)).frame(width: 64, alignment: .trailing)
            Text(count(\.changes, ui.valueChanges)).frame(width: 64, alignment: .trailing)
            Text(count(\.latest, ui.total)).frame(width: 64, alignment: .trailing)
            HStack(spacing: 6) {
                if let stats {
                    ProgressView(value: Double(stats.retained), total: Double(WatchTrace.capacity))
                        .tint(stats.evicted > 0 ? .orange : .accentColor).frame(width: 46)
                        .accessibilityHidden(true)
                }
                Text(count(\.retained, ui.retained)).frame(width: 45, alignment: .trailing)
            }.frame(width: 98, alignment: .trailing)
            Text(count(\.evicted, ui.overwritten)).frame(width: 64, alignment: .trailing)
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 9).padding(.vertical, 5)
    }
}
