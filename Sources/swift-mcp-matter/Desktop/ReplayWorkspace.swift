import SwiftUI
import UniformTypeIdentifiers

/// Frozen content stays independent of the continuously updating device cards.
@MainActor
final class ReplayWorkspace: ObservableObject {
    struct Snapshot: Identifiable {
        let id = UUID()
        let node: UInt64?
        let title: String
        let trace: WatchTrace
        let channels: [TraceChannel]
        let signals: [TraceEntry]
        let reversed: Bool
    }

    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var channel: TraceChannel?
    @Published private(set) var history: HAHistoryFile?
    @Published private(set) var comparison: HistoryComparison?
    @Published private(set) var selections: [HistoryReport.Selection] = []
    @Published private(set) var busy = false
    @Published private(set) var problem: String?
    @Published private(set) var plot: TracePlot?
    @Published private(set) var offsetPlot: TracePlot?
    @Published var entity = "" { didSet { if entity != oldValue { clearComparison() } } }
    @Published var window = 2000 { didSet { if window != oldValue { clearComparison() } } }
    @Published var tab = 0
    private var generation = UUID()
    private var pending: Task<Void, Never>?

    func set(_ trace: WatchTrace, node: UInt64?, title: String) {
        let same = node != nil && node == snapshot?.node
        resetTask()
        selections = []
        let channels = trace.orderedChannels
        let previous = channel
        snapshot = Snapshot(node: node, title: title, trace: trace, channels: channels,
                            signals: trace.signals, reversed: trace.clockReversed)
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

    func importTrace() {
        guard let url = choose(.json, title: "打开 Matter Desk 订阅回放 JSON") else { return }
        load({ try WatchTrace.load(url) }) { [weak self] trace in
            self?.set(trace, node: nil, title: "本地文件")
        }
    }

    func importHistory() {
        guard let url = choose(.commaSeparatedText, title: "选择 HA 历史页下载的 CSV") else { return }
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
        let trace = snapshot.trace, entity = entity, tolerance = window
        clearComparison()
        load({
            let series = try history.series(for: entity)
            return try HistoryComparison(trace: trace, channel: channel, history: series, windowMS: tolerance)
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
            problem = "此实体已用于另一测量项，请先移除原对应关系。"
            return
        }
        if let index = selections.firstIndex(where: { $0.channel == pair.channel }) {
            selections[index] = pair
        } else if selections.count < HistoryReport.maxTracks {
            selections.append(pair)
        } else {
            problem = "联合报告最多保留 \(HistoryReport.maxTracks) 个测量项。"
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
        let trace = snapshot.trace, selected = window
        load({
            try HistoryReport.html(trace: trace, file: history, selections: choices, preferred: selected)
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
                problem = error.localizedDescription
                busy = false
            }
        }
    }
}
