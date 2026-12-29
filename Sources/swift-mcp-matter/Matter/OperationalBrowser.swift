import Foundation
import Network

enum OperationalBrowser {
    static func list(seconds: Double) async -> [[String: Any]] {
        let browser = NWBrowser(for: .bonjour(type: "_matter._tcp", domain: nil), using: .tcp)
        let collector = OperationalCollector()
        browser.browseResultsChangedHandler = { results, _ in
            collector.replace(with: results)
        }
        browser.start(queue: DispatchQueue(label: "dev.swift-mcp-matter.operational-browse"))
        let duration = max(1.0, min(seconds, 20.0))
        try? await Task.sleep(for: .seconds(duration))
        browser.cancel()
        return collector.snapshot()
    }
}

private final class OperationalCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var devices: [[String: Any]] = []

    func replace(with results: Set<NWBrowser.Result>) {
        let mapped: [[String: Any]] = results.compactMap { result in
            guard case let .service(name, type, domain, _) = result.endpoint else {
                return nil
            }
            return [
                "instance_name": name,
                "service_type": type,
                "domain": domain,
            ]
        }
        .sorted { ($0["instance_name"] as? String ?? "") < ($1["instance_name"] as? String ?? "") }

        lock.lock()
        devices = mapped
        lock.unlock()
    }

    func snapshot() -> [[String: Any]] {
        lock.lock()
        defer { lock.unlock() }
        return devices
    }
}
