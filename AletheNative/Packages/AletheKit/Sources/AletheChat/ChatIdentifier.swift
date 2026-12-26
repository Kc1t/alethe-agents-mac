import Foundation

public enum ChatIdentifier {
    private static let radix = 36
    private static let randomLength = 6
    private static let digits = Array("0123456789abcdefghijklmnopqrstuvwxyz")

    public static func make(at now: Double = Date().timeIntervalSince1970 * 1_000) -> String {
        let random = String((0..<randomLength).compactMap { _ in digits.randomElement() })
        return "chat-\(String(Int(now), radix: radix))-\(random)"
    }
}
