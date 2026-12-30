import Foundation

/// A single HA History export. Entity names stay in this local selection step.
struct HAHistoryFile: Sendable {
    private struct Row: Sendable {
        let timeMS: Int
        let state: String
    }

    private var records: [String: [Row]] = [:]
    var entities: [String] { records.keys.sorted() }
    func count(_ entity: String) -> Int { records[entity]?.count ?? 0 }

    static func load(_ url: URL) throws -> Self {
        let bytes: Data
        do { bytes = try PrivateLabFiles.boundedData(at: url, limit: 8 * 1024 * 1024) }
        catch { throw MatterError.invalidArgument("无法读取 CSV。请选择不超过 8 MiB 的 HA 历史文件。") }
        guard let text = String(data: bytes, encoding: .utf8) else {
            throw MatterError.invalidArgument("HA 历史文件需使用 UTF-8 编码")
        }
        return try Self(text)
    }

    init(_ text: String) throws {
        let invalid = MatterError.invalidArgument("需要 HA 历史 CSV，表头为 entity_id、state、last_changed")
        var lines = text.drop(while: { $0 == "\u{FEFF}" }).split(whereSeparator: \.isNewline).makeIterator()
        guard let first = lines.next(), let header = Self.columns(first), header.count == 3,
              let entity = header.firstIndex(of: "entity_id"), let state = header.firstIndex(of: "state"),
              let time = header.firstIndex(of: "last_changed") else { throw invalid }
        var reader = TimestampReader()
        var lineNumber = 1
        while let line = lines.next() {
            lineNumber += 1
            if lineNumber.isMultiple(of: 1024) { try Task.checkCancellation() }
            guard lineNumber <= 100_001, let fields = Self.columns(line), fields.count == 3,
                  Self.validEntity(fields[entity]), fields[state].utf8.count <= 128,
                  let stamp = reader.parse(fields[time]) else {
                throw MatterError.invalidArgument("HA 历史第 \(lineNumber) 行无效或超出 10 万行。时间需带时区。")
            }
            let id = fields[entity]
            records[id, default: []].append(Row(timeMS: stamp, state: fields[state]))
            guard records.count <= 128 else { throw MatterError.invalidArgument("请选择不超过 128 个 HA 实体") }
        }
        guard !records.isEmpty else { throw MatterError.invalidArgument("这份历史文件没有数据行") }
    }

    private static func validEntity(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2 && name.utf8.count <= 255 && parts.allSatisfy {
            !$0.isEmpty && $0.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 95 }
        }
    }

    // HA exports three single-line fields. Reject multiline fields and invalid quote placement.
    private static func columns(_ line: Substring) -> [String]? {
        guard line.utf8.count <= 1024 else { return nil }
        var result: [String] = []
        var field = ""
        var quoted = false
        var closed = false
        for ch in line {
            if quoted {
                if ch == "\"" { quoted = false; closed = true }
                else { field.append(ch) }
            } else if ch == "," {
                result.append(field)
                guard result.count <= 2 else { return nil }
                field = ""
                closed = false
            } else if ch == "\"" {
                if closed { field.append(ch) }
                else if !field.isEmpty { return nil }
                closed = false
                quoted = true
            } else if closed { return nil }
            else { field.append(ch) }
        }
        guard !quoted else { return nil }
        result.append(field)
        return result
    }

    func series(for entity: String) throws -> HAHistorySeries {
        guard let rows = records[entity] else { throw MatterError.invalidArgument("请指定文件中的一个 HA 实体") }
        var points = [HistoryPoint]()
        var flag: Bool?
        for row in rows.sorted(by: { $0.timeMS < $1.timeMS }) {
            if points.count.isMultiple(of: 1024) { try Task.checkCancellation() }
            let raw = row.state.trimmingCharacters(in: .whitespaces).lowercased()
            let value: Double?
            if ["unknown", "unavailable", ""].contains(raw) { value = nil }
            else {
                let binary = raw == "on" || raw == "off"
                guard flag == nil || flag == binary else {
                    throw MatterError.invalidArgument("一个实体不能混合二值状态和数字")
                }
                flag = binary
                if binary { value = raw == "on" ? 1 : 0 }
                else {
                    guard raw.utf8.allSatisfy({ "0123456789+-.e".utf8.contains($0) }),
                          let number = Double(raw), number.isFinite, abs(number) <= 1e20 else {
                        throw MatterError.invalidArgument("只支持数值或 on/off 状态。请核对实体和单位。")
                    }
                    value = number
                }
            }
            if let last = points.last, last.timeMS == row.timeMS {
                guard value == last.value else {
                    throw MatterError.invalidArgument("同一毫秒内有相互矛盾的 HA 状态，无法确定先后顺序")
                }
                continue
            }
            points.append(.init(timeMS: row.timeMS, value: value))
        }
        guard let flag else { throw MatterError.invalidArgument("所选实体没有有效读数") }
        return try HAHistorySeries(binary: flag, points: points)
    }
}

private struct TimestampReader {
    // HA writes RFC 3339 timestamps. Parse once per row with a strict calendar:
    // permissive date formatters can silently roll February 30 into March.
    private let shape = #/([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(?:\.([0-9]{1,9}))?(?:Z|([+-])([0-9]{2}):([0-9]{2}))/#
    private var lastDay: (key: Int, start: Int)?
    private let calendar: Calendar = {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        return utc
    }()

    mutating func parse(_ value: String) -> Int? {
        guard (20...35).contains(value.utf8.count), let fields = value.wholeMatch(of: shape)?.output,
              let year = Int(fields.1), year >= 1969, let month = Int(fields.2), let day = Int(fields.3),
              let hour = Int(fields.4), hour < 24, let minute = Int(fields.5), minute < 60,
              let second = Int(fields.6), second < 60 else { return nil }
        var offset = 0
        if let sign = fields.8 {
            guard let hours = fields.9.flatMap({ Int($0) }), hours < 24,
                  let minutes = fields.10.flatMap({ Int($0) }), minutes < 60 else { return nil }
            offset = (hours * 60 + minutes) * (sign == "+" ? 1 : -1)
        }
        let key = year * 10_000 + month * 100 + day
        if lastDay?.key != key {
            let date = DateComponents(year: year, month: month, day: day)
            guard date.isValidDate(in: calendar), let midnight = calendar.date(from: date) else { return nil }
            lastDay = (key, midnight.epochMS)
        }
        guard let midnight = lastDay?.start else { return nil }
        // Sub-millisecond digits are truncated consistently, including at the next second.
        let fraction = Int(((fields.7 ?? "") + "000").prefix(3)) ?? 0
        let seconds = ((hour * 60 + minute) - offset) * 60 + second
        let stamp = midnight + seconds * 1000 + fraction
        return (0...WatchTrace.maxTime).contains(stamp) ? stamp : nil
    }
}

struct HistoryPoint: Codable, Sendable, Equatable {
    let timeMS: Int
    let value: Double?
}

struct HAHistorySeries: Codable, Sendable {
    static let maxBytes = 524_288
    private let source: String
    let binary: Bool
    let points: [HistoryPoint]

    init(binary: Bool, points: [HistoryPoint]) throws {
        source = "ha_history_v1"
        self.binary = binary
        self.points = points
        try validate()
    }

    private func validate() throws {
        let invalid = MatterError.invalidArgument("HA 历史数据不完整、时间无序或数值无效")
        guard source == "ha_history_v1", (1...100_000).contains(points.count),
              points.contains(where: { $0.value != nil }) else { throw invalid }
        var last = -1
        for point in points {
            guard (0...WatchTrace.maxTime).contains(point.timeMS), point.timeMS > last else { throw invalid }
            last = point.timeMS
            if let value = point.value {
                guard value.isFinite, abs(value) <= 1e20, !binary || value == 0 || value == 1 else { throw invalid }
            }
        }
    }

    var text: String {
        get throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(self)
            guard data.count <= Self.maxBytes else {
                throw MatterError.invalidArgument("超出 MCP 历史数据上限，请缩短 HA 时间范围，或使用桌面端对照")
            }
            return String(decoding: data, as: UTF8.self)
        }
    }

    static func parse(_ text: String) throws -> Self {
        let invalid = MatterError.invalidArgument("只接受 --ha-history-reference 导出的单实体摘要，不接受路径或原始历史文件")
        guard text.utf8.count <= maxBytes else { throw invalid }
        let bytes = Data(text.utf8)
        guard let raw = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              Set(raw.keys) == ["source", "binary", "points"],
              let points = raw["points"] as? [[String: Any]],
              points.allSatisfy({ Set($0.keys).isSubset(of: ["timeMS", "value"]) }),
              let series = try? JSONDecoder().decode(Self.self, from: bytes) else { throw invalid }
        try series.validate()
        return series
    }
}
