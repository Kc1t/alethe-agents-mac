import Foundation

public struct SavedUI: Codable, Equatable, Sendable {
    public var view: String?
    public var rightSidebarMode: String?
    public var leftSidebarTab: String?

    public init(view: String? = nil, rightSidebarMode: String? = nil, leftSidebarTab: String? = nil) {
        self.view = view
        self.rightSidebarMode = rightSidebarMode
        self.leftSidebarTab = leftSidebarTab
    }
}

public enum UIRestore {
    public static let storageKey = "ui-restore"
    public static let homeView = "home"
    public static let workspaceView = "workspace"
    public static let restorableViews: Set<String> = [homeView, workspaceView, "agentSandbox", "chat"]
    public static let transientRightModes: Set<String> = ["docs", "markdown", "chat"]

    public static func key(for profile: ProfileID, root: String) -> String {
        [storageKey, root, profile.rawValue].joined(separator: ".")
    }

    public static func read(_ data: Data?) -> SavedUI {
        guard let data, let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return SavedUI()
        }
        let view = (raw["view"] as? String).flatMap { restorableViews.contains($0) ? $0 : nil }
        let right = (raw["rightSidebarMode"] as? String).flatMap { transientRightModes.contains($0) ? nil : $0 }
        let left = (raw["leftSidebarTab"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return SavedUI(view: view, rightSidebarMode: right, leftSidebarTab: left)
    }

    public static func saving(showingHome: Bool, rightSidebarMode: String?, leftSidebarTab: String?,
                              previous: SavedUI) -> SavedUI {
        let lasting = rightSidebarMode.flatMap { transientRightModes.contains($0) ? nil : $0 }
        return SavedUI(view: showingHome ? homeView : workspaceView,
                       rightSidebarMode: lasting ?? previous.rightSidebarMode,
                       leftSidebarTab: leftSidebarTab ?? previous.leftSidebarTab)
    }

    public static func startsOnHome(alwaysStartOnHome: Bool, saved: SavedUI) -> Bool {
        alwaysStartOnHome || saved.view == homeView
    }
}
