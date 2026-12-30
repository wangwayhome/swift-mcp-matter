import Darwin
import Foundation
import MCP

/// The GUI owns the fabric. Additional stdio processes can forward messages to
/// their own MCP sessions over this user-only Unix socket. No TCP listener.
final class LocalBridge {
    private let source: DispatchSourceRead
    private static let path = FabricStore.defaultRootURL().appendingPathComponent("mcp.sock").path

    private static func address(_ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let path = Self.path.utf8CString
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw MatterError.storage("本机通信路径过长")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            path.withUnsafeBytes { destination.copyBytes(from: $0) }
        }
        let count = socklen_t(address.sun_len)
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, count) }
        }
    }

    private static func verifiedPeer(_ fd: Int32) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == geteuid()
    }

    private static func transport(_ fd: Int32) -> StdioTransport {
        StdioTransport(input: .init(rawValue: fd), output: .init(rawValue: fd))
    }

    /// Only start after acquiring the controller's exclusive lease.
    init() throws {
        let listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0 else { throw MatterError.storage("无法启动本机通信") }
        do {
            var existing = stat()
            if lstat(Self.path, &existing) == 0 {
                guard existing.st_uid == geteuid(), existing.st_mode & S_IFMT == S_IFSOCK,
                      unlink(Self.path) == 0 else { throw MatterError.storage("本机通信位置已被占用") }
            }
            guard try Self.address({ bind(listener, $0, $1) }) == 0, chmod(Self.path, 0o600) == 0,
                  fcntl(listener, F_SETFD, FD_CLOEXEC) == 0, fcntl(listener, F_SETFL, O_NONBLOCK) == 0,
                  listen(listener, 8) == 0 else { throw MatterError.storage("无法监听本机通信") }
        } catch {
            close(listener)
            throw error
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: .init(label: "dev.matterdesk.clients"))
        self.source = source
        source.setEventHandler {
            let peer = accept(listener, nil, nil)
            guard peer >= 0 else { return }
            guard Self.verifiedPeer(peer), fcntl(peer, F_SETFD, FD_CLOEXEC) == 0 else { close(peer); return }
            Task {
                let transport = Self.transport(peer)
                do { try await MatterMCPServer.run(transport: transport) }
                catch { Log.error("本机客户端会话结束") }
                await transport.disconnect()
                close(peer)
            }
        }
        source.setCancelHandler { close(listener) }
        source.resume()
    }

    deinit {
        source.cancel()
        unlink(Self.path)
    }

    private static func desktopSocket() throws -> Int32? {
        var item = stat()
        guard lstat(path, &item) == 0, item.st_uid == geteuid(), item.st_mode & S_IFMT == S_IFSOCK else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw MatterError.storage("无法连接本机控制器") }
        var connected = false
        defer { if !connected { close(fd) } }
        guard try address({ Darwin.connect(fd, $0, $1) }) == 0 else {
            if errno == ECONNREFUSED || errno == ENOENT { return nil }
            throw MatterError.storage("连接 Matter Desk 失败")
        }
        guard verifiedPeer(fd) else { throw MatterError.security("本机服务的用户不匹配") }
        connected = true
        return fd
    }

    /// Local capture must never start a fresh standalone fabric as a fallback.
    static func withDesktop<T: Sendable>(_ action: (Client) async throws -> T) async throws -> T {
        guard let fd = try desktopSocket() else { throw MatterError.invalidArgument("请先启动 Matter Desk 桌面应用") }
        defer { close(fd) }
        let client = Client(name: "matter-desk-recorder", version: AppVersion.current)
        do {
            _ = try await client.connect(transport: transport(fd))
            let result = try await action(client)
            await client.disconnect()
            return result
        } catch {
            await client.disconnect()
            throw error
        }
    }

    static func forwardIfAvailable() async throws -> Bool {
        guard let fd = try desktopSocket() else { return false }
        defer { close(fd) }
        let terminal = StdioTransport()
        let local = transport(fd)
        try await terminal.connect()
        do {
            try await local.connect()
            try await withThrowingTaskGroup(of: Void.self) { group in
                for (input, output) in [(terminal, local), (local, terminal)] {
                    group.addTask {
                        for try await data in await input.receive() { try await output.send(data) }
                    }
                }
                defer { group.cancelAll() }
                _ = try await group.next()
            }
        } catch {
            await terminal.disconnect()
            await local.disconnect()
            throw error
        }
        await terminal.disconnect()
        await local.disconnect()
        return true
    }
}
