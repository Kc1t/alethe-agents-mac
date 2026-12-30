import SwiftUI

extension EnvironmentValues {
    @Entry var webMenuIsOpen: Binding<Bool>?
}

extension View {
    func webMenuOwner(_ isOpen: Binding<Bool>) -> some View { environment(\.webMenuIsOpen, isOpen) }
}
