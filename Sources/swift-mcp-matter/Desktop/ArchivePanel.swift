import SwiftUI

struct RecordingPanel: View {
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace
    @ObservedObject var recording: ArchiveRecording
    @ViewState private var seconds = 3600

    var body: some View {
        if let output = recording.output {
            Panel {
                HStack {
                    Label(recording.active ? "正在归档" : "归档结果", systemImage: recording.active ? "record.circle" : "archivebox")
                        .font(.headline).foregroundStyle(recording.active ? Color.accentColor : .primary)
                    Text(recording.title).lineLimit(1)
                    Spacer()
                    if recording.stats != nil {
                        Button("查看已保存记录") { workspace.loadArchive(output) }.disabled(workspace.busy)
                    }
                    if recording.active {
                        Button(recording.stopping ? "正在保存…" : "停止归档") {
                            Task { await recording.stop() }
                        }.disabled(recording.stopping)
                    } else {
                        Button("收起") { recording.dismiss() }
                    }
                }
                if let stats = recording.stats {
                    HStack {
                        Text("已保存 \(stats.count) 条 · #\(stats.first) – #\(stats.through)").fontWeight(.medium)
                        Spacer()
                        if let deadline = recording.deadline {
                            Text("预计结束 \(deadline.formatted(date: .abbreviated, time: .shortened))")
                        } else if let end = stats.end {
                            Text(end.title).foregroundStyle([.stopped, .duration].contains(end) ? Color.secondary : .orange)
                        }
                    }.monospacedDigit()
                    if stats.skipped > 0 {
                        Label("启动归档前已有 \(stats.skipped) 条记录被覆盖。", systemImage: "info.circle")
                            .foregroundStyle(.orange)
                    }
                } else if recording.active {
                    Text("正在读取本次订阅的保留记录…").foregroundStyle(.secondary)
                }
                if let message = recording.problem {
                    Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if recording.stats != nil {
                    HStack {
                        Text(output.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([output]) }.buttonStyle(.link)
                    }.font(.callout).foregroundStyle(.secondary)
                }
            }
        } else if let snapshot = workspace.snapshot, let node = snapshot.node, model.live(node) {
            Panel {
                HStack {
                    Label("连续归档", systemImage: "archivebox").font(.headline)
                    Text(snapshot.title).lineLimit(1)
                    Spacer()
                    Picker("时长", selection: $seconds) {
                        Text("5 分钟").tag(300)
                        Text("1 小时").tag(3600)
                        Text("6 小时").tag(21_600)
                        Text("12 小时").tag(43_200)
                        Text("24 小时").tag(86_400)
                    }.fixedSize()
                    Button("开始归档…") { model.startRecording(node, seconds: seconds) }
                        .disabled(workspace.busy)
                }
                Text("先保存当前保留段，再每 15 秒追加新记录。文件含实际时间与读数。暂停该设备订阅、退出应用或达到上限时结束。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ArchiveNavigator: View {
    @ObservedObject var workspace: ReplayWorkspace
    let archive: WatchArchive
    let first: Int
    @ViewState private var position = ""
    private var stats: ArchiveStats { archive.stats }
    private var end: Int { min(stats.through, first + WatchTrace.capacity - 1) }

    nonisolated static func unsealedNote(_ bytes: Int) -> String {
        let message = "文件可能仍在写入或已中断。只显示已写完的批次。"
        return bytes > 0 ? message + "已跳过末尾 \(bytes) 字节。" : message
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("归档共 \(stats.count) 条 · #\(stats.first) – #\(stats.through)").fontWeight(.medium)
                if stats.fileCount > 1 { Text("\(stats.fileCount) 卷").foregroundStyle(.secondary) }
                Spacer()
                if let reason = stats.end {
                    Text(reason.title).foregroundStyle([.stopped, .duration, .joined].contains(reason) ? Color.secondary : .orange)
                } else if let url = workspace.archiveURL {
                    Text("尚无结束标记").foregroundStyle(.secondary)
                    Button("重新读取", systemImage: "arrow.clockwise") { workspace.loadArchive(url, refresh: true) }
                }
            }
            if let volume = stats.volume {
                Label("当前只打开了第 \(volume.index) 卷。在「归档中心」打开上层归档目录可跨卷回放。", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.orange)
            }
            if stats.end == nil {
                Label(Self.unsealedNote(archive.unfinishedBytes), systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.orange)
            }
            if let entry = workspace.snapshot?.trace.events.first, let last = workspace.snapshot?.trace.events.last {
                Text("当前片段 #\(first) – #\(end)  ·  \(ReplayClock.full(entry.timeMS)) – \(ReplayClock.full(last.timeMS))")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if stats.count > WatchTrace.capacity {
                HStack(spacing: 8) {
                    Button("最早") { workspace.showArchive(first: stats.first) }.disabled(first == stats.first)
                    Button("上一段") { workspace.showArchive(first: max(stats.first, first - WatchTrace.capacity)) }
                        .disabled(first == stats.first)
                    Button("下一段") { workspace.showArchive(first: end + 1) }.disabled(end == stats.through)
                    Button("最近") { workspace.showArchive(first: stats.through - WatchTrace.capacity + 1) }
                        .disabled(first == stats.through - WatchTrace.capacity + 1)
                    Spacer()
                    TextField("起始序号", text: $position).frame(width: 100)
                        .onSubmit { locate() }
                    Button("定位") { locate() }.disabled(!valid)
                }
                Text("曲线和事件列表每次显示最多 \(WatchTrace.capacity) 条。HA 对照和活动报告使用整份归档。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.monospacedDigit()
    }

    private var valid: Bool {
        guard let number = Int(position) else { return false }
        return (stats.first...stats.through).contains(number)
    }

    private func locate() {
        guard valid, let number = Int(position) else { return }
        workspace.showArchive(first: number)
        position = ""
    }
}
