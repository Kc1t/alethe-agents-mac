import AletheFoundation
import Foundation

public enum CodexFolderTrust {
    public static func isRefused(_ folder: String, home: McpHome) -> Bool {
        guard let text = try? String(contentsOf: home.path(".codex", "config.toml"), encoding: .utf8),
              let document = try? TOMLDocument(parsing: text) else { return false }
        return document.value(at: ["projects", folder, "trust_level"])?.stringValue == "untrusted"
    }
}
