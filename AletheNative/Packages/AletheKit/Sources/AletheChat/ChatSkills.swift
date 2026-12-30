public struct ChatSkill: Hashable, Sendable, Identifiable {
    public var name: String
    public var description: String
    public var path: String

    public var id: String { path }

    public init(name: String, description: String, path: String) {
        self.name = name
        self.description = description
        self.path = path
    }
}

public enum ChatSkills {
    public static func mentioned(in text: String, _ skills: [ChatSkill]) -> [ChatSkill] {
        let names = Set(text.matches(of: /\$([\w:.\-]+)/).map { String($0.output.1) })
        return skills.filter { names.contains($0.name) }
    }
}
