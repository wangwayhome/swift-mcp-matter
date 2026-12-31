import SwiftUI
import UniformTypeIdentifiers

struct ArchiveCenterLabel: View {
    @ObservedObject var archives: ArchiveCenter
    var body: some View {
        HStack {
            Label("归档中心", systemImage: "archivebox")
            if archives.active {
                Spacer()
                Label("\(archives.runningCount)", systemImage: "record.circle.fill")
                    .font(.caption).foregroundStyle(.tint)
                    .accessibilityLabel("\(archives.runningCount) 台归档中")
            }
        }
    }
}

struct ArchiveCenterView: View {
    @ObservedObject var model: DeskModel
    @ObservedObject var center: ArchiveCenter
    @ObservedObject var workspace: ReplayWorkspace

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("归档中心").font(.largeTitle.bold())
                    if center.busy { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("打开目录…", systemImage: "folder") { openDirectory() }
                    Button("合并归档…", systemImage: "square.stack.3d.up") { chooseFiles() }
                }.disabled(center.busy)
                if let failure = center.problem {
                    Label(failure, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if let join = center.join { preview(join) }
                if let summary = center.summary { library(summary) }
                if let group = center.group { recording(group) }
                else { GroupSetup(model: model) }
                if center.summary == nil && center.join == nil {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("回放多设备归档", systemImage: "folder").font(.headline)
                        Text("打开含 session.json 的目录，再点设备行的「回放」。会核对并读取该设备的所有分卷，保留跨卷的连接状态和测量基准。")
                        Divider().padding(.vertical, 3)
                        Label("合并同一次订阅的重叠文件", systemImage: "square.stack.3d.up").font(.headline)
                        Text("选取 2–8 份已封存的独立 .matterlog 文件。核对重叠部分后另存新文件。重启前后、序号缺失或只有相邻记录都无法合并。")
                    }.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(24)
        }
    }

    private func replay(_ url: URL, series: UUID? = nil) {
        workspace.loadArchive(url, expectedSeries: series)
        model.selected = .replay
    }

    private func openDirectory() {
        let panel = NSOpenPanel()
        panel.title = "打开多设备归档"
        panel.message = "请选择含 session.json 的目录，将核对每台设备的分卷。"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        center.inspect(folder)
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.title = "核对重叠归档"
        panel.message = "请仅选择你能确认来自同一设备、同一次订阅的文件。归档不含设备标识。"
        panel.allowedContentTypes = [.matterLog]
        panel.allowsMultipleSelection = true
        panel.prompt = "核对"
        guard panel.runModal() == .OK else { return }
        center.compare(panel.urls)
    }

    private func preview(_ join: ArchiveJoin) -> some View {
        let stats = join.archive.stats
        return Panel {
            HStack {
                Label("核对结果", systemImage: "checkmark.circle").font(.headline)
                Spacer()
                Button("取消合并") { center.clearJoin() }
                Button("确认同源并另存…") {
                    guard let url = ArchiveRecording.chooseDestination(prefix: "joined", title: "保存合并后的归档",
                        message: "合并结果含实际时间和读数，请在本机私有目录中另存新文件。") else { return }
                    center.saveJoin(url) { replay($0) }
                }.buttonStyle(.borderedProminent).disabled(workspace.busy)
            }
            Text("\(join.inputs) 份文件 · 已核对 \(join.duplicates) 条重复记录 · 合并后 \(stats.count) 条")
                .font(.title3.weight(.medium)).monospacedDigit()
            Text("#\(stats.first) – #\(stats.through)  ·  更早缺少 \(stats.skipped) 条").monospacedDigit()
            Text("时间、序号和重叠内容一致。请确认这些文件来自同一次订阅。合并会另存含实际读数的新文件，保留所有原件。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if stats.clockWarning {
                Label("原始归档有时钟倒退，合并后仍无法对照 HA。", systemImage: "clock.badge.exclamationmark").foregroundStyle(.orange)
            }
        }.disabled(center.busy)
    }

    private func recording(_ group: ArchiveGroup) -> some View {
        Panel {
            HStack {
                Label(center.active ? "多设备归档中" : "本次归档", systemImage: center.active ? "record.circle" : "archivebox")
                    .font(.headline).foregroundStyle(center.active ? Color.accentColor : .primary)
                Spacer()
                Button("核对目录") { center.inspect(group.root) }.disabled(center.busy)
                if center.active {
                    Button("全部停止并保存") { Task { await center.stop() } }
                        .disabled(!center.rows.contains { $0.running && !$0.stopping })
                } else {
                    Button("收起") { center.dismiss() }
                }
            }
            HStack(spacing: 12) {
                Text("已保存 \(center.records) 条").font(.title3.weight(.semibold))
                Text("\(center.files) 卷").foregroundStyle(.secondary)
                Spacer()
                if let date = center.deadline {
                    Text("预计结束 \(date.formatted(date: .abbreviated, time: .shortened))").foregroundStyle(.secondary)
                }
            }.monospacedDigit()
            ForEach(center.rows) { row in
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: row.running ? "waveform" : (row.problem == nil ? "archivebox" : "exclamationmark.triangle"))
                            .foregroundStyle(row.running ? Color.accentColor : .secondary).frame(width: 18)
                        Text("\(row.sample). \(row.title)").fontWeight(.medium).lineLimit(1)
                        Spacer()
                        if let stats = row.stats { Text("\(stats.count) 条 · \(stats.fileCount) 卷").monospacedDigit() }
                        Button("回放") { replay(row.folder, series: row.stats?.archive) }.disabled(row.stats == nil || workspace.busy)
                            .accessibilityLabel("回放设备 \(row.sample)")
                        if row.running {
                            Button(row.stopping ? "保存中…" : "停止") { Task { await center.stop(row.node) } }
                                .disabled(row.stopping).accessibilityLabel("停止设备 \(row.sample) 归档")
                        }
                    }
                    if let message = row.problem {
                        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                    if let stats = row.stats { details(stats) }
                    else if row.running { Text("等待读取记录…").font(.callout).foregroundStyle(.secondary) }
                }
            }
            folderLink(group.root)
        }
    }

    private func details(_ stats: ArchiveStats) -> some View {
        HStack(spacing: 10) {
            Text("#\(stats.first) – #\(stats.through)")
            Text("值变化 \(stats.changes) 次")
            if stats.skipped > 0 { Text("更早缺少 \(stats.skipped) 条").foregroundStyle(.orange) }
            if let end = stats.end {
                Text(end.title).foregroundStyle([.duration, .stopped, .joined].contains(end) ? Color.secondary : .orange)
            }
        }.font(.callout).monospacedDigit().foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func library(_ summary: GroupSummary) -> some View {
        let group = summary.group
        return Panel {
            HStack {
                Label("目录快照", systemImage: "folder").font(.headline)
                Spacer()
                Button("重新核对", systemImage: "arrow.clockwise") { center.inspect(group.root) }
                Menu("导出", systemImage: "square.and.arrow.up") {
                    Button("多设备活动 HTML…") {
                        center.exportTimeline { model.export(name: "matter-group.html", text: $0) }
                    }
                    Button("目录摘要 JSON…") {
                        do { model.export(name: "matter-group.json", text: try MatterJSON.stringify(summary.json)) }
                        catch { model.alert = error.localizedDescription }
                    }
                }.fixedSize()
                Button("收起快照") { center.clearSummary() }
            }.disabled(center.busy)
            Text("已读取 \(summary.rows.filter { $0.stats != nil }.count) / \(summary.rows.count) 台 · 共 \(summary.records) 条")
                .font(.title3.weight(.medium)).monospacedDigit()
            ForEach(summary.rows) { row in
                Divider()
                HStack {
                    Text("设备 \(row.sample)").fontWeight(.medium)
                    if let stats = row.stats {
                        Text("\(stats.count) 条 · \(stats.fileCount) 卷 · 离线 \(stats.offlineEvents) 次").monospacedDigit()
                        Spacer()
                        Button("回放") {
                            if let track = group.tracks.first(where: { $0.sample == row.sample }) {
                                replay(group.directory(for: track), series: track.series)
                            }
                        }.disabled(workspace.busy).accessibilityLabel("回放归档设备 \(row.sample)")
                    }
                }
                if let stats = row.stats {
                    details(stats)
                    if stats.end == nil {
                        Text(ArchiveNavigator.unsealedNote(row.unfinished ?? 0))
                            .font(.callout).foregroundStyle(.orange)
                    }
                }
                if let problem = row.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }
            Text("序号来自录制当时的设备列表。这里只显示核对时的快照，回放时会重新读取文件。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            folderLink(group.root)
        }
    }

    private func folderLink(_ root: URL) -> some View {
        HStack {
            Image(systemName: "folder")
            Text(root.lastPathComponent).lineLimit(1).truncationMode(.middle)
            Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([root]) }.buttonStyle(.link)
        }.font(.callout).foregroundStyle(.secondary)
    }
}

private struct GroupSetup: View {
    @ObservedObject var model: DeskModel
    @ViewState private var chosen = Set<UInt64>()
    @ViewState private var seconds = 43_200
    @ViewState private var size = ArchiveGroup.defaultSize
    private var eligible: [UInt64] { model.records.map(\.id).filter(model.live) }
    private var all: Set<UInt64> { Set(eligible.prefix(ArchiveGroup.maxDevices)) }

    var body: some View {
        Panel {
            HStack {
                Label("多设备连续归档", systemImage: "square.stack.3d.up").font(.headline)
                Spacer()
                Text("已选 \(chosen.count) 台").foregroundStyle(.secondary).monospacedDigit()
                Button(eligible.count > ArchiveGroup.maxDevices ? "前 16 台" : "全选") { chosen = all }
                    .disabled(all.isEmpty || chosen == all)
                Button("清空") { chosen = [] }.disabled(chosen.isEmpty)
            }
            if model.records.isEmpty {
                Text("当前没有设备。可打开本机归档目录或核对已有文件。").foregroundStyle(.secondary)
            } else {
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    let health = chosen.compactMap(model.health)
                    let count = health.reduce(0) { $0 + $1.retained }
                    let volumes = health.reduce(0) { $0 + ($1.retained + size - 1) / size }
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text("当前可保存 \(count) 条").font(.title3.weight(.semibold)).foregroundStyle(.tint)
                            Text("·  预计 \(volumes) 卷").foregroundStyle(.secondary)
                            Spacer()
                            Text("已选设备的首轮记录").font(.callout).foregroundStyle(.secondary)
                        }.monospacedDigit()
                        Divider()
                        ForEach(model.records) { record in
                            let item = model.health(record.id)
                            HStack(spacing: 12) {
                                Toggle(isOn: Binding(get: { chosen.contains(record.id) }, set: { value in
                                    if value { chosen.insert(record.id) } else { chosen.remove(record.id) }
                                })) {
                                    HStack(spacing: 8) {
                                        DeviceGlyph(device: model.devices[record.id], size: 25)
                                        Text(model.title(record)).lineLimit(1)
                                        if let room = record.room, !room.isEmpty {
                                            Text(room).lineLimit(1).foregroundStyle(.secondary).font(.callout)
                                        }
                                    }
                                }.disabled(item == nil || (chosen.count >= ArchiveGroup.maxDevices && !chosen.contains(record.id)))
                                Spacer()
                                if let item {
                                    if item.evicted > 0 { Text("已覆盖 \(item.evicted) 条").foregroundStyle(.orange) }
                                    Text("\(item.retained) 条").frame(minWidth: 76, alignment: .trailing)
                                    Text("\((item.retained + size - 1) / size) 卷").frame(minWidth: 48, alignment: .trailing)
                                        .font(.callout).foregroundStyle(.secondary)
                                } else { Text("未订阅") }
                            }.monospacedDigit()
                        }
                    }
                }
                Divider()
                HStack(spacing: 14) {
                    Picker("时长", selection: $seconds) {
                        Text("仅当前").tag(0)
                        Text("5 分钟").tag(300)
                        Text("1 小时").tag(3600)
                        Text("6 小时").tag(21_600)
                        Text("12 小时").tag(43_200)
                        Text("24 小时").tag(86_400)
                        Text("48 小时").tag(172_800)
                        Text("72 小时").tag(259_200)
                    }.fixedSize()
                    Picker("每卷", selection: $size) {
                        ForEach(ArchiveGroup.sizes, id: \.self) { Text("\($0) 条").tag($0) }
                    }.fixedSize()
                    Spacer(minLength: 0)
                    Button("选择保存位置…") { model.startGroup(chosen, seconds: seconds, size: size) }
                        .buttonStyle(.borderedProminent).disabled(chosen.isEmpty)
                }
                Text(seconds == 0 ? "每台设备只保存当前保留的记录，完成后立即封存。" :
                    "先保存现有记录，再每 15 秒追加。每台最多 262,144 条或 64 MiB。可单独停止。退出应用会结束归档，重启后不会自动续录。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Label("文件含实际时间和读数，请选择本机私有目录。已覆盖的记录无法从内存补回。", systemImage: "lock")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.onAppear { chosen = all }
        .onChange(of: eligible) { old, new in
            if old.isEmpty { chosen = all } else { chosen.formIntersection(new) }
        }
    }
}
