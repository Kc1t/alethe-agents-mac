import Foundation

public protocol ShellHost: AnyObject, Sendable {
    func open(_ id: String, run: UInt64, command: String, cwd: String,
              onExit: @escaping @Sendable (Int32?) -> Void) async throws(OrchestratorToolError)
    func output(_ id: String, maxBytes: Int) async -> String
    func stop(_ id: String) async throws(OrchestratorToolError)
    func close() async
}

public enum OrchestratorShells {
    public static let defaultOutputLines = 40
    public static let maxOutputLines = 200
    public static let outputBytes = 64 * 1024
    public static let stopGrace: Duration = .seconds(5)
    public static let exitDrain: Duration = .seconds(3)

    public static func environment(_ base: [String: String], searchDirectories: [String]) -> [String: String] {
        var environment = base
        var path: [String] = []
        for directory in searchDirectories where !directory.isEmpty && !path.contains(directory) {
            path.append(directory)
        }
        if !path.isEmpty { environment["PATH"] = path.joined(separator: ":") }
        return environment
    }
}

public actor ProcessShellHost: ShellHost {
    private let shell: String
    private let environment: [String: String]
    private let registry: WorkerRegistry?
    private let grace: Duration
    private var processes: [String: ShellProcess] = [:]
    private var isClosed = false

    public init(shell: String = "/bin/zsh", environment: [String: String] = ProcessInfo.processInfo.environment,
                registry: WorkerRegistry? = nil, grace: Duration = OrchestratorShells.stopGrace) {
        self.shell = shell
        self.environment = environment
        self.registry = registry
        self.grace = grace
    }

    public func open(_ id: String, run: UInt64, command: String, cwd: String,
                     onExit: @escaping @Sendable (Int32?) -> Void) async throws(OrchestratorToolError) {
        if let previous = processes.removeValue(forKey: id) {
            await previous.stop(grace: grace, drain: OrchestratorShells.exitDrain)
        }
        let folder = try? URL(filePath: cwd).resourceValues(forKeys: [.isDirectoryKey])
        guard !cwd.isEmpty, folder?.isDirectory == true else {
            throw OrchestratorToolError("the folder \(cwd) does not exist")
        }
        guard !isClosed else { throw OrchestratorToolError("the orchestrator is shutting down") }
        let spawn = ShellSpawn(command: command, cwd: cwd, shell: shell, environment: environment, label: id)
        processes[id] = try ShellProcess.start(spawn, registry: registry, onExit: onExit)
    }

    public func output(_ id: String, maxBytes: Int) -> String {
        processes[id]?.output(maxBytes: maxBytes) ?? ""
    }

    public func stop(_ id: String) async throws(OrchestratorToolError) {
        guard let process = processes.removeValue(forKey: id) else { return }
        await process.stop(grace: grace, drain: OrchestratorShells.exitDrain)
    }

    public func close() async {
        isClosed = true
        let held = Array(processes.values)
        processes.removeAll()
        let (wait, drain) = (grace, OrchestratorShells.exitDrain)
        await withTaskGroup(of: Void.self) { group in
            for process in held { group.addTask { await process.stop(grace: wait, drain: drain) } }
        }
    }
}
