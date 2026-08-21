import Foundation

/// Where a live link listener (Cadova Viewer) binds its socket, and where a sender
/// (e.g. Cadova) looks for one. Both sides compute this independently; there's no
/// discovery or registration step.
public enum LiveLinkEndpoint {
    /// Used to namespace the directory; there's no path both sides could otherwise agree on
    /// without hardcoding something app-specific.
    private static let viewerBundleIdentifier = "se.tomasf.CadovaViewer"

    /// Both `socketPath` and `statePath` live here, so they're created and removed together —
    /// `LiveLinkHost.start()`/`stop()` and `LiveLinkHostState.write(toFileAt:)` each create this
    /// directory on demand rather than assuming it exists. Plain `/tmp` rather than a per-app
    /// container: Cadova Viewer used to be sandboxed, which meant its socket had to live inside
    /// its own container (`~/Library/Containers/<bundle-id>/Data/`) — but that made this file
    /// reachable only by crossing a sandboxed app's container boundary, which macOS's TCC gates
    /// for some kinds of access (see the `LiveLinkHostState` comment) in ways that are opaque
    /// enough to be impossible to fully rule out for every case. Cadova Viewer no longer
    /// sandboxes itself, so there's no longer a container to route around.
    private static var directory: String {
        "/tmp/\(viewerBundleIdentifier).LiveLink"
    }

    public static var socketPath: String {
        directory + "/link.sock"
    }

    /// Where the host declares its `LiveLinkHostState` (protocol compatibility, open document
    /// paths) — kept alongside `socketPath` so both files live and disappear together.
    public static var statePath: String {
        directory + "/host-state.json"
    }
}
