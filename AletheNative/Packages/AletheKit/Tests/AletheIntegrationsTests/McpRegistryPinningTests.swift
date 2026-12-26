@testable import AletheIntegrations
import Foundation
import Testing

@Suite struct McpRegistryPinningTests {
    private func installs(_ raw: String) -> [McpInstallOption] {
        McpRegistryParser.entry(from: Data(raw.utf8))?.installs ?? []
    }

    private func package(_ fields: String) -> String {
        #"{"name":"a/b","packages":[{"identifier":"srv",\#(fields)}]}"#
    }

    @Test func aPypiPackageIsPinnedToItsVersion() {
        let options = installs(package(#""registryType":"pypi","version":"1.2.0""#))
        #expect(options.first?.command == "uvx")
        #expect(options.first?.args == ["srv==1.2.0"])
    }

    @Test func dockerAndDnxPackagesAreNotOffered() {
        #expect(installs(package(#""registryType":"oci","version":"1.0.0""#)).isEmpty)
        #expect(installs(package(#""registryType":"nuget","version":"1.0.0""#)).isEmpty)
        #expect(installs(package(#""registryType":"npm","runtimeHint":"docker","version":"1.0.0""#)).isEmpty)
        #expect(installs(package(#""registryType":"pypi","runtimeHint":"dnx","version":"1.0.0""#)).isEmpty)
    }

    @Test func aPackageWithoutAnExactVersionIsNotOffered() {
        #expect(installs(package(#""registryType":"npm""#)).isEmpty)
        #expect(installs(package(#""registryType":"npm","version":"latest""#)).isEmpty)
        #expect(installs(package(#""registryType":"npm","version":"^1.2.0""#)).isEmpty)
        #expect(installs(package(#""registryType":"npm","version":"1.0.0_beta""#)).isEmpty)
        #expect(installs(package(#""registryType":"pypi","version":">=1.0""#)).isEmpty)
    }

    @Test func exactVersionsStayOffered() {
        #expect(installs(package(#""registryType":"npm","version":"1.0.0-rc.1+build""#)).first?.args
            == ["srv@1.0.0-rc.1+build"])
        #expect(installs(package(#""registryType":"pypi","version":"2.0.0rc1""#)).first?.args == ["srv==2.0.0rc1"])
    }
}
