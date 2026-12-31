import Darwin
import Foundation

/// One writer per device. Rotation never reopens a watch or resets its cursor.
/// File-local counters and identifiers are independent of the logical track.
private final class ArchiveWriter {
    private let id: UUID
    private let url: URL
    private var volume: ArchiveVolume?
    private var fileID: UUID
    private var fileBlocks = 0
    private var fileRecords = 0
    private var output: FileHandle?
    private let directory: FileHandle?
    private var bytes = 0
    private var observedMS: Int?
    private var warning = false
    private(set) var stats = ArchiveStats()

    init(_ url: URL, split: ArchiveVolume? = nil) throws {
        self.url = url
        volume = split
        id = split?.series ?? UUID()
        fileID = split == nil ? id : UUID()
        if split != nil {
            // Anchor future parts to the originally selected private directory.
            let fd = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { throw MatterError.storage("无法打开设备归档目录") }
            directory = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        } else { directory = nil }
    }

    func observe(_ page: TimelinePage) {
        if page.clockWarning || page.capturedMS < (observedMS ?? page.startedMS) { warning = true }
        observedMS = page.capturedMS
    }

    private func encode(_ block: ArchiveBlock) throws -> Data {
        var data = try JSONEncoder().encode(block)
        data.append(10)
        guard data.count <= ArchiveStats.lineLimit else { throw MatterError.storage("归档批次过大") }
        return data
    }

    private func write(_ data: Data) throws {
        guard bytes + data.count <= ArchiveStats.maxBytes else { throw MatterError.storage("归档容量不足") }
        if output == nil {
            let flags = O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC | O_NOFOLLOW
            let fd: Int32
            if let volume, let directory {
                fd = openat(directory.fileDescriptor, volume.filename, flags, 0o600)
            } else {
                fd = Darwin.open(url.path, flags, 0o600)
            }
            guard fd >= 0 else { throw MatterError.storage("请选择新的归档文件名，不会覆盖已有文件") }
            output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        }
        guard let output else { throw MatterError.storage("无法创建归档") }
        do { try output.write(contentsOf: data) }
        catch { throw MatterError.storage("归档写入中断，请检查剩余空间和权限") }
        fileBlocks += 1
        bytes += data.count
    }

    private func sealFile(_ reason: RecordingEnd, captured: Int) throws {
        let closing = ArchiveBlock(archive: fileID, number: fileBlocks + 1, startedMS: stats.startedMS,
            capturedMS: captured, clockWarning: warning, through: stats.through, events: [], end: reason, volume: volume)
        try write(encode(closing))
        try flush()
        try output?.close()
        output = nil
    }

    func append(_ events: [TraceEntry], startedMS: Int, through: Int) throws -> Bool {
        guard let captured = observedMS, !events.isEmpty, events.count <= 512, through >= events.count else {
            throw MatterError.invalidArgument("缺少有效的订阅记录或时间")
        }
        if stats.count + events.count > ArchiveStats.maxEvents { return false }
        var offset = 0
        while offset < events.count {
            let rotating = volume?.limit == fileRecords
            let part = volume.map { ArchiveVolume(series: $0.series, index: $0.index + (rotating ? 1 : 0), limit: $0.limit) }
            let available = (part?.limit ?? ArchiveStats.maxEvents) - (rotating ? 0 : fileRecords)
            let stop = min(events.count, offset + available)
            let rows = Array(events[offset..<stop])
            let last = through - events.count + stop
            var next = stats
            try next.append(ArchiveBlock(archive: id, number: stats.blocks + 1, startedMS: startedMS,
                capturedMS: captured, clockWarning: warning, through: last, events: rows, end: nil))
            let nextID = rotating ? UUID() : fileID
            let data = try encode(ArchiveBlock(archive: nextID, number: rotating ? 1 : fileBlocks + 1,
                startedMS: startedMS, capturedMS: captured, clockWarning: warning, through: last,
                events: rows, end: nil, volume: part))
            // Reserve both closing blocks before promising another part.
            guard bytes + data.count + (rotating ? 2048 : 1024) <= ArchiveStats.maxBytes else { return false }
            if rotating {
                try sealFile(.rotated, captured: stats.capturedMS)
                volume = part
                fileID = nextID
                fileRecords = 0
                fileBlocks = 0
                next.fileCount += 1
            }
            try write(data)
            fileRecords += rows.count
            stats = next
            offset = stop
        }
        return true
    }

    func flush() throws {
        do { try output?.synchronize() }
        catch { throw MatterError.storage("归档未能保存到磁盘，请检查剩余空间") }
    }

    func finish(_ reason: RecordingEnd) throws -> ArchiveStats {
        guard let captured = observedMS, stats.count > 0 else {
            throw MatterError.invalidArgument("没有可保存的记录，请确认订阅后重试")
        }
        var next = stats
        try next.append(ArchiveBlock(archive: id, number: stats.blocks + 1, startedMS: stats.startedMS,
            capturedMS: captured, clockWarning: warning, through: stats.through, events: [], end: reason))
        try sealFile(reason, captured: captured)
        stats = next
        return stats
    }
}

enum ArchiveRecorder {
    typealias Source = @Sendable (_ after: Int, _ through: Int?) async throws -> TimelinePage
    typealias Progress = @Sendable (ArchiveStats) async -> Void

    /// Pin the first page of each drain. A gap on the initial page is
    /// accounted for as a missing prefix. A later gap terminates the file.
    static func run(to url: URL, seconds: Int, interval: Int = 15,
                    split: ArchiveVolume? = nil, read: @escaping Source, progress: Progress = { _ in }) async throws -> ArchiveStats {
        let maxSeconds = split == nil ? 86_400 : ArchiveGroup.maxSeconds
        guard url.isFileURL, split.map({ $0.valid && $0.index == 1 }) ?? true,
              (0...maxSeconds).contains(seconds), (1...60).contains(interval) else {
            throw MatterError.invalidArgument("归档时长应在 0–\(maxSeconds) 秒之间")
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(seconds))
        let writer = try ArchiveWriter(url, split: split)
        var startedMS: Int?
        var first = true
        while true {
            // Stop still performs one final drain using the existing watch.
            let stop = Task.isCancelled
            let expired = clock.now >= deadline
            var pin: Int?
            let previous = writer.stats.count
            repeat {
                let cursor = writer.stats.through
                let page: TimelinePage
                // Cancelling the outer task asks for a final drain. Do not pass
                // that cancellation into the SDK's in-flight read or final page.
                let bound = pin
                do { page = try await Task.detached { try await read(cursor, bound) }.value }
                catch {
                    guard writer.stats.count > 0 else { throw error }
                    return try writer.finish(.disconnected)
                }
                if let startedMS, startedMS != page.startedMS { return try writer.finish(.disconnected) }
                if !first && (page.gap || page.evicted > cursor) { return try writer.finish(.gap) }
                let base = first ? page.evicted : cursor
                guard page.format == 1,
                      (0...WatchTrace.maxTime).contains(page.startedMS),
                      (0...WatchTrace.maxTime).contains(page.capturedMS),
                      page.evicted >= 0, page.evicted <= page.through,
                      page.through <= Int.max - WatchTrace.capacity,
                      pin == nil || page.through == pin,
                      page.gap == (page.evicted > cursor), base <= page.through,
                      page.through - base <= WatchTrace.capacity,
                      page.events.count <= 512, page.next == base + page.events.count,
                      page.next <= page.through, page.complete == (page.next == page.through),
                      page.complete || !page.events.isEmpty else {
                    throw MatterError.invalidArgument("订阅返回的分页信息不一致，已停止写入")
                }
                startedMS = page.startedMS
                first = false
                writer.observe(page)
                if !page.events.isEmpty {
                    let remaining = ArchiveStats.maxEvents - writer.stats.count
                    let rows = page.events.count > remaining ? Array(page.events.prefix(remaining)) : page.events
                    guard try writer.append(rows, startedMS: page.startedMS, through: base + rows.count),
                          writer.stats.count < ArchiveStats.maxEvents else { return try writer.finish(.capacity) }
                }
                pin = page.complete ? nil : page.through
            } while pin != nil
            if stop || expired { return try writer.finish(stop ? .stopped : .duration) }
            if previous != writer.stats.count {
                try writer.flush()
                await progress(writer.stats)
            }
            let wake = min(deadline, clock.now.advanced(by: .seconds(interval)))
            do { try await clock.sleep(until: wake) }
            catch is CancellationError { continue }
        }
    }
}
