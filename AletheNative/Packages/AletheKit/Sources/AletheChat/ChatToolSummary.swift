import AletheFoundation
import Foundation

public enum ChatToolSummary {
    public static let detailLimit = 120
    private static let keys = ["command", "file_path", "path", "pattern", "url", "query", "description", "prompt"]

    public static func detail(_ tool: ChatToolBlock) -> String {
        let value = keys.lazy.compactMap { tool.input[$0]?.nonEmptyString }.first ?? ""
        let line = value.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return String(line.trimmingCharacters(in: .whitespaces).prefix(detailLimit))
    }

    public static func lineCount(_ text: String?) -> Int {
        guard let text, !text.isEmpty else { return 0 }
        return text.split(separator: "\n", omittingEmptySubsequences: false).count
    }

    public static func failed(_ tool: ChatToolBlock) -> Bool {
        tool.isError == true || (tool.exitCode ?? 0) != 0
    }
}
