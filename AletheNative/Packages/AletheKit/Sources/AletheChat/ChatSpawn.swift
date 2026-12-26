import Darwin
import Foundation

struct ChatPipes: Hashable, Sendable {
    var input: Int32
    var output: Int32
    var errors: Int32
}

struct ChatSpawned: Hashable, Sendable {
    var pid: pid_t
    var pipes: ChatPipes
}

enum ChatSpawn {
    private struct Ends {
        var child: [Int32]
        var parent: ChatPipes

        func closeChild() { child.forEach { _ = Darwin.close($0) } }

        func closeParent() { [parent.input, parent.output, parent.errors].forEach { _ = Darwin.close($0) } }
    }

    static func start(_ program: ChatProgram, arguments: [String],
                      directory: String) throws(ChatProcessError) -> ChatSpawned {
        let ends = try openPipes()
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, ends.child[0], STDIN_FILENO)
        posix_spawn_file_actions_adddup2(&actions, ends.child[1], STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, ends.child[2], STDERR_FILENO)
        posix_spawn_file_actions_addchdir(&actions, directory)
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        configure(&attributes)
        let path = program.executable.path(percentEncoded: false)
        let argv = [path] + program.leadingArguments + arguments
        let envp = program.environment.map { "\($0.key)=\($0.value)" }
        var pid: pid_t = 0
        let result = withCStrings(argv) { cArgv in
            withCStrings(envp) { cEnvp in posix_spawn(&pid, path, &actions, &attributes, cArgv, cEnvp) }
        }
        ends.closeChild()
        guard result == 0 else {
            ends.closeParent()
            let name = program.executable.lastPathComponent
            throw ChatProcessError("\(name) did not start: \(String(cString: strerror(result)))")
        }
        return ChatSpawned(pid: pid, pipes: ends.parent)
    }

    private static func openPipes() throws(ChatProcessError) -> Ends {
        var opened: [Int32] = []
        for _ in 0..<3 {
            var pair: [Int32] = [-1, -1]
            guard pipe(&pair) == 0 else {
                let code = errno
                opened.forEach { _ = Darwin.close($0) }
                throw ChatProcessError("chat pipe failed: \(String(cString: strerror(code)))")
            }
            opened += pair
        }
        opened.forEach { _ = fcntl($0, F_SETFD, FD_CLOEXEC) }
        _ = fcntl(opened[1], F_SETNOSIGPIPE, 1)
        return Ends(child: [opened[0], opened[3], opened[5]],
                    parent: ChatPipes(input: opened[1], output: opened[2], errors: opened[4]))
    }

    private static func configure(_ attributes: inout posix_spawnattr_t?) {
        posix_spawnattr_setpgroup(&attributes, 0)
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignals)
        var allSignals = sigset_t()
        sigfillset(&allSignals)
        posix_spawnattr_setsigdefault(&attributes, &allSignals)
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT
        posix_spawnattr_setflags(&attributes, Int16(flags))
    }
}

private func withCStrings<Value>(_ strings: [String], _ body: ([UnsafeMutablePointer<CChar>?]) -> Value) -> Value {
    let pointers = strings.map { strdup($0) } + [nil]
    defer { pointers.forEach { free($0) } }
    return body(pointers)
}
