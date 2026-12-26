import CAlethePTY
import Darwin

enum ShellPTY {
    static let program = "/bin/sh"
    static let columns: UInt16 = 120
    static let rows: UInt16 = 30

    static func spawn(_ arguments: [String], in cwd: String,
                      environment: [String: String]) throws(OrchestratorToolError) -> (pid: pid_t, terminal: Int32) {
        var terminal: Int32 = -1
        let envp = environment.map { "\($0.key)=\($0.value)" }
        let (pid, code) = withCStrings([program] + arguments) { argv in
            withCStrings(envp) { cEnvp in
                let spawned = alethe_pty_spawn(program, argv, cEnvp, cwd, columns, rows, &terminal)
                return (spawned, errno)
            }
        }
        guard pid > 0, terminal >= 0 else {
            throw OrchestratorToolError("the shell did not start: \(String(cString: strerror(code)))")
        }
        let flags = fcntl(terminal, F_GETFL)
        if flags >= 0 { _ = fcntl(terminal, F_SETFL, flags & ~O_NONBLOCK) }
        return (pid, terminal)
    }
}

private func withCStrings<R>(_ strings: [String], _ body: ([UnsafeMutablePointer<CChar>?]) -> R) -> R {
    let pointers = strings.map { strdup($0) } + [nil]
    defer { pointers.forEach { free($0) } }
    return body(pointers)
}
