@MainActor
public protocol WorkspaceControlHost: AnyObject {
    var agents: [String] { get }
    func projects() -> [ControlledProject]
    func openProject(folder: String, name: String?) throws -> String
    func openGrid(_ name: String, in project: String) throws -> String
    func describe(_ text: String, project: String, grid: String?) throws
    func openTerminal(_ request: OpenTerminalRequest) throws -> String
    func send(_ message: String, to terminal: String) async throws
    func wake(_ terminal: String, with notice: String) async -> Bool
    func resume(_ terminal: String) throws
    func canResume(_ terminal: String) async -> Bool
    func suspend(_ terminals: [String])
    func messages(of terminal: String, limit: Int) async -> [ControlledMessage]
    func screen(of terminal: String) -> String?
}
