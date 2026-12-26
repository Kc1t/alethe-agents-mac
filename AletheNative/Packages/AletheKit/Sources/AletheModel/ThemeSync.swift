import Foundation

public enum ThemeSlot: String, Hashable, Sendable, CaseIterable {
    case light, dark
}

public struct ThemeSync: Codable, Hashable, Sendable {
    public static let defaultLight = "elite-original"
    public static let defaultDark = "elite-pure-black"

    public var followSystem: Bool
    public var light: String
    public var dark: String

    public init(followSystem: Bool = false, light: String = defaultLight, dark: String = defaultDark) {
        self.followSystem = followSystem
        self.light = light
        self.dark = dark
    }

    private enum CodingKeys: String, CodingKey {
        case followSystem, light, dark
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        followSystem = (try? container.decodeIfPresent(Bool.self, forKey: .followSystem)) == true
        light = Self.named(try? container.decodeIfPresent(String.self, forKey: .light), or: Self.defaultLight)
        dark = Self.named(try? container.decodeIfPresent(String.self, forKey: .dark), or: Self.defaultDark)
    }

    public subscript(slot: ThemeSlot) -> String {
        get { slot == .dark ? dark : light }
        set {
            if slot == .dark { dark = newValue } else { light = newValue }
        }
    }

    public func theme(systemIsDark: Bool) -> String {
        systemIsDark ? dark : light
    }

    public func following(from themeID: String, isLight: Bool) -> ThemeSync {
        var next = self
        next.followSystem = true
        next[isLight ? .light : .dark] = themeID
        return next
    }

    private static func named(_ value: String?, or fallback: String) -> String {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return fallback
        }
        return value
    }
}
