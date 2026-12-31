import Darwin
import Foundation

/// A random identifier for one device in one recording. Watches for different
/// devices can start within the same millisecond, so time is not an identity.
struct ArchiveVolume: Codable, Sendable, Equatable {
    let series: UUID
    let index: Int
    let limit: Int

    var valid: Bool {
        ArchiveGroup.sizes.contains(limit) && (1...ArchiveStats.maxEvents / limit).contains(index)
    }

    var filename: String { String(format: "part-%04d.matterlog", index) }
}

/// Only numeric samples and per-recording random identifiers go to disk.
/// No paths, watch tokens, node identifiers or labels are taken from the index.
struct ArchiveGroup: Sendable {
    static let sizes = [512, 4096, 16_384, 65_536]
    static let defaultSize = 16_384
    static let maxDevices = 16
    static let maxSeconds = 72 * 3600
    static let manifest = "session.json"

    struct Track: Codable, Sendable {
        let sample: Int
        let series: UUID
        var folder: String { "device-\(sample)" }
    }

    private struct Index: Codable {
        let format: String
        let seconds: Int
        let partSize: Int
        let tracks: [Track]
    }

    let root: URL
    let seconds: Int
    let partSize: Int
    let tracks: [Track]

    static func validate(_ samples: [Int], seconds: Int, size: Int) throws {
        guard (1...maxDevices).contains(samples.count), Set(samples).count == samples.count,
              samples.allSatisfy({ $0 > 0 }), (0...maxSeconds).contains(seconds),
              sizes.contains(size) else {
            throw MatterError.invalidArgument("请选择 1–16 台不重复的设备、0–259200 秒及每卷 512、4096、16384 或 65536 条")
        }
    }

    private static func directory(_ url: URL, create: Bool = false) throws {
        guard url.isFileURL else { throw MatterError.invalidArgument("请选择本机目录") }
        if create {
            guard Darwin.mkdir(url.path, 0o700) == 0 else {
                throw MatterError.storage("需要新的归档目录，请确认名称未使用且上层目录可写")
            }
        }
        let meta = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard meta.isDirectory == true, meta.isSymbolicLink != true else {
            throw MatterError.storage("归档目录无效，不能使用符号链接")
        }
    }

    static func create(at root: URL, samples: [Int], seconds: Int, partSize: Int) throws -> Self {
        try validate(samples, seconds: seconds, size: partSize)
        let tracks = samples.sorted().map { Track(sample: $0, series: UUID()) }
        let index = Index(format: "matter_desk_group_v1", seconds: seconds, partSize: partSize, tracks: tracks)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let contents = String(decoding: try encoder.encode(index), as: UTF8.self)
        try directory(root, create: true)
        for track in tracks { try directory(root.appendingPathComponent(track.folder), create: true) }
        try HistoryReport.writeNew(contents, to: root.appendingPathComponent(manifest).path)
        return Self(root: root, seconds: seconds, partSize: partSize, tracks: tracks)
    }

    static func open(_ root: URL) throws -> Self {
        try directory(root)
        guard let index = try? PrivateLabFiles.read(Index.self, at: root.appendingPathComponent(manifest), limit: 16_384),
              index.format == "matter_desk_group_v1",
              Set(index.tracks.map(\.series)).count == index.tracks.count else {
            throw MatterError.invalidArgument("请选择含 session.json 的多设备归档目录")
        }
        try validate(index.tracks.map(\.sample), seconds: index.seconds, size: index.partSize)
        return Self(root: root, seconds: index.seconds, partSize: index.partSize, tracks: index.tracks)
    }

    func directory(for track: Track) -> URL { root.appendingPathComponent(track.folder, isDirectory: true) }

    func record(_ track: Track, read: @escaping ArchiveRecorder.Source,
                progress: @escaping ArchiveRecorder.Progress = { _ in }) async throws -> ArchiveStats {
        guard tracks.contains(where: { $0.series == track.series && $0.sample == track.sample }) else {
            throw MatterError.invalidArgument("设备不在本次归档中")
        }
        let folder = directory(for: track)
        try Self.directory(folder)
        return try await ArchiveRecorder.run(to: folder, seconds: seconds,
            split: .init(series: track.series, index: 1, limit: partSize), read: read, progress: progress)
    }

    static func loadTrack(_ folder: URL) throws -> WatchArchive {
        let group = try open(folder.deletingLastPathComponent())
        guard let track = group.tracks.first(where: { $0.folder == folder.lastPathComponent }) else {
            throw MatterError.invalidArgument("请选择多设备归档中的 device-序号 子目录")
        }
        return try group.read(track)
    }

    func read(_ track: Track) throws -> WatchArchive {
        let folder = directory(for: track)
        try Self.directory(folder)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.lowercased().hasSuffix(".matterlog") }.sorted()
        guard !files.isEmpty, files.count <= ArchiveStats.maxEvents / partSize else {
            throw MatterError.invalidArgument("没有已写入的分卷，或分卷数量超出上限")
        }
        var state = ArchiveStats()
        var events = [TraceEntry]()
        var bytes = 0, tail = 0
        var seen = Set<UUID>()
        for (offset, name) in files.enumerated() {
            try Task.checkCancellation()
            let volume = ArchiveVolume(series: track.series, index: offset + 1, limit: partSize)
            guard name == volume.filename else { throw MatterError.invalidArgument("分卷名称不连续，缺少或误放了第 \(offset + 1) 卷") }
            let url = folder.appendingPathComponent(name)
            let data = try PrivateLabFiles.boundedData(at: url, limit: ArchiveStats.maxBytes - bytes)
            bytes += data.count
            let part = try WatchArchive(data: data)
            let stats = part.stats
            let last = offset == files.count - 1
            guard stats.volume == volume, let id = stats.archive, seen.insert(id).inserted,
                  last || stats.end == .rotated else {
                throw MatterError.invalidArgument("第 \(offset + 1) 卷来源或结束标记不一致，已停止合并")
            }
            guard !last || stats.end != .rotated else {
                throw MatterError.invalidArgument("缺少下一卷。若正在换卷，请稍后重新读取")
            }
            try state.consume(part.events, id: track.series, start: stats.startedMS,
                              captured: stats.capturedMS, warning: stats.clockWarning, end: last ? stats.end : nil)
            events += part.events
            tail = part.unfinishedBytes
        }
        state.fileCount = files.count
        return WatchArchive(stats: state, events: events, unfinishedBytes: tail)
    }
}
