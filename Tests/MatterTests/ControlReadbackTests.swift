import Foundation
import Testing
@testable import swift_mcp_matter

@Test func delayedTransitionReadsUntilTarget() async throws {
    var reads = 0
    let reply = await ControlReadback.observe(expected: ["level": .number(127)], attempts: 4, interval: .zero) {
        reads += 1
        return ["level": .number(reads < 3 ? 229 : 127)]
    }
    #expect(reads == 3 && reply.verified)
    #expect(reply.error == nil)
    let data = reply.json(id: 1, endpoint: 1, expected: ["level": .number(127)])
    #expect(data["acknowledged"] as? Bool == true)
    #expect(data["level"] as? Double == 127)
    _ = try MatterJSON.stringify(data)
}

@Test func acknowledgementIsNotProofOfState() async {
    var reads = 0
    let target: [String: Reading] = ["hue": .number(98), "saturation": .number(33)]
    let reply = await ControlReadback.observe(expected: target, attempts: 3, interval: .zero) {
        reads += 1
        return ["hue": .number(98), "saturation": .number(34)]
    }
    #expect(reads == 3 && !reply.verified)
    #expect(reply.actual["saturation"] == .number(34))
    let json = reply.json(id: 1, endpoint: 1, expected: target)
    #expect(json["verified"] as? Bool == false)
    #expect(json["acknowledged"] as? Bool == true)
}

@Test func failedReadbackPreservesAcknowledgement() async {
    let target: [String: Reading] = ["on": .flag(true)]
    let reply = await ControlReadback.observe(expected: target) { throw MatterError.timeout("timeout") }
    let result = reply.json(id: 1, endpoint: 1, expected: target)
    #expect(result["on"] == nil)
    #expect(result["acknowledged"] as? Bool == true)
    #expect(result["verified"] as? Bool == false)
    #expect(result["readback_error"] != nil)
}

@Test func cancelledFadeDoesNotStartARead() async {
    let task = Task {
        await ControlReadback.observe(expected: ["on": .flag(true)], transition: 50) {
            Issue.record("read after cancellation")
            return [:]
        }
    }
    task.cancel()
    let result = await task.value
    #expect(result.error != nil)
    #expect(!result.verified)
}
