import AletheIntegrations
import Foundation

extension ActivityText {
    static let shells: Set<String> = ["bash", "sh", "zsh", "dash", "pwsh", "powershell", "cmd"]
    static let scriptFlags: Set<String> = ["-c", "-lc", "-ic", "-command", "/c", "/k"]

    static func displayCommand(_ command: String, actions: OrderedJSON?) -> String {
        if let script = unwrapShell(command) { return script }
        let listed = (actions?.arrayValue ?? []).compactMap { nonEmpty($0.text(at: "command").activityTrimmed) }
        if listed.count == 1, let only = listed.first { return only }
        return command.activityTrimmed
    }

    private static func unwrapShell(_ command: String) -> String? {
        guard let first = nextToken(Substring(command)) else { return nil }
        let base = first.token.split(omittingEmptySubsequences: false) { $0 == "\\" || $0 == "/" }.last ?? ""
        let name = base.lowercased()
        guard shells.contains(name.hasSuffix(".exe") ? String(name.dropLast(4)) : name) else { return nil }
        var rest = first.rest
        while let next = nextToken(rest) {
            if scriptFlags.contains(next.token.lowercased()) {
                let script = String(next.rest).activityTrimmed
                return script.isEmpty ? nil : unquote(script)
            }
            guard next.token.hasPrefix("-") || next.token.hasPrefix("/") else { return nil }
            rest = next.rest
        }
        return nil
    }

    private static func nextToken(_ text: Substring) -> (token: String, rest: Substring)? {
        let text = text.drop(while: \.isWhitespace)
        guard let quote = text.first else { return nil }
        guard quote == "\"" || quote == "'" else {
            let end = text.firstIndex { $0.isWhitespace } ?? text.endIndex
            return (String(text[..<end]), text[end...])
        }
        let open = text.index(after: text.startIndex)
        var escaped = false
        var index = open
        while index < text.endIndex {
            let character = text[index]
            if escaped {
                escaped = false
            } else if character == "\\", quote == "\"" {
                escaped = true
            } else if character == quote {
                return (String(text[open..<index]), text[text.index(after: index)...])
            }
            index = text.index(after: index)
        }
        return nil
    }

    private static func unquote(_ script: String) -> String {
        let double = script.hasPrefix("\"")
        guard double || script.hasPrefix("'"), let token = nextToken(Substring(script)),
              token.rest.allSatisfy(\.isWhitespace) else { return script }
        guard double else { return token.token }
        return token.token.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
    }

    static func cleanOutput(_ text: String) -> String {
        let bytes = Array(text.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 0x1B {
                guard let end = escapeEnd(bytes, at: index) else {
                    out.append(contentsOf: bytes[index...])
                    break
                }
                index = end
                continue
            }
            if byte == 0x0D {
                let next: UInt8? = index + 1 < bytes.count ? bytes[index + 1] : nil
                if next == nil { out.append(0x0D) } else if next != 0x0A { out.append(0x0A) }
            } else {
                out.append(byte)
            }
            index += 1
        }
        return String(bytes: out, encoding: .utf8) ?? text
    }

    private static func escapeEnd(_ bytes: [UInt8], at start: Int) -> Int? {
        guard start + 1 < bytes.count else { return nil }
        let next = bytes[start + 1]
        let body = start + 2..<bytes.count
        if next == UInt8(ascii: "[") {
            return body.first { (0x40...0x7E).contains(bytes[$0]) }.map { $0 + 1 }
        }
        if next == UInt8(ascii: "]") {
            return body.first { bytes[$0] == 0x07 || stringTerminator(bytes, at: $0) }
                .map { bytes[$0] == 0x07 ? $0 + 1 : $0 + 2 }
        }
        return next < 0x80 ? start + 2 : start + 1
    }

    private static func stringTerminator(_ bytes: [UInt8], at index: Int) -> Bool {
        bytes[index] == 0x1B && index + 1 < bytes.count && bytes[index + 1] == UInt8(ascii: "\\")
    }
}
