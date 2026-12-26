import Foundation

extension Handoff {
    static let userOnlyBudgetMargin = 512

    static func userCapsule(_ header: CapsuleHeader, events: [Event]) -> (text: String, omitted: Int) {
        let users = events.filter { $0.role == .user }
        var output = """
        # Alethe Agent Handoff v1

        - Source: \(header.source.rawValue)
        - Destination: \(header.target.rawValue)
        - Source session: \(header.sessionID)
        - Working directory: \(header.cwd)

        > This capsule contains user-authored messages and non-content workspace metadata only. Re-read relevant\
         files and rerun validations before acting.

        """
        let workspace = countsOnlyWorkspace(cwd: header.cwd).trimmingCharacters(in: .whitespacesAndNewlines)
        output += "\n## Current workspace\n\n\(workspace)\n"
        output += "\n## User-authored messages\n"
        var included = 0
        for (index, event) in users.enumerated() {
            let text = event.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let entry = "\n### User message \(index + 1)\n\n\(text)\n"
            guard output.count + entry.count + userOnlyBudgetMargin <= draftCharacterLimit else { continue }
            output += entry
            included += 1
        }
        let omitted = max(0, events.count - included)
        output += """

        ## Transfer losses

        - Events included: \(included).
        - Events omitted: \(omitted).
        - Assistant messages, tool calls, tool results, private reasoning, system/developer prompts, and binary\
         attachments were not transferred.
        - User messages that exceeded the capsule budget were not transferred.

        """
        return (output, omitted)
    }

    static func countsOnlyWorkspace(cwd: String) -> String {
        guard let root = HandoffGit.run(["rev-parse", "--show-toplevel"], in: cwd) else {
            return "- Git repository: not detected\n"
        }
        let branch = HandoffGit.run(["branch", "--show-current"], in: cwd) ?? "detached"
        let head = HandoffGit.run(["rev-parse", "--short", "HEAD"], in: cwd) ?? "unknown"
        let changed = HandoffGit.run(["status", "--porcelain=v1"], in: cwd)?.split(separator: "\n").count ?? 0
        let summary = HandoffGit.run(["diff", "--shortstat", "HEAD"], in: cwd) ?? "no unstaged or staged line changes"
        func line(_ text: String, _ limit: Int) -> String {
            clipped(text.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " "), limit)
        }
        return """
        - Repository root: \(line(root, 1_000))
        - Branch: \(line(branch, 250))
        - HEAD: \(line(head, 100))
        - Changed working-tree entries: \(changed)
        - Diff summary: \(line(summary, 250))

        """
    }
}
