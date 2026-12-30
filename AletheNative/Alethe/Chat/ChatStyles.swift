import AletheChat
import AletheDesign
import AppKit
import SwiftUI

enum ChatLayout {
    static let column: CGFloat = 780
    static let narrow: CGFloat = 620
    static let tight: CGFloat = 440
}

enum ChatBarStage {
    static let chevron: CGFloat = 720
    static let first: CGFloat = 600
    static let second: CGFloat = 520
    static let third: CGFloat = 440
    static let last: CGFloat = 380
}

extension EnvironmentValues {
    @Entry var chatWidth: CGFloat = 1_000
    @Entry var chatBarWidth: CGFloat = 780
    @Entry var chatActions = ChatThreadActions()
}

struct ChatThreadActions {
    var retry: (@MainActor () -> Void)?
    var edit: (@MainActor (String) -> Void)?
    var signIn: (@MainActor () -> Void)?
    var rewind: (@MainActor (String) -> Void)?
    var openSource: (@MainActor (String) -> Void)?
}

struct ChatDraftInsert: Equatable {
    var text = ""
    var nonce = 0
}

struct ChatIconButtonStyle: ButtonStyle {
    var width: CGFloat = 28
    var height: CGFloat = 28
    var radius: CGFloat = 6
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        ChatIconButtonBody(configuration: configuration, style: self)
    }
}

private struct ChatIconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let style: ChatIconButtonStyle
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    private var lit: Bool { hovering && isEnabled }

    var body: some View {
        configuration.label
            .labelStyle(.iconOnly)
            .foregroundStyle(theme[lit || style.active ? .fg : .fgFaint])
            .frame(width: metrics.size(style.width), height: metrics.size(style.height))
            .background(theme[.panelHover].opacity(lit ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.size(style.radius)))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { hovering = $0 }
    }
}

struct ChatPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChatPillBody(label: configuration.label)
    }
}

struct ChatPillBody<Content: View>: View {
    let label: Content
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @State private var hovering = false

    var body: some View {
        label
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[hovering ? .fg : .fgMuted])
            .lineLimit(1)
            .padding(.horizontal, metrics.size(width <= metrics.size(ChatLayout.tight) ? 6 : 8))
            .frame(height: metrics.size(28))
            .background(theme[.panelHover].opacity(hovering ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.size(6)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

struct ChatButtonStyle: ButtonStyle {
    enum Kind { case filled, outlined, quiet }

    var kind = Kind.outlined
    var height: CGFloat = 28
    var fontSize: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        ChatButtonBody(configuration: configuration, style: self)
    }
}

private struct ChatButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let style: ChatButtonStyle
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: metrics.radius(.md)) }

    var body: some View {
        if style.kind == .quiet {
            configuration.label
                .font(metrics.font(size: style.fontSize))
                .foregroundStyle(theme[hovering ? .fg : .fgMuted])
                .underline(hovering)
                .padding(.horizontal, metrics.size(4))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        } else {
            configuration.label
                .font(metrics.font(size: style.fontSize, weight: style.height > 30 ? .medium : .regular))
                .foregroundStyle(theme[style.kind == .filled ? .bg : .fg])
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, metrics.size(style.height > 30 ? 18 : 12))
                .frame(height: metrics.size(style.height))
                .background(fill, in: shape)
                .overlay(shape.strokeBorder(theme[style.kind == .filled ? .fg : .borderStrong],
                                            lineWidth: metrics.size(1)))
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { hovering = $0 }
        }
    }

    private var fill: Color {
        if style.kind == .filled { return theme[.fg].opacity(hovering && isEnabled ? 0.88 : 1) }
        return theme[.panelHover].opacity(hovering && isEnabled ? 1 : 0)
    }
}

struct ChatCard: ViewModifier {
    var radius: CGFloat?
    var fill = ThemeToken.bgElevated
    var stroke = ThemeToken.borderSubtle
    var dashed = false
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? metrics.radius(.lg))
        content
            .background(theme[fill], in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme[stroke], style: line))
    }

    private var line: StrokeStyle {
        StrokeStyle(lineWidth: metrics.size(1), dash: dashed ? [metrics.size(3), metrics.size(3)] : [])
    }
}

struct ChatRule: View {
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View { theme[.borderSubtle].frame(height: metrics.size(1)) }
}

struct ChatPopup: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    func body(content: Content) -> some View {
        let shadow = theme.shadow(.lg)
        let shape = RoundedRectangle(cornerRadius: metrics.size(metrics.style == .clean ? 4 : 12))
        content
            .padding(metrics.size(6))
            .background(theme[.surfaceModal], in: shape)
            .overlay(shape.strokeBorder(theme[.borderStrong], lineWidth: metrics.size(1)))
            .shadow(color: shadow.color.color, radius: metrics.size(shadow.blur / 2),
                    x: metrics.size(shadow.x), y: metrics.size(shadow.y))
    }
}

struct ChatCopyButton: View {
    private static let shown = Duration.milliseconds(1_200)

    let text: String
    let label: LocalizedStringKey
    var size: CGFloat = 12
    var titled = false
    var style = ChatIconButtonStyle(width: 24, height: 22, radius: 5)
    @Environment(\.metrics) private var metrics
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task {
                try? await Task.sleep(for: Self.shown)
                copied = false
            }
        } label: {
            HStack(spacing: metrics.size(5)) {
                WebIcon(copied ? "checkmark" : "doc.on.doc").webProfileSized(size)
                if titled { Text("terminal.input.copy").font(metrics.font(size: 11)) }
            }
        }
            .buttonStyle(style)
            .help(Text(label))
            .accessibilityLabel(Text(label))
    }
}

enum ChatText {
    static func name(_ agent: ChatAgent) -> String { agent == .codex ? "Codex" : "Claude Code" }

    static func seconds(_ milliseconds: Double) -> String {
        let seconds = Int(max(0, (milliseconds / 1_000).rounded()))
        return seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m \(seconds % 60)s"
    }

    static func tokens(_ count: Double) -> String {
        count >= 1_000 ? String(format: "%.1fk", count / 1_000) : String(Int(count))
    }

    static func stamp(_ milliseconds: Double) -> String {
        let date = Date(timeIntervalSince1970: milliseconds / 1_000)
        let hour = Date.FormatStyle.Symbol.Hour.twoDigits(amPM: .abbreviated)
        if Calendar.current.isDateInToday(date) { return date.formatted(.dateTime.hour(hour).minute(.twoDigits)) }
        return date.formatted(.dateTime.day().month(.abbreviated).hour(hour).minute(.twoDigits))
    }
}
