import AlethePluginKit
import Foundation

@MainActor
public final class ComputersPlugin: AlethePlugin {
    public static let manifest = PluginManifest(
        id: ComputerPluginLifecycle.pluginID, version: "1.0.0", name: "Computers",
        capabilities: [.network], enabledByDefault: false
    )
    public static let viewID = "computers"
    public static let openCommandID = "computers.open"
    private var lifecycle: ComputerPluginLifecycle?

    public init() {}

    public func activate(context: PluginContext) throws {
        let lifecycle = try context.computerLinks()
        try context.addSidebarTab(SidebarTabContribution(
            id: Self.viewID, title: "computers.title", symbol: "desktopcomputer", side: .right, viewID: Self.viewID
        ))
        try context.addCommand(CommandContribution(id: Self.openCommandID, title: lifecycle.title) {
            lifecycle.open()
        })
        self.lifecycle = lifecycle
        lifecycle.enable()
    }

    public func deactivate() {
        lifecycle?.disable()
        lifecycle = nil
    }
}
