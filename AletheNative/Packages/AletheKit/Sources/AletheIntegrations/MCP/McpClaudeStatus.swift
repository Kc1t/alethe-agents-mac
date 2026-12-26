import Foundation

enum McpClaudeStatus {
    static let markers: [Unicode.Scalar: McpHealthStatus] = [
        "✔": .connected, "✓": .connected,
        "✘": .failed, "✗": .failed, "✕": .failed, "×": .failed,
        "!": .needsAuth, "⚠": .needsAuth,
    ]
    static let labels: [String: McpHealthStatus] = [
        "connected": .connected,
        "needs authentication": .needsAuth, "needs auth": .needsAuth, "authentication required": .needsAuth,
        "disabled": .disabled,
        "disconnected": .failed, "error": .failed,
    ]

    static func status(of tail: String) -> McpHealthStatus {
        if let marker = tail.unicodeScalars.first, let status = markers[marker] { return status }
        let label = tail.lowercased()
        if let status = labels[label] { return status }
        return label.hasPrefix("failed") ? .failed : .unknown
    }
}
