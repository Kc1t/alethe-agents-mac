# Computers plugin on macOS

The official `alethe.computers` plugin starts disabled. Enable it in Plugins and select Computers in the
right sidebar. Its button opens the desk modal. This Mac is in the centre, with up to eight linked computers
around it; nearby computers, code confirmation, pasted links, incoming-control permission and trusted folders
are on the same screen. An incoming request appears in the main window while the modal is closed.

The shared protocol is section 4 of the baseline repository's `docs/COMPUTER_LINK.md`. Its request routes
are served only by the dedicated local listener on ports 9361–9380. The remote-control listener continues
to serve encrypted calls and pasted-link pairing, without exposing the code-link routes. Links remain stored
when the plugin is disabled; a peer's 403 does not remove them.

## ADR: inject the official plugin lifecycle through plugin services

Context: official plugins activate before the remote service is ready, and activation is synchronous.
Linking actions must remain unavailable to agents and other plugins.

Decision: inject enable, disable and open callbacks through `ComputerPluginLifecycle`, and restrict access
to the official plugin ID in `PluginContext.computerLinks`
(`AletheNative/Packages/AletheKit/Sources/AlethePluginKit/PluginContext.swift:40`). The app owns one desk and
one gate, shared by the client and host
(`AletheNative/Alethe/Remote/LinkedComputersController.swift:32`). Desired activation survives startup ordering;
deactivation closes the gate synchronously and cancels pending activation. Async state updates stay on MainActor.

Rejected alternatives: new global lifecycle hooks would couple profiles and tests; a generic plugin network
capability must not grant access to person-only linking actions. Storing plugin state in remote preferences would
duplicate the plugin host's persisted enabled state.

Consequences: the remote package depends on PluginKit to declare its official plugin. The app supplies translated
command text. The desk canvas is a data-only Design component reused by the app and its ImageRenderer test.
The remote-control ownership policy is independently tested. Deactivation asks for the current phone-session
count before undoing remote control started for links, matching the baseline's paired-session count.

## Tests

`AletheRemoteTests` covers the link flow between two in-memory computers, limits, expiry, the gate and the
wire values of the contract. `AlethePluginKitTests` covers the plugin default and its lifecycle, and
`ComputerDeskRenderingTests` renders the desk with invented computers.
