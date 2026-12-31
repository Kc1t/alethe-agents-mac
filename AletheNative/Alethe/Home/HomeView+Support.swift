import AletheAgents
import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct QuickProjectStyle: ViewModifier {
    @Environment(\.metrics) private var metrics
    func body(content: Content) -> some View {
        if metrics.isWebInterface { content.buttonStyle(.plain) } else { content }
    }
}

struct HomeWebHelp: ViewModifier {
    let text: String
    @Environment(\.metrics) private var metrics
    func body(content: Content) -> some View {
        if metrics.isWebInterface { content.help(Text(verbatim: text)) } else { content }
    }
}

struct HomeWebTerminalBarClip: ViewModifier {
    @Environment(\.metrics) private var metrics
    func body(content: Content) -> some View {
        if metrics.isWebInterface {
            content.clipShape(UnevenRoundedRectangle(
                topLeadingRadius: metrics.radius(.lg), topTrailingRadius: metrics.radius(.lg)))
        } else { content }
    }
}
