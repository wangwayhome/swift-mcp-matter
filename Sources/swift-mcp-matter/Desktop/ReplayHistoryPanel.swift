import SwiftUI

struct ReplayHistoryPanel: View {
    @ObservedObject var workspace: ReplayWorkspace
    let channel: TraceChannel
    @ViewState private var differences = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let archive = workspace.archive {
                Label("对照使用归档中全部 \(archive.stats.count) 条记录。翻页只改变曲线和事件列表。", systemImage: "archivebox")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Button(workspace.history == nil ? "导入 HA 历史 CSV…" : "更换 CSV…", systemImage: "doc.badge.plus") {
                    workspace.importHistory()
                }
                if let history = workspace.history {
                    Picker("HA 实体", selection: $workspace.entity) {
                        Text("选择对应实体").tag("")
                        ForEach(history.entities, id: \.self) { name in Text(name).tag(name) }
                    }.lineLimit(1)
                } else {
                    Text("在 HA「历史」中选择实体，再从菜单下载数据。")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }.disabled(workspace.busy)
            if let history = workspace.history {
                HStack {
                    Picker("匹配窗口", selection: $workspace.window) {
                        ForEach(HistoryReport.windows, id: \.self) {
                            Text("± \($0) ms").tag($0)
                        }
                    }.fixedSize()
                    if !workspace.entity.isEmpty {
                        Text("\(history.count(workspace.entity)) 行").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("对照变化") { differences = false; workspace.compare() }
                        .buttonStyle(.borderedProminent).disabled(workspace.entity.isEmpty || workspace.busy)
                }.disabled(workspace.busy)
                let unit = channel.isFlag ? "on / off" : (channel.unit.isEmpty ? "Matter 原始数值" : channel.unit.trimmingCharacters(in: .whitespaces))
                Text("请确认实物与单位相同（\(unit)）。两边的变化前后值需一致，且在窗口内互相唯一。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if workspace.comparison != nil || !workspace.selections.isEmpty {
                    reportChoices.disabled(workspace.busy)
                }
            }
            if let report = workspace.comparison, let plot = workspace.offsetPlot {
                Divider()
                Text("共同区间  \(ReplayClock.full(report.start)) – \(ReplayClock.full(report.end))")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                if report.coverage.outside > 0 {
                    Label(report.coverage.note, systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 16) {
                    metric("唯一匹配", String(report.matched))
                    metric("未匹配 · 本机 / HA", "\(report.unmatchedMatter) / \(report.unmatchedHA)")
                    metric("时间差中位数", report.signedMedian.map { "\($0.formatted()) ms" } ?? "—")
                    metric("绝对值 P95", report.p95Absolute.map { "\($0.formatted()) ms" } ?? "—")
                }
                if report.unmatchedMatter + report.unmatchedHA > 0 {
                    Label("未匹配按两端分别计数。同一次变化超过窗口时，两端可能各留一条记录。", systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                Text(HistoryComparison.note).font(.callout).foregroundStyle(.secondary)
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
                Button(added ? "已加入联合报告" : (replacing ? "更新此项" : "加入联合报告"),
                       systemImage: added ? "checkmark" : "plus") {
                    workspace.addSelection()
                }.disabled(added)
            }
            if !workspace.selections.isEmpty {
                Menu("已选 \(workspace.selections.count) 项") {
                    ForEach(workspace.selections, id: \.channel) { item in
                        Button("移除 \(item.channel.label)  ·  \(item.entity)") { workspace.removeSelection(item) }
                    }
                }.fixedSize()
            }
            Text(workspace.selections.isEmpty ? "可合并多个测量项。" : "从右上角「导出」生成联合报告。")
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
                Text("变化明细 · \(rows.count)").font(.headline)
                Spacer()
                Toggle("仅未匹配", isOn: $differences)
            }
            detailRow(nil).foregroundStyle(.secondary)
            if rows.isEmpty {
                Text(result.rows.isEmpty ? "共同时间内没有可比较的状态变化。" : "当前筛选没有记录。")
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
            Text("共同时间段  \(ReplayClock.full(result.start)) – \(ReplayClock.full(result.end))")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func detailRow(_ row: HistoryMatch?) -> some View {
        HStack(spacing: 6) {
            Text(row?.matter.map(ReplayClock.short) ?? (row == nil ? "Matter" : "—"))
                .frame(width: 103, alignment: .leading)
            Text(row?.ha.map(ReplayClock.short) ?? (row == nil ? "HA" : "—"))
                .frame(width: 103, alignment: .leading)
            let values = row.map { "\(channel.text($0.before)) → \(channel.text($0.after))" } ?? "变化"
            Text(values).frame(maxWidth: .infinity, alignment: .leading).help(values)
            Text(row?.difference.map { "\($0) ms" } ?? (row == nil ? "时间差" : "—"))
                .frame(width: 75, alignment: .trailing)
            Text(row?.status.title ?? "结果")
                .foregroundStyle(row == nil || row?.status == .matched ? Color.secondary : .orange)
                .frame(width: 94, alignment: .trailing)
        }.font(.callout).monospacedDigit().lineLimit(1)
    }
}
