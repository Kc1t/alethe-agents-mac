import Foundation

final class UsageNoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}

enum UsageHTTP {
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func send(_ request: URLRequest) async -> (Data, Int)? {
        guard let (data, response) = try? await URLSession.shared.data(for: request, delegate: UsageNoRedirect())
        else { return nil }
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func form(_ fields: [(String, String)]) -> String {
        fields.map { "\(encode($0.0))=\(encode($0.1))" }.joined(separator: "&")
    }

    static func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
    }

    static func trimmingSlashes(_ address: String) -> String {
        var address = address
        while address.hasSuffix("/") { address.removeLast() }
        return address
    }

    static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}

enum UsageCredentialFile {
    static func replace(_ url: URL, with bytes: Data) -> Bool {
        let temporary = url.deletingPathExtension()
            .appendingPathExtension("alethe-\(ProcessInfo.processInfo.processIdentifier).tmp")
        let temporaryPath = temporary.path(percentEncoded: false)
        let descriptor = open(temporaryPath, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard descriptor >= 0 else { return false }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        let written = (try? handle.write(contentsOf: bytes)) != nil
        try? handle.close()
        guard written, rename(temporaryPath, url.path(percentEncoded: false)) == 0 else {
            unlink(temporaryPath)
            return false
        }
        return true
    }
}
