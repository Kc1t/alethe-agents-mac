import AletheIntegrations
import Foundation
import Synchronization

public final class WaitingCalls: Sendable {
    private struct Key: Hashable {
        var planner: String
        var request: String
    }

    private let waiting = Mutex<[Key: Task<String?, Never>]>([:])

    public init() {}

    public func answer(
        _ body: Data, planner: String?, run: @escaping @Sendable () async -> String?
    ) async -> String? {
        let message = (try? OrderedJSON.parse(body))?.objectValue ?? [:]
        let params = message["params"]?.objectValue ?? [:]
        let method = message["method"]?.stringValue
        if method == "notifications/cancelled", let request = params["requestId"] { cancel(request, of: planner) }
        let work = Task { await run() }
        guard method == "tools/call", let planner, let id = message["id"], Self.waits(params) else {
            return await work.value
        }
        let key = Key(planner: planner, request: id.compactRendered())
        waiting.withLock { $0[key] = work }
        defer { waiting.withLock { if $0[key] == work { $0[key] = nil } } }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    private func cancel(_ request: OrderedJSON, of planner: String?) {
        guard let planner else { return }
        let key = Key(planner: planner, request: request.compactRendered())
        waiting.withLock { $0[key] }?.cancel()
    }

    private static func waits(_ params: OrderedJSONObject) -> Bool {
        let name = params["name"]?.stringValue
        return name == WorkspaceControl.waitTool
            || name == WorkspaceControl.readTool && params["arguments"]?.objectValue?["wait"]?.boolValue == true
    }
}
