import SwiftUI
import Combine

@MainActor
final class DeskModel: ObservableObject {
    let controller = MatterController.shared
    let owner = UUID()
    @Published var records: [DeviceRecord] = []
    @Published var devices: [UInt64: DeviceSnapshot] = [:]
    @Published var errors: [UInt64: String] = [:]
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
    @Published var alert: String?
    @Published var startupFailure: String?
    @Published var pairing = false
    @Published var offline: HomeAssistantSnapshot?
    @Published var editing: DeviceRecord?
    @Published var settingsProblem: String?
    @Published var ready = false
    @Published var trustCount = 0
    private var watchers: [UInt64: DeviceWatch] = [:]
    private var running = false
    private var paused: Set<UInt64> = []

    func title(_ record: DeviceRecord) -> String {
        record.name ?? devices[record.id]?.name ?? "设备 #\(record.id)"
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
            startupFailure = error.localizedDescription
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
            catch { alert = error.localizedDescription }
            await syncLab()
        }
    }

    func stopLab(_ id: UUID) {
        guard !labBusy else { return }
        labBusy = true
        Task {
            defer { labBusy = false }
            do { _ = try await controller.stopStability(id: id) }
            catch { alert = error.localizedDescription }
            await syncLab()
        }
    }

    private func updateReports() async {
        guard let next = await controller.reportChanges(since: history.revision), next.revision > history.revision else { return }
        for (id, list) in next.entries {
            let previous = history.entries[id]?.first?.id
            let newReports = list.prefix { $0.id != previous }
            if let failed = newReports.first(where: { $0.restored == false }) {
                alert = "无法确认「\(failed.name)」已恢复，请立即检查灯具的实际状态。"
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
        } catch { alert = error.localizedDescription }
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
            let updated = try await controller.snapshot(id)
            guard records.contains(where: { $0.id == id }) else { return }
            devices[id] = updated
            errors[id] = nil
        } catch is CancellationError {
        } catch { errors[id] = error.localizedDescription }
    }

    func toggleWatch(_ id: UInt64) async {
        do {
            if watchers[id] != nil {
                paused.insert(id)
                await controller.unwatch(id, owner: owner)
                watchers[id] = nil
                events[id] = nil
            } else {
                watchers[id] = try await controller.watch(id, owner: owner)
                paused.remove(id)
                events[id] = watchers[id]?.current()
            }
        } catch { alert = error.localizedDescription }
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
            for event in log.events where event.id > before && event.date >= device.date {
                guard let path = event.path, event.kind == "change" || event.kind == "initial",
                      let index = device.endpoints.firstIndex(where: { $0.id == path.endpoint }) else { continue }
                device.endpoints[index].readings[event.label] = event.value
            }
            devices[id] = device
        }
    }

    func perform(_ id: UInt64, action: @escaping () async throws -> Void) {
        guard !busy.contains(id) else { return }
        busy.insert(id)
        Task {
            defer { busy.remove(id) }
            do { try await action() }
            catch { alert = error.localizedDescription }
            await refresh(id)
        }
    }

    func control(_ id: UInt64, action: @escaping () async throws -> String) {
        perform(id) {
            let result = try await action()
            struct Result: Decodable { let verified: Bool? }
            if try JSONDecoder().decode(Result.self, from: Data(result.utf8)).verified == false {
                self.alert = "设备已应答，当前回读与目标不同。请检查最新状态。"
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
        catch { alert = error.localizedDescription }
    }

    func save(_ record: DeviceRecord, name: String, room: String, readOnly: Bool, mcpAccess: MCPAccess) async {
        do {
            try await controller.customize(record.id, name: name, room: room, readOnly: readOnly, mcpAccess: mcpAccess)
            editing = nil
            records = try await controller.records()
            await refresh(record.id)
        } catch { settingsProblem = error.localizedDescription }
    }

    func export(name: String, text: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { alert = error.localizedDescription }
    }
}
