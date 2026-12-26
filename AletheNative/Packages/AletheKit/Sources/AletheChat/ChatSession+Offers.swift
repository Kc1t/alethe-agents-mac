import Foundation

extension ChatSession {
    public func recordOffer(_ toolID: String, chat: String?) {
        var offers = state.conversation.offers ?? [:]
        guard offers[toolID] == nil else { return }
        offers.updateValue(chat, forKey: toolID)
        state.conversation.offers = offers
        publish()
    }
}
