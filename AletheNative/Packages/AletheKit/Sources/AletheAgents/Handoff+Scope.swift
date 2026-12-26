import Foundation

extension Handoff {
    public enum Scope: String, Sendable, CaseIterable {
        case full
        case userOnly = "user-only"

        public init(preference: String?) {
            guard let preference else {
                self = .full
                return
            }
            self = preference == Self.full.rawValue ? .full : .userOnly
        }
    }
}
