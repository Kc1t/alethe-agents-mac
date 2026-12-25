import Foundation

public enum ClaudeVersion {
    private static let firstWithInterruptHook = "2.1.335"
    private static let packageFolder = "claude-code"

    public static func reportsInterrupts(_ executable: String?) -> Bool {
        guard let version = executable.flatMap({ installed(at: URL(filePath: $0)) }) else { return false }
        return !AgentVersions.isOutdated(version, latest: firstWithInterruptHook)
    }

    static func installed(at executable: URL) -> String? {
        let program = executable.resolvingSymlinksInPath()
        return packaged(program) ?? program.pathComponents.compactMap(version).last
    }

    private static func packaged(_ program: URL) -> String? {
        var folder = program.deletingLastPathComponent()
        while folder.path != "/" {
            if folder.lastPathComponent == packageFolder,
               let data = try? Data(contentsOf: folder.appending(path: "package.json")),
               let content = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                return content["version"] as? String
            }
            folder.deleteLastPathComponent()
        }
        return nil
    }

    private static func version(_ component: String) -> String? {
        let name = component.prefix { $0 != "@" }
        return name.wholeMatch(of: /\d+\.\d+\.\d+/).map { String($0.output) }
    }
}
