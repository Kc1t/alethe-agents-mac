import AletheFoundation
import AletheGitControl
import AletheIntegrations
import AletheModel
import AlethePluginKit
import AletheRemote
import AletheThemePack
import AletheTodos
import Foundation

extension AppEnvironment {
    func loadPlugins(locations: DataLocations, profile: ProfileID) async {
        let plugins = PluginHost(plugins: Self.builtinPlugins, dataRoot: locations.profileDirectory(profile),
                                 services: computerPluginServices)
        TodosPlugin.onNewTodo = { [weak self] in
            guard let self else { return }
            self.showTodos()
            self.newTodoRequest += 1
        }
        GitControlPlugin.onOpen = { [weak self] in
            self?.openPluginSheet(GitControlPlugin.sheetID, project: nil)
        }
        await plugins.load()
        self.plugins = plugins
        let extensions = ExtensionManager(profileDirectory: locations.profileDirectory(profile))
        self.extensions = extensions
        plugins.events.attach(multiagent.bus)
        extensions.events.attach(multiagent.bus)
        Task { await extensions.start() }
    }

    var todoStore: TodoStore? {
        guard plugins?.record(for: TodosPlugin.manifest.id)?.state == .active else { return nil }
        return TodosPlugin.activeStore
    }

    func showTodos() {
        rightSidebarTab = TodosPlugin.sidebarTabID
        rightSidebarVisible = true
    }

    static let pluginServices = PluginServices(
        readFile: { url in
            try await Task.detached { try Data(contentsOf: url) }.value
        },
        writeFile: { data, url in
            try await Task.detached {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try data.write(to: url, options: .atomic)
            }.value
        }
    )

    static let builtinPlugins: [any AlethePlugin.Type] = [
        ThemePackPlugin.self, TodosPlugin.self, GitControlPlugin.self, ComputersPlugin.self,
    ]

    func hasPluginCommand(_ id: String) -> Bool {
        plugins?.contributions.commands.contains { $0.id == id } == true
    }

    func performPluginCommand(_ id: String) {
        plugins?.contributions.commands.first { $0.id == id }?.perform()
    }

    func openPluginSheet(_ id: String, project: ProjectID?) {
        guard let sheet = plugins?.contributions.sheets.first(where: { $0.id == id }) else { return }
        editorRequest = .pluginSheet(viewID: sheet.viewID, project: project)
    }
}
