import Foundation

private struct Transition: Sendable {
    struct Values: Hashable, Sendable {
        let before: Double
        let after: Double
    }
    let time: Int
    let values: Values
}

/// Only actual transitions count. The first row in a HA export can describe
/// a state that already existed at the beginning of the selected period.
private struct Transitions {
    var changes: [Transition] = []
    var gaps: [ClosedRange<Int>] = []
    private var unavailable: Int?
    private var previous: Double?

    mutating func accept(_ value: Double?, at time: Int, initial: Bool = false) {
        guard let value else {
            if unavailable == nil { unavailable = time }
            previous = nil
            return
        }
        if let start = unavailable {
            gaps.append(start...time)
            unavailable = nil
        }
        if !initial, let old = previous, value != old {
            changes.append(.init(time: time, values: .init(before: old, after: value)))
        }
        previous = value
    }

    mutating func close(at time: Int) {
        if let start = unavailable, start <= time { gaps.append(start...time) }
    }
}

struct HistoryMatch: Identifiable, Sendable {
    enum Status: String, Sendable {
        case matched, matterOnly = "matter_only", haOnly = "ha_only", ambiguous, boundary, unavailable
        var title: String {
            switch self {
            case .matched: return "已匹配"
            case .matterOnly: return "仅 Matter"
            case .haOnly: return "仅 HA"
            case .ambiguous: return "无法唯一匹配"
            case .boundary: return "时间边界"
            case .unavailable: return "记录中断"
            }
        }
    }
    let id: Int
    let matter: Int?
    let ha: Int?
    let before: Double
    let after: Double
    let status: Status
    var time: Int { matter ?? ha ?? 0 }
    var difference: Int? {
        guard let ha, let matter else { return nil }
        return ha - matter
    }
    var json: [String: Any] {
        ["matter_ms": matter as Any, "ha_ms": ha as Any, "delta_ms": difference as Any,
         "before": before, "after": after, "status": status.rawValue]
    }
}

struct HistoryComparison: Sendable {
    /// HA's last row may be an old state change. It does not establish that
    /// observation continued through the time the CSV was downloaded.
    struct Coverage: Encodable, Sendable {
        let matterBefore, matterAfter, haBefore, haAfter: Int
        var outside: Int { matterBefore + matterAfter + haBefore + haAfter }
        var note: String {
            "共同区间外还有本机 \(matterBefore + matterAfter) 次、HA \(haBefore + haAfter) 次变化，未计入匹配。HA 的末行可能早于导出时间。"
        }
        var json: [String: Int] {
            ["matter_before": matterBefore, "matter_after": matterAfter, "ha_before": haBefore, "ha_after": haAfter]
        }
    }
    static let note = "时间差为 HA 记录时间减去本机接收时间。两端时钟、采样和处理均会影响结果，不能据此确定网络延迟或控制来源。"
    let channel: TraceChannel
    let window: Int
    let start: Int
    let end: Int
    let evicted: Int
    let gaps: Int
    let coverage: Coverage
    let span: HistoryInput.Span?
    let rows: [HistoryMatch]
    let matched: Int
    let unmatchedMatter: Int
    let unmatchedHA: Int
    let signedMedian: Double?
    let p95Absolute: Int?
    let maxAbsolute: Int?

    init(trace: WatchTrace, channel: TraceChannel, history: HAHistorySeries, windowMS: Int = 2000) throws {
        try self.init(input: HistoryInput(trace: trace), channel: channel, history: history, windowMS: windowMS)
    }

    init(input: HistoryInput, channel: TraceChannel, history: HAHistorySeries, windowMS: Int = 2000) throws {
        guard (1...30_000).contains(windowMS) else {
            throw MatterError.invalidArgument("允许的时间差范围为 1–30000 毫秒")
        }
        guard let spec = channel.spec, let first = input.events.first(where: { $0.channel == channel }),
              let head = history.points.first, let tail = history.points.last else {
            throw MatterError.invalidArgument("回放中没有该端点和测量项，请检查选择")
        }
        guard channel.isFlag == history.binary else {
            throw MatterError.invalidArgument("二值状态与数字不能互比。请确认 HA 实体和测量单位。")
        }
        let begin = max(first.timeMS, head.timeMS)
        let finish = min(input.capturedMS, tail.timeMS)
        guard finish > begin else { throw MatterError.invalidArgument("两份记录没有共同时间段，请检查时区和 HA 导出范围") }

        self.channel = channel
        window = windowMS
        start = begin
        end = finish
        evicted = input.unavailablePrefix
        span = input.span

        // A float produced by arithmetic may be an adjacent representation of
        // the same wire value. Snap only within two ULPs of a representable
        // reading. Preserve additional physical precision and all other values.
        func canonical(_ value: Double?) -> Double? {
            guard let value, !history.binary else { return value }
            let exact = (value * spec.divisor).rounded() / spec.divisor
            return abs(exact - value) <= 2 * max(exact.ulp, value.ulp) ? exact : value
        }
        var local = Transitions()
        for entry in input.events {
            if entry.sequence.isMultiple(of: 4096) { try Task.checkCancellation() }
            if entry.state == "unreachable" { local.accept(nil, at: entry.timeMS) }
            else if entry.channel == channel {
                local.accept(canonical(entry.value), at: entry.timeMS, initial: entry.kind == "initial")
            }
        }
        local.close(at: input.capturedMS)
        var remote = Transitions()
        for point in history.points { remote.accept(canonical(point.value), at: point.timeMS) }
        remote.close(at: tail.timeMS)
        coverage = Coverage(matterBefore: local.changes.prefix { $0.time < begin }.count,
                            matterAfter: local.changes.reversed().prefix { $0.time > finish }.count,
                            haBefore: remote.changes.prefix { $0.time < begin }.count,
                            haAfter: remote.changes.reversed().prefix { $0.time > finish }.count)
        let interruptions = (local.gaps + remote.gaps).filter { $0.overlaps(begin...finish) }
        gaps = interruptions.count
        let pairs = Self.align(local.changes, remote.changes, gaps: interruptions, period: begin...finish,
                               tolerance: windowMS)
        rows = pairs
        let offsets = pairs.compactMap(\.difference).sorted()
        matched = offsets.count
        unmatchedMatter = pairs.filter { $0.ha == nil }.count
        unmatchedHA = pairs.filter { $0.matter == nil }.count
        if offsets.isEmpty {
            signedMedian = nil
            p95Absolute = nil
            maxAbsolute = nil
        } else {
            signedMedian = Double(offsets[(offsets.count - 1) / 2] + offsets[offsets.count / 2]) / 2
            let magnitudes = offsets.map(abs).sorted()
            p95Absolute = magnitudes[(magnitudes.count * 95 + 99) / 100 - 1]
            maxAbsolute = magnitudes.last
        }
    }

    // Both directions must have a single candidate. No nearest-neighbour guess, no reuse.
    // A lower-bound lookup also keeps long, repetitive switch histories bounded in cost.
    private enum Candidate {
        case none, only(Int), many
    }

    private static func candidates(_ from: [Transition], in to: [Transition], tolerance: Int) -> [Candidate] {
        let buckets = Dictionary(grouping: to.indices, by: { to[$0].values })
        return from.map { item in
            guard let bucket = buckets[item.values] else { return .none }
            var low = 0, high = bucket.count
            while low < high {
                let mid = (low + high) / 2
                if to[bucket[mid]].time < item.time - tolerance { low = mid + 1 }
                else { high = mid }
            }
            guard low < bucket.count && to[bucket[low]].time <= item.time + tolerance else { return .none }
            if low + 1 < bucket.count && to[bucket[low + 1]].time <= item.time + tolerance { return .many }
            return .only(bucket[low])
        }
    }

    private static func align(_ local: [Transition], _ remote: [Transition], gaps: [ClosedRange<Int>],
                              period: ClosedRange<Int>, tolerance: Int) -> [HistoryMatch] {
        var result = [HistoryMatch]()
        func emit(_ x: Transition, left: Bool, status: HistoryMatch.Status, match: Int? = nil) {
            result.append(.init(id: result.count, matter: left ? x.time : nil, ha: left ? match : x.time,
                                before: x.values.before, after: x.values.after, status: status))
        }

        // Keep candidates just outside the common period and near a gap as
        // evidence of ambiguity. Filtering them out before the search can make
        // an actually repeated transition look unique.
        let search = (period.lowerBound - tolerance)...(period.upperBound + tolerance)
        let a = local.filter { search.contains($0.time) }
        let b = remote.filter { search.contains($0.time) }
        let ranges = gaps.sorted { $0.lowerBound < $1.lowerBound }
        func excluded(_ sequence: [Transition]) -> [HistoryMatch.Status?] {
            var i = 0
            return sequence.map { change in
                guard period.contains(change.time) else { return .boundary }
                while i < ranges.count && ranges[i].upperBound + tolerance < change.time { i += 1 }
                if i < ranges.count && ranges[i].lowerBound - tolerance <= change.time {
                    return .unavailable
                }
                return nil
            }
        }

        let skipA = excluded(a), skipB = excluded(b)
        let forward = candidates(a, in: b, tolerance: tolerance)
        let backward = candidates(b, in: a, tolerance: tolerance)
        let mutual: [(Int, Int)] = a.indices.compactMap { i in
            guard skipA[i] == nil, case .only(let j) = forward[i], skipB[j] == nil,
                  case .only(let back) = backward[j], back == i else { return nil }
            return (i, j)
        }

        // Reject both sides of every ordering inversion, including non-adjacent crossings.
        var conflict = Set<Int>()
        var high = -1, low = b.count
        for (i, j) in mutual {
            if j < high { conflict.insert(i) }
            high = max(high, j)
        }
        for (i, j) in mutual.reversed() {
            if j > low { conflict.insert(i) }
            low = min(low, j)
        }
        var pairedA = Set<Int>(), pairedB = Set<Int>()
        for (i, j) in mutual where !conflict.contains(i) {
            pairedA.insert(i)
            pairedB.insert(j)
            emit(a[i], left: true, status: .matched, match: b[j].time)
        }
        func unmatched(_ x: Transition, left: Bool, skip: HistoryMatch.Status?, candidate: Candidate) {
            guard period.contains(x.time) else { return }
            let status: HistoryMatch.Status
            if let skip { status = skip }
            else if case .none = candidate {
                let edge = x.time - period.lowerBound < tolerance || period.upperBound - x.time < tolerance
                status = edge ? .boundary : (left ? .matterOnly : .haOnly)
            } else if case .only(let j) = candidate, let reason = left ? skipB[j] : skipA[j] {
                status = reason
            } else { status = .ambiguous }
            emit(x, left: left, status: status)
        }
        for i in a.indices where !pairedA.contains(i) { unmatched(a[i], left: true, skip: skipA[i], candidate: forward[i]) }
        for j in b.indices where !pairedB.contains(j) { unmatched(b[j], left: false, skip: skipB[j], candidate: backward[j]) }
        return result.sorted { $0.time == $1.time ? $0.id < $1.id : $0.time < $1.time }
    }

    var summary: [String: Any] {
        let counts = Dictionary(grouping: rows, by: \.status).mapValues(\.count)
        var data: [String: Any] = ["endpoint": channel.endpoint, "key": channel.key, "unit": channel.unit,
                "window_ms": window, "from_ms": start, "to_ms": end, "evicted": evicted,
                "outside_overlap": coverage.json,
                "matter_changes": matched + unmatchedMatter, "ha_changes": matched + unmatchedHA, "matched": matched,
                "unmatched_matter": unmatchedMatter, "unmatched_ha": unmatchedHA,
                "matter_only": counts[.matterOnly, default: 0], "ha_only": counts[.haOnly, default: 0],
                "ambiguous": counts[.ambiguous, default: 0], "boundary": counts[.boundary, default: 0],
                "gaps": gaps, "near_gap": counts[.unavailable, default: 0],
                "median_delta_ms": signedMedian as Any, "p95_abs_ms": p95Absolute as Any,
                "max_abs_ms": maxAbsolute as Any, "note": Self.note]
        if let span { data["recording"] = span.json }
        return data
    }

    var markdown: String {
        let iso = ISO8601DateFormatter()
        let period = "\(iso.string(from: Date(epochMS: start))) – \(iso.string(from: Date(epochMS: end)))"
        let values = summary
        let keys = [("Matter 变化", "matter_changes"), ("HA 变化", "ha_changes"),
                    ("唯一匹配", "matched"), ("本机未匹配", "unmatched_matter"), ("HA 未匹配", "unmatched_ha"),
                    ("仅 Matter", "matter_only"), ("仅 HA", "ha_only"),
                    ("无法唯一匹配", "ambiguous"), ("边界记录", "boundary"), ("中断附近", "near_gap")]
        var lines = ["# HA 历史与订阅对照", "", "\(channel.label)　\(period)", "",
                     "仅匹配 \(window) ms 内前后值相同、双向唯一且顺序一致的变化。首条读数和中断后的初始值不算变化。", "",
                     "| 项目 | 数量 |", "| --- | ---: |"]
        for (label, key) in keys { lines.append("| \(label) | \(values[key] as? Int ?? 0) |") }
        if let span { lines += ["", span.label] }
        if coverage.outside > 0 { lines += ["", coverage.note] }
        let median = signedMedian.map { $0.formatted() } ?? "—"
        lines += ["", "未匹配按两端各自计数。同一次变化超过窗口时，两端可能各留一条记录。", "",
                  "时间差中位数 \(median) ms，绝对时间差 P95 为 \(p95Absolute.map { $0.formatted() } ?? "—") ms。",
                  "共同时间段内有 \(gaps) 段不可用记录。回放开始前已覆盖 \(evicted) 条。", "", Self.note, ""]
        return lines.joined(separator: "\n")
    }
}
