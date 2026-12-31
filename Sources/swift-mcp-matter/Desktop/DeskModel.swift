import SwiftUI
import Combine

@MainActor
final class DeskModel: ObservableObject {
    let controller = MatterController.shared
    let owner = UUID()
    let replay = ReplayWorkspace()
    let recording = ArchiveRecording()
    let archives = ArchiveCenter()
    @Published var records: [DeviceRecord] = []
    @Published var devices: [UInt64: DeviceSnapshot] = [:]
    @Published var errors: [UInt64: DeskMessage] = [:]
    @Published var loading: Set<UInt64> = []
    @Published var busy: Set<UInt64> = []
    @Published var capabilities: [UInt64: [Capability]] = [:]
    @Published var history = VerificationHistory()
    @Published var stability = StabilityHistory()
    @Published var baselines = BaselineLibrary()
    @Published var labBusy = false
    @Published var operations: [MCPOperation] = []
    @Published var events: [UInt64: EventBuffer] = [:]
    @Published var selected: DeskPage? = .overview
    @Published var alert: DeskMessage?
    @Published var startupFailure: DeskMessage?
    @Published var pairing = false
    @Published var offline: HomeAssistantSnapshot?
    @Published var editing: DeviceRecord?
    @Published var settingsProblem: DeskMessage?
    @Published var ready = false
    @Published var trustCount = 0
    private var watchers: [UInt64: DeviceWatch] = [:]
    private var running = false
    private var paused: Set<UInt64> = []

    // Resolve only the fallback in the display language. Keep captured names
    // unchanged when a subscription is frozen or a recording is in progress.
    private func name(_ record: DeviceRecord) -> String? {
        let snapshot = devices[record.id]
        return [record.name, snapshot?.nodeLabel, snapshot?.product].compactMap { $0 }.first { !$0.isEmpty }
    }

    func title(_ record: DeviceRecord, in ui: DeskLanguage) -> String {
        name(record) ?? ui.deviceFallback(record.id)
    }

    func start() async {
        guard !running else { return }
        running = true
        defer { running = false }
        do {
            try await controller.serveDesktopClients()
            trustCount = try ProductionTrust.load(in: FabricStore.defaultRootURL())?.paa.count ?? 0
            startupFailure = nil
            ready = true
            await syncLab()
            await reload()
            var ticks = 0
            while !Task.isCancelled {
                try await Task.sleep(for: .milliseconds(750))
                harvestEvents()
                await updateReports()
                await syncLab()
                ticks += 1
                // Notice pairing and removal performed by a concurrent MCP client.
                if ticks % 6 == 0, try await controller.records() != records { await reload() }
            }
        } catch is CancellationError {
        } catch {
            startupFailure = DeskMessage(error)
            ready = false
        }
    }

    private func syncLab() async {
        if let next = await MCPOperationLog.shared.changes(after: operations.first?.id ?? 0),
           (next.first?.id ?? 0) > (operations.first?.id ?? 0) { operations = next }
        if let next = await controller.baselineUpdates(after: baselines.revision), next.revision > baselines.revision {
            baselines = next
        }
        if let update = await controller.stabilityUpdates(after: stability.revision), update.revision > stability.revision {
            stability = update
        }
    }

    func refreshBaselines() async { await syncLab() }

    func startLab(nodes: [UInt64], rounds: Int, interval: Int) {
        guard !labBusy else { return }
        labBusy = true
        Task {
            defer { labBusy = false }
            do { _ = try await controller.startStability(nodes: nodes, rounds: rounds, interval: interval) }
            catch { alert = DeskMessage(error) }
            await syncLab()
        }
    }

    func stopLab(_ id: UUID) {
        guard !labBusy else { return }
        labBusy = true
        Task {
            defer { labBusy = false }
            do { _ = try await controller.stopStability(id: id) }
            catch { alert = DeskMessage(error) }
            await syncLab()
        }
    }

    private func updateReports() async {
        guard let next = await controller.reportChanges(since: history.revision), next.revision > history.revision else { return }
        for (id, list) in next.entries {
            let previous = history.entries[id]?.first?.id
            let newReports = list.prefix { $0.id != previous }
            if let failed = newReports.first(where: { $0.restored == false }) {
                alert = DeskMessage { [name = failed.name] in $0.restoreWarning(name) }
            }
        }
        history = next
    }

    func reload() async {
        do {
            records = try await controller.records()
            let ids = Set(records.map(\.id))
            for id in Set(watchers.keys).union(devices.keys).union(errors.keys) where !ids.contains(id) {
                paused.remove(id)
                if replay.snapshot?.node == id { replay.clear() }
                if recording.node == id { await recording.stop() }
                await archives.stop(id)
                await controller.unwatch(id, owner: owner)
                watchers[id] = nil
                events[id] = nil
                devices[id] = nil
                capabilities[id] = nil
                errors[id] = nil
            }
            if case .device(let id) = selected, !ids.contains(id) { selected = .overview }
            await withTaskGroup(of: Void.self) { group in
                for record in records { group.addTask { await self.refresh(record.id) } }
            }
        } catch { alert = DeskMessage(error) }
    }

    func refresh(_ id: UInt64) async {
        guard !loading.contains(id) else { return }
        loading.insert(id)
        defer { loading.remove(id) }
        do {
            // Register even when an initial read may fail, so a reachability
            // transition can refresh the view after the device comes back.
            if watchers[id] == nil && !paused.contains(id) {
                watchers[id] = try await controller.watch(id, owner: owner)
                events[id] = watchers[id]?.current()
            }
            var updated = try await controller.snapshot(id)
            guard records.contains(where: { $0.id == id }) else { return }
            // The UI may have harvested newer reports while the read was pending.
            if let log = watchers[id]?.current() { updated.mergeReports(log, after: 0) }
            devices[id] = updated
            errors[id] = nil
        } catch is CancellationError {
        } catch { errors[id] = DeskMessage(error) }
    }

    func toggleWatch(_ id: UInt64) async {
        do {
            if watchers[id] != nil {
                paused.insert(id)
                if recording.node == id { await recording.stop() }
                await archives.stop(id)
                await controller.unwatch(id, owner: owner)
                watchers[id] = nil
                events[id] = nil
            } else {
                watchers[id] = try await controller.watch(id, owner: owner)
                paused.remove(id)
                events[id] = watchers[id]?.current()
            }
        } catch { alert = DeskMessage(error) }
    }

    func health(_ id: UInt64) -> WatchHealth? { watchers[id]?.health() }

    func overview() -> WatchOverview {
        WatchOverview(records.compactMap { record in
            health(record.id).map { WatchOverview.Row(node: record.id, health: $0) }
        })
    }

    func startGroup(_ selection: Set<UInt64>, seconds: Int, size: Int, in ui: DeskLanguage) {
        guard !archives.active, !selection.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.title = ui.groupLocation
        panel.message = ui.groupLocationHelp
        panel.prompt = ui.startArchive
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        let inputs = records.enumerated().compactMap { offset, record -> ArchiveCenter.Input? in
            guard selection.contains(record.id), !paused.contains(record.id), let watch = watchers[record.id] else { return nil }
            return .init(node: record.id, sample: offset + 1, title: name(record)) { after, pin in
                try watch.timeline(after: after, through: pin, limit: 512)
            }
        }
        guard inputs.count == selection.count else {
            alert = DeskMessage { $0.subscriptionChanged }
            return
        }
        let root = parent.appendingPathComponent("Matter-\(Date().epochMS)", isDirectory: true)
        do { try archives.start(inputs, at: root, seconds: seconds, size: size) }
        catch { alert = DeskMessage(error) }
    }

    func startRecording(_ id: UInt64, seconds: Int, in ui: DeskLanguage) {
        guard !recording.active, let url = recording.chooseFile(in: ui) else { return }
        guard let watch = watchers[id], let record = records.first(where: { $0.id == id }) else {
            alert = DeskMessage { $0.subscriptionEnded }
            return
        }
        recording.start(node: id, title: name(record), to: url, seconds: seconds) { after, pin in
            try watch.timeline(after: after, through: pin, limit: 512)
        }
    }

    func freeze(_ id: UInt64) {
        guard let watch = watchers[id], let record = records.first(where: { $0.id == id }) else { return }
        replay.set(watch.snapshot(), node: id, title: name(record))
        selected = .replay
    }

    func live(_ id: UInt64) -> Bool { watchers[id] != nil }
    func reachable(_ id: UInt64) -> Bool {
        devices[id] != nil && errors[id] == nil && events[id]?.state != "unreachable"
    }

    var online: Int { records.filter { reachable($0.id) }.count }

    private func harvestEvents() {
        for (id, watch) in watchers {
            let log = watch.current()
            let before = events[id]?.sequence ?? 0
            guard log.sequence != before || events[id] == nil else { continue }
            let stale = !reachable(id)
            events[id] = log
            if stale && log.state == "reachable" { Task { await refresh(id) } }
            guard var device = devices[id] else { continue }
            device.mergeReports(log, after: before)
            devices[id] = device
        }
    }

    func perform(_ id: UInt64, action: @escaping () async throws -> Void) {
        guard !busy.contains(id) else { return }
        busy.insert(id)
        Task {
            defer { busy.remove(id) }
            do { try await action() }
            catch { alert = DeskMessage(error) }
            await refresh(id)
        }
    }

    func control(_ id: UInt64, action: @escaping () async throws -> String) {
        perform(id) {
            let result = try await action()
            struct Result: Decodable { let verified: Bool? }
            if try JSONDecoder().decode(Result.self, from: Data(result.utf8)).verified == false {
                self.alert = DeskMessage { $0.readbackMismatch }
            }
        }
    }

    func audit(_ id: UInt64, light: UInt16? = nil) {
        perform(id) {
            if let light {
                _ = try await self.controller.lightTest(id, endpoint: light)
            } else {
                _ = try await self.controller.audit(id, samples: 3)
            }
            await self.updateReports()
        }
    }

    func loadCapabilities(_ id: UInt64) async {
        do { capabilities[id] = try await controller.capabilities(id) }
        catch is CancellationError {}
        catch { alert = DeskMessage(error) }
    }

    func save(_ record: DeviceRecord, name: String, room: String, readOnly: Bool, mcpAccess: MCPAccess) async {
        do {
            try await controller.customize(record.id, name: name, room: room, readOnly: readOnly, mcpAccess: mcpAccess)
            editing = nil
            records = try await controller.records()
            await refresh(record.id)
        } catch { settingsProblem = DeskMessage(error) }
    }

    func export(name: String, text: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { alert = DeskMessage(error) }
    }
}

extension DeviceSnapshot {
    mutating func mergeReports(_ log: EventBuffer, after cursor: Int) {
        let cutoff = readingsRequestedAt ?? date
        for item in log.events where item.id > cursor && item.date >= cutoff {
            guard let path = item.path, item.kind == "change" || item.kind == "initial",
                  let index = endpoints.firstIndex(where: { $0.id == path.endpoint }),
                  endpoints[index].clusters.contains(path.cluster) else { continue }
            // A watch can initially replay cached values. During an explicit
            // read, an initial report may fill a missing value but not undo it.
            if item.kind == "initial", item.date < date, endpoints[index].readings[item.label] != nil { continue }
            endpoints[index].readings[item.label] = item.value
        }
    }
}
