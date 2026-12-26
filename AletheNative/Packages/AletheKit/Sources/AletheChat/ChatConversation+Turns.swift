extension ChatConversation {
    var openAssistantIndex: Int? {
        guard let last = messages.indices.last, case .assistant(let message) = messages[last],
              message.endedAt == nil else { return nil }
        return last
    }

    var openAssistant: ChatAssistantMessage? {
        guard let index = openAssistantIndex, case .assistant(let message) = messages[index] else { return nil }
        return message
    }

    mutating func withOpenAssistant(at now: Double, _ update: (inout ChatAssistantMessage) -> Void) {
        if updateOpenAssistant(update) { return }
        var fresh = ChatAssistantMessage(id: "a-\(ChatNumber.text(now))-\(messages.count)", startedAt: now)
        fresh.model = resolvedModel
        update(&fresh)
        messages.append(.assistant(fresh))
    }

    @discardableResult
    mutating func updateOpenAssistant(_ update: (inout ChatAssistantMessage) -> Void) -> Bool {
        guard let index = openAssistantIndex, case .assistant(var message) = messages[index] else { return false }
        update(&message)
        messages[index] = .assistant(message)
        return true
    }

    mutating func updateTool(_ id: String, _ change: (inout ChatToolBlock) -> Void) {
        for index in messages.indices.reversed() {
            guard case .assistant(var message) = messages[index],
                  ChatBlocks.updateTool(id, in: &message.blocks, change) else { continue }
            messages[index] = .assistant(message)
            return
        }
    }

    mutating func closeOpenTurn(at time: Double) {
        updateOpenAssistant { open in
            let endedAt = Swift.max(time, open.startedAt)
            open.endedAt = endedAt
            open.durationMs = endedAt - open.startedAt
            open.blocks = ChatBlocks.closeTools(open.blocks, at: endedAt)
        }
    }
}

enum ChatBlocks {
    static func updateTool(_ id: String, in blocks: inout [ChatBlock],
                           _ change: (inout ChatToolBlock) -> Void) -> Bool {
        for index in blocks.indices {
            guard case .tool(var tool) = blocks[index] else { continue }
            if tool.id == id {
                change(&tool)
                blocks[index] = .tool(tool)
                return true
            }
            guard var children = tool.children, updateTool(id, in: &children, change) else { continue }
            tool.children = children
            blocks[index] = .tool(tool)
            return true
        }
        return false
    }

    static func merge(_ existing: [ChatBlock], _ incoming: [ChatBlock]) -> [ChatBlock] {
        var next = existing
        for block in incoming {
            guard case .tool(let tool) = block,
                  let index = next.firstIndex(where: { toolID(of: $0) == tool.id }),
                  case .tool(var previous) = next[index] else {
                next.append(block)
                continue
            }
            previous.name = tool.name
            previous.input = tool.input
            next[index] = .tool(previous)
        }
        return next
    }

    static func closeTools(_ blocks: [ChatBlock], at time: Double) -> [ChatBlock] {
        blocks.map { block in
            guard case .tool(var tool) = block, tool.endedAt == nil else { return block }
            tool.endedAt = time
            return .tool(tool)
        }
    }

    static func toolID(of block: ChatBlock) -> String? {
        guard case .tool(let tool) = block else { return nil }
        return tool.id
    }
}
