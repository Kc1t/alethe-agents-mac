import AletheRemote

extension RemoteControlController {
    func reconcileComputerControl() {
        linksPolicyTask?.cancel()
        linksPolicyTask = Task { [weak self] in
            guard let self, let service = self.service else { return }
            let current = await service.info()
            guard !Task.isCancelled else { return }
            self.applyComputerPolicy(connectedPhones: current.connectedDevices)
        }
    }

    private func applyComputerPolicy(connectedPhones: Int) {
        var state = LinkedRemoteControlPolicy.State()
        state.pluginEnabled = computers.pluginEnabled
        state.hasLinks = !computers.computers.isEmpty
        state.allowsControl = environment?.preferences?.document.remoteSettings.allowComputerControl == true
        state.remoteEnabled = isEnabled
        state.connectedPhones = connectedPhones
        guard let action = linksPolicy.reconcile(state) else { return }
        setEnabled(action == .enable)
    }
}
