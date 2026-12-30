import AletheDesign
import SwiftUI

struct WebMenuDisclosure: View {
    let title: LocalizedStringKey
    let symbol: String
    @Binding var isOpen: Bool
    @Environment(\.webMenuSession) private var session
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var id = UUID()

    init(_ title: LocalizedStringKey, symbol: String, isOpen: Binding<Bool>) {
        self.title = title
        self.symbol = symbol
        _isOpen = isOpen
    }

    var body: some View {
        let clean = metrics.style == .clean
        HStack(spacing: metrics.size(8)) {
            WebIcon(symbol).webProfileSized(14)
                .frame(width: metrics.size(15), height: metrics.size(15))
                .foregroundStyle(theme[.fgMuted])
            Text(title).lineLimit(1)
            Spacer(minLength: metrics.size(12))
            WebIcon("chevron.right").webProfileSized(11)
                .foregroundStyle(theme[.fgMuted])
                .rotationEffect(.degrees(isOpen ? 90 : 0))
        }
        .font(metrics.font(size: 13))
        .foregroundStyle(theme[.fg])
        .frame(maxWidth: .infinity, minHeight: clean ? metrics.size(20) : nil, alignment: .leading)
        .padding(.horizontal, metrics.size(clean ? 9 : 10))
        .padding(.vertical, metrics.size(clean ? 5 : 6))
        .background(RoundedRectangle(cornerRadius: clean ? metrics.size(4) : metrics.radius(.sm))
            .fill(session?.highlighted == id ? theme[.panelHover] : .clear))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { session?.place(id, at: $0) }
        .onHover { inside in
            if inside {
                session?.highlighted = id
                session?.openSubmenu = nil
            } else if session?.highlighted == id { session?.highlighted = nil }
        }
        .onTapGesture(perform: toggle)
        .onAppear { session?.register(.init(id: id, enabled: true, opensSubmenu: false, trigger: toggle)) }
        .onDisappear { session?.unregister(id) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(Text(isOpen ? "terminal.image.more.open" : "terminal.image.more.closed"))
        .accessibilityAction(.default, toggle)
    }

    private func toggle() {
        withAnimation(metrics.reducesMotion ? nil : .easeOut(duration: 0.15)) { isOpen.toggle() }
    }
}
