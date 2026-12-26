import Foundation

public enum ShellAttachment: Hashable, Sendable {
    case attached
    case detached
}

public struct BoardShell: Hashable, Sendable, Identifiable {
    public var shell: Shell
    public var attachment: ShellAttachment

    public init(shell: Shell, attachment: ShellAttachment) {
        self.shell = shell
        self.attachment = attachment
    }

    public var id: String { shell.id }
}

public enum ShellControl: String, Hashable, Sendable, CaseIterable {
    case stop
    case restart
    case play
    case remove
}

public enum BoardShells {
    public static func forBoard(_ shells: [Shell], activePlanner: String?, livePlanners: Set<String>,
                                projectFolder: String?) -> [BoardShell] {
        let folder = projectFolder.flatMap { $0.isEmpty ? nil : $0 }
        var board: [BoardShell] = []
        for shell in shells {
            let owner = shell.owner?.id
            if let activePlanner, owner == activePlanner {
                board.append(BoardShell(shell: shell, attachment: .attached))
            } else if let owner, livePlanners.contains(owner) {
                continue
            } else if folder.map({ shell.cwd.hasPrefix($0) }) ?? true {
                board.append(BoardShell(shell: shell, attachment: .detached))
            }
        }
        return board
    }

    public static func controls(for status: ShellStatus) -> [ShellControl] {
        status == .running ? [.stop, .restart] : [.play, .remove]
    }
}
