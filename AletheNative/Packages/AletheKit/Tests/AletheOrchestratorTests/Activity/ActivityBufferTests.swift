import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct ActivityBufferTests {
    private typealias Fixture = ActivityFixture

    @Test func theBufferKeepsTheNewestItemsWithinItsCaps() {
        var buffer = WorkerActivityBuffer()
        for number in 0..<(ActivityLimits.maxItems + 10) {
            buffer.push("status", kind: .status, now: UInt64(number)) { $0.text = "step \(number)" }
        }
        #expect(buffer.items.count == ActivityLimits.maxItems)
        #expect(buffer.items.first?.text == "step 10")
        #expect(buffer.items.last?.seq == UInt64(ActivityLimits.maxItems + 10))

        let fill = Fixture.repeated("x", ActivityLimits.textChars)
        var heavy = WorkerActivityBuffer()
        for number in 0..<100 {
            heavy.upsert("msg-\(number)", kind: .message, now: 0) { $0.text = fill }
        }
        #expect(heavy.bytes <= ActivityLimits.maxBytes)
        #expect(heavy.bytes == heavy.items.map(\.weight).reduce(0, +))
        #expect(heavy.items.count == ActivityLimits.maxBytes / ActivityLimits.textChars)
        #expect(heavy.items.last?.id == "msg-99")

        var tight = WorkerActivityBuffer()
        tight.upsert(ActivityLimits.planID, kind: .plan, now: 0) { $0.text = "plan" }
        for number in 0..<(ActivityLimits.maxBytes / ActivityLimits.textChars) {
            tight.upsert("msg-\(number)", kind: .message, now: 0) { $0.text = fill }
        }
        #expect(tight.items.count == ActivityLimits.maxBytes / ActivityLimits.textChars + 1)
        tight.update(ActivityLimits.planID, now: 0) { $0.text = Fixture.repeated("y", ActivityLimits.textChars) }
        #expect(tight.items.first?.id == ActivityLimits.planID)
        #expect(tight.position("msg-0") == nil)
        #expect(tight.bytes <= ActivityLimits.maxBytes)
    }

    @Test func longTextsAreCutAtCharacterBoundaries() {
        var buffer = WorkerActivityBuffer()
        let mixed = "\u{E3}\u{20AC}\u{1F600}"
        for _ in 0..<3 {
            Fixture.codex(&buffer, Fixture.notify("item/agentMessage/delta", [
                "itemId": "m", "delta": .string(Fixture.repeated(mixed, 1_500)),
            ]))
        }
        let message = buffer.item("m")?.text ?? ""
        #expect(message.unicodeScalars.count == ActivityLimits.textChars)
        #expect(message.hasSuffix(mixed))

        let long = "echo " + Fixture.repeated("\u{E9}", ActivityLimits.textChars)
        Fixture.codex(&buffer, Fixture.notify("item/started", [
            "item": ["type": "commandExecution", "id": "c", "command": .string(long), "status": "inProgress"],
        ]))
        let command = buffer.item("c")?.text ?? ""
        #expect(command.unicodeScalars.count == ActivityLimits.textChars + 1)
        #expect(command.hasPrefix("echo \u{E9}") && command.hasSuffix("…"))

        for _ in 0..<5 {
            Fixture.codex(&buffer, Fixture.notify("item/commandExecution/outputDelta", [
                "itemId": "c", "delta": .string(Fixture.repeated("\u{E7}", 1_000) + "\n"),
            ]))
        }
        let output = buffer.item("c")?.detail ?? ""
        #expect(output.unicodeScalars.count == ActivityLimits.detailChars)
        #expect(output.hasSuffix("\u{E7}\n"))

        Fixture.codex(&buffer, Fixture.notify("item/completed", [
            "item": ["type": "commandExecution", "id": "c", "command": "x", "status": "completed", "exitCode": 0],
        ]))
        #expect(buffer.item("c")?.detail?.hasSuffix("\u{E7}") == true)
        #expect(buffer.bytes == buffer.items.map(\.weight).reduce(0, +))
    }

    @Test func hugeOutputsAreReadFromTheirTailAndKeptWithinTheDetailLimit() {
        var buffer = WorkerActivityBuffer()
        let huge = Fixture.repeated("\u{20AC}", 500_000) + "end\n"
        Fixture.codex(&buffer, Fixture.notify("item/completed", [
            "item": [
                "type": "commandExecution", "id": "big", "command": "x", "status": "completed", "exitCode": 0,
                "aggregatedOutput": .string(huge),
            ],
        ]))
        let big = buffer.item("big")?.detail ?? ""
        #expect(big.unicodeScalars.count == ActivityLimits.detailChars)
        #expect(big.hasSuffix("\u{20AC}end"))

        Fixture.claude(&buffer, Fixture.assistant("u1", [
            "type": "tool_use", "id": "toolu_r", "name": "Read", "input": [:],
        ]))
        let read = "\u{E9}" + Fixture.repeated("\u{1F600}", 300_000)
        Fixture.claude(&buffer, Fixture.toolResult("toolu_r", .string(read)))
        #expect(buffer.item("toolu_r")?.detail?.unicodeScalars.count == ActivityLimits.detailChars)
        #expect(buffer.bytes == buffer.items.map(\.weight).reduce(0, +))
    }

    @Test func identicalItemsAreNotEmittedAgainOrGivenANewTimestamp() {
        var buffer = WorkerActivityBuffer()
        let message = Fixture.notify("item/completed", ["item": ["id": "m", "type": "agentMessage", "text": "Done"]])
        Fixture.codex(&buffer, message, now: 10)
        let first = buffer.takeChanged()
        #expect(first.count == 1)
        Fixture.codex(&buffer, message, now: 20)
        #expect(!buffer.dirty)
        #expect(buffer.takeChanged().isEmpty)
        #expect(buffer.item("m")?.at == 10)

        Fixture.codex(&buffer, Fixture.notify("item/completed", [
            "item": ["id": "m", "type": "agentMessage", "text": "Corrected"],
        ]), now: 30)
        let changed = buffer.takeChanged()
        #expect(changed.map(\.text) == ["Corrected"])
        #expect(changed.first?.at == 30)
        #expect(changed.first?.seq == first.first?.seq)
    }

    @Test func onlyItemsChangedSinceTheLastTakeAreHandedOut() {
        var buffer = WorkerActivityBuffer()
        Fixture.codex(&buffer, Fixture.notify("turn/started", ["turn": ["id": "t1"]]))
        Fixture.codex(&buffer, Fixture.notify("item/agentMessage/delta", ["itemId": "m", "delta": "Hi"]))
        #expect(buffer.dirty)
        #expect(Fixture.ids(buffer.takeChanged()) == ["turn:t1:started", "m"])
        #expect(!buffer.dirty)
        #expect(buffer.takeChanged().isEmpty)

        Fixture.codex(&buffer, Fixture.notify("item/agentMessage/delta", ["itemId": "m", "delta": " there"]))
        let changed = buffer.takeChanged()
        #expect(Fixture.ids(changed) == ["m"])
        #expect(changed.first?.text == "Hi there" && changed.first?.seq == 2)

        Fixture.codex(&buffer, Fixture.notify("turn/completed", ["turn": ["id": "t1", "status": "completed"]]))
        #expect(Fixture.ids(buffer.takeChanged()) == ["turn:t1:ended"])
        #expect(buffer.items.count == 3)
    }
}
