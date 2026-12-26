import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat queue")
struct ChatQueueTests {
    private static func conversation(_ blocks: [ChatBlock]) -> ChatConversation {
        var conversation = ChatConversation(id: "c", agent: .claude, title: "Chat", cwd: "/repo", model: "opus",
                                            createdAt: 0)
        conversation.messages = [
            .user(ChatUserMessage(id: "u-1", text: "go", at: 0)),
            .assistant(ChatAssistantMessage(id: "a-1", blocks: blocks, startedAt: 0)),
        ]
        return conversation
    }

    private static let also = ChatUserMessage(id: "u-2", text: "also this", at: 50)

    private static func reply(_ message: ChatMessage?) -> ChatAssistantMessage? {
        guard case .assistant(let reply) = message else { return nil }
        return reply
    }

    @Test func slashCommandsAndShellRunsWaitForTheTurnToEnd() {
        #expect(ChatQueue.joinsRunningTurn("use the other file"))
        #expect(!ChatQueue.joinsRunningTurn("/compact"))
        #expect(!ChatQueue.joinsRunningTurn("  !git status"))
        #expect(ChatQueue.joinsRunningTurn("!"))
    }

    @Test func aMessageLandsAfterWhatWasDoneAndOpensAReplyBelowIt() {
        var conversation = Self.conversation([.tool(ChatToolBlock(id: "t1", name: "Bash", startedAt: 1))])
        conversation.interject(Self.also)
        #expect(conversation.messages.map(\.id) == ["u-1", "a-1", "u-2", "a-u-2"])
        #expect(Self.reply(conversation.messages[1])?.endedAt == 50)
        #expect(Self.reply(conversation.messages.last)?.endedAt == nil)
    }

    @Test func noEmptyReplyIsLeftWhenNothingWasAnsweredYet() {
        var conversation = Self.conversation([])
        conversation.interject(Self.also)
        #expect(conversation.messages.map(\.id) == ["u-1", "u-2", "a-u-2"])
    }

    @Test func aStoppedTurnHoldsTheQueue() {
        var conversation = Self.conversation([])
        #expect(!ChatQueue.lastTurnStopped(conversation))
        var stopped = ChatAssistantMessage(id: "a-1", startedAt: 0)
        stopped.interrupted = true
        conversation.messages[1] = .assistant(stopped)
        #expect(ChatQueue.lastTurnStopped(conversation))
    }

    @Test func theQueueIsWrittenAndReadBack() throws {
        let entry = ChatIndexEntry(conversation: Self.conversation([]), messageCount: 2)
        let attachment = ChatAttachment(path: "/repo/a.png", name: "a.png", size: 3, image: true)
        let queued = [ChatQueuedMessage(id: "q-1", text: "next", attachments: [attachment])]
        let index = ChatIndex(entries: [entry], queued: ["c": queued, "gone": queued])
        let data = try JSONEncoder().encode(index)
        let read = try JSONDecoder().decode(ChatIndex.self, from: data)
        #expect(read.queued == ["c": queued])
        #expect(String(bytes: data, encoding: .utf8)?.contains(#""queued""#) == true)
        let empty = try JSONEncoder().encode(ChatIndex(entries: [entry]))
        #expect(String(bytes: empty, encoding: .utf8)?.contains("queued") == false)
    }
}
