import Foundation

public enum KittyImageStream {
    private static let opening = Data([0x1b, 0x5f, 0x47])
    private static let closing = Data([0x1b, 0x5c])

    public static func png(_ id: UInt32, in stream: Data) -> Data? {
        var found: Data?
        var chunks: Data?
        var position = stream.startIndex
        while let start = stream.range(of: opening, in: position..<stream.endIndex),
              let end = stream.range(of: closing, in: start.upperBound..<stream.endIndex) {
            position = end.upperBound
            let command = stream[start.upperBound..<end.lowerBound]
            let split = command.firstIndex(of: 0x3b) ?? command.endIndex
            let keys = Self.keys(command[..<split])
            if let action = keys["a"] {
                chunks = action == "T" && keys["i"].flatMap { UInt32($0) } == id && isDirectPNG(keys) ? Data() : nil
            }
            guard chunks != nil else { continue }
            chunks?.append(command[split...].dropFirst())
            if keys["m"] != "1" {
                found = chunks.flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) } ?? found
                chunks = nil
            }
        }
        return found
    }

    private static func isDirectPNG(_ keys: [Substring: Substring]) -> Bool {
        keys["f"] == "100" && (keys["t"] ?? "d") == "d"
    }

    private static func keys(_ header: Data) -> [Substring: Substring] {
        (String(bytes: header, encoding: .utf8) ?? "").split(separator: ",").reduce(into: [:]) { keys, pair in
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { keys[parts[0]] = parts[1] }
        }
    }
}
