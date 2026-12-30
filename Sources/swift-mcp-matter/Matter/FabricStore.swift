import Foundation
import Security

struct DeviceRecord: Codable, Sendable, Identifiable, Equatable {
    var id: UInt64 { nodeID }
    var nodeID: UInt64
    var name: String?
    var commissionedAt: Date
    var attestation: String?
    var room: String?
    var readOnly: Bool?
    var mcpAccess: MCPAccess?
}

struct FabricRecord: Codable, Sendable {
    var fabricID: UInt64
    var vendorID: UInt16
    var controllerNodeID: UInt64
    var nextNodeID: UInt64
    var devices: [DeviceRecord]
}

final class FabricStore: @unchecked Sendable {
    static let testVendorID: UInt16 = 0xFFF1
    static let defaultControllerNodeID: UInt64 = 112233

    let rootURL: URL
    private let recordURL: URL
    private let lease: FileHandle
    private let lock = NSLock()
    private var record: FabricRecord

    init(rootURL: URL = FabricStore.defaultRootURL()) throws {
        self.rootURL = rootURL
        self.recordURL = rootURL.appendingPathComponent("fabric.json")
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: rootURL.path)

        let lockPath = rootURL.appendingPathComponent("controller.lock").path
        let descriptor = open(lockPath, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw MatterError.storage("无法打开控制器锁") }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            throw MatterError.storage("另一进程正在使用控制器，请先退出桌面应用或其他 MCP 客户端。")
        }
        self.lease = file
        if FileManager.default.fileExists(atPath: recordURL.path) {
            let data = try Data(contentsOf: recordURL)
            self.record = try JSONDecoder.matter.decode(FabricRecord.self, from: data)
        } else {
            guard !["ipk.bin", "root-key.bin"].contains(where: { name in
                FileManager.default.fileExists(atPath: rootURL.appendingPathComponent(name).path)
            }) else {
                throw MatterError.storage("存在控制器密钥但设备清单缺失。请从同一份本机备份恢复，已停止创建新 Fabric。")
            }
            self.record = FabricRecord(
                fabricID: UInt64.random(in: 1...UInt64.max),
                vendorID: Self.testVendorID,
                controllerNodeID: Self.defaultControllerNodeID,
                nextNodeID: 1,
                devices: []
            )
            try persistLocked()
        }
    }

    static func defaultRootURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("SwiftMCPMatter", isDirectory: true)
    }

    var snapshot: FabricRecord {
        lock.lock()
        defer { lock.unlock() }
        return record
    }

    func ipk() throws -> Data {
        try loadOrCreateSecret(named: "ipk.bin", count: 16)
    }

    func rootKeyData() throws -> Data? {
        let url = rootURL.appendingPathComponent("root-key.bin")
        guard FileManager.default.fileExists(atPath: url.path) else {
            guard snapshot.devices.isEmpty else {
                throw MatterError.storage("配对记录存在但控制器根密钥缺失，请从原备份恢复。")
            }
            return nil
        }
        return try Data(contentsOf: url)
    }

    func saveRootKeyData(_ data: Data) throws {
        let url = rootURL.appendingPathComponent("root-key.bin")
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func storageDirectory() throws -> URL {
        let url = rootURL.appendingPathComponent("storage", isDirectory: true)
        if !snapshot.devices.isEmpty && !FileManager.default.fileExists(atPath: url.path) {
            throw MatterError.storage("已配对的设备缺少控制器存储目录，请从同一份备份恢复。")
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        return url
    }

    func allocateNodeID() throws -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        var candidate = record.nextNodeID
        let used = Set(record.devices.map(\.nodeID) + [record.controllerNodeID])
        let firstReserved: UInt64 = 0xffff_fff0_0000_0000  // CHIP NodeId.h, kMaxOperationalNodeId + 1
        while candidate < firstReserved && (used.contains(candidate) || candidate == 0) { candidate += 1 }
        guard candidate < firstReserved else { throw MatterError.storage("节点号不在设备允许的范围") }
        let previous = record.nextNodeID
        record.nextNodeID = candidate + 1
        do { try persistLocked() }
        catch { record.nextNodeID = previous; throw error }
        return candidate
    }

    func rememberDevice(nodeID: UInt64, name: String?, attestation: String? = nil, readOnly: Bool = false) throws {
        lock.lock()
        defer { lock.unlock() }
        if let index = record.devices.firstIndex(where: { $0.nodeID == nodeID }) {
            if let name, !name.isEmpty {
                record.devices[index].name = name
            }
        } else {
            record.devices.append(DeviceRecord(nodeID: nodeID, name: name, commissionedAt: Date(),
                                               attestation: attestation, readOnly: readOnly,
                                               mcpAccess: readOnly ? .readOnly : .control))
        }
        try persistLocked()
    }

    func updateDevice(nodeID: UInt64, name: String, room: String, readOnly: Bool, mcpAccess: MCPAccess? = nil) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let room = room.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count <= 80, room.count <= 48 else { throw MatterError.invalidArgument("设备名称或房间名称过长") }
        lock.lock()
        defer { lock.unlock() }
        guard let i = record.devices.firstIndex(where: { $0.nodeID == nodeID }) else {
            throw MatterError.deviceNotFound(nodeID)
        }
        let previous = record.devices[i]
        record.devices[i].name = name.isEmpty ? nil : name
        record.devices[i].room = room.isEmpty ? nil : room
        record.devices[i].readOnly = readOnly
        if let mcpAccess { record.devices[i].mcpAccess = mcpAccess }
        do { try persistLocked() }
        catch { record.devices[i] = previous; throw error }
    }

    func forgetDevice(nodeID: UInt64) throws {
        lock.lock()
        defer { lock.unlock() }
        let previous = record.devices
        record.devices.removeAll { $0.nodeID == nodeID }
        do { try persistLocked() }
        catch { record.devices = previous; throw error }
    }

    func deviceName(nodeID: UInt64) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return record.devices.first(where: { $0.nodeID == nodeID })?.name
    }

    func knownNodeIDs() -> [UInt64] {
        lock.lock()
        defer { lock.unlock() }
        return record.devices.map(\.nodeID).sorted()
    }

    private func persistLocked() throws {
        let data = try JSONEncoder.matter.encode(record)
        try data.write(to: recordURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: recordURL.path)
    }

    private func loadOrCreateSecret(named: String, count: Int) throws -> Data {
        let url = rootURL.appendingPathComponent(named)
        if FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url)
            guard data.count == count else {
                throw MatterError.storage("\(named) 长度不正确")
            }
            return data
        }
        guard snapshot.devices.isEmpty else {
            throw MatterError.storage("配对记录存在但控制器密钥缺失，请从原备份恢复。")
        }
        var bytes = Data(count: count)
        let status = bytes.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, count, buffer.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw MatterError.security("无法生成随机密钥")
        }
        try bytes.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return bytes
    }
}

private extension JSONEncoder {
    static let matter: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
}

private extension JSONDecoder {
    static let matter: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
