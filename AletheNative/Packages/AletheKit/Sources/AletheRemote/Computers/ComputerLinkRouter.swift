struct ComputerLinkRouter: RemoteRouter {
    let hub: RemoteHub
    let computers: ComputerLinkHost?
    let next: any RemoteRouter
    var desk: ComputerDesk?

    func route(_ request: RemoteRequest) async -> RemoteResponse {
        guard let answer = await computers?.route(request, hub: hub) else { return await next.route(request) }
        await desk?.reload()
        return answer
    }
}
