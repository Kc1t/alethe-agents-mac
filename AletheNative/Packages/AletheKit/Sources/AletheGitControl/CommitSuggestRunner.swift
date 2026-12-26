import Foundation

public enum CommitSuggestRunner {
    public static let removedVariables = ["ALETHE_PLANNER"]
    static let killGrace: Duration = .seconds(2)
    static let pollInterval: Duration = .milliseconds(50)

    public struct Request: Sendable {
        public var program: URL
        public var arguments: [String]
        public var input: String
        public var directory: URL
        public var environment: [String: String]
        public var outputFile: URL?
        public var timeout: Duration

        public init(program: URL, arguments: [String], input: String, directory: URL,
                    environment: [String: String], outputFile: URL?, timeout: Duration) {
            self.program = program
            self.arguments = arguments
            self.input = input
            self.directory = directory
            self.environment = environment
            self.outputFile = outputFile
            self.timeout = timeout
        }
    }

    public static func run(_ request: Request) async throws(CommitSuggestError) -> String {
        let inputFile = FileManager.default.temporaryDirectory
            .appending(path: "alethe-commit-input-\(UUID().uuidString).txt")
        defer {
            try? FileManager.default.removeItem(at: inputFile)
            if let output = request.outputFile { try? FileManager.default.removeItem(at: output) }
        }
        var environment = request.environment
        for key in removedVariables { environment[key] = nil }
        guard (try? Data(request.input.utf8).write(to: inputFile)) != nil,
              let process = CommitSuggestProcess.spawn(program: request.program, arguments: request.arguments,
                                                       input: inputFile, directory: request.directory,
                                                       environment: environment)
        else { throw .failed }
        let deadline = ContinuousClock.now + request.timeout
        while ContinuousClock.now < deadline, !Task.isCancelled {
            if let status = process.exitStatus() {
                guard status == 0 else { throw .failed }
                if let printed = process.finishedOutput { return reply(printed, outputFile: request.outputFile) }
            }
            try? await Task.sleep(for: pollInterval)
        }
        process.stopGroup(grace: killGrace)
        throw Task.isCancelled ? CommitSuggestError.failed : .timeout
    }

    private static func reply(_ printed: String, outputFile: URL?) -> String {
        let written = outputFile.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return written.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? printed : written
    }
}
