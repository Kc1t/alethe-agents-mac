import Foundation

public struct ChatToolLaunch: Hashable, Sendable {
    public var mcpConfigs: [String]
    public var codexConfig: [String]

    public init(mcpConfigs: [String] = [], codexConfig: [String] = []) {
        self.mcpConfigs = mcpConfigs
        self.codexConfig = codexConfig
    }
}
