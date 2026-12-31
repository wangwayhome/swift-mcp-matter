import SwiftUI

struct ReplayHistoryPanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var workspace: ReplayWorkspace
    let channel: TraceChannel
    @ViewState private var differences = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let archive = workspace.archive {
                Label(ui.compareWholeArchive(archive.stats.count), systemImage: "archivebox")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Button(workspace.history == nil ? ui.importHistory : ui.replaceCSV, systemImage: "doc.badge.plus") {
                    workspace.importHistory(in: ui)
                }
                if let history = workspace.history {
                    Picker(ui.haEntity, selection: $workspace.entity) {
                        Text(ui.chooseEntity).tag("")
                        ForEach(history.entities, id: \.self) { name in Text(name).tag(name) }
                    }.lineLimit(1)
                } else {
                    Text(ui.downloadHistory)
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }.disabled(workspace.busy)
            if let history = workspace.history {
                HStack {
                    Picker(ui.window, selection: $workspace.window) {
                        ForEach(HistoryReport.windows, id: \.self) {
                            Text("± \($0) ms").tag($0)
                        }
                    }.fixedSize()
                    if !workspace.entity.isEmpty {
                        Text(ui.rows(history.count(workspace.entity))).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(ui.compareChanges) { differences = false; workspace.compare() }
                        .buttonStyle(.borderedProminent).disabled(workspace.entity.isEmpty || workspace.busy)
                }.disabled(workspace.busy)
                let unit = channel.isFlag ? "on / off" : (channel.unit.isEmpty ? ui.rawValueLabel : ui.channelUnit(channel).trimmingCharacters(in: .whitespaces))
                Text(ui.matchHelp(unit))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if workspace.comparison != nil || !workspace.selections.isEmpty {
                    reportChoices.disabled(workspace.busy)
                }
            }
            if let report = workspace.comparison, let plot = workspace.offsetPlot {
                Divider()
                Text(ui.commonRange(ui.timestamp(report.start), ui.timestamp(report.end)))
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                if report.coverage.outside > 0 {
                    Label(ui.coverageNote(report.coverage), systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 16) {
                    metric(ui.matched, String(report.matched))
                    metric(ui.unmatched, "\(report.unmatchedMatter) / \(report.unmatchedHA)")
                    metric(ui.medianOffset, report.signedMedian.map { "\($0.formatted(.number.locale(ui.locale))) ms" } ?? "—")
                    metric(ui.absoluteP95, report.p95Absolute.map { "\($0.formatted(.number.locale(ui.locale))) ms" } ?? "—")
                }
                if report.unmatchedMatter + report.unmatchedHA > 0 {
                    Label(ui.unmatchedHelp, systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                Text(ui.historyNote).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TraceChart(plot: plot, channel: channel)
                    .id("\(report.start)/\(report.end)/\(report.window)/\(channel.id)")
                Divider()
                details(report)
            }
        }
    }

    private var reportChoices: some View {
        HStack(spacing: 10) {
            if let pair = workspace.currentSelection {
                let added = workspace.selections.contains(pair)
                let replacing = workspace.selections.contains { $0.channel == channel }
                Button(added ? ui.addedToReport : (replacing ? ui.replaceSelection : ui.addToReport),
                       systemImage: added ? "checkmark" : "plus") {
                    workspace.addSelection()
                }.disabled(added)
            }
            if !workspace.selections.isEmpty {
                Menu(ui.selectedCount(workspace.selections.count)) {
                    ForEach(workspace.selections, id: \.channel) { item in
                        Button(ui.removeSelection(ui.channelLabel(item.channel), item.entity)) { workspace.removeSelection(item) }
                    }
                }.fixedSize()
            }
            Text(workspace.selections.isEmpty ? ui.combineHint : ui.exportCombinedHint)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func details(_ result: HistoryComparison) -> some View {
        let rows = differences ? result.rows.filter { $0.status != .matched } : result.rows
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ui.changeDetails(rows.count)).font(.headline)
                Spacer()
                Toggle(ui.unmatchedOnly, isOn: $differences)
            }
            detailRow(nil).foregroundStyle(.secondary)
            if rows.isEmpty {
                Text(result.rows.isEmpty ? ui.noComparableChanges : ui.emptyFilter)
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(rows.reversed()) { row in
                            detailRow(row).accessibilityElement(children: .combine)
                        }
                    }
                }.id(differences).frame(height: min(235, CGFloat(rows.count) * 28))
            }
            Text(ui.commonRange(ui.timestamp(result.start), ui.timestamp(result.end)))
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func detailRow(_ row: HistoryMatch?) -> some View {
        HStack(spacing: 6) {
            Text(row?.matter.map(ui.clock) ?? (row == nil ? "Matter" : "—"))
                .frame(width: 103, alignment: .leading)
            Text(row?.ha.map(ui.clock) ?? (row == nil ? "HA" : "—"))
                .frame(width: 103, alignment: .leading)
            let values = row.map { "\(ui.traceValue(channel, $0.before)) → \(ui.traceValue(channel, $0.after))" } ?? ui.changes
            Text(values).frame(maxWidth: .infinity, alignment: .leading).help(values)
            Text(row?.difference.map { "\($0) ms" } ?? (row == nil ? ui.offset : "—"))
                .frame(width: 75, alignment: .trailing)
            Text(row.map { ui.matchStatus($0.status) } ?? ui.result)
                .foregroundStyle(row == nil || row?.status == .matched ? Color.secondary : .orange)
                .frame(width: 94, alignment: .trailing)
        }.font(.callout).monospacedDigit().lineLimit(1)
    }
}
