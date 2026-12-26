import Darwin
import Foundation

enum HandoffPacketFiles {
    static let folderPermissions: mode_t = 0o700
    static let filePermissions: mode_t = 0o600

    static func createFolder(_ folder: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard mkdir(folder.path, folderPermissions) == 0 else { throw POSIXError(errno: errno) }
        guard chmod(folder.path, folderPermissions) == 0 else { throw POSIXError(errno: errno) }
    }

    static func write(_ data: Data, to file: URL) throws {
        let descriptor = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, filePermissions)
        guard descriptor >= 0 else { throw POSIXError(errno: errno) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        do {
            guard fchmod(descriptor, filePermissions) == 0 else { throw POSIXError(errno: errno) }
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }
}

extension POSIXError {
    init(errno code: Int32) {
        self.init(POSIXErrorCode(rawValue: code) ?? .EIO)
    }
}
