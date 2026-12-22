public enum CodexLaunchPolicy {
    public static let reviewedAutomatically = [
        "-c", "approval_policy=\"on-request\"",
        "-c", "sandbox_mode=\"workspace-write\"",
        "-c", "approvals_reviewer=\"auto_review\"",
    ]

    static func trusting(_ folder: String?) -> [String] {
        guard let folder else { return [] }
        let trusted = "projects={\(AgentHookWiring.toml(folder))={trust_level=\"trusted\"}}"
        return ["-c", trusted, "-c", "check_for_update_on_startup=false"]
    }
}
