import Foundation

struct McpPackagePin {
    static let runtimes = ["npm": "npx", "pypi": "uvx"]
    static let versionPunctuation: Set<Character> = [".", "-", "+", "_", "!"]
    static let refusedInNpm: Set<Character> = ["_", "!"]

    var identifier: String
    var registryType: String
    var version: String?

    static func runtime(registryType: String, hint: String?) -> String? {
        guard let runtime = runtimes[registryType] else { return nil }
        guard let hint else { return runtime }
        return hint == runtime ? runtime : nil
    }

    static func isVersionCharacter(_ character: Character) -> Bool {
        (character.isASCII && (character.isLetter || character.isNumber)) || versionPunctuation.contains(character)
    }

    var exactVersion: String? {
        guard let version = version?.trimmingCharacters(in: .whitespacesAndNewlines),
              let first = version.first, first.isASCII, first.isNumber,
              version.allSatisfy(Self.isVersionCharacter)
        else { return nil }
        guard registryType != "npm" || !version.contains(where: Self.refusedInNpm.contains) else { return nil }
        return version
    }

    var argument: String? {
        guard let version = exactVersion else { return nil }
        let separators = ["npm": "@", "pypi": "=="]
        return separators[registryType].map { "\(identifier)\($0)\(version)" }
    }
}
