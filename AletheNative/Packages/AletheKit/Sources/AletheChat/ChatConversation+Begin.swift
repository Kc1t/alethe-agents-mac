extension ChatConversation {
    mutating func beginTurn(prompt: String, attachments: [ChatAttachment], at now: Double) {
        if untitled == true {
            title = ChatFormat.titleFromPrompt(prompt)
            untitled = nil
        }
        updatedAt = now
        openedInTerminalAt = nil
        let stamp = ChatNumber.text(now)
        let user = ChatUserMessage(id: "u-\(stamp)", text: prompt, at: now,
                                   attachments: attachments.isEmpty ? nil : attachments)
        var reply = ChatAssistantMessage(id: "a-\(stamp)", startedAt: now)
        reply.model = resolvedModel
        messages += [.user(user), .assistant(reply)]
    }
}
