public enum ChatApprovalChoices {
    public static let planTool = "ExitPlanMode"
    public static let keepPlanningMessage = "The user wants to keep planning. Do not start yet."
    public static let skipMessage = "The user skipped the question."
    public static let skip = ChatApprovalAnswer(decision: .deny, message: skipMessage)
    public static let deny = ChatApprovalAnswer(decision: .deny)
    public static let allow = ChatApprovalAnswer(decision: .allow)
    public static let allowSession = ChatApprovalAnswer(decision: .allowSession)
    public static let keepPlanning = ChatApprovalAnswer(decision: .deny, message: keepPlanningMessage)
    public static let approvePlanAsking = ChatApprovalAnswer(decision: .allow, mode: .standard)
    public static let approvePlan = ChatApprovalAnswer(decision: .allow, mode: .acceptEdits)

    public static func deny(note: String) -> ChatApprovalAnswer {
        ChatApprovalAnswer(decision: .deny, message: note)
    }

    public static func isPlan(_ approval: ChatApproval) -> Bool {
        approval.questions == nil && approval.tool == planTool
    }

    public static func offersSession(_ approval: ChatApproval) -> Bool {
        approval.agent == .codex || !(approval.suggestions ?? []).isEmpty
    }

    public static func planText(_ approval: ChatApproval) -> String {
        approval.input["plan"]?.stringValue ?? approval.detail
    }
}
