import SwiftUI

struct TerminalImageMenu: View {
    let environment: AppEnvironment
    let gallery: TerminalImageGallery
    @State private var showsMore = false

    var body: some View {
        SidebarMenuButton("terminal.image.fullscreen", symbol: "arrow.up.left.and.arrow.down.right") {
            environment.terminalImages = gallery
        }
        SidebarMenuButton("terminal.link.browser", symbol: "globe") { environment.openImageInBrowser(gallery) }
        WebMenuDisclosure("terminal.image.more", symbol: "ellipsis", isOpen: $showsMore)
        if showsMore {
            WebMenuDivider()
            SidebarMenuButton("terminal.link.openInGrid", symbol: "square.grid.2x2") {
                environment.openImageInGrid(gallery)
            }
            SidebarMenuButton("terminal.image.copy", symbol: "doc.on.doc") { environment.copyImage(gallery) }
            SidebarMenuButton("terminal.image.save", symbol: "arrow.down.to.line") { environment.saveImage(gallery) }
        }
    }
}
