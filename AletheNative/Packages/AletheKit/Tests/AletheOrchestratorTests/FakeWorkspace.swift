import AletheIntegrations
@testable import AletheOrchestrator
import Foundation

@MainActor
final class FakeWorkspace: WorkspaceControlHost {
    var agents = ["claude", "codex", "shell"]
    var list: [ControlledProject]
    var unresumable: Set<String> = []
    var silent: Set<String> = []
    var opened: [OpenTerminalRequest] = []
    var sent: [String] = []
    var notices: [String] = []
    var takesNotices = true
    var suspended: [String] = []
    var startsWorkingOnPrompt = true
    var onRead: (FakeWorkspace) -> Void = { _ in }
    private(set) var reads = 0

    init(_ list: [ControlledProject]) {
        self.list = list
    }

    func projects() -> [ControlledProject] {
        reads += 1
        onRead(self)
        return list
    }

    func change(_ id: String, _ body: (inout ControlledTerminal) -> Void) {
        for project in list.indices {
            for index in list[project].terminals.indices where list[project].terminals[index].id == id {
                body(&list[project].terminals[index])
            }
        }
    }

    func openProject(folder: String, name: String?) throws -> String {
        if let known = list.first(where: { $0.folder == folder }) { return known.id }
        list.append(ControlledProject(id: "new", name: name ?? "new", folder: folder))
        return "new"
    }

    func openGrid(_ name: String, in project: String) throws -> String {
        guard let index = list.firstIndex(where: { $0.id == project }) else { return "none" }
        list[index].grids.append(ControlledGrid(id: "grid-\(name)", name: name))
        return "grid-\(name)"
    }

    func describe(_ text: String, project: String, grid: String?) throws {
        guard let index = list.firstIndex(where: { $0.id == project }) else { return }
        let date = Date(timeIntervalSince1970: 0)
        let description = text.isEmpty ? nil : ControlledDescription(text: text, writtenAt: date)
        guard let grid else {
            list[index].description = description
            return
        }
        guard let position = list[index].grids.firstIndex(where: { $0.id == grid }) else { return }
        list[index].grids[position].description = description
    }

    func openTerminal(_ request: OpenTerminalRequest) throws -> String {
        opened.append(request)
        return "opened"
    }

    func send(_ message: String, to terminal: String) async throws {
        sent.append("\(terminal): \(message)")
        change(terminal) {
            $0.state = .running
            $0.activity = startsWorkingOnPrompt ? .working : .idle
        }
    }

    func wake(_ terminal: String, with notice: String) async -> Bool {
        guard takesNotices else { return false }
        notices.append("\(terminal): \(notice)")
        change(terminal) { $0.activity = .working }
        return true
    }

    func resume(_ terminal: String) throws { change(terminal) { $0.state = .running } }
    func canResume(_ terminal: String) async -> Bool { !unresumable.contains(terminal) }

    func suspend(_ terminals: [String]) {
        suspended += terminals
        for id in terminals { change(id) { $0.state = .suspended } }
    }

    func messages(of terminal: String, limit: Int) async -> [ControlledMessage] {
        silent.contains(terminal) ? [] : [ControlledMessage(role: "assistant", text: "answer of \(terminal)")]
    }

    func screen(of terminal: String) -> String? { "screen of \(terminal)" }
}

extension FakeWorkspace {
    static func shop() -> FakeWorkspace {
        FakeWorkspace([ControlledProject(id: "p1", name: "Shop", folder: "/code/shop", terminals: [.idle("me")])])
    }
}

extension ControlledTerminal {
    static func idle(_ id: String, quiet minutes: Int = 60, memory: Int = 300) -> ControlledTerminal {
        var terminal = ControlledTerminal(id: id, title: id.uppercased(), agent: "claude", state: .running)
        terminal.activity = .done
        terminal.quietSeconds = minutes * 60
        terminal.ageSeconds = minutes * 60 + 600
        terminal.memoryMB = memory
        return terminal
    }

    func with(_ body: (inout ControlledTerminal) -> Void) -> ControlledTerminal {
        var copy = self
        body(&copy)
        return copy
    }
}
