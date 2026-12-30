import AletheDesign
import SwiftUI

struct TerminalImageViewerLayer: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        ZStack {
            if let gallery = environment.terminalImages {
                TerminalImageViewer(gallery: gallery) { environment.terminalImages = nil }
                    .transition(.opacity)
            }
        }
        .animation(metrics.reducesMotion ? nil : .easeOut(duration: 0.16), value: environment.terminalImages == nil)
    }
}

private struct TerminalImageViewer: View {
    let gallery: TerminalImageGallery
    let close: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var picture: CGImage?
    @State private var actualSize = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            bar
            theme[.border].frame(height: metrics.size(1))
            stage
        }
        .foregroundStyle(theme[.fg])
        .background(theme[.bg])
        .background {
            TerminalImageKeys(move: move, copy: copy, close: close)
        }
        .ignoresSafeArea(.container, edges: .top)
        .task(id: gallery.shown) { await load() }
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(1.5))) != nil else { return }
            copied = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("terminal.imageViewer")
    }

    private var bar: some View {
        HStack(spacing: metrics.size(4)) {
            Text(verbatim: String(format: String(localized: "terminal.image.position"),
                                  gallery.index + 1, gallery.images.count))
                .font(metrics.font(size: 13, weight: .medium))
            if let picture {
                Text(verbatim: "\(picture.width) × \(picture.height)")
                    .font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                    .padding(.leading, metrics.size(4))
            }
            if gallery.isSearching { ProgressView().controlSize(.mini).padding(.leading, metrics.size(4)) }
            Spacer(minLength: metrics.size(12))
            TerminalImageBarButton(title: actualSize ? "chat.media.fit" : "chat.media.actualSize",
                                   symbol: "magnifyingglass") { actualSize.toggle() }
            TerminalImageBarButton(title: copied ? "terminal.image.copied" : "terminal.image.copy",
                                   symbol: copied ? "checkmark" : "doc.on.doc", action: copy)
            TerminalImageBarButton(title: "terminal.link.browser", symbol: "globe") {
                environment.openImageInBrowser(gallery)
            }
            Button(action: close) { WebIcon("xmark").webProfileSized(15) }
                .buttonStyle(AletheIconButtonStyle(side: 30))
                .accessibilityLabel(Text("terminal.link.close"))
                .accessibilityIdentifier("terminal.imageViewer.close")
        }
        .lineLimit(1)
        .padding(.leading, metrics.size(16)).padding(.trailing, metrics.size(8))
        .frame(height: metrics.size(44))
        .background { WindowDragRegion() }
    }

    private var stage: some View {
        ZStack {
            if let picture {
                if actualSize {
                    ScrollView([.horizontal, .vertical]) { Image(decorative: picture, scale: 1) }
                        .defaultScrollAnchor(.center)
                } else {
                    Image(decorative: picture, scale: 1).resizable().interpolation(.high).scaledToFit()
                        .padding(metrics.size(20))
                }
            }
            if gallery.images.count > 1 {
                HStack {
                    arrow("chevron.left", label: "terminal.image.previous", delta: -1)
                    Spacer()
                    arrow("chevron.right", label: "terminal.image.next", delta: 1)
                }
                .padding(.horizontal, metrics.size(14))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private func arrow(_ symbol: String, label: LocalizedStringKey, delta: Int) -> some View {
        Button { move(delta) } label: { WebIcon(symbol).webProfileSized(16) }
            .buttonStyle(AletheIconButtonStyle(side: 40))
            .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm))
                .strokeBorder(theme[.border], lineWidth: metrics.size(1)))
            .accessibilityLabel(Text(label))
    }

    private func move(_ delta: Int) {
        gallery.move(delta)
        actualSize = false
        copied = false
    }

    private func copy() {
        environment.copyImage(gallery)
        copied = true
    }

    private func load() async {
        let data = gallery.shown
        let decoded = await Task.detached(priority: .userInitiated) { TerminalImageFile.decoded(data) }.value
        if !Task.isCancelled, let decoded { picture = decoded }
    }
}

private struct TerminalImageBarButton: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: metrics.size(7)) {
                WebIcon(symbol).webProfileSized(14)
                Text(title).font(metrics.font(size: 12))
            }
            .foregroundStyle(theme[hovered ? .fg : .fgMuted])
            .padding(.horizontal, metrics.size(10))
            .frame(height: metrics.size(30))
            .background(hovered ? theme[.panelHover] : .clear, in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
