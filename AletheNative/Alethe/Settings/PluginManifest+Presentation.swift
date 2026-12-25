import AlethePluginKit
import Foundation

extension PluginManifest {
    var displayName: String {
        id == ComputerPluginLifecycle.pluginID ? String(localized: "computers.title") : name
    }

    var displayDescription: String? {
        id == ComputerPluginLifecycle.pluginID ? String(localized: "computers.pluginDescription") : nil
    }
}
