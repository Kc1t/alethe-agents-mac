@testable import AletheIntegrations
import Foundation
import Testing

@Suite struct Router9LaunchArgumentsTests {
    private let paths = Router9Paths(profileDirectory: URL(filePath: "/p", directoryHint: .isDirectory))
    private let loopbackFlags = ["--tray", "--no-browser", "--skip-update", "--host", "127.0.0.1", "--port", "31000"]

    @Test func theManagedCopyStartsWithoutItsMenuOnLoopback() throws {
        let launch = try Router9Launch.make(source: .managed, port: 31000, paths: paths, entryScriptExists: true,
                                            node: "/opt/homebrew/bin/node", external: nil)
        #expect(launch.arguments == ["/p/tools/9router/node_modules/9router/cli.js"] + loopbackFlags)
    }

    @Test func theUsersOwnInstallStartsWithoutItsMenuOnLoopback() throws {
        let launch = try Router9Launch.make(source: .external, port: 31000, paths: paths, entryScriptExists: false,
                                            node: nil, external: "/usr/local/bin/9router")
        #expect(launch.arguments == loopbackFlags)
    }

    @Test func thePortFlagFollowsTheNormalizedPort() throws {
        let launch = try Router9Launch.make(source: .external, port: 0, paths: paths, entryScriptExists: false,
                                            node: nil, external: "/usr/local/bin/9router")
        #expect(launch.arguments.suffix(2) == ["--port", String(Router9.normalizePort(0))])
        #expect(launch.environment["PORT"] == String(Router9.normalizePort(0)))
    }
}
