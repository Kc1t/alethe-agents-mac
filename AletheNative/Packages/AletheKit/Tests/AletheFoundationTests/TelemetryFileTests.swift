@testable import AletheFoundation
import Foundation
import Testing

@Suite struct TelemetryFileTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "alethe-telemetry-file-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func writtenObject(for event: BusEvent) async throws -> [String: Any] {
        let telemetry = Telemetry(logsDirectory: directory)
        await telemetry.record(event)
        let text = try String(contentsOf: directory.appending(path: Telemetry.fileName), encoding: .utf8)
        let line = try #require(text.split(separator: "\n").first)
        return try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }

    @Test func theFileKeepsOnlyIdentifiersAndNumbers() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let event = BusEvent(type: "AgentSpawned", timestampMS: 7, correlationID: "c-1", taskID: "t-1", agentID: "a-1",
                             data: .object(["prompt": .string("rename the billing module"),
                                            "cwd": .string("/Users/someone/work"),
                                            "duration_ms": .number(12), "cost_usd": .number(0.5),
                                            "tokens": .number(900)]))
        let object = try await writtenObject(for: event)
        #expect(object["event_type"] as? String == "AgentSpawned")
        #expect(object["timestamp_ms"] as? Int == 7)
        #expect(object["correlation_id"] as? String == "c-1")
        #expect(object["task_id"] as? String == "t-1")
        #expect(object["agent_id"] as? String == "a-1")
        let data = try #require(object["data"] as? [String: Any])
        #expect(Set(data.keys) == ["duration_ms", "cost_usd"])
    }

    @Test func eventsWithoutNumbersKeepAnEmptyData() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let event = BusEvent(type: "PlanningUpdated", timestampMS: 1, correlationID: "c",
                             data: .object(["note": .string("text"), "memory_mb": .string("12")]))
        let object = try await writtenObject(for: event)
        let data = try #require(object["data"] as? [String: Any])
        #expect(data.isEmpty)
    }
}
