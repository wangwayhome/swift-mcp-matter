import SwiftUI

struct ReplayDashboard: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let problem = workspace.problem {
                        Label(problem.render(ui), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !model.records.isEmpty { WatchOverviewPanel(model: model, workspace: workspace) }
                    RecordingPanel(model: model, workspace: workspace, recording: model.recording)
                    if let snapshot = workspace.snapshot {
                        ReplayInspector(model: model, workspace: workspace, snapshot: snapshot)
                    } else {
                        ContentUnavailableView(ui.chooseReplay, systemImage: "clock.arrow.circlepath",
                            description: Text(ui.replayHelp))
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
        ViewThatFits(in: .horizontal) {
            HStack { heading; Spacer(); fileActions }
            VStack(alignment: .leading, spacing: 12) { heading; fileActions }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        HStack {
            Text(ui.replay).font(.largeTitle.bold())
            if workspace.busy { ProgressView().controlSize(.small) }
        }
    }

    private var fileActions: some View {
        HStack(spacing: 12) {
            Button(ui.openReplay, systemImage: "folder") { workspace.importTrace(in: ui) }.disabled(workspace.busy)
            Button(ui.openArchive, systemImage: "archivebox") { workspace.importArchive(in: ui) }.disabled(workspace.busy)
            Menu(ui.export, systemImage: "square.and.arrow.up") {
                if !model.records.isEmpty {
                    Button(ui.exportSubscriptions) {
                        export("matter-watches.json") { try MatterJSON.stringify(model.overview().json()) }
                    }
                }
                if let snapshot = workspace.snapshot {
                    Button(workspace.archive == nil ? ui.activityHTML : ui.archiveHTML) {
                        workspace.exportActivity { model.export(name: "matter-activity.html", text: $0) }
                    }
                    Button(ui.replayJSON) {
                        export("matter-trace.json") { try snapshot.trace.text }
                    }
                    Button(ui.replaySummary) {
                        export("matter-trace-summary.json") { try MatterJSON.stringify(snapshot.trace.summary) }
                    }
                }
                if !workspace.selections.isEmpty {
                    Divider()
                    Button(ui.combinedHTML(workspace.selections.count)) {
                        workspace.exportHTML(combined: true) { model.export(name: "matter-combined.html", text: $0) }
                    }
                }
                if let comparison = workspace.comparison {
                    Divider()
                    Button(ui.interactiveHTML) {
                        workspace.exportHTML { model.export(name: "matter-history.html", text: $0) }
                    }
                    Button(ui.comparisonMarkdown) { export("matter-history.md") { comparison.markdown } }
                    Button(ui.comparisonJSON) {
                        export("matter-history.json") { try MatterJSON.stringify(comparison.summary) }
                    }
                    Button(ui.comparisonValues) {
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
        catch { model.alert = DeskMessage(error) }
    }

}

private struct ReplayInspector: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ObservedObject var workspace: ReplayWorkspace
    let snapshot: ReplayWorkspace.Snapshot

    private var modePicker: some View {
        Picker(ui.replayMode, selection: $workspace.tab) {
            Text(ui.readings).tag(0)
            Text(ui.haHistory).tag(1)
            Text(ui.events).tag(2)
        }.labelsHidden().pickerStyle(.segmented).fixedSize()
    }

    @ViewBuilder private var channelPicker: some View {
        if workspace.tab != 2, let channel = workspace.channel {
            Picker(ui.measurement, selection: Binding(get: { channel }, set: { workspace.select($0) })) {
                ForEach(snapshot.channels) { item in Text(ui.channelLabel(item)).tag(item) }
            }.labelsHidden().frame(minWidth: 165, maxWidth: 212).disabled(workspace.busy)
        }
    }

    var body: some View {
        Panel {
            HStack(spacing: 10) {
                Text(snapshot.title(in: ui)).font(.headline).lineLimit(1)
                Text(ui.entries(snapshot.trace.events.count)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let node = snapshot.node {
                    Button(ui.refreshSnapshot, systemImage: "arrow.clockwise") { model.freeze(node) }
                        .disabled(!model.live(node) || workspace.busy)
                }
                Button(ui.clearView) { workspace.clear() }.disabled(workspace.busy)
            }
            if let archive = workspace.archive {
                ArchiveNavigator(workspace: workspace, archive: archive, first: snapshot.trace.evicted + 1)
                    .disabled(workspace.busy)
            } else {
                Text(ui.frozen(ui.timestamp(snapshot.trace.capturedMS)))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if snapshot.trace.archiveRange != nil {
                    Text(ui.archivePart(snapshot.trace.evicted + 1, snapshot.trace.evicted + snapshot.trace.events.count))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            if snapshot.trace.unavailablePrefix > 0 && workspace.archive?.stats.volume == nil {
                Label(ui.unavailablePrefix(snapshot.trace.unavailablePrefix), systemImage: "info.circle")
                    .foregroundStyle(.orange)
            }
            if snapshot.reversed {
                Label(ui.clockReversed, systemImage: "clock.badge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            ViewThatFits(in: .horizontal) {
                HStack { modePicker; Spacer(); channelPicker }
                VStack(alignment: .leading, spacing: 10) { modePicker; channelPicker }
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
                Text(ui.noReadings).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ReplaySignals: View {
    @Environment(\.deskLanguage) private var ui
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
            Picker(ui.filter, selection: $filter) {
                Text(ui.all).tag(0)
                Text(ui.connection).tag(1)
                Text(ui.restarts).tag(2)
                Text(ui.power).tag(3)
                Text(ui.invalidEvents).tag(4)
            }.fixedSize()
            Spacer()
            Text(ui.entries(events.count)).foregroundStyle(.secondary)
        }
        Text(ui.signalCounts(counts.counterRises, counts.uptimeDrops, counts.switches))
            .font(.callout).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        if counts.counterRises + counts.counterFalls + counts.uptimeDrops > 0 {
            Label(ui.signalsHelp, systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if events.isEmpty {
            Text(ui.noSignals).foregroundStyle(.secondary)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(events.reversed()) { signal in
                        let item = signal.item
                        HStack {
                            Text("#\(item.sequence)").frame(width: 60, alignment: .leading).foregroundStyle(.secondary)
                            Text(ui.timestamp(item.timeMS)).foregroundStyle(.secondary)
                            Spacer()
                            Text(ui.signalDescription(signal))
                                .foregroundStyle(signal.kind == .online ? Color.green :
                                    ([.event, .power].contains(signal.kind) ? .primary : .orange))
                        }.monospacedDigit().accessibilityElement(children: .combine)
                    }
                }
            }.frame(height: min(260, CGFloat(events.count) * 30))
        }
    }
}
