import AletheIntegrations
import Foundation

extension OrchestratorCore {
    func delegateArguments(_ arguments: OrderedJSONObject, planner: String?) throws(OrchestratorToolError)
        -> OrderedJSONObject {
        if arguments["readOnly"]?.boolValue == true, arguments["askForApproval"]?.boolValue == true {
            throw OrchestratorToolError("readOnly and askForApproval cannot be combined")
        }
        var result = arguments
        let given = arguments["cwd"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        result["cwd"] = given.isEmpty ? nil : .string(given)
        let tasks = arguments["tasks"]?.arrayValue ?? []
        guard given.isEmpty, let planner, !tasks.isEmpty else { return result }
        guard let folder = planners.first(where: { $0.id == planner })?.cwd else {
            throw OrchestratorToolError(
                "cwd is required: Alethe does not know your terminal's folder, so pass cwd with the project's folder")
        }
        result["cwd"] = .string(folder)
        return result
    }

    public static func worktreeSuffix() -> String {
        String(format: "%06x", UInt32.random(in: 0...0xff_ffff))
    }
}

extension DelegateRequest {
    static func readOnly(_ value: OrderedJSON?) throws(OrchestratorToolError) -> Bool {
        guard let value, value != .null else { return false }
        guard let flag = value.boolValue else {
            throw OrchestratorToolError("readOnly must be true or false, got \(value.compactRendered())")
        }
        return flag
    }
}
