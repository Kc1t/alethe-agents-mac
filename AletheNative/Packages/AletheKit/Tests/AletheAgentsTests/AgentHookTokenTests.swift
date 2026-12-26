@testable import AletheAgents
import Foundation
import Synchronization
import Testing

@Suite(.timeLimit(.minutes(1))) struct AgentHookTokenTests {
    private let token = "tok3nNotOnTheCommandLine"

    private var scripts: [String] {
        [AgentHookWiring.codexForwarder(endpoint: "http://127.0.0.1:5000", token: token),
         AgentHookWiring.codexHookForwarder(endpoint: "http://127.0.0.1:5000", token: token)]
    }

    @Test func theTokenNeverReachesCurlsArguments() {
        for script in scripts {
            let lines = script.split(separator: "\n").map(String.init)
            let carrying = lines.filter { $0.contains(token) }
            #expect(carrying == [#"header = "X-Alethe-Token: \#(token)""#])
            #expect(!lines.contains { $0.contains("X-Alethe-Token") && $0.contains("-H") })
        }
    }

    @Test func theForwarderStillDeliversTheEvent() async throws {
        let received = Mutex<[String]>([])
        let server = AgentHookServer(token: token) { agent, tab, body in
            received.withLock { $0.append("\(agent)|\(tab)|\(String(bytes: body, encoding: .utf8) ?? "")") }
        }
        let endpoint = try #require(await server.start())
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-hook-token-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appending(path: "codex-notify.sh")
        try Data(AgentHookWiring.codexForwarder(endpoint: endpoint, token: server.token).utf8).write(to: script)
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = [script.path, "tab1", #"{"type":"agent-turn-complete"}"#]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        #expect(received.withLock { $0 } == [#"codex|tab1|{"type":"agent-turn-complete"}"#])
    }
}
