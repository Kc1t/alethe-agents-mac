import AletheModel
import Foundation

enum ProjectGridTabsVisibility {
    static let key = "workspace.web.shownGridTabs"
    static let everyProject = "all"
    static let tabsKey = "workspace.web.hiddenGridTabItems"

    static func isShown(_ project: ProjectID, in stored: String) -> Bool {
        let shown = ids(stored)
        return shown.contains(project.rawValue) || shown.contains(everyProject)
    }

    static func toggled(_ project: ProjectID, in stored: String) -> String {
        toggled(project.rawValue, in: stored)
    }

    static func isTabHidden(_ grid: ProjectGridID, in project: ProjectID, stored: String) -> Bool {
        ids(stored).contains(tabID(grid, project))
    }

    static func tabToggled(_ grid: ProjectGridID, in project: ProjectID, stored: String) -> String {
        toggled(tabID(grid, project), in: stored)
    }

    private static func tabID(_ grid: ProjectGridID, _ project: ProjectID) -> String {
        "\(project.rawValue):\(grid.rawValue)"
    }

    private static func toggled(_ id: String, in stored: String) -> String {
        var hidden = ids(stored)
        if hidden.remove(id) == nil { hidden.insert(id) }
        return hidden.sorted().joined(separator: "|")
    }

    private static func ids(_ stored: String) -> Set<String> {
        Set(stored.split(separator: "|").map(String.init))
    }
}
