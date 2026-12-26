import AletheChat
import AletheFoundation
import Foundation
import Testing

private func tool(_ id: String, _ name: String, isError: Bool = false, input: JSONObject = [:]) -> ChatBlock {
    var block = ChatToolBlock(id: id, name: name, input: input, startedAt: 0)
    block.endedAt = 1
    block.isError = isError
    return .tool(block)
}

private func conversation(_ messages: [ChatMessage], agent: ChatAgent = .claude) -> ChatConversation {
    var made = ChatConversation(id: "c_1", agent: agent, title: "Backend", cwd: "/repo", model: "sonnet",
                                permissionMode: .acceptEdits, createdAt: 1, messages: messages)
    made.projectId = "p_1"
    made.effort = "high"
    return made
}

private func reply(_ id: String, _ blocks: [ChatBlock]) -> ChatMessage {
    .assistant(ChatAssistantMessage(id: id, blocks: blocks, startedAt: 0))
}

private func offerTool(_ input: JSONObject, ended: Bool = true) -> ChatToolBlock {
    var block = ChatToolBlock(id: "o1", name: "mcp__alethe__alethe_offer_chat", input: input, startedAt: 0)
    block.endedAt = ended ? 1 : nil
    return block
}

@Suite struct ChatOrchestrationTests {
    @Test func theActionIsReadFromClaudeAndCodexToolNames() {
        #expect(ChatOrchestration.action("mcp__alethe__alethe_delegate") == "delegate")
        #expect(ChatOrchestration.action("alethe.alethe_check") == "check")
        #expect(ChatOrchestration.action("Bash") == nil)
        #expect(ChatOrchestration.action("mcp__alethe__alethe_") == nil)
        #expect(ChatOrchestration.action("mcp__alethe__alethe_a-b") == nil)
    }

    @Test func checksAfterADelegateFoldIntoItsCount() {
        let fold = ChatOrchestration.fold([
            tool("a", "mcp__alethe__alethe_check"),
            tool("d", "mcp__alethe__alethe_delegate"),
            tool("c1", "mcp__alethe__alethe_check"),
            tool("b", "Bash"),
            tool("c2", "mcp__alethe__alethe_status"),
            tool("c3", "mcp__alethe__alethe_check", isError: true),
            tool("r", "mcp__alethe__alethe_release"),
        ])
        #expect(fold.hidden == ["c1", "c2"])
        #expect(fold.checks["d"] == 2)
        #expect(!fold.hides(tool("a", "mcp__alethe__alethe_check")))
    }

    @Test func theRunIsReadFromTheDelegateResult() {
        #expect(ChatOrchestration.runID(in: #"{"accepted":2,"runId" : "run-03","jobs":[]}"#) == "run-03")
        #expect(ChatOrchestration.runID(in: "error: no workers") == nil)
        #expect(ChatOrchestration.runID(in: nil) == nil)
    }

    @Test func theLatestDelegateAndThePromptBeforeItAreFound() {
        let user = ChatMessage.user(ChatUserMessage(id: "u1", text: "Split the work", at: 0))
        let chat = conversation([
            user,
            reply("a1", [tool("d1", "mcp__alethe__alethe_delegate"), tool("c1", "alethe.alethe_check")]),
            reply("a2", [tool("d2", "mcp__alethe__alethe_delegate", isError: true)]),
        ])
        let latest = ChatOrchestration.latestDelegate(in: chat)
        #expect(latest?.tool.id == "d1")
        #expect(latest?.checks == 1)
        #expect(ChatOrchestration.prompt(before: "d1", in: chat) == "Split the work")
        #expect(ChatOrchestration.prompt(before: "missing", in: chat) == "Split the work")
    }

    @Test func firstLineCutsAtTheLimit() {
        #expect(ChatOrchestration.firstLine("  one\ntwo", max: 10) == "one")
        #expect(ChatOrchestration.firstLine("abcdefghij", max: 5) == "abcd…")
    }

    @Test func anOfferNeedsABriefAndFallsBackToThisChatsAgent() throws {
        let chat = conversation([])
        #expect(ChatOffer(tool: offerTool(["title": .string("x"), "brief": .string("  ")]), in: chat) == nil)
        let offer = try #require(ChatOffer(tool: offerTool([
            "title": .string(" Login form "), "brief": .string("Build the login form"),
            "agent": .string("gemini"), "role": .string("frontend"),
        ]), in: chat))
        #expect(offer.title == "Login form")
        #expect(offer.role == "frontend")
        #expect(offer.agent == .claude)
        #expect(offer.briefTokens == 5)
    }

    @Test func anOfferWaitsForItsToolCallToEnd() {
        let input: JSONObject = ["title": .string("Login"), "brief": .string("Build it")]
        #expect(ChatOffer(tool: offerTool(input, ended: false), in: conversation([])) == nil)
        #expect(ChatOffer(tool: offerTool(input), in: conversation([])) != nil)
    }

    @Test func aBriefThatWouldRunACommandIsNotOffered() {
        #expect(ChatOffer(tool: offerTool(["title": .string("x"), "brief": .string("!rm -r build")]),
                          in: conversation([])) == nil)
        #expect(ChatOffer(tool: offerTool(["title": .string("x"), "brief": .string("/clear")]),
                          in: conversation([])) == nil)
        #expect(ChatOffer.sendsAsPrompt("Build the login page"))
    }

    @Test func anOfferIsNeverAskedAboutBecauseItsCardIsTheQuestion() {
        #expect(ChatApprovals.skipsApproval(.standard, tool: "mcp__alethe__alethe_offer_chat"))
        #expect(ChatApprovals.skipsApproval(.plan, tool: "alethe.alethe_offer_chat"))
        #expect(!ChatApprovals.skipsApproval(.standard, tool: "mcp__alethe__alethe_delegate"))
    }

    @Test func theAnswerIsReadFromTheOffersRecord() {
        var chat = conversation([])
        #expect(ChatOffer.answer("o1", in: chat) == .waiting)
        chat.offers = ["o1": "c_2", "o2": String?.none]
        #expect(ChatOffer.answer("o1", in: chat) == .opened("c_2"))
        #expect(ChatOffer.answer("o2", in: chat) == .kept)
    }

    @Test func theSideChatKeepsTheFolderAndTheModelOfTheSameAgent() throws {
        let source = conversation([])
        let same = try #require(ChatOffer(tool: offerTool(["title": .string("Login"), "brief": .string("b")]),
                                          in: source))
        let made = same.conversation(from: source, id: "c_2", at: 9)
        #expect(made.cwd == "/repo" && made.projectId == "p_1" && made.permissionMode == .acceptEdits)
        #expect(made.model == "sonnet" && made.effort == "high" && made.title == "Login")
        #expect(made.handoff?.fromId == "c_1" && made.handoff?.delivered == true)
        let other = try #require(ChatOffer(tool: offerTool(["brief": .string("Write the tests\nmore"),
                                                           "agent": .string("codex")]), in: source))
        let codex = other.conversation(from: source, id: "c_3", at: 9)
        #expect(codex.agent == .codex && codex.model.isEmpty && codex.effort == nil)
        #expect(codex.title == "Write the tests")
    }

    @Test func recordingAnAnswerIsKeptOnceAndSurvivesARoundTrip() async throws {
        let environment = ChatSessionEnvironment(program: { _ in nil })
        let session = ChatSession(conversation: conversation([]), environment: environment)
        #expect(await session.recordOffer("o1", chat: nil))
        #expect(await !session.recordOffer("o1", chat: "c_9"))
        #expect(await session.recordOffer("o2", chat: "c_2"))
        let saved = await session.snapshot.conversation
        let decoded = try JSONDecoder().decode(ChatConversation.self, from: JSONEncoder().encode(saved))
        #expect(ChatOffer.answer("o1", in: decoded) == .kept)
        #expect(ChatOffer.answer("o2", in: decoded) == .opened("c_2"))
    }
}
