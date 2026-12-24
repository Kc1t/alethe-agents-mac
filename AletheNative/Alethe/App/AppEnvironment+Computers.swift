import AlethePluginKit
import AletheRemote
import Foundation

extension AppEnvironment {
    var computerPluginServices: PluginServices {
        var services = Self.pluginServices
        services.computerLinks = ComputerPluginLifecycle(
            enable: { [weak self] in self?.remoteControl.computers.activate() },
            disable: { [weak self] in self?.remoteControl.computers.deactivate() },
            open: { [weak self] in self?.openComputers() }, title: String(localized: "computers.open")
        )
        return services
    }

    func openComputers() {
        guard remoteControl.computers.pluginEnabled else { return }
        editorRequest = .computers
    }
}
