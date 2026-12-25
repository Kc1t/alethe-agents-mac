import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private final class Disk {
    let root = FileManager.default.temporaryDirectory.appending(path: "places-\(UUID().uuidString)").resolvingSymlinksInPath()
    var home: String { root.appending(path: "home").path }
    var shop: String { root.appending(path: "code/shop").path }

    init() throws {
        for folder in ["home/Notes", "code/shop/src", "code/other", "outside"] {
            try FileManager.default.createDirectory(at: root.appending(path: folder), withIntermediateDirectories: true)
        }
        try write("one\ntwo\nthree\nfour", to: "code/shop/src/list.txt")
        try write("TOKEN=1", to: "code/shop/.env.local")
        try write("secret", to: "outside/secret.txt")
        try FileManager.default.createSymbolicLink(at: root.appending(path: "code/shop/link"),
                                                   withDestinationURL: root.appending(path: "outside"))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func write(_ text: String, to path: String) throws {
        try Data(text.utf8).write(to: root.appending(path: path))
    }

    var folders: WorkspaceFolders { WorkspaceFolders(home: home, projects: [shop]) }
}

private func refused(_ body: () throws -> Void) -> String {
    do { try body() } catch { return String(describing: error) }
    return "accepted"
}

private func refusedRead(_ disk: Disk, _ path: String) -> String {
    refused { _ = try disk.folders.read(disk.shop + path, line: nil, lines: nil) }
}

@Suite struct WorkspaceFoldersTests {
    @Test func aPathKeepsTheNameTheAgentsConversationIsStoredUnder() throws {
        #expect(try WorkspaceFolders.absolute("/private/tmp/shop/../store//./api") == "/private/tmp/store/api")
    }

    @Test func listsFoldersFirstAndHidesDotEntries() throws {
        let disk = try Disk()
        let reply = try disk.folders.list(disk.shop).objectValue
        let entries = reply?["entries"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(entries.compactMap { $0["name"]?.stringValue } == ["link", "src"])
        #expect(entries.allSatisfy { $0["kind"] == "folder" })
        #expect(try disk.folders.list(nil).objectValue?["folder"]?.stringValue == disk.home)
        #expect(refused { _ = try disk.folders.list("src") }.contains("absolute"))
    }

    @Test func readsOnlyTextInsideAProject() throws {
        let disk = try Disk()
        let part = try disk.folders.read(disk.shop + "/src/list.txt", line: 2, lines: 2).objectValue
        #expect(part?["text"] == "two\nthree")
        #expect(part?["totalLines"] == 4)
        #expect(part?["nextLine"] == 4)
        let last = try disk.folders.read(disk.shop + "/src/list.txt", line: 4, lines: nil).objectValue
        #expect(last?["nextLine"] == nil)
        for path in ["/link/secret.txt", "/../../outside/secret.txt", "/../other/none.txt"] {
            #expect(refusedRead(disk, path).contains("inside a project"))
        }
    }

    @Test func credentialsAreRefusedByName() throws {
        let disk = try Disk()
        #expect(refusedRead(disk, "/.env.local").contains("credentials"))
        for path in ["/p/.ssh/config", "/p/ID_RSA", "/p/cert.PEM", "/p/.npmrc", "/p/.aws/credentials",
                     "/p/.claude/.credentials.json", "/h/.codex/auth.json", "/L/com.kc1t.alethe.dev/x/a.json"] {
            #expect(WorkspaceFolders.isPrivate(path), "\(path)")
        }
        #expect(!WorkspaceFolders.isPrivate("/p/environment.ts"))
        #expect(!WorkspaceFolders.isPrivate("/p/src/auth.json"))
    }

    @Test func theHomeFolderAndTheOnesAboveItAreNoProject() throws {
        let disk = try Disk()
        for folder in ["/", disk.home, disk.root.path, disk.home + "/Notes/..", disk.home + "/"] {
            #expect(!disk.folders.mayBeProject(folder), "\(folder)")
        }
        for folder in [disk.home + "/Notes", disk.root.path + "/outside", disk.root.path + "/home2"] {
            #expect(disk.folders.mayBeProject(folder), "\(folder)")
        }
        #expect(WorkspaceFolders(home: disk.home, projects: [disk.home]).mayBeProject(disk.home.uppercased()))
    }

    @Test func createsOnlyNearTheHomeFolderAndTheProjects() throws {
        let disk = try Disk()
        #expect(try disk.folders.create(disk.home + "/new/deep").created)
        #expect(try disk.folders.create(disk.shop + "/docs").created)
        #expect(try disk.folders.create(disk.root.path + "/code/beside").created)
        #expect(try !disk.folders.create(disk.shop + "/docs").created)
        #expect(refused { try disk.folders.create(disk.root.path + "/outside/x") }.contains("home folder"))
        #expect(refused { try disk.folders.create(disk.shop + "/link/x") }.contains("home folder"))
        #expect(refused { try disk.folders.create(disk.home + "/.config/x") }.contains("dot"))
        #expect(refused { try disk.folders.create(disk.shop + "/src/list.txt") }.contains("there is a file"))
    }
}

@MainActor
@Suite struct WorkspacePlacesTests {
    private let host = FakeWorkspace.shop()

    private func call(_ name: String, _ arguments: OrderedJSONObject) async throws -> OrderedJSONObject {
        let reply = try await WorkspaceControl(host: host).callTool(name: name, arguments: arguments, planner: "me")
        return try #require(reply.objectValue)
    }

    @Test func describesAProjectAndAGrid() async throws {
        let asked: OrderedJSONObject = ["project": "shop", "name": "Checkout", "description": "Pay page"]
        let made = try await call("alethe_open_grid", asked)
        #expect(made["created"] == true)
        let again = try await call("alethe_open_grid", ["project": "p1", "name": "checkout"])
        #expect(again["created"] == false)
        #expect(again["gridId"] == made["gridId"])
        let written = try await call("alethe_describe", ["project": "Shop", "description": "Store. Next: tests"])
        #expect(written["description"] == "Store. Next: tests")
        #expect(written["describedAt"] == "1970-01-01T00:00:00Z")

        let listed = try await call("alethe_terminals", [:])["projects"]?.arrayValue?.first?.objectValue
        #expect(listed?["description"] == "Store. Next: tests")
        #expect(listed?["grids"]?.arrayValue?.first?.objectValue?["description"] == "Pay page")

        let cleared = try await call("alethe_describe", ["project": "Shop", "description": ""])
        #expect(cleared["description"] == nil)
        await #expect(throws: OrchestratorToolError.self) {
            let long = OrderedJSON.string(String(repeating: "a", count: 2_001))
            _ = try await call("alethe_describe", ["project": "Shop", "description": long])
        }
        await #expect(throws: OrchestratorToolError.self) {
            try await call("alethe_describe", ["project": "Shop", "grid": "none", "description": "x"])
        }
    }

    @Test func theHomeFolderIsNotOpenedAsAProject() async throws {
        let error = await #expect(throws: OrchestratorToolError.self) {
            try await call("alethe_open_project", ["folder": "~"])
        }
        #expect(error?.description == "open a project folder, not the home folder or one above it")
        #expect(host.list.count == 1)
    }

    @Test func aTerminalOpensInTheGridAsked() async throws {
        _ = try await call("alethe_open_grid", ["project": "p1", "name": "Checkout"])
        _ = try await call("alethe_open_terminal", ["project": "p1", "grid": "checkout", "message": "hi"])
        #expect(host.opened.last?.gridID == "grid-Checkout")
    }
}
