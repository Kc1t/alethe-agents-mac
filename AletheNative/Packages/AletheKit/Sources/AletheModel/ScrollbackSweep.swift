import Foundation

public enum ScrollbackSweep {
    public static func run(in locations: DataLocations, profiles: [ProfileID], active: ProfileID,
                           activeTabs: Set<TabID>, before cutoff: Date) {
        for profile in profiles {
            let tabs = profile == active ? activeTabs : savedTabs(at: locations.workspace(profile))
            guard let tabs, !tabs.isEmpty else { continue }
            sweep(locations.scrollback(profile), keeping: tabs, before: cutoff)
        }
    }

    public static func savedTabs(at url: URL) -> Set<TabID>? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(WorkspaceDocument.self, from: data),
              document.schemaVersion == WorkspaceDocument.currentVersion else { return nil }
        return Set(document.projects.flatMap(\.panes).flatMap(\.tabs).map(\.id))
    }

    public static func sweep(_ directory: URL, keeping tabs: Set<TabID>, before cutoff: Date) {
        let names = Set(tabs.map { "\($0.rawValue).bin" })
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let manager = FileManager.default
        let files = (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []
        for file in files where file.pathExtension == "bin" && !names.contains(file.lastPathComponent) {
            let modified = (try? file.resourceValues(forKeys: Set(keys)))?.contentModificationDate ?? cutoff
            if modified < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }
}
