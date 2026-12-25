public struct OpenTerminalRequest: Hashable, Sendable {
    public var projectID: String
    public var agent: String
    public var message: String?
    public var title: String?
    public var model: String?
    public var gridID: String?

    public init(projectID: String, agent: String, message: String? = nil, title: String? = nil, model: String? = nil,
                gridID: String? = nil) {
        self.projectID = projectID
        self.agent = agent
        self.message = message
        self.title = title
        self.model = model
        self.gridID = gridID
    }
}
