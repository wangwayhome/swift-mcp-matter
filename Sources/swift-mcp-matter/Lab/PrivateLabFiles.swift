import Foundation

/// Local lab data is independent of commissioning storage. A failed report
/// write must never damage the fabric or prevent a controller from starting.
struct PrivateLabFiles: Sendable {
    let folder: URL
    init(root: URL = FabricStore.defaultRootURL()) {
        folder = root.appendingPathComponent("Lab", isDirectory: true)
    }

    enum FileName: String, Sendable {
        case stability = "stability-v1.json"
        case baselines = "baselines-v1.json"
    }

    static func read<T: Decodable>(_ type: T.Type, at url: URL, limit: Int) throws -> T {
        let data = try boundedData(at: url, limit: limit)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    static func boundedData(at url: URL, limit: Int) throws -> Data {
        let properties = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
        guard properties.isRegularFile == true, properties.isSymbolicLink != true,
              let size = properties.fileSize, size > 0, size <= limit else {
            throw MatterError.invalidArgument("文件无效或超过大小限制")
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw MatterError.invalidArgument("文件过大") }
        return data
    }

    func load<T: Decodable>(_ type: T.Type, from file: FileName) throws -> T? {
        let path = folder.appendingPathComponent(file.rawValue)
        guard FileManager.default.fileExists(atPath: path.path) else { return nil }
        return try Self.read(T.self, at: path, limit: 32 * 1024 * 1024)
    }

    func save<T: Encodable>(_ record: T, to file: FileName) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let meta = try folder.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
        guard meta.isDirectory == true, meta.isSymbolicLink != true else { throw MatterError.storage("验收记录目录无效") }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(record)
        guard data.count <= 32 * 1024 * 1024 else { throw MatterError.storage("验收记录超出本机存储上限") }
        let path = folder.appendingPathComponent(file.rawValue)
        try data.write(to: path, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
    }
}
