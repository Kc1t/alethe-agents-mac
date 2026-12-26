import AletheDocuments
import AppKit
import SwiftUI

struct MarkdownMoreMenu: View {
    let file: MarkdownFile
    let copySource: () -> Void

    var body: some View {
        WebMenu(content: { items }, label: {
            Label("pane.web.moreActions", systemImage: "ellipsis")
        }, trailing: true, headerPinned: true)
        .fixedSize()
        .help(Text("pane.web.moreActions"))
        .accessibilityLabel(Text("pane.web.moreActions"))
        .accessibilityIdentifier("markdown.more")
    }

    @ViewBuilder private var items: some View {
        Button("markdown.refresh") { file.reload() }
        Button("markdown.copySource", action: copySource)
        if !file.isEditing {
            Button("markdown.edit") { file.beginEditing() }
                .disabled(file.loadError != nil)
        }
        Button("markdown.revealInFinder") {
            NSWorkspace.shared.activateFileViewerSelecting([file.url])
        }
    }
}
