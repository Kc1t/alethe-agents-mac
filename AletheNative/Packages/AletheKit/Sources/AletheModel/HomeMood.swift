import Foundation

public enum HomeMood: String, Sendable {
    case look, point, wave, cheer, sleep, coffee, sit

    public static func choose(typing: Bool, installed: Bool,
                              attention: (waiting: Bool, finished: Bool), hour: Int) -> Self {
        if typing { return .look }
        if !installed { return .point }
        if attention.waiting { return .point }
        if attention.finished { return .cheer }
        if hour >= 22 || hour < 6 { return .sleep }
        if hour < 9 { return .coffee }
        return .wave
    }
}
