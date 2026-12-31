import AletheDesign
import AletheModel
import SwiftUI

struct BundledRelease {
    let version: String
    let notes: [String]
    var highlights: [HomeNews.Highlight] = []

    @MainActor static var current: Self {
        Self(version: SidebarNativeRelease.installedVersion, notes: [
            "whatsNew.current.home", "whatsNew.current.sidebar", "whatsNew.current.chat",
            "whatsNew.current.session",
            "whatsNew.current.menus", "whatsNew.current.preferences",
            "whatsNew.current.handoff", "whatsNew.current.mcp",
        ], highlights: [
            HomeNews.Highlight(title: "home.news.rename.title", detail: "home.news.rename.detail"),
            HomeNews.Highlight(title: "home.news.images.title", detail: "home.news.images.detail"),
            HomeNews.Highlight(title: "home.news.chat.title", detail: "whatsNew.current.chat"),
            HomeNews.Highlight(title: "home.news.sessions.title", detail: "whatsNew.current.session"),
        ])
    }
}
