import Darwin
import Foundation

/// The only writer to a new file. All I/O runs outside the Matter delegate lock.
private final class ArchiveWriter {
    private let id = UUID()
    private let url: URL
    private var output: FileHandle?
    private var bytes = 0
    private var observedMS: Int?
    private var warning = false
    private(set) var stats = ArchiveStats()

    init(_ url: URL) { self.url = url }

    func observe(_ page: TimelinePage) {
        if page.clockWarning || page.capturedMS < (observedMS ?? page.startedMS) { warning = true }
        observedMS = page.capturedMS
    }

    func append(_ events: [TraceEntry], startedMS: Int, through: Int, end: RecordingEnd? = nil) throws -> Bool {
        guard let observedMS else { throw MatterError.storage("缺少订阅时间") }
        let block = ArchiveBlock(archive: id, number: stats.blocks + 1, startedMS: startedMS,
                                 capturedMS: observedMS, clockWarning: warning, through: through,
                                 events: events, end: end)
        if stats.count + events.count > ArchiveStats.maxEvents { return false }
        var next = stats
        try next.append(block)
        var data = try JSONEncoder().encode(block)
        data.append(10)
        // Reserve room for a closing block even when a recording stops at the byte limit.
        let allowance = end == nil ? 1024 : 0
        guard data.count <= ArchiveStats.lineLimit,
              bytes + data.count + allowance <= ArchiveStats.maxBytes else { return false }
        if output == nil {
            let fd = Darwin.open(url.path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC | O_NOFOLLOW, 0o600)
            guard fd >= 0 else { throw MatterError.storage("请选择新的归档文件名，不会覆盖已有文件") }
            output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        }
        guard let output else { throw MatterError.storage("无法创建归档") }
        do { try output.write(contentsOf: data) }
        catch { throw MatterError.storage("归档写入中断，请检查剩余空间和权限") }
        bytes += data.count
        stats = next
        return true
    }

    func flush() throws {
        do { try output?.synchronize() }
        catch { throw MatterError.storage("归档未能保存到磁盘，请检查剩余空间") }
    }

    func finish(_ reason: RecordingEnd) throws -> ArchiveStats {
        guard stats.count > 0 else { throw MatterError.invalidArgument("没有可保存的记录，请确认订阅后重试") }
        guard try append([], startedMS: stats.startedMS, through: stats.through, end: reason) else {
            throw MatterError.storage("归档未能写入结束标记")
        }
        try flush()
        try output?.close()
        output = nil
        return stats
    }
}

enum ArchiveRecorder {
    typealias Source = @Sendable (_ after: Int, _ through: Int?) async throws -> TimelinePage
    typealias Progress = @Sendable (ArchiveStats) async -> Void

    /// Pin the first page of each drain. A gap on the initial page is
    /// accounted for as a missing prefix. A later gap terminates the file.
    static func run(to url: URL, seconds: Int, interval: Int = 15,
                    read: @escaping Source, progress: Progress = { _ in }) async throws -> ArchiveStats {
        guard url.isFileURL, (0...86_400).contains(seconds), (1...60).contains(interval) else {
            throw MatterError.invalidArgument("归档时长应在 0–86400 秒之间")
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(seconds))
        let writer = ArchiveWriter(url)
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
