import AletheChat
import AletheDesign
import SwiftUI

struct ChatOutlineView: View {
    let items: [ChatOutlineItem]
    let active: String?
    let onJump: (String) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovered = false
    @State private var hoveredItem: String?

    private var dense: Bool { items.count > ChatOutline.denseItems }

    var body: some View {
        VStack(alignment: .trailing, spacing: metrics.size(dense ? 7 : 14)) {
            ForEach(items) { item in
                row(item)
            }
        }
        .padding(.vertical, metrics.size(14))
        .padding(.leading, metrics.size(32))
        .padding(.trailing, metrics.size(14))
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.3)) { hovered = inside }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("chat.outline"))
        .accessibilityIdentifier("chat.outline")
    }

    private func row(_ item: ChatOutlineItem) -> some View {
        let lit = item.id == active || item.id == hoveredItem
        return Button { onJump(item.id) } label: {
            HStack(spacing: metrics.size(10)) {
                if hovered {
                    Text(verbatim: item.label)
                        .font(metrics.font(size: 12))
                        .foregroundStyle(theme[lit ? .textPrimary : .textTertiary])
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: metrics.size(240), alignment: .trailing)
                        .padding(.horizontal, metrics.size(6))
                        .padding(.vertical, metrics.size(2))
                        .background(theme[.bg], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
                Rectangle()
                    .fill(theme[lit ? .textPrimary : .textTertiary])
                    .frame(width: metrics.size(lit ? 28 : 16), height: metrics.size(1))
            }
            .frame(height: metrics.size(1))
            .contentShape(Rectangle().inset(by: -metrics.size(dense ? 4 : 7)))
        }
        .buttonStyle(.plain)
        .onHover { inside in hoveredItem = inside ? item.id : (hoveredItem == item.id ? nil : hoveredItem) }
        .help(Text(verbatim: item.label))
        .accessibilityLabel(Text(verbatim: item.label))
        .accessibilityAddTraits(item.id == active ? .isSelected : [])
    }
}

@MainActor @Observable
final class ChatOutlineTracker {
    var tops: [String: Double] = [:]
    var height: Double = 0

    func record(_ id: String, top: Double) {
        guard tops[id] != top else { return }
        tops[id] = top
    }

    func reset() {
        tops = [:]
    }
}

struct ChatOutlineHost: View {
    let messages: [ChatMessage]
    let tracker: ChatOutlineTracker
    let onJump: (String) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width

    var body: some View {
        let items = ChatOutline.items(messages)
        if width > metrics.size(760), ChatOutline.shows(items) {
            GeometryReader { geometry in
                ChatOutlineView(items: items, active: ChatOutline.active(items, tops: tracker.tops,
                                                                          height: tracker.height), onJump: onJump)
                    .frame(maxHeight: geometry.size.height * 0.8)
                    .clipped()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            }
        }
    }
}
