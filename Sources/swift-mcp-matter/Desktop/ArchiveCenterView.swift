import SwiftUI
import UniformTypeIdentifiers

struct ArchiveCenterLabel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var archives: ArchiveCenter
    var body: some View {
        HStack {
            Label(ui.archives, systemImage: "archivebox")
            if archives.active {
                Spacer()
                Label("\(archives.runningCount)", systemImage: "record.circle.fill")
                    .font(.caption).foregroundStyle(.tint)
                    .accessibilityLabel(ui.recordingCount(archives.runningCount))
            }
        }
    }
}

struct ArchiveCenterView: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ObservedObject var center: ArchiveCenter
    @ObservedObject var workspace: ReplayWorkspace

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(ui.archives).font(.largeTitle.bold())
                    if center.busy { ProgressView().controlSize(.small) }
                    Spacer()
                    Button(ui.openDirectory, systemImage: "folder") { openDirectory() }
                    Button(ui.mergeArchives, systemImage: "square.stack.3d.up") { chooseFiles() }
                }.disabled(center.busy)
                if let failure = center.problem {
                    Label(failure.render(ui), systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if let join = center.join { preview(join) }
                if let summary = center.summary { library(summary) }
                if let group = center.group { recording(group) }
                else { GroupSetup(model: model) }
                if center.summary == nil && center.join == nil {
                    VStack(alignment: .leading, spacing: 9) {
                        Label(ui.groupReplay, systemImage: "folder").font(.headline)
                        Text(ui.groupReplayHelp)
                        Divider().padding(.vertical, 3)
                        Label(ui.mergeTitle, systemImage: "square.stack.3d.up").font(.headline)
                        Text(ui.mergeHelp)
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
        panel.title = ui.openGroup
        panel.message = ui.openGroupHelp
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        center.inspect(folder)
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.title = ui.checkOverlap
        panel.message = ui.checkOverlapHelp
        panel.allowedContentTypes = [.matterLog]
        panel.allowsMultipleSelection = true
        panel.prompt = ui.verify
        guard panel.runModal() == .OK else { return }
        center.compare(panel.urls)
    }

    private func preview(_ join: ArchiveJoin) -> some View {
        let stats = join.archive.stats
        return Panel {
            HStack {
                Label(ui.verificationResult, systemImage: "checkmark.circle").font(.headline)
                Spacer()
                Button(ui.cancelMerge) { center.clearJoin() }
                Button(ui.saveMerge) {
                    guard let url = ArchiveRecording.chooseDestination(prefix: "joined", title: ui.saveMergedTitle,
                        message: ui.saveMergedHelp) else { return }
                    center.saveJoin(url) { replay($0) }
                }.buttonStyle(.borderedProminent).disabled(workspace.busy)
            }
            Text(ui.mergeSummary(join.inputs, join.duplicates, stats.count))
                .font(.title3.weight(.medium)).monospacedDigit()
            Text(ui.missingRange(stats.first, stats.through, stats.skipped)).monospacedDigit()
            Text(ui.mergeConfirmation)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if stats.clockWarning {
                Label(ui.mergeClockWarning, systemImage: "clock.badge.exclamationmark").foregroundStyle(.orange)
            }
        }.disabled(center.busy)
    }

    private func recording(_ group: ArchiveGroup) -> some View {
        Panel {
            HStack {
                Label(center.active ? ui.groupRecording : ui.currentGroup, systemImage: center.active ? "record.circle" : "archivebox")
                    .font(.headline).foregroundStyle(center.active ? Color.accentColor : .primary)
                Spacer()
                Button(ui.checkFolder) { center.inspect(group.root) }.disabled(center.busy)
                if center.active {
                    Button(ui.stopAll) { Task { await center.stop() } }
                        .disabled(!center.rows.contains { $0.running && !$0.stopping })
                } else {
                    Button(ui.dismiss) { center.dismiss() }
                }
            }
            HStack(spacing: 12) {
                Text(ui.savedCount(center.records)).font(.title3.weight(.semibold))
                Text(ui.parts(center.files)).foregroundStyle(.secondary)
                Spacer()
                if let date = center.deadline {
                    Text(ui.estimatedEnd(ui.date(date, date: .abbreviated, time: .shortened))).foregroundStyle(.secondary)
                }
            }.monospacedDigit()
            ForEach(center.rows) { row in
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: row.running ? "waveform" : (row.problem == nil ? "archivebox" : "exclamationmark.triangle"))
                            .foregroundStyle(row.running ? Color.accentColor : .secondary).frame(width: 18)
                        Text("\(row.sample). \(row.title ?? ui.deviceFallback(row.node))").fontWeight(.medium).lineLimit(1)
                        Spacer()
                        if let stats = row.stats { Text(ui.fileCount(stats.count, stats.fileCount)).monospacedDigit() }
                        Button(ui.play) { replay(row.folder, series: row.stats?.archive) }.disabled(row.stats == nil || workspace.busy)
                            .accessibilityLabel(ui.playDevice(row.sample))
                        if row.running {
                            Button(row.stopping ? ui.saving : ui.stop) { Task { await center.stop(row.node) } }
                                .disabled(row.stopping).accessibilityLabel(ui.stopDevice(row.sample))
                        }
                    }
                    if let message = row.problem {
                        Label(message.render(ui), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                    if let stats = row.stats { details(stats) }
                    else if row.running { Text(ui.waitingForEntries).font(.callout).foregroundStyle(.secondary) }
                }
            }
            folderLink(group.root)
        }
    }

    private func details(_ stats: ArchiveStats) -> some View {
        HStack(spacing: 10) {
            Text("#\(stats.first) – #\(stats.through)")
            Text(ui.changeCount(stats.changes))
            if stats.skipped > 0 { Text(ui.missingEntries(stats.skipped)).foregroundStyle(.orange) }
            if let end = stats.end {
                Text(ui.endReason(end)).foregroundStyle([.duration, .stopped, .joined].contains(end) ? Color.secondary : .orange)
            }
        }.font(.callout).monospacedDigit().foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func library(_ summary: GroupSummary) -> some View {
        let group = summary.group
        return Panel {
            HStack {
                Label(ui.folderSnapshot, systemImage: "folder").font(.headline)
                Spacer()
                Button(ui.recheck, systemImage: "arrow.clockwise") { center.inspect(group.root) }
                Menu(ui.export, systemImage: "square.and.arrow.up") {
                    Button(ui.exportGroupHTML) {
                        center.exportTimeline { model.export(name: "matter-group.html", text: $0) }
                    }
                    Button(ui.exportGroupJSON) {
                        do { model.export(name: "matter-group.json", text: try MatterJSON.stringify(summary.json)) }
                        catch { model.alert = DeskMessage(error) }
                    }
                }.fixedSize()
                Button(ui.hideSnapshot) { center.clearSummary() }
            }.disabled(center.busy)
            Text(ui.groupCount(summary.rows.filter { $0.stats != nil }.count, summary.rows.count, summary.records))
                .font(.title3.weight(.medium)).monospacedDigit()
            ForEach(summary.rows) { row in
                Divider()
                HStack {
                    Text(ui.deviceNumber(row.sample)).fontWeight(.medium)
                    if let stats = row.stats {
                        Text(ui.groupStats(stats.count, stats.fileCount, stats.offlineEvents)).monospacedDigit()
                        Spacer()
                        Button(ui.play) {
                            if let track = group.tracks.first(where: { $0.sample == row.sample }) {
                                replay(group.directory(for: track), series: track.series)
                            }
                        }.disabled(workspace.busy).accessibilityLabel(ui.playArchivedDevice(row.sample))
                    }
                }
                if let stats = row.stats {
                    details(stats)
                    if stats.end == nil {
                        Text(ui.unsealedNote(row.unfinished ?? 0))
                            .font(.callout).foregroundStyle(.orange)
                    }
                }
                if let problem = row.problem {
                    Label(ui.diagnostic(problem), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }
            Text(ui.snapshotHelp)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            folderLink(group.root)
        }
    }

    private func folderLink(_ root: URL) -> some View {
        HStack {
            Image(systemName: "folder")
            Text(root.lastPathComponent).lineLimit(1).truncationMode(.middle)
            Button(ui.reveal) { NSWorkspace.shared.activateFileViewerSelecting([root]) }.buttonStyle(.link)
        }.font(.callout).foregroundStyle(.secondary)
    }
}

private struct GroupSetup: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ViewState private var chosen = Set<UInt64>()
    @ViewState private var seconds = 43_200
    @ViewState private var size = ArchiveGroup.defaultSize
    private var eligible: [UInt64] { model.records.map(\.id).filter(model.live) }
    private var all: Set<UInt64> { Set(eligible.prefix(ArchiveGroup.maxDevices)) }

    var body: some View {
        Panel {
            HStack {
                Label(ui.groupSetup, systemImage: "square.stack.3d.up").font(.headline)
                Spacer()
                Text(ui.selectedDevices(chosen.count)).foregroundStyle(.secondary).monospacedDigit()
                Button(eligible.count > ArchiveGroup.maxDevices ? ui.first16 : ui.selectAll) { chosen = all }
                    .disabled(all.isEmpty || chosen == all)
                Button(ui.clear) { chosen = [] }.disabled(chosen.isEmpty)
            }
            if model.records.isEmpty {
                Text(ui.emptyGroup).foregroundStyle(.secondary)
            } else {
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    let health = chosen.compactMap(model.health)
                    let count = health.reduce(0) { $0 + $1.retained }
                    let volumes = health.reduce(0) { $0 + ($1.retained + size - 1) / size }
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(ui.availableEntries(count)).font(.title3.weight(.semibold)).foregroundStyle(.tint)
                            Text(ui.estimatedFiles(volumes)).foregroundStyle(.secondary)
                            Spacer()
                            Text(ui.initialArchive).font(.callout).foregroundStyle(.secondary)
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
                                        Text(model.title(record, in: ui)).lineLimit(1)
                                        if let room = record.room, !room.isEmpty {
                                            Text(room).lineLimit(1).foregroundStyle(.secondary).font(.callout)
                                        }
                                    }
                                }.disabled(item == nil || (chosen.count >= ArchiveGroup.maxDevices && !chosen.contains(record.id)))
                                Spacer()
                                if let item {
                                    if item.evicted > 0 { Text(ui.overwrittenEntries(item.evicted)).foregroundStyle(.orange) }
                                    Text(ui.entries(item.retained)).frame(minWidth: 76, alignment: .trailing)
                                    Text(ui.parts((item.retained + size - 1) / size)).frame(minWidth: 48, alignment: .trailing)
                                        .font(.callout).foregroundStyle(.secondary)
                                } else { Text(ui.unsubscribed) }
                            }.monospacedDigit()
                        }
                    }
                }
                Divider()
                HStack(spacing: 14) {
                    Picker(ui.duration, selection: $seconds) {
                        Text(ui.snapshotOnly).tag(0)
                        Text(ui.fiveMinutes).tag(300)
                        Text(ui.oneHour).tag(3600)
                        Text(ui.sixHours).tag(21_600)
                        Text(ui.twelveHours).tag(43_200)
                        Text(ui.day).tag(86_400)
                        Text(ui.twoDays).tag(172_800)
                        Text(ui.threeDays).tag(259_200)
                    }.fixedSize()
                    Picker(ui.perPart, selection: $size) {
                        ForEach(ArchiveGroup.sizes, id: \.self) { Text(ui.entries($0)).tag($0) }
                    }.fixedSize()
                    Spacer(minLength: 0)
                    Button(ui.chooseLocation) { model.startGroup(chosen, seconds: seconds, size: size, in: ui) }
                        .buttonStyle(.borderedProminent).disabled(chosen.isEmpty)
                }
                Text(seconds == 0 ? ui.oneBatchHelp :
                    ui.continuousGroupHelp)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Label(ui.archivePrivacy, systemImage: "lock")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.onAppear { chosen = all }
        .onChange(of: eligible) { old, new in
            if old.isEmpty { chosen = all } else { chosen.formIntersection(new) }
        }
    }
}
