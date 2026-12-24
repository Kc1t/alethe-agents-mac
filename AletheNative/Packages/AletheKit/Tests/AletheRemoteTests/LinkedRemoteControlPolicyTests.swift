@testable import AletheRemote
import Testing

@Suite struct LinkedRemoteControlPolicyTests {
    @Test func onlyAllowedLinksOnAnEnabledPluginStartRemoteControl() {
        var policy = LinkedRemoteControlPolicy()
        var state = LinkedRemoteControlPolicy.State()
        state.hasLinks = true
        state.allowsControl = true
        #expect(policy.reconcile(state) == nil)
        state.pluginEnabled = true
        #expect(policy.reconcile(state) == .enable)
        state.remoteEnabled = true
        #expect(policy.reconcile(state) == nil)
    }

    @Test func disablingThePluginStopsOnlyRemoteControlStartedForLinksWithoutAPhone() {
        var policy = LinkedRemoteControlPolicy()
        var state = allowedLinks()
        #expect(policy.reconcile(state) == .enable)
        state.remoteEnabled = true
        state.pluginEnabled = false
        state.connectedPhones = 0
        #expect(policy.reconcile(state) == .disable)
        state.pluginEnabled = true
        state.remoteEnabled = false
        #expect(policy.reconcile(state) == .enable)
    }

    @Test func aPhoneOrUnknownPhoneCountKeepsRemoteControlRunning() {
        for phones in [1, nil] {
            var policy = LinkedRemoteControlPolicy()
            var state = allowedLinks()
            #expect(policy.reconcile(state) == .enable)
            state.remoteEnabled = true
            state.pluginEnabled = false
            state.connectedPhones = phones
            #expect(policy.reconcile(state) == nil)
        }
    }

    @Test func remoteControlThatWasAlreadyEnabledStaysEnabled() {
        var policy = LinkedRemoteControlPolicy()
        var state = allowedLinks()
        state.remoteEnabled = true
        #expect(policy.reconcile(state) == nil)
        state.pluginEnabled = false
        state.connectedPhones = 0
        #expect(policy.reconcile(state) == nil)
    }

    private func allowedLinks() -> LinkedRemoteControlPolicy.State {
        var state = LinkedRemoteControlPolicy.State()
        state.pluginEnabled = true
        state.hasLinks = true
        state.allowsControl = true
        return state
    }
}
