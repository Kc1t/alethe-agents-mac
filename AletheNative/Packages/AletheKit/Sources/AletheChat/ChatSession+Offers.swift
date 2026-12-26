import Foundation

extension ChatSession {
    @discardableResult
    public func recordOffer(_ toolID: String, chat: String?) -> Bool {
        var offers = state.conversation.offers ?? [:]
        guard offers[toolID] == nil else { return false }
        offers.updateValue(chat, forKey: toolID)
        state.conversation.offers = offers
        publish()
        return true
    }
}
