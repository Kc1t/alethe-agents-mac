import Foundation

public struct ComputerPluginLifecycle: Sendable {
    public static let pluginID = "alethe.computers"
    public let title: String
    public let enable: @MainActor @Sendable () -> Void
    public let disable: @MainActor @Sendable () -> Void
    public let open: @MainActor @Sendable () -> Void

    public init(enable: @escaping @MainActor @Sendable () -> Void,
                disable: @escaping @MainActor @Sendable () -> Void,
                open: @escaping @MainActor @Sendable () -> Void, title: String) {
        self.title = title
        self.enable = enable
        self.disable = disable
        self.open = open
    }
}
