import Foundation

struct TracePlot: Sendable {
    struct Sample: Identifiable, Sendable {
        let id: Int
        let ms: Int
        let value: Double
        let segment: Int
        var date: Date { Date(epochMS: ms) }
    }

    let samples: [Sample]
    let visible: [Sample]
    let domain: ClosedRange<Double>
    let peak: Int
    let deltas: Bool

    init(trace: WatchTrace, channel: TraceChannel) {
        var segment = 0
        var points = [Sample]()
        for entry in trace.events {
            if entry.state == "unreachable" { segment += 1 }
            guard entry.channel == channel else { continue }
            guard let value = entry.value else { segment += 1; continue }
            if entry.kind == "initial" { segment += 1 }
            points.append(.init(id: entry.sequence, ms: entry.timeMS, value: value, segment: segment))
        }
        self.init(samples: points, deltas: false)
    }

    init(report: HistoryComparison) {
        let points: [Sample] = report.rows.compactMap { row in
            guard let dt = row.difference else { return nil }
            return Sample(id: row.id, ms: row.time, value: Double(dt), segment: 0)
        }
        self.init(samples: points, deltas: true)
    }

    init(samples: [Sample], deltas: Bool) {
        self.samples = samples
        self.deltas = deltas
        visible = Self.reduced(samples)
        var top = 0
        var maximum = -Double.infinity
        var lower = samples.first?.value ?? 0
        var upper = lower
        for (index, point) in samples.enumerated() {
            lower = min(lower, point.value)
            upper = max(upper, point.value)
            let metric = deltas ? abs(point.value) : point.value
            if metric > maximum { top = index; maximum = metric }
        }
        let pad = max(deltas ? 1 : 0.05, (upper - lower) * 0.12, max(abs(lower), abs(upper)) * 1e-10)
        domain = (lower - pad)...(upper + pad)
        peak = top
    }

    /// For screen rendering keep the first, low, high and last point of each
    /// bucket. The scrubber and exported reports always use the full data set.
    private static func reduced(_ input: [Sample]) -> [Sample] {
        guard input.count > 800 else { return input }
        var result = [Sample]()
        let size = (input.count + 199) / 200
        for first in stride(from: 0, to: input.count, by: size) {
            let last = min(input.count, first + size) - 1
            var low = first, high = first
            for i in first...last {
                if input[i].value < input[low].value { low = i }
                if input[i].value > input[high].value { high = i }
            }
            result += Set([first, low, high, last]).sorted().map { input[$0] }
        }
        return result
    }

    func closest(to ms: Int) -> Int? {
        guard !samples.isEmpty else { return nil }
        var lo = 0, hi = samples.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if samples[mid].ms < ms { lo = mid + 1 }
            else { hi = mid }
        }
        if lo == 0 { return 0 }
        if lo == samples.count { return lo - 1 }
        return ms - samples[lo - 1].ms < samples[lo].ms - ms ? lo - 1 : lo
    }
}

extension WatchTrace {
    var signals: [TraceEntry] {
        events.filter { $0.kind == "availability" || $0.kind == "event" || ($0.kind == "change" && $0.value == nil) }
    }

    // A sensor's primary measurement is more useful on entry than root endpoint diagnostics.
    var orderedChannels: [TraceChannel] {
        let all = channels
        return all.filter { $0.endpoint != 0 } + all.filter { $0.endpoint == 0 }
    }
}
