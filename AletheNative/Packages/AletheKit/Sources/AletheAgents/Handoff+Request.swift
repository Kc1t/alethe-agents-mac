import Foundation

extension Handoff {
    public enum Scope: String, Sendable, CaseIterable {
        case full
        case userOnly = "user-only"

        public init(preference: String?) {
            guard let preference else {
                self = .full
                return
            }
            self = preference == Self.full.rawValue ? .full : .userOnly
        }
    }

    public struct Request: Sendable {
        public var source: AgentKind
        public var target: AgentKind
        public var sessionID: String?
        public var cwd: String
        public var scope: Scope
        public var homeDirectory: String

        public init(source: AgentKind, target: AgentKind, sessionID: String?, cwd: String, scope: Scope = .full,
                    homeDirectory: String = NSHomeDirectory()) {
            self.source = source
            self.target = target
            self.sessionID = sessionID
            self.cwd = cwd
            self.scope = scope
            self.homeDirectory = homeDirectory
        }
    }

    struct CapsuleHeader {
        var source: AgentKind
        var target: AgentKind
        var sessionID: String
        var cwd: String
    }

    public static func prepare(source: AgentKind, target: AgentKind, sessionID: String?, cwd: String,
                               homeDirectory: String = NSHomeDirectory()) -> Result<Draft, Failure> {
        prepare(Request(source: source, target: target, sessionID: sessionID, cwd: cwd, homeDirectory: homeDirectory))
    }

    static func render(_ scope: Scope, header: CapsuleHeader, events: [Event]) -> (text: String, omitted: Int) {
        guard scope == .full else { return userCapsule(header, events: events) }
        return capsule(source: header.source, target: header.target, sessionID: header.sessionID, cwd: header.cwd,
                       events: events, workspace: workspaceContext(cwd: header.cwd))
    }
}
