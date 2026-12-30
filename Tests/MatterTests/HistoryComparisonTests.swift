import Foundation
import Testing
@testable import swift_mcp_matter

private let inputHeader = "entity_id,state,last_changed"
private let entity = "sensor.lab_temperature"
private let temp = TraceChannel(endpoint: 1, key: "temperature_c")

@Test func realExportShapeAndTimeZonesPreserveMilliseconds() throws {
    let file = try HAHistoryFile("""
    \u{feff}"entity_id","state","last_changed"\r
    "sensor.lab_temperature","21.11","2026-01-14T08:30:01.057+08:00"\r
    binary_sensor.test,on,2026-01-14T00:30:01Z\r
    sensor.lab_temperature,21.12,2026-01-14T00:30:02.058000Z\r
    sensor.lab_temperature,unknown,2026-01-14T00:30:03Z\r
    sensor.lab_temperature,21.12,2026-01-14T00:30:02.058Z\r
    """)
    #expect(file.entities == ["binary_sensor.test", entity])
    #expect(file.count(entity) == 4)
    let values = try file.series(for: entity)
    #expect(values.points.map(\.value) == [21.11, 21.12, nil])
    #expect(values.points[1].timeMS - values.points[0].timeMS == 1001)
    #expect(try file.series(for: "binary_sensor.test").binary)
    let compact = try values.text
    #expect(!compact.contains(entity) && !compact.contains("binary_sensor"))
    #expect(try HAHistorySeries.parse(compact).points == values.points)
    #expect(throws: MatterError.self) { try HAHistorySeries.parse(String(compact.dropLast()) + ",\"path\":\"any\"}") }
    #expect(throws: MatterError.self) { try HAHistorySeries.parse("history.csv") }
    #expect(throws: MatterError.self) { try HAHistorySeries.parse(String(repeating: "1", count: 524289)) }
}

@Test func rejectUnsafeOrUnsupportedHistories() throws {
    for line in ["foo,on,2026-01-14T00:30:01Z", "sensor.t,on,2026-01-14T00:30:01",
                 "=sensor.t,21,2026-01-14T00:30:01Z", "sensor.t,\"21,2026-01-14T00:30:01Z",
                 "sensor.t,21,bad", "sensor.t,21,2026-01-14T00:30:01Z,extra"] {
        #expect(throws: MatterError.self) { try HAHistoryFile(inputHeader + "\n" + line) }
    }
    #expect(throws: MatterError.self) { try HAHistoryFile(inputHeader) }
    for state in ["NaN", "infinity", "off", "=42", "0x10", "no"] {
        let rows = try HAHistoryFile(inputHeader + "\n\(entity),21,2026-01-01T00:00:01Z\n\(entity),\(state),2026-01-01T00:00:02Z")
        #expect(throws: MatterError.self) { try rows.series(for: entity) }
    }
    let conflict = try HAHistoryFile(inputHeader + "\n\(entity),1,2026-01-01T00:00:01Z\n\(entity),0,2026-01-01T00:00:01Z")
    #expect(throws: MatterError.self) { try conflict.series(for: entity) }
    #expect(throws: MatterError.self) { try HAHistorySeries(binary: true, points: [.init(timeMS: 5, value: 2)]) }
}

private func sampleTrace(_ values: [(Int, Int?)], end: Int = 20_000) -> WatchTrace {
    var log = WatchJournal(started: Date(epochMS: 0))
    for (ms, value) in values {
        log.report(.init(1, 0x402, 0), raw: value.map { $0 * 100 }, at: Date(epochMS: ms))
    }
    return log.trace(at: Date(epochMS: end))
}

private func series(_ values: [(Int, Int?)]) throws -> HAHistorySeries {
    try HAHistorySeries(binary: false, points: values.map { .init(timeMS: $0.0, value: $0.1.map(Double.init)) })
}

@Test func timeOffsetsUseTransitionPairsInBothDirections() throws {
    let local = sampleTrace([(0, 10), (4000, 12), (5000, 13), (6000, 14), (7000, 15)])
    let ha = try series([(0, 10), (3950, 12), (5000, 13), (6020, 14), (7100, 15), (20_000, 15)])
    let result = try HistoryComparison(trace: local, channel: temp, history: ha, windowMS: 100)
    #expect(result.rows.map(\.difference) == [-50, 0, 20, 100])
    #expect(result.matched == 4 && result.p95Absolute == 100)
    #expect(result.signedMedian == 10)
    #expect(!result.markdown.contains("sensor."))
    let short = try HistoryComparison(trace: local, channel: temp, history: ha, windowMS: 99)
    #expect(short.matched == 3)
    #expect(short.rows.filter { $0.status == .matterOnly }.count == 1)
    #expect(short.rows.filter { $0.status == .haOnly }.count == 1)
}

@Test func repeatedEdgesAreNotGuessedOrReused() throws {
    let a = sampleTrace([(0, 1), (5000, 2), (5100, 1), (5200, 2)])
    let b = try series([(0, 1), (5090, 2), (20_000, 2)])
    let result = try HistoryComparison(trace: a, channel: temp, history: b, windowMS: 200)
    #expect(result.matched == 0 && result.signedMedian == nil && result.p95Absolute == nil)
    #expect(result.rows.filter { $0.status == .ambiguous }.count == 3)
    #expect(result.rows.filter { $0.status == .matterOnly }.count == 1)
    #expect(result.rows.filter { $0.ha != nil }.count == 1)
    let c = try series([(0, 9), (5000, 2), (20_000, 2)])
    #expect(try HistoryComparison(trace: a, channel: temp, history: c).matched == 0)
}

@Test func quietEntityExposesChangesOutsideBothEndsOfOverlap() throws {
    let local = sampleTrace([(3000, 1), (4000, 2), (16000, 1)])
    let ha = try series([(0, 3), (2000, 1), (4010, 2), (9000, 1)])
    let comparison = try HistoryComparison(trace: local, channel: temp, history: ha)
    #expect(comparison.coverage.haBefore == 1 && comparison.coverage.matterAfter == 1)
    #expect(comparison.coverage.outside == 2)
    #expect(comparison.matched == 1 && comparison.unmatchedHA == 1 && comparison.unmatchedMatter == 0)
    #expect(comparison.markdown.contains("共同区间外"))
    #expect(comparison.summary["outside_overlap"] as? [String: Int] == comparison.coverage.json)
}

@Test func crossingPairsAndWindowEdgesStayUnconfirmed() throws {
    let a = sampleTrace([(0, 1), (5000, 2), (5100, 3), (5200, 1), (19_990, 2)])
    let b = try series([(0, 2), (5000, 3), (5100, 1), (5200, 2), (20_000, 2)])
    let result = try HistoryComparison(trace: a, channel: temp, history: b, windowMS: 500)
    #expect(result.matched == 0 && result.rows.filter { $0.status == .ambiguous }.count == 6)
    #expect(result.rows.last?.status == .boundary)
}

@Test func unavailableBreaksContinuityAndRequiresFreshBaseline() throws {
    let a = sampleTrace([(0, 0), (4100, 1), (5000, 2), (8000, 3), (8100, 4), (10_000, 8)])
    let b = try series([(0, 0), (4100, 1), (4500, nil), (4600, nil), (8020, 3), (8100, 4), (9995, 8), (19_990, 8)])
    let result = try HistoryComparison(trace: a, channel: temp, history: b, windowMS: 100)
    #expect(result.gaps == 1 && result.matched == 2)
    #expect(result.rows.filter { $0.status == .unavailable }.count == 4)
    #expect(result.rows.filter { $0.ha != nil }.count == 3)
    let c = sampleTrace([(0, 0), (4100, nil), (5000, 2)])
    #expect(try HistoryComparison(trace: c, channel: temp, history: b).matched == 0)
}

@Test func historyRefusesWrongChannelClockRollbackAndDisjointPeriods() throws {
    let a = sampleTrace([(10, 1), (20, 2)])
    let b = try series([(100, 3), (3000, 4)])
    let wrong = TraceChannel(endpoint: 2, key: "temperature_c")
    #expect(throws: MatterError.self) { try HistoryComparison(trace: a, channel: wrong, history: b) }
    #expect(throws: MatterError.self) { try HistoryComparison(trace: a, channel: temp, history: b, windowMS: 0) }
    #expect(throws: MatterError.self) { try HistoryComparison(trace: a, channel: temp, history: b, windowMS: 30001) }
    let old = sampleTrace([(10, 1), (20, 2)], end: 60)
    #expect(throws: MatterError.self) { try HistoryComparison(trace: old, channel: temp, history: b) }
    let reversed = sampleTrace([(400, 1), (300, 2)])
    #expect(throws: MatterError.self) { try HistoryComparison(trace: reversed, channel: temp, history: b) }
    let binary = try HAHistorySeries(binary: true, points: [.init(timeMS: 0, value: 1), .init(timeMS: 500, value: 0)])
    #expect(throws: MatterError.self) { try HistoryComparison(trace: a, channel: temp, history: binary) }
}

@Test func timestampsRejectCalendarRolloverAndKeepExplicitOffsets() throws {
    let day = "2024-02-29"
    for timestamp in ["2025-02-29T00:00:00Z", "2024-02-30T00:00:00Z",
                      "2024-13-01T00:00:00Z", "\(day)T24:00:00Z", "\(day)T00:60:00Z",
                      "\(day)T00:00:60Z", "\(day)T00:00:00-08:61", "\(day)T00:00:00+24:00",
                      "\(day)T00:00:00.0000000001Z", "1970-01-01T00:00:00+01:00"] {
        #expect(throws: MatterError.self) { try HAHistoryFile(inputHeader + "\n\(entity),1,\(timestamp)") }
    }
    let file = try HAHistoryFile("""
    \(inputHeader)
    \(entity),1,2024-02-29T00:15:00.001+00:30
    \(entity),1,2024-02-28T22:45:00.001999999-01:00
    \(entity),2,2024-02-29T00:00:00.5Z
    \(entity),3,2024-03-01T00:00:00.5Z
    """)
    let times = try file.series(for: entity).points.map(\.timeMS)
    #expect(times.count == 3)
    #expect(times[1] - times[0] == 900_499)
    #expect(times[2] - times[1] == 86_400_000)
}

@Test func repeatedCandidateOutsideOverlapCannotCreateFalseUniquePair() throws {
    let local = sampleTrace([(1000, 10), (1100, 11)])
    let remote = try series([(0, 10), (900, 11), (1000, 10), (1150, 11), (3000, 11)])
    let result = try HistoryComparison(trace: local, channel: temp, history: remote, windowMS: 250)
    #expect(result.matched == 0)
    #expect(result.rows.count == 3)
    #expect(result.rows.allSatisfy { $0.time >= result.start })
    #expect(result.rows.filter { $0.status == .ambiguous }.count == 2)
    #expect(result.rows.filter { $0.status == .boundary }.count == 1)
    #expect(try HistoryComparison(trace: local, channel: temp, history: remote, windowMS: 100).matched == 1)
}

@Test func repeatedCandidateInsideGapMarginCannotCreateFalseUniquePair() throws {
    let local = sampleTrace([(0, 10), (1100, nil), (1200, 10), (1500, 11)])
    let remote = try series([(0, 10), (1390, 11), (1400, 10), (1510, 11), (3000, 11)])
    let result = try HistoryComparison(trace: local, channel: temp, history: remote, windowMS: 200)
    #expect(result.matched == 0)
    #expect(result.rows.filter { $0.status == .unavailable }.count == 2)
    #expect(result.rows.filter { $0.status == .ambiguous }.count == 2)
}

@Test func floatRepresentationNoiseIsIgnoredButExtraPhysicalPrecisionIsNot() throws {
    let x = 11.12, y = 11.13
    var stream = WatchJournal(started: Date(epochMS: 0))
    stream.report(.init(1, 0x402, 0), raw: 1112, at: Date(epochMS: 0))
    stream.report(.init(1, 0x402, 0), raw: 1113, at: Date(epochMS: 5000))
    let trace = stream.trace(at: Date(epochMS: 10_000))
    func compare(_ before: Double, _ after: Double) throws -> HistoryComparison {
        let data = try HAHistorySeries(binary: false, points: [
            .init(timeMS: 0, value: before), .init(timeMS: 1000, value: before.nextDown),
            .init(timeMS: 5050, value: after), .init(timeMS: 10_000, value: after)])
        return try HistoryComparison(trace: trace, channel: temp, history: data)
    }
    let same = try compare(x.nextUp, y.nextDown)
    #expect(same.rows.count == 1 && same.matched == 1)
    #expect(same.rows.first?.after == y && same.signedMedian == 50)
    #expect(try compare(x, y.nextUp.nextUp).matched == 1)
    #expect(try compare(x, y.nextUp.nextUp.nextUp).matched == 0)
    #expect(try compare(x, y + 0.000000001).matched == 0)
    #expect(try compare(x, 11.131).matched == 0)
    let power = TraceChannel(endpoint: 1, key: "energy_kwh")
    #expect(power.text(0.000001) != power.text(0))
}
