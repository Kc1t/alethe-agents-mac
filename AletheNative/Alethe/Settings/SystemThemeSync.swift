import AletheModel
import AppKit
import Combine
import SwiftUI

enum SystemAppearance {
    static var changed: Publishers.ReceiveOn<NotificationCenter.Publisher, DispatchQueue> {
        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .receive(on: DispatchQueue.main)
    }

    static var prefersDark: Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle")?.lowercased() == "dark"
    }
}

struct SystemThemeSyncModifier: ViewModifier {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    func body(content: Content) -> some View {
        content
            .onAppear(perform: apply)
            .onChange(of: environment.preferences?.document.themeSync) { _, _ in apply() }
            .onReceive(SystemAppearance.changed) { _ in
                apply()
                Task { @MainActor in apply() }
            }
    }

    private func apply() {
        guard metrics.isWebInterface, let preferences = environment.preferences else { return }
        let sync = preferences.document.themeSyncSettings
        guard sync.followSystem else { return }
        let next = sync.theme(systemIsDark: SystemAppearance.prefersDark)
        guard preferences.document.themeID != next else { return }
        preferences.update { $0.themeID = next }
    }
}

extension View {
    func followsSystemTheme() -> some View { modifier(SystemThemeSyncModifier()) }
}
