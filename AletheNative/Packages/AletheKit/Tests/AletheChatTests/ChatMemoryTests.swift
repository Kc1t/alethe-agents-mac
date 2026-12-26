import AletheChat
import Foundation
import Testing

@Suite struct ChatMemoryTests {
    private func conversation(_ id: String, messages: [String] = []) -> ChatConversation {
        let items = messages.map { ChatMessage.user(ChatUserMessage(id: $0, text: $0, at: 0)) }
        return ChatConversation(id: id, agent: .claude, title: id, cwd: "/a", model: "", createdAt: 0, messages: items)
    }

    private func index(_ entries: [(String, Int)]) -> ChatIndex {
        ChatIndex(entries: entries.map { ChatIndexEntry(conversation: conversation($0.0), messageCount: $0.1) })
    }

    @Test func messagesStayOnDiskUntilAPaneShowsThem() {
        var memory = ChatMemory()
        let conversations = memory.conversations(from: index([("a", 2), ("b", 0)]))
        let allLight = conversations.allSatisfy(\.messages.isEmpty)
        #expect(allLight)
        #expect(memory.isOnDisk("a") && !memory.isOnDisk("b"))
        #expect(memory.hasMessages(conversations[0]) && !memory.hasMessages(conversations[1]))
        #expect(memory.idsToRead(shown: ["a", "b", "a"]) == ["a"])
        let loaded = memory.withMessages([.unknown(["id": .string("m1")])], of: "a", in: conversations)
        #expect(loaded?.first?.messages.map(\.id) == ["m1"])
        #expect(!memory.isOnDisk("a"))
        #expect(memory.withMessages([], of: "a", in: conversations) == nil)
    }

    @Test func savesOnlyTheConversationsThatChanged() {
        var memory = ChatMemory()
        var conversations = [conversation("a", messages: ["1"]), conversation("b", messages: ["2"])]
        let first = memory.plan(conversations)
        #expect(first.changed.map(\.id) == ["a", "b"])
        #expect(first.index.entries.map(\.messageCount) == [1, 1])
        let listOnly = first.index.entries.allSatisfy(\.conversation.messages.isEmpty)
        #expect(listOnly)
        memory.didWrite(first)
        conversations[1] = conversation("b", messages: ["2", "3"])
        #expect(memory.plan(conversations).changed.map(\.id) == ["b"])
    }

    @Test func dropsTheMessagesOfSavedConversationsNobodyUses() {
        var memory = ChatMemory()
        let conversations = [conversation("a", messages: ["1"]), conversation("b", messages: ["2"])]
        let plan = memory.plan(conversations)
        #expect(memory.withoutSavedMessages(conversations, inUse: []) == nil)
        memory.didWrite(plan)
        let light = memory.withoutSavedMessages(conversations, inUse: ["b"])
        #expect(light?.map(\.messages.count) == [0, 1])
        #expect(memory.isOnDisk("a"))
        #expect(memory.plan(light ?? []).changed.isEmpty)
        #expect(memory.plan(light ?? []).index.entries.first?.messageCount == 1)
    }

    @Test func deletesTheConversationsThatAreGone() {
        var memory = ChatMemory()
        _ = memory.conversations(from: index([("a", 3)]))
        let plan = memory.plan([conversation("b", messages: ["1"])])
        #expect(plan.gone == ["a"])
        #expect(!memory.isOnDisk("a"))
        #expect(memory.plan([]).gone.isEmpty)
    }

    @Test func aConversationWhoseIdCannotNameAFileKeepsItsMessagesInTheList() {
        var memory = ChatMemory()
        let plan = memory.plan([conversation("../x", messages: ["1"])])
        #expect(plan.changed.isEmpty)
        #expect(plan.index.entries.first?.messageCount == nil)
        #expect(plan.index.entries.first?.conversation.messages.count == 1)
    }
}
