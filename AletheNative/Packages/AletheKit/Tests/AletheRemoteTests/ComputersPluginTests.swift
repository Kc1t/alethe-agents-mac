import AlethePluginKit
@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputersPluginTests {
    @Test func theOfficialPluginStartsDisabledAndItsLifecycleControlsTheDesk() async throws {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Computer", address: "192.0.2.1", bus: bus)
        let lifecycle = DeskPluginLifecycleProbe(desk: machine.desk)
        var services = PluginServices()
        services.computerLinks = ComputerPluginLifecycle(
            enable: { lifecycle.enable() }, disable: { lifecycle.disable() }, open: {}, title: "Open Computers"
        )
        let host = PluginHost(plugins: [ComputersPlugin.self], dataRoot: machine.folder, services: services)
        await host.load()
        #expect(ComputersPlugin.manifest.id == "alethe.computers")
        #expect(host.record(for: ComputersPlugin.manifest.id)?.state == .disabled)
        #expect(!machine.desk.isEnabled)
        try await host.setEnabled(true, for: ComputersPlugin.manifest.id)
        await lifecycle.activation?.value
        #expect(machine.desk.isEnabled)
        #expect(host.contributions.sidebarTabs.first?.viewID == ComputersPlugin.viewID)
        try await host.setEnabled(false, for: ComputersPlugin.manifest.id)
        #expect(!machine.desk.isEnabled)
        #expect(host.contributions.sidebarTabs.isEmpty)
    }

    @Test func anotherPluginCannotObtainTheComputerLinkLifecycle() async {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Computer", address: "192.0.2.1", bus: bus)
        var services = PluginServices()
        services.computerLinks = ComputerPluginLifecycle(
            enable: {}, disable: {}, open: {}, title: "Open Computers"
        )
        let host = PluginHost(plugins: [OtherNetworkPlugin.self], dataRoot: machine.folder, services: services)
        await host.load()
        guard let record = host.record(for: OtherNetworkPlugin.manifest.id) else {
            Issue.record("The test plugin was not registered")
            return
        }
        if case .failed = record.state {
            #expect(!machine.desk.isEnabled)
        } else {
            Issue.record("Another plugin obtained computer link actions")
        }
    }
}

@MainActor
private final class DeskPluginLifecycleProbe {
    let desk: ComputerDesk
    var activation: Task<Void, Never>?

    init(desk: ComputerDesk) { self.desk = desk }
    func enable() { activation = Task { await desk.enable() } }
    func disable() { desk.disable() }
}

@MainActor
private final class OtherNetworkPlugin: AlethePlugin {
    static let manifest = PluginManifest(id: "test.other", version: "1.0.0", name: "Other", capabilities: [.network])
    init() {}
    func activate(context: PluginContext) throws { _ = try context.computerLinks() }
}
