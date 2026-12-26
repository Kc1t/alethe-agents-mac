import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ChatApprovalsTests {
    private typealias Support = ClaudeStreamSupport

    @Test func letsEveryToolThroughWithoutAskingExceptAQuestionForThePerson() {
        #expect(ChatApprovals.skipsApproval(ChatPermissionMode.bypassPermissions, tool: "Bash"))
        #expect(!ChatApprovals.skipsApproval(ChatPermissionMode.bypassPermissions, tool: "AskUserQuestion"))
        #expect(!ChatApprovals.skipsApproval(ChatPermissionMode.acceptEdits, tool: "Bash"))
        var question = ChatApproval(requestId: .string("ask"), agent: .claude, tool: "AskUserQuestion", detail: "")
        question.questions = []
        let bash = ChatApproval(requestId: .string("bash"), agent: .claude, tool: "Bash", detail: "")
        #expect(ChatApprovals.skipped(by: ChatPermissionMode.bypassPermissions, [bash, question]) == [bash])
        #expect(ChatApprovals.skipped(by: ChatPermissionMode.standard, [bash, question]).isEmpty)
    }

    @Test func restartsTheChatToEnterBypassSinceClaudeRefusesThatSwitchLive() {
        #expect(!ChatApprovals.switchesLive(ChatPermissionMode.bypassPermissions))
        #expect(ChatApprovals.switchesLive(ChatPermissionMode.plan))
    }

    @Test func asksBeforeACommandOnlyInTheDefaultMode() {
        let request = Support.object(#"{"id":7,"method":"item/commandExecution/requestApproval","#
            + #""params":{"command":"bash -lc ls","reason":"list"}}"#)
        guard case .ask(let approval) = CodexChatRequests.handle(request, mode: .standard, at: 5) else {
            Issue.record("expected a question")
            return
        }
        #expect(approval.tool == "Bash" && approval.detail == "bash -lc ls" && approval.requestId == .number(7))
        let accepted = CodexChatRequests.handle(request, mode: .bypassPermissions, at: 5)
        #expect(accepted == .reply(["id": .number(7), "result": .object(["decision": .string("accept")])]))
        let declined = CodexChatRequests.handle(request, mode: .acceptEdits, at: 5)
        #expect(declined == .reply(["id": .number(7), "result": .object(["decision": .string("decline")])]))
    }

    @Test func refusesARequestTheChatCannotAnswer() {
        let request = Support.object(#"{"id":"r1","method":"item/permissions/requestApproval","params":{}}"#)
        guard case .reply(let reply) = CodexChatRequests.handle(request, mode: .standard, at: 0) else {
            Issue.record("expected a reply")
            return
        }
        #expect(reply["error"]?.objectValue?["code"] == .number(-32_601))
        #expect(CodexChatRequests.handle(Support.object(#"{"method":"turn/started"}"#), mode: .standard, at: 0) == nil)
    }

    @Test func turnsCodexQuestionsIntoACardAndSendsTheAnswersBack() {
        let request = Support.object(#"{"id":3,"method":"item/tool/requestUserInput","params":{"questions":["#
            + #"{"id":"q1","header":"Pick","question":"Which?","options":[{"label":"A","description":"first"}]},"#
            + #"{"id":"q2","question":"Why?","options":[],"isOther":false},{"question":"no id"}]}}"#)
        guard case .ask(let approval) = CodexChatRequests.handle(request, mode: .bypassPermissions, at: 0) else {
            Issue.record("expected a question")
            return
        }
        #expect(approval.tool == "AskUserQuestion" && approval.detail == "Which?\nWhy?")
        #expect(approval.questions?.map(\.allowOther) == [false, true])
        let answer = ChatApprovalAnswer(decision: .allow, answers: ["q1": ["A"]])
        let reply = CodexChatRequests.reply(to: approval, with: answer)
        let answers = reply["result"]?.objectValue?["answers"]?.objectValue
        #expect(answers?["q1"] == .object(["answers": .array([.string("A")])]))
        let declined = CodexChatRequests.reply(to: approval, with: ChatApprovalAnswer(decision: .deny))
        #expect(declined["result"] == .object(["answers": .object([:])]))
    }

    @Test func sendsTheDecisionCodexExpects() {
        let approval = ChatApproval(requestId: .number(9), agent: .codex, tool: "Edit", detail: "")
        let session = CodexChatRequests.reply(to: approval, with: ChatApprovalAnswer(decision: .allowSession))
        #expect(session["result"] == .object(["decision": .string("acceptForSession")]))
    }

    @Test func readsClaudeQuestionsAndDescribesARequest() {
        let input = Support.object(#"{"questions":[{"question":"Ship?","header":"Go","multiSelect":true,"#
            + #""options":[{"label":"Yes"}]},{"header":"skipped"}]}"#)
        let questions = ChatApprovals.claudeQuestions(input)
        #expect(questions?.map(\.id) == ["Ship?"] && questions?.first?.multiSelect == true)
        #expect(ChatApprovals.claudeQuestions([:]) == nil)
        #expect(ChatApprovals.detail(["file_path": .string("a.ts")], fallback: "Edit") == "a.ts")
        #expect(ChatApprovals.detail([:], fallback: "Edit") == "Edit")
    }
}
