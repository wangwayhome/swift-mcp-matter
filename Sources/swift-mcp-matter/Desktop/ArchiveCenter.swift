import SwiftUI

/// Lives with DeskModel so changing pages and closing the window do not
/// interrupt recording. Only in-memory rows know the node or display name.
@MainActor
final class ArchiveCenter: ObservableObject {
    struct Input: Sendable {
        let node: UInt64
        let sample: Int
        let title: String?
        let read: ArchiveRecorder.Source
    }

    struct Row: Identifiable {
        let node: UInt64
        let sample: Int
        let title: String?
        let folder: URL
        var id: UInt64 { node }
        var stats: ArchiveStats?
        var problem: DeskMessage?
        var stopping = false
        var running: Bool { stats?.end == nil && problem == nil }
    }

    @Published private(set) var rows = [Row]()
    @Published private(set) var group: ArchiveGroup?
    @Published private(set) var deadline: Date?
    @Published private(set) var summary: GroupSummary?
    @Published private(set) var join: ArchiveJoin?
    @Published private(set) var busy = false
    @Published private(set) var problem: DeskMessage?
    private var tasks: [UInt64: Task<Void, Never>] = [:]

    var active: Bool { !tasks.isEmpty }
    var runningCount: Int { tasks.count }
    var records: Int { rows.reduce(0) { $0 + ($1.stats?.count ?? 0) } }
    var files: Int { rows.reduce(0) { $0 + ($1.stats?.fileCount ?? 0) } }

    func start(_ inputs: [Input], at root: URL, seconds: Int, size: Int) throws {
        guard !active, Set(inputs.map(\.node)).count == inputs.count else {
            throw MatterError.invalidArgument("有正在进行的多设备归档，或选择了重复设备")
        }
        let plan = try ArchiveGroup.create(at: root, samples: inputs.map(\.sample), seconds: seconds, partSize: size)
        let sources = Dictionary(uniqueKeysWithValues: inputs.map { ($0.sample, $0) })
        group = plan
        deadline = Date().addingTimeInterval(Double(seconds))
        problem = nil
        rows = []
        for track in plan.tracks {
            guard let input = sources[track.sample] else { continue }
            let node = input.node
            rows.append(Row(node: node, sample: track.sample, title: input.title, folder: plan.directory(for: track)))
            tasks[node] = Task { [weak self] in
                do {
                    let stats = try await plan.record(track, read: input.read) { [weak self] latest in
                        await self?.update(node, stats: latest)
                    }
                    self?.update(node, stats: stats)
                } catch {
                    self?.update(node, error: (error as? MatterError).map(DeskMessage.init) ?? DeskMessage { $0.recordingFailed })
                }
                self?.tasks[node] = nil
                if self?.tasks.isEmpty == true { self?.deadline = nil }
            }
        }
    }

    private func update(_ node: UInt64, stats: ArchiveStats? = nil, error: DeskMessage? = nil) {
        guard let i = rows.firstIndex(where: { $0.node == node }) else { return }
        if let stats { rows[i].stats = stats }
        rows[i].problem = error
        if !rows[i].running { rows[i].stopping = false }
    }

    func stop(_ node: UInt64? = nil) async {
        let pending = tasks.filter { node == nil || node == $0.key }
        for (id, task) in pending {
            if let index = rows.firstIndex(where: { $0.node == id }) { rows[index].stopping = true }
            task.cancel()
        }
        for task in pending.values { await task.value }
    }

    func dismiss() {
        guard !active else { return }
        rows = []
        group = nil
        deadline = nil
    }

    func clearSummary() { if !busy { summary = nil; problem = nil } }
    func clearJoin() { if !busy { join = nil; problem = nil } }

    private func work<T: Sendable>(_ action: @escaping @Sendable () throws -> T, apply: @escaping (T) -> Void) {
        guard !busy else { return }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do {
                let result = try await Task.detached(priority: .userInitiated, operation: action).value
                apply(result)
            } catch {
                problem = (error as? MatterError).map(DeskMessage.init) ?? DeskMessage { $0.fileAccessFailed }
            }
        }
    }

    func inspect(_ root: URL) {
        guard !busy else { return }
        summary = nil
        work({ try GroupSummary(ArchiveGroup.open(root)) }) { [weak self] in self?.summary = $0 }
    }

    func exportTimeline(_ show: @escaping (String) -> Void) {
        guard let summary else { return }
        work({ try GroupReport.html(summary) }, apply: show)
    }

    func compare(_ urls: [URL]) {
        guard !busy else { return }
        join = nil
        work({ try ArchiveJoin(urls) }) { [weak self] in self?.join = $0 }
    }

    func saveJoin(_ url: URL, open: @escaping (URL) -> Void) {
        guard let join else { return }
        work({ try join.write(to: url) }) { [weak self] in
            self?.join = nil
            open(url)
        }
    }
}
