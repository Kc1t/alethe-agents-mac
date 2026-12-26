import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct ChatPaneTests {
    private let windowsProject = Data(#"""
    {"id":"web-project","name":"Shop","color":"#ef4444","defaultCwd":"/work/shop","createdAt":10,
     "terminals":[
       {"id":"chat-pane","kind":"chat","name":"Fix the cart","cwd":"/work/shop","tabs":[],"activeTabId":"",
        "disabled":false,"laneVisible":true,"lastUsedAt":20,"chatConversationId":"chat-mk1-a2b3c4","customName":true}
     ]}
    """#.utf8)

    private func json(_ data: Data) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: data)
    }

    @Test func aChatPaneSavesItsConversation() throws {
        let content = PaneContent.chat(conversationId: "chat-1")
        let data = try JSONEncoder().encode(content)
        #expect(try json(data) == .object(["kind": .string("chat"), "chatConversationId": .string("chat-1")]))
        #expect(try JSONDecoder().decode(PaneContent.self, from: data) == content)
        #expect(content.kind == .chat && content.kindName == "chat" && !content.isUnknown && !content.isTerminal)
        #expect(content.chatConversationId == "chat-1")
        #expect(PaneContent.terminal.chatConversationId == nil)
    }

    @Test func aWindowsChatPaneComesInAndGoesBackWithItsConversation() throws {
        let project = try WebProjectFile.decode(windowsProject)
        let pane = try #require(project.panes.first)
        #expect(pane.content == .chat(conversationId: "chat-mk1-a2b3c4"))
        #expect(pane.tabs.isEmpty)
        let terminals = try json(WebProjectFile.data(project)).objectValue?["terminals"]?.arrayValue ?? []
        #expect(terminals.count == 1)
        let terminal = terminals.first?.objectValue
        #expect(terminal?["kind"] == .string("chat"))
        #expect(terminal?["chatConversationId"] == .string("chat-mk1-a2b3c4"))
        #expect(terminal?["name"] == .string("Fix the cart"))
        #expect(terminal?["customName"] == .bool(true))
        #expect(terminal?["tabs"] == .array([]))
    }

    @Test func aNewChatPaneExportsItsConversation() throws {
        let pane = Pane(content: .chat(conversationId: "chat-new"))
        let project = Project(name: "a", folder: "/a", panes: [pane])
        let terminals = try json(WebProjectFile.data(project)).objectValue?["terminals"]?.arrayValue ?? []
        let terminal = terminals.first?.objectValue
        #expect(terminal?["kind"] == .string("chat"))
        #expect(terminal?["chatConversationId"] == .string("chat-new"))
    }
}
