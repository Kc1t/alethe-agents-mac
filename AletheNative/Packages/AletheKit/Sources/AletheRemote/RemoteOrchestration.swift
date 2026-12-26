import Foundation

public struct RemoteBoardJob: Equatable, Sendable {
    public var id: String
    public var agent: String
    public var status: String
    public var cwd: String
    public var spec: String
    public var summary: String
    public var outcome: String?
    public var seconds: Double?
    public var costUSD: Double?
    public var needsApproval: Bool
    public var isSuperseded: Bool

    public init(id: String, agent: String, status: String, cwd: String, spec: String, summary: String = "",
                outcome: String? = nil, seconds: Double? = nil, costUSD: Double? = nil,
                needsApproval: Bool = false, isSuperseded: Bool = false) {
        self.id = id
        self.agent = agent
        self.status = status
        self.cwd = cwd
        self.spec = spec
        self.summary = summary
        self.outcome = outcome
        self.seconds = seconds
        self.costUSD = costUSD
        self.needsApproval = needsApproval
        self.isSuperseded = isSuperseded
    }
}

public protocol RemoteOrchestrationSource: Sendable {
    func boardJobs() async -> [RemoteBoardJob]
    func sharedProjectFolders() async -> [String]
}

public struct RemoteNoOrchestration: RemoteOrchestrationSource {
    public init() {}

    public func boardJobs() async -> [RemoteBoardJob] { [] }

    public func sharedProjectFolders() async -> [String] { [] }
}

public struct RemoteWorker: Codable, Equatable, Sendable {
    public var id: String
    public var agent: String
    public var status: String
    public var outcome: String?
    public var seconds: Double?
    public var costUsd: Double?
    public var needsApproval: Bool
    public var task: String
    public var summary: String
}

public struct RemoteOrchestration: Codable, Equatable, Sendable {
    public var jobs: [RemoteWorker]

    static let maxTask = 160
    static let maxSummary = 600

    public static func forDevice(_ board: [RemoteBoardJob], sharedFolders: [String]) -> RemoteOrchestration {
        var roots: [String] = []
        for folder in sharedFolders.map(normalizedFolder) where !folder.isEmpty && !roots.contains(folder) {
            roots.append(folder)
        }
        let shown = board.filter { !$0.isSuperseded && isWithin($0.cwd, roots: roots) }
        return RemoteOrchestration(jobs: shown.map(worker))
    }

    static func worker(_ job: RemoteBoardJob) -> RemoteWorker {
        let line = job.spec.components(separatedBy: "\n").first ?? ""
        let task = line.hasSuffix("\r") ? String(line.dropLast()) : line
        return RemoteWorker(id: job.id, agent: job.agent, status: job.status, outcome: job.outcome,
                            seconds: job.seconds, costUsd: job.costUSD, needsApproval: job.needsApproval,
                            task: clip(task, to: maxTask), summary: clip(job.summary, to: maxSummary))
    }

    static func normalizedFolder(_ path: String) -> String {
        var folder = path.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\\", with: "/")
        while folder.hasSuffix("/") { folder.removeLast() }
        return folder.lowercased()
    }

    static func isWithin(_ cwd: String, roots: [String]) -> Bool {
        let folder = normalizedFolder(cwd)
        return roots.contains { folder == $0 || folder.hasPrefix($0 + "/") }
    }

    static func clip(_ text: String, to maxCharacters: Int) -> String {
        let scalars = text.unicodeScalars
        guard scalars.count > maxCharacters else { return text }
        return String(String.UnicodeScalarView(scalars.prefix(maxCharacters))) + "…"
    }
}

public struct RemoteOpenAgentEvent: Equatable, Sendable {
    public var projectID: String
    public var agent: String
    public var deviceID: Int
    public var deviceName: String

    public init(projectID: String, agent: String, deviceID: Int, deviceName: String) {
        self.projectID = projectID
        self.agent = agent
        self.deviceID = deviceID
        self.deviceName = deviceName
    }
}
