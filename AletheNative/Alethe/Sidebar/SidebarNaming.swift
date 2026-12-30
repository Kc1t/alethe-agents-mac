import AletheDesign
import AppKit
import SwiftUI

@MainActor @Observable
final class SidebarNaming {
    static let shared = SidebarNaming()
    private(set) var item: SidebarItem?
    @ObservationIgnored private let focus = ReturningFocus()

    func begin(_ item: SidebarItem) {
        focus.remember(in: WebMenuHost.shared.layerView?.window ?? NSApp.keyWindow)
        self.item = item
    }

    func end(leaving: Bool) {
        item = nil
        focus.giveBack(leaving: leaving)
    }

    func ownsClick(_ event: NSEvent? = NSApp.currentEvent) -> Bool {
        guard item != nil, let event, let editor = event.window?.firstResponder as? NSTextView,
              editor.isFieldEditor else { return false }
        return editor.visibleRect.contains(editor.convert(event.locationInWindow, from: nil))
    }

    func finish(before click: NSEvent) {
        guard item != nil, !ownsClick(click), let window = click.window,
              (window.firstResponder as? NSTextView)?.isFieldEditor == true else { return }
        window.makeFirstResponder(nil)
    }
}

struct SidebarRowName<Label: View>: View {
    let item: SidebarItem
    let name: String
    let apply: (String) -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        if SidebarNaming.shared.item == item {
            SidebarNameField(item: item, name: name, apply: apply)
        } else {
            label()
        }
    }
}

private struct SidebarNameField: View {
    let item: SidebarItem
    let name: String
    let apply: (String) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var draft: String
    @FocusState private var focused: Bool

    init(item: SidebarItem, name: String, apply: @escaping (String) -> Void) {
        self.item = item
        self.name = name
        self.apply = apply
        _draft = State(initialValue: name)
    }

    var body: some View {
        TextField("", text: $draft)
            .textFieldStyle(.plain)
            .font(metrics.font(size: 12.5))
            .foregroundStyle(theme[.fg])
            .focused($focused)
            .onSubmit { finish(saving: true, leaving: true) }
            .onExitCommand { finish(saving: false, leaving: true) }
            .onChange(of: focused) { if !focused { finish(saving: true, leaving: false) } }
            .onAppear { focused = true }
            .onDisappear { finish(saving: true, leaving: false) }
            .padding(.horizontal, metrics.size(5))
            .frame(maxWidth: .infinity, minHeight: metrics.size(20))
            .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.size(4)))
            .overlay(RoundedRectangle(cornerRadius: metrics.size(4))
                .strokeBorder(theme[.accent], lineWidth: metrics.size(1)))
            .padding(.leading, -metrics.size(6))
            .accessibilityLabel(Text("sidebar.rename"))
            .accessibilityIdentifier("sidebar.rename.name")
    }

    private func finish(saving: Bool, leaving: Bool) {
        guard SidebarNaming.shared.item == item else { return }
        SidebarNaming.shared.end(leaving: leaving)
        let next = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if saving, !next.isEmpty, next != name { apply(next) }
    }
}
