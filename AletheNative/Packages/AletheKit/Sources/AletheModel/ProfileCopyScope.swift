import Foundation

public enum ProfileCopyScope: Sendable {
    case wholeProfile
    case backup

    func leavesOut(relativePath: String) -> Bool {
        guard self == .backup else { return ProfileFiles.isRuntimeFile(relativePath: relativePath) }
        return ProfileFiles.isLeftOutOfBackups(relativePath: relativePath)
    }
}
