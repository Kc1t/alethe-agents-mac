import AletheIntegrations
import AletheModel
@testable import AletheOrchestrator
import Foundation
import Testing

private struct SilentHandler: OrchestratorToolHandler {
    func callTool(name: String, arguments: OrderedJSONObject, planner: String?) async throws -> OrderedJSON {
        "core"
    }
}

private func windowsOffer() throws -> OrderedJSON {
    let url = try #require(Bundle.module.url(forResource: "tools", withExtension: "json",
                                             subdirectory: "Fixtures/windows"))
    let tools = try OrderedJSON.parse(Data(contentsOf: url)).arrayValue ?? []
    return try #require(tools.first { $0.objectValue?["name"] == "alethe_offer_chat" })
}

private func names(_ tools: OrderedJSON) -> [String] {
    tools.arrayValue?.compactMap { $0.objectValue?["name"]?.stringValue } ?? []
}

private func offer(_ arguments: OrderedJSONObject, planner: String? = "chat-abc") -> String? {
    do {
        let reply = try ChatPlannerTools.offer(arguments, planner: planner)
        return reply.objectValue?["offered"] == true ? nil : "not offered"
    } catch {
        return String(describing: error)
    }
}

@Suite struct ChatPlannerToolsTests {
    @Test func theOfferToolIsWindowsText() throws {
        #expect(ChatPlannerTools.tools.arrayValue == [try windowsOffer()])
    }

    @Test func onlyAChatPlannerSeesTheOfferTool() {
        let router = PlannerToolRouter(core: SilentHandler(), workspace: nil)
        #expect(names(router.tools(for: "chat-abc")).last == "alethe_offer_chat")
        #expect(!names(router.tools(for: "pty-1")).contains("alethe_offer_chat"))
        #expect(!names(router.tools(for: nil)).contains("alethe_offer_chat"))
        #expect(Array(names(router.tools(for: "chat-abc")).dropLast()) == names(router.tools))
        #expect(ChatPlannerTools.plannerID(conversation: "abc") == "chat-abc")
        #expect(ChatPlannerTools.conversation(ofPlanner: "chat-abc") == "abc")
        #expect(ChatPlannerTools.conversation(ofPlanner: "pty-1") == nil)
    }

    @Test func onlyAChatPlannerIsToldAboutSideChats() throws {
        let chat = PlannerInstructions.make(workers: ["codex"], limit: 2, ruleSets: [], sideChats: true)
        let terminal = PlannerInstructions.make(workers: ["codex"], limit: 2, ruleSets: [])
        #expect(chat.contains("call alethe_offer_chat"))
        #expect(!terminal.contains("alethe_offer_chat"))
        #expect(chat.replacingOccurrences(of: ChatPlannerTools.instructions, with: "") == terminal)
        let sides = try #require(chat.range(of: "\nSide chats\n"))
        let working = try #require(chat.range(of: "\nWorking with workers\n"))
        #expect(sides.lowerBound < working.lowerBound)
    }

    @Test func theCoreTellsOnlyAChatPlannerAboutSideChats() async {
        let core = OrchestratorCore()
        #expect(await core.instructions(planner: "chat-x")?.contains("\nSide chats\n") == true)
        #expect(await core.instructions(planner: "pty-1")?.contains("Side chats") == false)
    }

    @Test func anOfferIsCheckedLikeWindows() {
        let good: OrderedJSONObject = ["title": "Login form", "brief": "Build the login form"]
        #expect(offer(good) == nil)
        #expect(offer(good, planner: "pty-1") == "only a chat in Alethe can offer a new chat")
        #expect(offer(good, planner: nil) == "only a chat in Alethe can offer a new chat")
        #expect(offer(["title": "x", "brief": "  "]) == "title and brief must not be empty")
        #expect(offer(["title": "x", "brief": "y", "agent": "gemini"]) == "unknown agent gemini: use claude or codex")
        #expect(offer(["title": "x"]) == "brief is required")
        let longRole = String(repeating: "a", count: 41)
        #expect(offer(["title": "x", "brief": "y", "role": .string(longRole)]) == "role must be one or two words")
        #expect(offer(["title": "x", "brief": "y", "agent": "codex", "role": "tests"]) == nil)
        let accented = String(repeating: "e\u{301}", count: 21)
        #expect(offer(["title": "x", "brief": "y", "role": .string(accented)]) == "role must be one or two words")
    }

    @Test func theRouterAnswersTheOfferItselfAndPassesTheRestOn() async throws {
        let router = PlannerToolRouter(core: SilentHandler(), workspace: nil)
        let offered = try await router.callTool(name: "alethe_offer_chat", arguments: ["title": "x", "brief": "y"],
                                                planner: "chat-abc")
        #expect(offered.objectValue?["note"]?.stringValue == ChatPlannerTools.offeredNote)
        #expect(try await router.callTool(name: "alethe_status", arguments: [:], planner: "chat-abc") == "core")
    }
}
