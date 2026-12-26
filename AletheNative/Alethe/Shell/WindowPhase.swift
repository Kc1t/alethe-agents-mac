import Observation
import SwiftUI

@Observable
@MainActor
final class WindowPhase {
    static let shared = WindowPhase()

    var phase: ScenePhase = .active
}

private struct WindowPhaseReport: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { WindowPhase.shared.phase = scenePhase }
            .onChange(of: scenePhase) { _, phase in WindowPhase.shared.phase = phase }
    }
}

struct WindowPhaseBridge: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.scenePhase, WindowPhase.shared.phase)
    }
}

extension View {
    func reportsWindowPhase() -> some View { modifier(WindowPhaseReport()) }
}
