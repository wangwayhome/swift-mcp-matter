import Foundation
import Testing
@testable import swift_mcp_matter

@Test func initialChangesAndLossAreDifferent() {
    var stream = EventBuffer()
    let temp = AttributeKey(1, 1026, 0)
    stream.updateState("reachable")
    stream.report(temp, raw: 2100)
    stream.report(temp, raw: 2100)
    stream.report(temp, raw: 2101)
    stream.report(.init(0, 0x28, 15), raw: "never retain serial number")
    stream.updateState("unreachable")
    stream.updateState("reachable")
    stream.report(temp, raw: 2101)
    #expect(stream.events.map(\.kind) == ["availability", "initial", "change", "availability", "availability", "initial"])
    #expect(stream.events[2].value == .number(21.01))
}

@Test func boundedReportsAndPagination() {
    var stream = EventBuffer()
    for i in 0..<300 { stream.add("event", "sample \(i)") }
    #expect(stream.events.count == 256)
    let first = stream.page(after: 0, limit: 4)
    #expect(first["gap"] as? Bool == true)
    #expect(first["next"] as? Int == 48)
    let second = stream.page(after: 48, limit: 4)
    #expect(second["gap"] as? Bool == false)
    #expect(second["next"] as? Int == 52)
    #expect(stream.page(after: 400, limit: 4)["gap"] as? Bool == true)
}
