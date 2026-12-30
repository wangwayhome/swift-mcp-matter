import Foundation
import Matter

struct WatchEvent: Identifiable, Sendable {
    let id: Int
    let date: Date
    let kind: String
    let path: AttributeKey?
    let label: String
    let value: Reading?
    let detail: String?

    var json: [String: Any] {
        var result: [String: Any] = ["sequence": id, "time": date, "time_ms": date.epochMS, "kind": kind, "key": label]
        if let path {
            result["endpoint"] = path.endpoint
            result["cluster_id"] = path.cluster
            result[kind == "event" ? "event_id" : "attribute_id"] = path.attribute
        }
        if let value { result["value"] = value.json }
        if let detail { result["detail"] = detail }
        return result
    }
}

struct EventBuffer {
    static let capacity = 256
    private(set) var state = "unknown"
    private(set) var sequence = 0
    private(set) var events: [WatchEvent] = []
    private var latest: [AttributeKey: Reading] = [:]

    mutating func add(_ kind: String, _ label: String, path: AttributeKey? = nil,
                      value: Reading? = nil, detail: String? = nil, at date: Date = Date()) {
        sequence += 1
        events.append(.init(id: sequence, date: date, kind: kind, path: path, label: label, value: value, detail: detail))
        if events.count > Self.capacity { events.removeFirst(events.count - Self.capacity) }
    }

    mutating func updateState(_ newState: String, at date: Date = Date()) {
        guard state != newState else { return }
        state = newState
        if newState == "unreachable" { latest.removeAll() }
        add("availability", "reachability", detail: newState, at: date)
    }

    mutating func report(_ key: AttributeKey, raw: Any?, at date: Date = Date()) {
        guard let spec = MeasurementSpec.find(key) else { return }
        let value = spec.decode(raw)
        let previous = latest.updateOrRemove(value, for: key)
        guard value != previous else { return }
        add(previous == nil ? "initial" : "change", spec.key, path: key, value: value,
            detail: value == nil ? "unavailable" : nil, at: date)
    }

    func page(after: Int, limit: Int) -> [String: Any] {
        let list = events.filter { $0.id > after }.prefix(limit)
        return [
            "state": state, "next": list.last?.id ?? min(after, sequence), "latest": sequence,
            "gap": after < (events.first?.id ?? 1) - 1 || after > sequence,
            "events": list.map(\.json), "overwritten": sequence - events.count,
        ]
    }
}

private extension Dictionary {
    mutating func updateOrRemove(_ value: Value?, for key: Key) -> Value? {
        if let value { return updateValue(value, forKey: key) }
        return removeValue(forKey: key)
    }
}

/// MTRDevice manages the underlying subscription and reconnects. Only selected,
/// normalized readings and event identifiers leave the delegate. Never cache raw reports.
final class DeviceWatch: NSObject, MTRDeviceDelegate, @unchecked Sendable {
    let device: MTRDevice
    let token = UUID().uuidString
    private let lock = NSLock()
    private var journal = WatchJournal()
    private var stopped = false

    init(device: MTRDevice) { self.device = device }

    func start(queue: DispatchQueue) {
        device.add(self, queue: queue)
        self.device(device, stateChanged: device.state)
    }

    func stop() {
        lock.withLock { stopped = true }
        device.remove(self)
    }

    func current() -> EventBuffer { lock.withLock { journal.recent } }

    func health() -> WatchHealth { lock.withLock { journal.health } }

    func snapshot() -> WatchTrace { lock.withLock { journal.trace() } }

    func timeline(after: Int, through: Int?, limit: Int) throws -> TimelinePage {
        try lock.withLock {
            guard !stopped else { throw MatterError.invalidArgument("本次订阅已结束") }
            return try journal.page(after: after, through: through, limit: limit)
        }
    }

    func device(_ device: MTRDevice, stateChanged state: MTRDeviceState) {
        lock.withLock {
            guard !stopped else { return }
            journal.updateState(state == .reachable ? "reachable" : state == .unreachable ? "unreachable" : "unknown")
        }
    }

    func device(_ device: MTRDevice, receivedAttributeReport reports: [[String: Any]]) {
        lock.withLock {
            guard !stopped else { return }
            let receipt = Date()
            journal.received(at: receipt)
            for report in reports {
                guard let path = report[MTRAttributePathKey] as? MTRAttributePath else { continue }
                let key = AttributeKey(path)
                guard MeasurementSpec.find(key) != nil else { continue }
                let raw = (report[MTRDataKey] as? [String: Any]).map(MatterJSON.decodeAttributeValue)
                journal.report(key, raw: raw, at: receipt)
            }
        }
    }

    func device(_ device: MTRDevice, receivedEventReport reports: [[String: Any]]) {
        lock.withLock {
            guard !stopped else { return }
            let receipt = Date()
            journal.received(at: receipt)
            for report in reports {
                guard let path = report[MTREventPathKey] as? MTREventPath,
                      (report[MTREventIsHistoricalKey] as? NSNumber)?.boolValue != true else { continue }
                let key = AttributeKey(path.endpoint.uint16Value, path.cluster.uint32Value, path.event.uint32Value)
                journal.event(key, at: receipt)
            }
        }
    }
}

extension MatterController {
    func watch(_ id: UInt64, owner: UUID) throws -> DeviceWatch {
        guard try records().contains(where: { $0.nodeID == id }) else { throw MatterError.deviceNotFound(id) }
        let watch: DeviceWatch
        if let existing = watches[id] {
            watch = existing
        } else {
            let device = MTRDevice(nodeID: NSNumber(value: id), controller: try requireController())
            watch = DeviceWatch(device: device)
            watches[id] = watch
            watch.start(queue: queue)
        }
        listeners[id, default: []].insert(owner)
        return watch
    }

    func unwatch(_ id: UInt64, owner: UUID) {
        listeners[id]?.remove(owner)
        if listeners[id]?.isEmpty == true {
            listeners[id] = nil
            watches.removeValue(forKey: id)?.stop()
        }
    }

    func disconnect(_ owner: UUID) {
        for id in Array(listeners.keys) { unwatch(id, owner: owner) }
    }

    func ownedWatch(_ id: UInt64, owner: UUID, expected: String?) throws -> DeviceWatch {
        guard let watch = watches[id], listeners[id]?.contains(owner) == true else {
            throw MatterError.invalidArgument("当前会话未监听此设备，请先调用 watch_device")
        }
        guard expected == nil || expected == watch.token else {
            throw MatterError.invalidArgument("订阅已变更。请通过 watch_device 获取新 watch_id 并从头读取。")
        }
        return watch
    }

    func eventResponse(_ id: UInt64, owner: UUID, operation: String, after: Int, limit: Int, expected: String? = nil) throws -> String {
        if operation == "stop_watch" {
            unwatch(id, owner: owner)
            return try MatterJSON.stringify(["node_id": id, "watching": false] as [String: Any])
        }
        if operation == "watch_device" { _ = try watch(id, owner: owner) }
        let watch = try ownedWatch(id, owner: owner, expected: expected)
        var page = watch.current().page(after: after, limit: limit)
        page["watching"] = true
        page["watch_id"] = watch.token
        page["node_id"] = id
        return try MatterJSON.stringify(page)
    }
}
