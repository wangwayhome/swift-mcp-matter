import Foundation
import Security

struct DeviceRecord: Codable, Sendable {
    var nodeID: UInt64
    var name: String?
    var commissionedAt: Date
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
    private let lock = NSLock()
    private var record: FabricRecord

    init(rootURL: URL = FabricStore.defaultRootURL()) throws {
        self.rootURL = rootURL
        self.recordURL = rootURL.appendingPathComponent("fabric.json")
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: rootURL.path)

        if FileManager.default.fileExists(atPath: recordURL.path) {
            let data = try Data(contentsOf: recordURL)
            self.record = try JSONDecoder.matter.decode(FabricRecord.self, from: data)
        } else {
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
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url)
    }

    func saveRootKeyData(_ data: Data) throws {
        let url = rootURL.appendingPathComponent("root-key.bin")
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func storageDirectory() throws -> URL {
        let url = rootURL.appendingPathComponent("storage", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func allocateNodeID() throws -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        var candidate = record.nextNodeID
        let used = Set(record.devices.map(\.nodeID) + [record.controllerNodeID])
        while used.contains(candidate) || candidate == 0 {
            candidate += 1
        }
        record.nextNodeID = candidate + 1
        try persistLocked()
        return candidate
    }

    func rememberDevice(nodeID: UInt64, name: String?) throws {
        lock.lock()
        defer { lock.unlock() }
        if let index = record.devices.firstIndex(where: { $0.nodeID == nodeID }) {
            if let name, !name.isEmpty {
                record.devices[index].name = name
            }
        } else {
            record.devices.append(DeviceRecord(nodeID: nodeID, name: name, commissionedAt: Date()))
        }
        try persistLocked()
    }

    func forgetDevice(nodeID: UInt64) throws {
        lock.lock()
        defer { lock.unlock() }
        record.devices.removeAll { $0.nodeID == nodeID }
        try persistLocked()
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
