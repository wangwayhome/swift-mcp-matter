import SwiftUI
import UniformTypeIdentifiers

/// Frozen content stays independent of the continuously updating device cards.
@MainActor
final class ReplayWorkspace: ObservableObject {
    struct Snapshot: Identifiable {
        let id = UUID()
        let node: UInt64?
        let name: String?
        let fromArchive: Bool
        let trace: WatchTrace
        let channels: [TraceChannel]
        let activity: TraceActivity
        let reversed: Bool

        func title(in ui: DeskLanguage) -> String {
            if let name { return name }
            if let node { return ui.deviceFallback(node) }
            return fromArchive ? ui.continuousRecording : ui.localFile
        }
    }

    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var archive: WatchArchive?
    @Published private(set) var archiveURL: URL?
    @Published private(set) var channel: TraceChannel?
    @Published private(set) var history: HAHistoryFile?
    @Published private(set) var comparison: HistoryComparison?
    @Published private(set) var selections: [HistoryReport.Selection] = []
    @Published private(set) var busy = false
    @Published private(set) var problem: DeskMessage?
    @Published private(set) var plot: TracePlot?
    @Published private(set) var offsetPlot: TracePlot?
    @Published var entity = "" { didSet { if entity != oldValue { clearComparison() } } }
    @Published var window = 2000 { didSet { if window != oldValue { clearComparison() } } }
    @Published var tab = 0
    private var generation = UUID()
    private var pending: Task<Void, Never>?

    func set(_ trace: WatchTrace, node: UInt64?, title: String? = nil, archive: WatchArchive? = nil, source: URL? = nil) {
        let same = (node != nil && node == snapshot?.node) ||
            (archive != nil && archive?.stats.archive == self.archive?.stats.archive)
        resetTask()
        self.archive = archive
        archiveURL = source
        selections = []
        var channels = trace.orderedChannels
        if let archive {
            // A quiet channel may have reported only on a previous page.
            let visible = Set(channels)
            channels += archive.channels.filter { !visible.contains($0) }
        }
        let previous = channel
        snapshot = Snapshot(node: node, name: title, fromArchive: archive != nil, trace: trace, channels: channels,
                            activity: TraceActivity(trace.events), reversed: trace.clockReversed)
        if !same {
            history = nil
            entity = ""
            tab = 0
        }
        select(same ? previous.flatMap { channels.contains($0) ? $0 : nil } ?? channels.first : channels.first)
        if channels.isEmpty { tab = 2 }
    }

    func clear() {
        resetTask()
        archive = nil
        archiveURL = nil
        selections = []
        snapshot = nil
        select(nil)
        history = nil
        entity = ""
        tab = 0
    }

    func select(_ choice: TraceChannel?) {
        if channel != choice { entity = selections.first { $0.channel == choice }?.entity ?? "" }
        channel = choice
        clearComparison()
        if let choice, let snapshot {
            plot = TracePlot(trace: snapshot.trace, channel: choice)
        } else { plot = nil }
    }

    private func resetTask() {
        generation = UUID()
        pending?.cancel()
        pending = nil
        busy = false
        problem = nil
    }

    private func clearComparison() {
        resetTask()
        comparison = nil
        offsetPlot = nil
    }

    private func choose(_ type: UTType, title: String) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type]
        panel.title = title
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    func importTrace(in ui: DeskLanguage) {
        guard let url = choose(.json, title: ui.chooseReplayJSON) else { return }
        load({ try WatchTrace.load(url) }) { [weak self] trace in
            self?.set(trace, node: nil)
        }
    }

    func importArchive(in ui: DeskLanguage) {
        guard let url = choose(.matterLog, title: ui.chooseRecording) else { return }
        loadArchive(url)
    }

    func loadArchive(_ url: URL, refresh: Bool = false, expectedSeries: UUID? = nil) {
        let expected = refresh ? archive?.stats.archive : expectedSeries
        let previous = refresh ? archive : nil
        load({
            let file = try WatchArchive.load(url)
            guard expected == nil || expected == file.stats.archive else {
                throw DeskMessage { $0.changedSource }
            }
            if let previous, previous.stats.startedMS != file.stats.startedMS ||
                !file.events.starts(with: previous.events) {
                throw DeskMessage { $0.changedArchive }
            }
            let first = max(file.stats.first, file.stats.through - WatchTrace.capacity + 1)
            return (file, try file.slice(first: first))
        }) { [weak self] result in
            self?.set(result.1, node: nil, archive: result.0, source: url)
        }
    }

    func showArchive(first: Int) {
        guard let archive, let snapshot, !busy else { return }
        do {
            let part = try archive.slice(first: first)
            // Page only the plot and the activity list. The HA comparison is
            // tied to the entire loaded archive and remains valid.
            self.snapshot = Snapshot(node: nil, name: snapshot.name, fromArchive: true, trace: part, channels: snapshot.channels,
                                     activity: TraceActivity(part.events), reversed: part.clockReversed)
            plot = channel.map { TracePlot(trace: part, channel: $0) }
            problem = nil
        } catch { problem = DeskMessage(error) }
    }

    func importHistory(in ui: DeskLanguage) {
        guard let url = choose(.commaSeparatedText, title: ui.chooseHistoryCSV) else { return }
        loadHistory(url)
    }

    func loadHistory(_ url: URL) {
        clearComparison()
        selections = []
        history = nil
        entity = ""
        load({ try HAHistoryFile.load(url) }) { [weak self] file in
            self?.history = file
        }
    }

    func compare() {
        guard let snapshot, let channel, let history, !entity.isEmpty else { return }
        let trace = snapshot.trace, archive = archive, entity = entity, tolerance = window
        clearComparison()
        load({
            let series = try history.series(for: entity)
            let input = try archive.map(HistoryInput.init(archive:)) ?? HistoryInput(trace: trace)
            return try HistoryComparison(input: input, channel: channel, history: series, windowMS: tolerance)
        }) { [weak self] result in
            self?.comparison = result
            self?.offsetPlot = TracePlot(report: result)
        }
    }

    var currentSelection: HistoryReport.Selection? {
        guard let channel, comparison?.channel == channel, !entity.isEmpty else { return nil }
        return .init(channel: channel, entity: entity)
    }

    func addSelection() {
        guard !busy, let pair = currentSelection else { return }
        guard !selections.contains(where: { $0.entity == pair.entity && $0.channel != pair.channel }) else {
            problem = DeskMessage { $0.duplicateEntity }
            return
        }
        if let index = selections.firstIndex(where: { $0.channel == pair.channel }) {
            selections[index] = pair
        } else if selections.count < HistoryReport.maxTracks {
            selections.append(pair)
        } else {
            problem = DeskMessage { $0.selectionLimit(HistoryReport.maxTracks) }
            return
        }
        problem = nil
    }

    func removeSelection(_ item: HistoryReport.Selection) {
        selections.removeAll { $0 == item }
        problem = nil
    }

    func exportHTML(combined: Bool = false, _ show: @escaping (String) -> Void) {
        guard let snapshot, let history, !busy else { return }
        let choices = combined ? selections : [currentSelection].compactMap { $0 }
        guard !choices.isEmpty else { return }
        let trace = snapshot.trace, archive = archive, selected = window
        load({
            let input = try archive.map(HistoryInput.init(archive:)) ?? HistoryInput(trace: trace)
            return try HistoryReport.html(input: input, file: history, selections: choices, preferred: selected)
        }, apply: show)
    }

    func exportActivity(_ show: @escaping (String) -> Void) {
        guard !busy, let trace = snapshot?.trace else { return }
        let file = archive
        load({
            if let file { return try ActivityReport.html(archive: file) }
            return try ActivityReport.html(trace: trace)
        }, apply: show)
    }

    private func load<T: Sendable>(_ action: @escaping @Sendable () throws -> T, apply: @escaping (T) -> Void) {
        resetTask()
        busy = true
        let id = generation
        pending = Task {
            do {
                let task = Task.detached(priority: .userInitiated, operation: action)
                let result = try await withTaskCancellationHandler {
                    try await task.value
                } onCancel: { task.cancel() }
                guard id == generation else { return }
                pending = nil
                busy = false
                apply(result)
            } catch {
                guard id == generation else { return }
                pending = nil
                problem = DeskMessage(error)
                busy = false
            }
        }
    }
}
