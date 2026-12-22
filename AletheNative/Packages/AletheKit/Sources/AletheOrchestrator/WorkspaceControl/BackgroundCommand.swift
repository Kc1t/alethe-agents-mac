public enum BackgroundCommand {
    private static let claudeMarker = "/.claude/shell-snapshots/"
    private static let codexShells = ["zsh -lc ", "bash -lc ", "sh -lc ", "fish -lc "]

    public static func isRunning(in commands: some Sequence<String>) -> Bool {
        commands.contains { command in
            command.contains(claudeMarker) || codexShells.contains { command.hasPrefix($0) }
        }
    }
}
