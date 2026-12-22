import Foundation

public struct TypedDraft: Sendable {
    static let pause: TimeInterval = 5

    private enum Sequence: Sendable { case none, escape, control, function, string, stringEscape }

    private static let introducers: [Unicode.Scalar: Sequence] = [
        "[": .control, "O": .function, "]": .string, "P": .string, "_": .string, "^": .string, "X": .string,
    ]
    private static let clearing: Set<String> = ["99;5u", "117;5u"]
    private static let recalling: Set<Unicode.Scalar> = ["A", "B"]

    private var sequence = Sequence.none
    private var parameters = ""
    private var isPasting = false
    private var characters = 0
    private var typedAt = -TimeInterval.infinity

    public init() {}

    public var hasText: Bool { characters > 0 }

    public func isOpen(at now: TimeInterval) -> Bool { characters > 1 || now - typedAt < Self.pause }

    public mutating func input(_ text: String, at now: TimeInterval) {
        for scalar in text.unicodeScalars { read(scalar, at: now) }
        guard sequence == .escape else { return }
        sequence = .none
        typedAt = now
    }

    private mutating func read(_ scalar: Unicode.Scalar, at now: TimeInterval) {
        if sequence == .none {
            readPlain(scalar, at: now)
        } else if sequence == .escape {
            sequence = Self.introducers[scalar] ?? .none
            parameters = ""
            if sequence == .none { typeText(at: now) }
        } else if sequence == .control {
            readControl(scalar, at: now)
        } else if sequence == .function {
            sequence = .none
            if Self.recalling.contains(scalar) { typeText(at: now) }
        } else if sequence == .stringEscape {
            sequence = scalar == "\\" ? .none : .string
        } else if scalar == "\u{7}" {
            sequence = .none
        } else if scalar == "\u{1B}" {
            sequence = .stringEscape
        }
    }

    private mutating func readPlain(_ scalar: Unicode.Scalar, at now: TimeInterval) {
        if scalar == "\u{1B}" {
            sequence = .escape
        } else if isPasting {
            type(at: now)
        } else if ["\r", "\u{3}", "\u{15}"].contains(scalar) {
            characters = 0
        } else if ["\u{8}", "\u{7F}"].contains(scalar) {
            characters = max(0, characters - 1)
            typedAt = now
        } else if ["\n", "\t", "\u{16}"].contains(scalar) {
            typeText(at: now)
        } else if scalar.value >= 0x20 {
            type(at: now)
        }
    }

    private mutating func readControl(_ scalar: Unicode.Scalar, at now: TimeInterval) {
        guard (0x40...0x7E).contains(scalar.value) else {
            parameters.unicodeScalars.append(scalar)
            return
        }
        sequence = .none
        if scalar == "~", ["200", "201"].contains(parameters) {
            isPasting = parameters == "200"
        } else if Self.clearing.contains(parameters + String(scalar)) {
            characters = 0
        } else if Self.recalling.contains(scalar) {
            typeText(at: now)
        }
    }

    private mutating func typeText(at now: TimeInterval) {
        characters = max(characters, 1)
        type(at: now)
    }

    private mutating func type(at now: TimeInterval) {
        characters += 1
        typedAt = now
    }
}
