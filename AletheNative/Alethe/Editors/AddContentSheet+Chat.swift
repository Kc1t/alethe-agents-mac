import AletheChat
import AletheModel
import SwiftUI

extension AddContentSheet {
    static let chatOption = Option(kind: .chat, title: "addContent.chat", detail: "addContent.chat.detail",
                                   symbol: "bubble.left.and.bubble.right") { _ in
        .chat(conversationId: ChatIdentifier.make())
    }
}
