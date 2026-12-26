extension TerminalRegistry.State {
    var exitCode: Int32? {
        if case .exited(let code) = self { return code }
        if case .exitedImmediately(let code) = self { return code }
        return nil
    }
}
