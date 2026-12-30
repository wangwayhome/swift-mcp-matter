import Foundation

/// Reports from CLI clients and the local window share this bounded history.
/// It never stores onboarding material and lasts only for the controller's lifetime.
struct VerificationHistory: Sendable {
    static let capacity = 10
    private(set) var revision: UInt64 = 0
    private(set) var entries: [UInt64: [VerificationReport]] = [:]

    mutating func add(_ report: VerificationReport) {
        var list = entries[report.nodeID] ?? []
        list.insert(report, at: 0)
        entries[report.nodeID] = Array(list.prefix(Self.capacity))
        revision &+= 1
    }

    mutating func remove(_ id: UInt64) {
        if entries.removeValue(forKey: id) != nil { revision &+= 1 }
    }
}

extension MatterController {
    func reportChanges(since revision: UInt64) -> VerificationHistory? {
        history.revision == revision ? nil : history
    }
}
