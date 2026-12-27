@testable import AletheChat
import AletheFoundation
import Testing

@Suite("What each approval answer sends")
struct ChatApprovalCardTests {
    private static func claude(_ tool: String = "Bash") -> ChatApproval {
        ChatApproval(requestId: .string("r1"), agent: .claude, tool: tool, detail: "ls",
                     input: ["command": .string("ls")])
    }

    private static func body(_ reply: JSONObject) -> JSONObject? {
        reply["response"]?.objectValue?["response"]?.objectValue
    }

    private static func question(_ id: String, multi: Bool) -> ChatQuestion {
        let options = [ChatQuestionOption(label: "A", description: ""), ChatQuestionOption(label: "B", description: "")]
        return ChatQuestion(id: id, header: id, question: id, options: options, multiSelect: multi, allowOther: true)
    }

    @Test func denyingWithANoteSendsTheNote() {
        let reply = ClaudeChatReplies.reply(to: Self.claude(), with: ChatApprovalChoices.deny(note: "use rg instead"))
        #expect(Self.body(reply)?["behavior"]?.stringValue == "deny")
        #expect(Self.body(reply)?["message"]?.stringValue == "use rg instead")
    }

    @Test func keepingThePlanTellsTheAgentNotToStart() {
        let plan = Self.claude(ChatApprovalChoices.planTool)
        #expect(ChatApprovalChoices.isPlan(plan))
        let reply = ClaudeChatReplies.reply(to: plan, with: ChatApprovalChoices.keepPlanning)
        #expect(Self.body(reply)?["message"]?.stringValue == ChatApprovalChoices.keepPlanningMessage)
    }

    @Test func approvingThePlanSwitchesTheMode() {
        let plan = Self.claude(ChatApprovalChoices.planTool)
        let accept = Self.body(ClaudeChatReplies.reply(to: plan, with: ChatApprovalChoices.approvePlan))
        let asking = Self.body(ClaudeChatReplies.reply(to: plan, with: ChatApprovalChoices.approvePlanAsking))
        let acceptMode = accept?["updatedPermissions"]?.arrayValue?.first?.objectValue?["mode"]
        let askingMode = asking?["updatedPermissions"]?.arrayValue?.first?.objectValue?["mode"]
        #expect(acceptMode == .string("acceptEdits"))
        #expect(askingMode == .string("default"))
    }

    @Test func codexOffersTheWholeChatAndSendsItsDecision() {
        let approval = ChatApproval(requestId: .number(7), agent: .codex, tool: "Bash", detail: "ls")
        #expect(ChatApprovalChoices.offersSession(approval))
        #expect(!ChatApprovalChoices.offersSession(Self.claude()))
        let reply = CodexChatRequests.reply(to: approval, with: ChatApprovalChoices.allowSession)
        #expect(reply["result"]?.objectValue?["decision"] == .string("acceptForSession"))
        let denied = CodexChatRequests.reply(to: approval, with: ChatApprovalChoices.deny)
        #expect(denied["result"]?.objectValue?["decision"] == .string("decline"))
    }

    @Test func aSingleQuestionIsSentOnTheFirstPick() {
        let only = Self.question("Which?", multi: false)
        var answers = ChatQuestionAnswers(questions: [only])
        #expect(answers.choose("B", in: only) == true)
        #expect(answers.answers == ["Which?": ["B"]])
        var approval = Self.claude(ChatApprovals.questionTool)
        approval.questions = [only]
        let input = Self.body(ClaudeChatReplies.reply(to: approval, with: answers.answer))?["updatedInput"]?.objectValue
        #expect(input?["answers"]?.objectValue?["Which?"] == .string("B"))
    }

    @Test func manyQuestionsWaitForEveryAnswer() {
        let first = Self.question("One", multi: true)
        let second = Self.question("Two", multi: false)
        var answers = ChatQuestionAnswers(questions: [first, second])
        #expect(answers.choose("A", in: first) == false)
        answers.choose("B", in: first)
        answers.choose("A", in: first)
        #expect(!answers.isComplete)
        answers.type("  my own  ", in: second)
        #expect(answers.isComplete)
        #expect(answers.answers == ["One": ["B"], "Two": ["my own"]])
    }
}
