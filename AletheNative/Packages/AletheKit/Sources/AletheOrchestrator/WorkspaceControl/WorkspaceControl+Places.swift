import AletheIntegrations
import AletheModel
import Foundation

extension WorkspaceControl {
    var folders: WorkspaceFolders { WorkspaceFolders(projects: projects.map(\.folder)) }

    func openProject(_ arguments: OrderedJSONObject) throws -> OrderedJSON {
        var folder = try WorkspaceFolders.absolute(arguments.requiredText("folder"))
        if arguments["create"]?.boolValue == true { folder = try folders.create(folder).path }
        guard folders.mayBeProject(folder) else {
            throw OrchestratorToolError("open a project folder, not the home folder or one above it")
        }
        let known = Set(projects.map(\.id))
        let id = try host.openProject(folder: folder, name: arguments.text("name"))
        if let description = arguments.text("description") {
            try host.describe(checked(description), project: id, grid: nil)
        }
        return ["projectId": .string(id), "created": .bool(!known.contains(id))]
    }

    func openGrid(_ arguments: OrderedJSONObject) throws -> OrderedJSON {
        let project = try project(arguments.requiredText("project"))
        let name = try arguments.requiredText("name")
        let known = project.grid(name)
        let id = try known?.id ?? host.openGrid(name, in: project.id)
        if let description = arguments.text("description") {
            try host.describe(checked(description), project: project.id, grid: id)
        }
        return ["projectId": .string(project.id), "gridId": .string(id), "created": .bool(known == nil)]
    }

    func describe(_ arguments: OrderedJSONObject) throws -> OrderedJSON {
        guard let text = arguments["description"]?.stringValue else {
            throw OrchestratorToolError("missing description")
        }
        let project = try project(arguments.requiredText("project"))
        let grid = try arguments.text("grid").map { try grid($0, in: project).id }
        try host.describe(checked(text), project: project.id, grid: grid)
        let updated = try self.project(project.id)
        var reply: OrderedJSONObject = ["projectId": .string(project.id)]
        reply["gridId"] = grid.map { .string($0) }
        let written = grid.map { id in updated.grids.first { $0.id == id }?.description } ?? updated.description
        written?.add(to: &reply)
        return .object(reply)
    }

    func createFolder(_ arguments: OrderedJSONObject) throws -> OrderedJSON {
        let made = try folders.create(arguments.requiredText("folder"))
        return ["folder": .string(made.path), "created": .bool(made.created)]
    }

    func readFile(_ arguments: OrderedJSONObject) throws -> OrderedJSON {
        try folders.read(arguments.requiredText("file"), line: arguments["line"]?.intValue,
                         lines: arguments["lines"]?.intValue)
    }

    func grid(_ reference: String, in project: ControlledProject) throws -> ControlledGrid {
        guard let grid = project.grid(reference) else {
            throw OrchestratorToolError("\(project.name) has no grid \(reference): call alethe_terminals, or alethe_open_grid")
        }
        return grid
    }

    private func checked(_ description: String) throws -> String {
        guard description.count <= WorkspaceDocument.descriptionLimit else {
            throw OrchestratorToolError("a description takes at most \(WorkspaceDocument.descriptionLimit) characters")
        }
        return description
    }
}
