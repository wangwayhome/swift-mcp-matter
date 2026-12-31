import Darwin
import Foundation
import MCP

/// A local client of the same read-only MCP tools shipped in Matter Desk 1.1.
/// The output path stays in this process, never in a tool invocation.
enum RecordingCommand {
    private struct Device: Decodable { let node_id: UInt64 }
    private struct Watch: Decodable { let watch_id: String }
    private struct Response: Decodable { let watch_id: String; let page: TimelinePage }

    private static func call<T: Decodable>(_ client: Client, _ tool: String,
                                           _ args: [String: Value] = [:]) async throws -> T {
        let result = try await client.callTool(name: tool, arguments: args)
        guard !result.isError, case .text(let output, _, _) = result.content.first,
              let value = try? JSONDecoder().decode(T.self, from: Data(output.utf8)) else {
            throw MatterError.invalidArgument("未能读取订阅，请确认 Matter Desk 为 1.1 或更高版本且设备仍在列表中")
        }
        return value
    }

    /// Join temporarily so this also works with a running 1.1 desktop.
    /// Closing this client releases only its own interests.
    static func summary() async throws -> String {
        try await LocalBridge.withDesktop { client in
            let devices: [Device] = try await call(client, "list_devices")
            var rows = [WatchOverview.Row]()
            for device in devices {
                let node = Value.string(String(device.node_id))
                let watch: Watch = try await call(client, "watch_device", ["node_id": node])
                let health: WatchHealth = try await call(client, "get_watch_health",
                    ["node_id": node, "watch_id": .string(watch.watch_id)])
                guard [health.latest, health.reports, health.changes, health.offlineEvents, health.recoveries]
                    .allSatisfy({ (0...Int.max / max(1, devices.count)).contains($0) }),
                      health.changes <= health.latest else { throw MatterError.invalidArgument("订阅计数无效") }
                rows.append(.init(node: device.node_id, health: health))
            }
            return try MatterJSON.stringify(WatchOverview(rows).json())
        }
    }

    static func run(_ args: [String]) async throws -> ArchiveStats {
        guard args.count == 4, let sample = Int(args[1]), sample >= 1,
              let seconds = Int(args[2]), (0...86_400).contains(seconds), !args[3].isEmpty else {
            throw MatterError.invalidArgument("用法 --record-watch 设备序号 时长秒数 新文件.matterlog")
        }
        let url = URL(fileURLWithPath: args[3])
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw MatterError.storage("请选择新的归档文件名，不会覆盖已有文件")
        }
        return try await LocalBridge.withDesktop { client in
            let devices: [Device] = try await call(client, "list_devices")
            guard sample <= devices.count else { throw MatterError.invalidArgument("设备序号超出列表") }
            let node = Value.string(String(devices[sample - 1].node_id))
            let read = try await source(client, node: node)
            Log.info("设备 \(sample) · 归档包含实际读数和时间 · 按 Ctrl-C 停止")
            let outcome = await interruptible {
                try await ArchiveRecorder.run(to: url, seconds: seconds, read: read)
            }
            _ = try? await client.callTool(name: "stop_watch", arguments: ["node_id": node])
            return try outcome.get()
        }
    }

    private static func source(_ client: Client, node: Value) async throws -> ArchiveRecorder.Source {
        let watch: Watch = try await call(client, "watch_device", ["node_id": node])
        return { after, pin in
            var fields: [String: Value] = ["node_id": node, "watch_id": .string(watch.watch_id),
                                           "after": .int(after), "limit": 512]
            if let pin { fields["through"] = .int(pin) }
            let reply: Response = try await call(client, "get_watch_timeline", fields)
            guard reply.watch_id == watch.watch_id else { throw MatterError.invalidArgument("订阅已更换") }
            return reply.page
        }
    }

    private static func interruptible<T: Sendable>(_ action: @escaping @Sendable () async throws -> T) async -> Result<T, Error> {
        let old = Darwin.signal(SIGINT, SIG_IGN)
        let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        let recorder = Task { try await action() }
        interrupt.setEventHandler { recorder.cancel() }
        interrupt.resume()
        defer {
            interrupt.cancel()
            Darwin.signal(SIGINT, old)
        }
        return await recorder.result
    }

    static func group(_ args: [String]) async throws -> GroupSummary {
        let usage = MatterError.invalidArgument("用法 --record-group 1,2,3 时长秒数 新目录 [每卷条数]")
        guard (4...5).contains(args.count), let seconds = Int(args[2]), !args[3].isEmpty,
              let size = args.count == 5 ? Int(args[4]) : ArchiveGroup.defaultSize else { throw usage }
        let samples = try args[1].split(separator: ",", omittingEmptySubsequences: false).map { raw -> Int in
            guard let sample = Int(raw) else { throw usage }
            return sample
        }
        try ArchiveGroup.validate(samples, seconds: seconds, size: size)
        let root = URL(fileURLWithPath: args[3], isDirectory: true)
        guard !FileManager.default.fileExists(atPath: root.path) else {
            throw MatterError.storage("请选择尚未使用的归档目录")
        }
        let group = try await LocalBridge.withDesktop { client in
            let devices: [Device] = try await call(client, "list_devices")
            guard samples.allSatisfy({ $0 <= devices.count }) else { throw MatterError.invalidArgument("设备序号超出列表") }
            var readers = [Int: ArchiveRecorder.Source]()
            for sample in samples {
                let node = Value.string(String(devices[sample - 1].node_id))
                readers[sample] = try await source(client, node: node)
            }
            let group = try ArchiveGroup.create(at: root, samples: samples, seconds: seconds, partSize: size)
            Log.info("\(samples.count) 台设备 · 归档包含实际读数和时间 · 按 Ctrl-C 保存并停止")
            let outcome = await interruptible { [readers] in
                await withTaskGroup(of: Void.self) { tasks in
                    for track in group.tracks {
                        guard let read = readers[track.sample] else { continue }
                        tasks.addTask {
                            do { _ = try await group.record(track, read: read) }
                            catch {
                                let reason = (error as? MatterError)?.localizedDescription ?? "未能保存完整归档"
                                Log.error("设备 \(track.sample) · \(reason)")
                            }
                        }
                    }
                }
            }
            for sample in samples {
                let node = Value.string(String(devices[sample - 1].node_id))
                _ = try? await client.callTool(name: "stop_watch", arguments: ["node_id": node])
            }
            try outcome.get()
            return group
        }
        return try GroupSummary(group)
    }
}
