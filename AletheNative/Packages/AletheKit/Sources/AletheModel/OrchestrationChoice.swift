import Foundation

public enum OrchestrationChoice: Hashable, Sendable {
    case chosen, declined, undecided
}

extension Project {
    public func orchestrationChoice(tab: TabID) -> OrchestrationChoice {
        orchestrationChoice(panes.first { $0.tabs.contains { $0.id == tab } })
    }

    public func orchestrationChoice(conversation id: String) -> OrchestrationChoice {
        orchestrationChoice(panes.first { $0.content == .chat(conversationId: id) })
    }

    private func orchestrationChoice(_ pane: Pane?) -> OrchestrationChoice {
        guard let pane else { return .undecided }
        let boarded = (paneGroups ?? []).contains { $0.kind == "orchestration" && $0.paneIds.contains(pane.id) }
        if boarded || pane.orchestrate == true { return .chosen }
        return pane.orchestrate == false ? .declined : .undecided
    }
}
