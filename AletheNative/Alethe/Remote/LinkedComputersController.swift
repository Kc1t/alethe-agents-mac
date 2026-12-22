import AletheIntegrations
import AletheModel
import AletheOrchestrator
import AletheRemote
import Foundation
import Observation

@Observable
@MainActor
final class LinkedComputersController {
    private(set) var computers: [LinkedComputer] = []
    private(set) var statuses: [String: LinkedComputerStatus] = [:]
    private(set) var isLinking = false
    private(set) var linkError: String?

    @ObservationIgnored private(set) var calls: AppLinkedComputerCalls?
    @ObservationIgnored private(set) var host: ComputerLinkHost?
    @ObservationIgnored private var store: LinkedComputerStore?

    func start(environment: AppEnvironment, folder: URL, ownURL: @escaping @Sendable () async -> String?) {
        let store = LinkedComputerStore(folder: folder)
        let identity = ComputerIdentity(name: Host.current().localizedName ?? "Mac")
        self.store = store
        calls = AppLinkedComputerCalls(store: store, identity: identity,
                                       client: ComputerLinkClient(store: store, identity: identity, ownURL: ownURL))
        host = ComputerLinkHost(store: store, identity: identity, handler: ComputerLinkHandler(
            isAllowed: { [weak environment] in
                await environment?.preferences?.document.remoteSettings.allowComputerControl == true
            },
            call: { [weak environment] link, tool, arguments in
                guard let control = await environment?.orchestrator.linkedComputerControl else {
                    throw OrchestratorToolError("Alethe has no workspace open")
                }
                return try await control.callFromLinkedComputer(link, tool: tool, arguments: arguments)
            },
            changed: { [weak environment] in await environment?.remoteControl.linkedComputersChanged() }
        ))
        reload()
    }

    func reload() {
        computers = store?.computers ?? []
        statuses = statuses.filter { status in computers.contains { $0.id == status.key } }
    }

    func refreshStatuses() async {
        guard let calls, !computers.isEmpty else { return }
        let found = await calls.statuses()
        statuses = Dictionary(found.map { ($0.id, $0) }) { $1 }
    }

    func link(_ text: String) async -> Bool {
        guard let calls, !isLinking else { return false }
        isLinking = true
        defer { isLinking = false }
        do throws(ComputerLinkError) {
            _ = try await calls.client.link(text)
            linkError = nil
            return true
        } catch {
            linkError = Self.message(error)
            return false
        }
    }

    func remove(_ computer: LinkedComputer) async {
        await calls?.client.remove(computer)
    }

    private static func message(_ error: ComputerLinkError) -> String {
        let known: [ComputerLinkError.Reason: String.LocalizationValue] = [
            .invalidLink: "settings.computers.error.invalid", .expiredLink: "settings.computers.error.expired",
            .unsupported: "settings.computers.error.unsupported", .unreachable: "settings.computers.error.unreachable",
            .unanswered: "settings.computers.error.unreachable",
        ]
        return known[error.reason].map { String(localized: $0) } ?? error.message
    }
}

struct AppLinkedComputerCalls: LinkedComputerCalls {
    let store: LinkedComputerStore
    let identity: ComputerIdentity
    let client: ComputerLinkClient

    var thisComputer: (name: String, platform: String) { (identity.name, identity.platform) }

    func statuses() async -> [LinkedComputerStatus] {
        await withTaskGroup(of: LinkedComputerStatus.self) { group in
            let computers = store.computers
            for computer in computers {
                group.addTask { await status(of: computer) }
            }
            let found = await group.reduce(into: [String: LinkedComputerStatus]()) { $0[$1.id] = $1 }
            return computers.compactMap { found[$0.id] }
        }
    }

    private func status(of computer: LinkedComputer) async -> LinkedComputerStatus {
        var status = LinkedComputerStatus(id: computer.id, name: computer.name, platform: computer.platform,
                                          isOnline: false)
        do throws(ComputerLinkError) {
            status.allowsControl = try await client.allowsControl(computer)
            status.isOnline = true
        } catch {
            status.problem = error.isSilence ? nil : error.message
        }
        return status
    }

    func call(_ computer: String, tool: String, arguments: OrderedJSONObject) async throws -> LinkedComputerAnswer {
        guard let target = store.computer(computer) else {
            throw OrchestratorToolError("no linked computer is called \(computer): call alethe_computers")
        }
        do throws(ComputerLinkError) {
            let reply = try await client.call(target, tool: tool, arguments: arguments)
            return LinkedComputerAnswer(name: target.name, reply: reply)
        } catch {
            throw OrchestratorToolError(error.message)
        }
    }
}
