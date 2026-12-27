@testable import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat catalog from the CLI's first answer")
struct ChatCatalogTests {
    private static let script = """
    printf '%s' "${ALETHE_PLANNER:-none}" > "$log.planner"
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"subtype":"initialize"'*)
          printf '{"type":"control_response","response":{"subtype":"success","request_id":"init","response":'
          printf '{"commands":[{"name":"review","description":"Review a PR","argumentHint":"<pr>"}],'
          printf '"agents":[{"name":"explorer","description":"Looks around"}],'
          echo '"models":[{"value":"opus","displayName":"Claude Opus","supportedEffortLevels":["low","high"]}]}}}'
          ;;
        *'"subtype":"mcp_status"'*)
          printf '{"type":"control_response","response":{"subtype":"success","request_id":"mcp","response":'
          echo '{"mcpServers":[{"name":"files","status":"connected","config":{"type":"stdio"}}]}}}'
          ;;
      esac
    done
    """

    private static func reply(_ id: String, _ body: JSONObject) -> JSONObject {
        let response: JSONObject = ["subtype": .string("success"), "request_id": .string(id), "response": .object(body)]
        return ["type": .string("control_response"), "response": .object(response)]
    }

    private static func servers(_ status: String) -> JSONObject {
        ["mcpServers": .array([.object(["name": .string("files"), "status": .string(status)])])]
    }

    @Test func theReadingAsksForServersAfterTheFirstAnswerAndWaitsWhileOneConnects() {
        var reading = ChatCatalogReading()
        #expect(reading.receive(["type": .string("system")]) == nil)
        #expect(reading.receive(Self.reply("init", [:])) == .askServers)
        #expect(reading.initialize?.isEmpty == true)
        #expect(reading.receive(Self.reply("mcp", Self.servers("pending"))) == .askServersAgain)
        #expect(reading.receive(Self.reply("mcp", Self.servers("connected"))) == .finished)
        #expect(reading.servers.map(\.status) == ["connected"])
    }

    @Test func theReadingGivesUpOnAServerThatNeverConnects() {
        var reading = ChatCatalogReading()
        _ = reading.receive(Self.reply("init", [:]))
        let pending = Self.reply("mcp", Self.servers("pending"))
        let steps = (0..<ChatCatalogReading.pollLimit).map { _ in reading.receive(pending) }
        #expect(steps.last == .finished)
        #expect(steps.dropLast().allSatisfy { $0 == .askServersAgain })
    }

    @Test func theCatalogReadsCommandsAgentsModelsAndServers() async throws {
        let cli = try FakeChatCLI(Self.script)
        var program = cli.program
        program.environment["ALETHE_PLANNER"] = "planner-1"
        let catalog = try await ChatCatalogReader.read(program, folder: cli.folder.path(percentEncoded: false))
        let review = ChatCatalogCommand(name: "review", description: "Review a PR", argumentHint: "<pr>")
        #expect(catalog.commands == [review])
        #expect(catalog.agents.map(\.name) == ["explorer"])
        #expect(catalog.models.first?.displayName == "Claude Opus")
        #expect(catalog.models.first?.supportedEffortLevels == ["low", "high"])
        #expect(catalog.mcpServers.map(\.transport) == ["stdio"])
        let planner = try String(contentsOf: cli.log.appendingPathExtension("planner"), encoding: .utf8)
        #expect(planner == "none")
        #expect(cli.arguments.contains("--permission-mode default"))
        #expect(!cli.arguments.contains("--resume"))
    }

    @Test func aCLIThatNeverAnswersEndsTheReadAtTheDeadline() async throws {
        let cli = try FakeChatCLI("while IFS= read -r line; do :; done\n")
        await #expect(throws: ChatCatalogError.noAnswer) {
            try await ChatCatalogReader.read(cli.program, folder: cli.folder.path(percentEncoded: false),
                                             deadline: .milliseconds(300))
        }
    }

    @Test func serversKeepTheirNameStatusAndTransport() {
        let config: JSONObject = ["type": .string("http")]
        let entry: JSONObject = ["name": .string("web"), "status": .string("needs-auth"), "scope": .string("user"),
                                 "config": .object(config)]
        let servers = ChatMcp.servers(["mcpServers": .array([.object(entry), .object(["status": .string("x")])])])
        #expect(servers.count == 1)
        #expect(servers.first?.status == ChatMcpServer.needsAuth)
        #expect(servers.first?.scope == "user")
        #expect(servers.first?.transport == "http")
        #expect(ChatMcp.servers(["mcpServers": .array([.object(["name": .string("a")])])]).first?.status == "pending")
    }
}
