import Foundation

/// A snapshot of the watches a caller has joined, never a global listener list.
struct WatchOverview: Sendable {
    struct Row: Sendable {
        let node: UInt64
        let health: WatchHealth
    }
    let rows: [Row]
    let observedMS: Int

    init(_ rows: [Row], observedMS: Int = Date().epochMS) {
        self.rows = rows
        self.observedMS = observedMS
    }

    func sum(_ key: KeyPath<WatchHealth, Int>) -> Int {
        rows.reduce(0) { $0 + $1.health[keyPath: key] }
    }

    var retained: Int { sum(\.retained) }
    var evicted: Int { sum(\.evicted) }
    var total: Int { sum(\.latest) }
    var full: Int { rows.filter { $0.health.retained == WatchTrace.capacity }.count }

    func json(includeNodes: Bool = false) -> [String: Any] {
        let devices = rows.enumerated().map { index, row -> [String: Any] in
            var record = row.health.json
            if includeNodes { record["node_id"] = row.node }
            else { record["sample"] = index + 1 }
            record["estimated_full_ms"] = row.health.estimatedFullMS(at: observedMS) as Any
            return record
        }
        let counts: [String: Int] = [
            "watching": rows.count, "reachable": rows.filter { $0.health.state == "reachable" }.count,
            "unreachable": rows.filter { $0.health.state == "unreachable" }.count,
            "unknown": rows.filter { $0.health.state == "unknown" }.count,
            "latest": total, "retained": retained, "evicted": evicted, "at_capacity": full,
            "reports": sum(\.reports), "changes": sum(\.changes),
            "offline_events": sum(\.offlineEvents), "recoveries": sum(\.recoveries)
        ]
        return ["observed_ms": observedMS, "capacity_per_watch": WatchTrace.capacity,
                "totals": counts, "devices": devices]
    }
}

extension WatchHealth {
    /// Use value changes after initial reports, not all reports. No projection
    /// for quiet, disconnected, recently restarted or clock-affected watches.
    func estimatedFullMS(at now: Int) -> Int? {
        guard state == "reachable", !clockReversed, offlineEvents == 0, changes >= 100,
              changes <= latest, latest < WatchTrace.capacity, startedMS >= 0,
              now <= WatchTrace.maxTime, now >= startedMS, now - startedMS >= 60_000,
              let lastChangeMS, (startedMS...now).contains(lastChangeMS), now - lastChangeMS <= 60_000 else { return nil }
        let remaining = WatchTrace.capacity - latest
        let estimate = now + (now - startedMS) * remaining / changes
        return estimate <= WatchTrace.maxTime ? estimate : nil
    }
}

extension MatterController {
    func overview(owner: UUID) -> WatchOverview {
        WatchOverview(watches.keys.sorted().compactMap { id in
            guard listeners[id]?.contains(owner) == true, let watch = watches[id] else { return nil }
            return WatchOverview.Row(node: id, health: watch.health())
        })
    }
}
