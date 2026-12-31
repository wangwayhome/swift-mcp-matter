import SwiftUI

struct RecordingPanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace
    @ObservedObject var recording: ArchiveRecording
    @ViewState private var seconds = 3600

    private func recordingTitle(_ snapshot: ReplayWorkspace.Snapshot) -> some View {
        HStack {
            Label(ui.continuousRecording, systemImage: "archivebox").font(.headline)
            Text(snapshot.title(in: ui)).lineLimit(1)
        }
    }

    private func startControls(_ node: UInt64) -> some View {
        HStack {
            Picker(ui.duration, selection: $seconds) {
                Text(ui.fiveMinutes).tag(300)
                Text(ui.oneHour).tag(3600)
                Text(ui.sixHours).tag(21_600)
                Text(ui.twelveHours).tag(43_200)
                Text(ui.day).tag(86_400)
            }.fixedSize()
            Button(ui.startRecording) { model.startRecording(node, seconds: seconds, in: ui) }
                .disabled(workspace.busy)
        }
    }

    var body: some View {
        if let output = recording.output {
            Panel {
                HStack {
                    Label(recording.active ? ui.recording : ui.recordingResult, systemImage: recording.active ? "record.circle" : "archivebox")
                        .font(.headline).foregroundStyle(recording.active ? Color.accentColor : .primary)
                    Text(recording.title(in: ui)).lineLimit(1)
                    Spacer()
                    if recording.stats != nil {
                        Button(ui.viewRecordingData) { workspace.loadArchive(output) }.disabled(workspace.busy)
                    }
                    if recording.active {
                        Button(recording.stopping ? ui.saving : ui.stopRecording) {
                            Task { await recording.stop() }
                        }.disabled(recording.stopping)
                    } else {
                        Button(ui.dismiss) { recording.dismiss() }
                    }
                }
                if let stats = recording.stats {
                    HStack {
                        Text(ui.savedRange(stats.count, stats.first, stats.through)).fontWeight(.medium)
                        Spacer()
                        if let deadline = recording.deadline {
                            Text(ui.estimatedEnd(ui.date(deadline, date: .abbreviated, time: .shortened)))
                        } else if let end = stats.end {
                            Text(ui.endReason(end)).foregroundStyle([.stopped, .duration].contains(end) ? Color.secondary : .orange)
                        }
                    }.monospacedDigit()
                    if stats.skipped > 0 {
                        Label(ui.overwrittenBeforeStart(stats.skipped), systemImage: "info.circle")
                            .foregroundStyle(.orange)
                    }
                } else if recording.active {
                    Text(ui.loadingEntries).foregroundStyle(.secondary)
                }
                if let message = recording.problem {
                    Label(message.render(ui), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if recording.stats != nil {
                    HStack {
                        Text(output.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Button(ui.reveal) { NSWorkspace.shared.activateFileViewerSelecting([output]) }.buttonStyle(.link)
                    }.font(.callout).foregroundStyle(.secondary)
                }
            }
        } else if let snapshot = workspace.snapshot, let node = snapshot.node, model.live(node) {
            Panel {
                ViewThatFits(in: .horizontal) {
                    HStack { recordingTitle(snapshot); Spacer(); startControls(node) }
                    VStack(alignment: .leading, spacing: 10) { recordingTitle(snapshot); startControls(node) }
                }
                Text(ui.recordingHelp)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ArchiveNavigator: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var workspace: ReplayWorkspace
    let archive: WatchArchive
    let first: Int
    @ViewState private var position = ""
    private var stats: ArchiveStats { archive.stats }
    private var end: Int { min(stats.through, first + WatchTrace.capacity - 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ui.archiveRange(stats.count, stats.first, stats.through)).fontWeight(.medium)
                if stats.fileCount > 1 { Text(ui.parts(stats.fileCount)).foregroundStyle(.secondary) }
                Spacer()
                if let reason = stats.end {
                    Text(ui.endReason(reason)).foregroundStyle([.stopped, .duration, .joined].contains(reason) ? Color.secondary : .orange)
                } else if let url = workspace.archiveURL {
                    Text(ui.noEnd).foregroundStyle(.secondary)
                    Button(ui.reload, systemImage: "arrow.clockwise") { workspace.loadArchive(url, refresh: true) }
                }
            }
            if let volume = stats.volume {
                Label(ui.singlePart(volume.index), systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.orange)
            }
            if stats.end == nil {
                Label(ui.unsealedNote(archive.unfinishedBytes), systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.orange)
            }
            if let entry = workspace.snapshot?.trace.events.first, let last = workspace.snapshot?.trace.events.last {
                Text(ui.currentRange(first, end, ui.timestamp(entry.timeMS), ui.timestamp(last.timeMS)))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if stats.count > WatchTrace.capacity {
                HStack(spacing: 8) {
                    Button(ui.earliest) { workspace.showArchive(first: stats.first) }.disabled(first == stats.first)
                    Button(ui.previousPage) { workspace.showArchive(first: max(stats.first, first - WatchTrace.capacity)) }
                        .disabled(first == stats.first)
                    Button(ui.nextPage) { workspace.showArchive(first: end + 1) }.disabled(end == stats.through)
                    Button(ui.latest) { workspace.showArchive(first: stats.through - WatchTrace.capacity + 1) }
                        .disabled(first == stats.through - WatchTrace.capacity + 1)
                    Spacer()
                    TextField(ui.sequence, text: $position).frame(width: 100)
                        .onSubmit { locate() }
                    Button(ui.locate) { locate() }.disabled(!valid)
                }
                Text(ui.rangeHelp(WatchTrace.capacity))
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
