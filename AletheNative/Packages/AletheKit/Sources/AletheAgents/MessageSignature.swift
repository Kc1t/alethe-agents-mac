public enum MessageSignature {
    public static let opening = "\n\n[Sent through Alethe by "

    static func removed(from text: String) -> String {
        guard let signature = text.range(of: opening) else { return text }
        return String(text[..<signature.lowerBound])
    }
}
