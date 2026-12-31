import Foundation

/// Every newline commits one bounded block. A private file contains a random
/// file ID, never a node ID, watch token, user label or raw Matter response.
enum RecordingEnd: String, Codable, Sendable {
    case stopped, duration, capacity, gap, disconnected, rotated, joined

    var title: String {
        switch self {
        case .rotated: return "本卷已满，记录转入下一卷"
        case .joined: return "已核对重叠记录并合并"
        case .stopped: return "已手动停止"
        case .duration: return "已到设定时长"
        case .capacity: return "已到归档容量上限"
        case .gap: return "订阅记录出现缺口，已停止"
        case .disconnected: return "订阅已结束或连接中断"
        }
    }
}

struct ArchiveBlock: Codable, Sendable {
    private(set) var format = "matter_desk_log_v1"
    let archive: UUID
    let number: Int
    let startedMS: Int
    let capturedMS: Int
    let clockWarning: Bool
    let through: Int
    let events: [TraceEntry]
    let end: RecordingEnd?
    var volume: ArchiveVolume?
}

struct ArchiveStats: Sendable {
    static let maxBytes = 64 * 1024 * 1024
    static let maxEvents = 262_144
    static let lineLimit = 256 * 1024
    private(set) var archive: UUID?
    private(set) var volume: ArchiveVolume?
    var fileCount = 1
    private(set) var blocks = 0
    private(set) var startedMS = 0
    private(set) var capturedMS = 0
    private(set) var firstTimeMS: Int?
    private(set) var lastTimeMS: Int?
    private(set) var through = 0
    private(set) var count = 0
    private(set) var clockWarning = false
    private var episodes = AvailabilityEpisodes()
    var offlineEvents: Int { episodes.offline }
    private(set) var changes = 0
    private(set) var end: RecordingEnd?
    var priorVolumes: Int { volume.map { ($0.index - 1) * $0.limit } ?? 0 }
    var skipped: Int { through - count - priorVolumes }
    var first: Int { through - count + 1 }

    mutating func append(_ block: ArchiveBlock) throws {
        let invalid = MatterError.invalidArgument("归档格式、序号或来源不连续，无法合并读取")
        guard block.format == "matter_desk_log_v1", block.number == blocks + 1, end == nil,
              (0...WatchTrace.maxTime).contains(block.startedMS),
              (0...WatchTrace.maxTime).contains(block.capturedMS),
              (0...Int.max - WatchTrace.capacity).contains(block.through),
              block.events.count <= 512, count + block.events.count <= Self.maxEvents,
              block.events.isEmpty == (block.end != nil), block.through >= block.events.count else { throw invalid }
        if let part = block.volume {
            guard part.valid, block.through - block.events.count >= (part.index - 1) * part.limit,
                  count + block.events.count <= part.limit,
                  block.end != .rotated || count == part.limit else { throw invalid }
        } else if block.end == .rotated { throw invalid }
        if let archive {
            guard archive == block.archive, volume == block.volume, startedMS == block.startedMS,
                  through == block.through - block.events.count else { throw invalid }
        } else {
            guard !block.events.isEmpty else { throw invalid }
            archive = block.archive
            volume = block.volume
            startedMS = block.startedMS
            firstTimeMS = block.events.first?.timeMS
        }
        var previous = lastTimeMS ?? block.startedMS
        var delta = 0
        for (i, event) in block.events.enumerated() {
            guard event.sequence == block.through - block.events.count + i + 1, event.valid else { throw invalid }
            if event.timeMS < previous { clockWarning = true }
            previous = event.timeMS
            if event.kind == "change", event.value != nil { delta += 1 }
            if event.kind == "availability" { episodes.observe(event.state) }
        }
        if block.clockWarning || previous > block.capturedMS || capturedMS > block.capturedMS { clockWarning = true }
        lastTimeMS = previous
        capturedMS = block.capturedMS
        changes += delta
        through = block.through
        count += block.events.count
        blocks += 1
        end = block.end
    }

    /// Re-run the same continuity checks over a whole track so availability
    /// episodes and clock warnings survive physical file boundaries.
    mutating func consume(_ events: [TraceEntry], id: UUID, start: Int, captured: Int,
                          warning: Bool, end: RecordingEnd?) throws {
        for offset in stride(from: 0, to: events.count, by: 512) {
            try Task.checkCancellation()
            let stop = min(offset + 512, events.count)
            try append(ArchiveBlock(archive: id, number: blocks + 1, startedMS: start,
                capturedMS: captured, clockWarning: warning, through: events[stop - 1].sequence,
                events: Array(events[offset..<stop]), end: nil))
        }
        if let end {
            try append(ArchiveBlock(archive: id, number: blocks + 1, startedMS: start, capturedMS: captured,
                clockWarning: warning, through: through, events: [], end: end))
        }
    }

    var json: [String: Any] {
        var result: [String: Any] = ["format": "matter_desk_log_v1", "records": count, "missing_before": skipped,
         "first_sequence": first, "last_sequence": through, "started_ms": startedMS,
         "first_event_ms": firstTimeMS as Any, "last_event_ms": lastTimeMS as Any,
         "captured_ms": capturedMS, "changes": changes, "offline_events": offlineEvents, "recoveries": episodes.recoveries,
         "clock_reversed": clockWarning, "sealed": end != nil, "end": end?.rawValue as Any]
        result["files"] = fileCount
        if let volume {
            result["part"] = volume.index
            result["part_size"] = volume.limit
            result["in_prior_parts"] = priorVolumes
        }
        return result
    }
}

/// A read-only point-in-time view. Only the uncommitted last line may be
/// ignored, for example if the program was interrupted during a write.
struct WatchArchive: Sendable {
    let stats: ArchiveStats
    let events: [TraceEntry]
    let channels: [TraceChannel]
    let unfinishedBytes: Int

    init(stats: ArchiveStats, events: [TraceEntry], unfinishedBytes: Int) {
        self.stats = stats
        self.events = events
        channels = TraceChannel.collect(events)
        self.unfinishedBytes = unfinishedBytes
    }

    init(data: Data) throws {
        let invalid = MatterError.invalidArgument("归档文件无效，请选择不超过 64 MiB 的 Matter Desk 归档")
        guard !data.isEmpty, data.count <= ArchiveStats.maxBytes else { throw invalid }
        var state = ArchiveStats()
        var rows = [TraceEntry]()
        let decoder = JSONDecoder()
        var start = data.startIndex
        while let newline = data[start...].firstIndex(of: 10) {
            try Task.checkCancellation()
            guard newline - start < ArchiveStats.lineLimit,
                  let block = try? decoder.decode(ArchiveBlock.self, from: data[start..<newline]) else { throw invalid }
            try state.append(block)
            rows.append(contentsOf: block.events)
            start = newline + 1
        }
        let trailing = data.endIndex - start
        guard !rows.isEmpty, trailing < ArchiveStats.lineLimit, state.end == nil || trailing == 0 else { throw invalid }
        stats = state
        events = rows
        channels = TraceChannel.collect(rows)
        unfinishedBytes = trailing
    }

    static func load(_ url: URL) throws -> WatchArchive {
        if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            return try ArchiveGroup.loadTrack(url)
        }
        return try WatchArchive(data: PrivateLabFiles.boundedData(at: url, limit: ArchiveStats.maxBytes))
    }

    var summary: [String: Any] {
        var result = stats.json
        result["activity"] = ActivityDetector.summarize(events).json
        result["unfinished_bytes"] = unfinishedBytes
        result["segments"] = (events.count + WatchTrace.capacity - 1) / WatchTrace.capacity
        return result
    }

    func slice(first: Int, limit: Int = WatchTrace.capacity) throws -> WatchTrace {
        guard (stats.first...stats.through).contains(first), (1...WatchTrace.capacity).contains(limit) else {
            throw MatterError.invalidArgument("请指定归档中存在的起始序号和 1–16384 条记录")
        }
        let offset = first - stats.first
        let end = min(events.count, offset + limit)
        let captured = end == events.count ? stats.capturedMS : events[end - 1].timeMS
        return WatchTrace(startedMS: stats.startedMS, capturedMS: captured, evicted: first - 1,
                          events: Array(events[offset..<end]), clockWarning: stats.clockWarning,
                          archiveRange: .init(first: stats.skipped + 1, last: stats.through))
    }
}
