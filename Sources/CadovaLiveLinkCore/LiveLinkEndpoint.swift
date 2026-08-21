import Foundation
import Darwin

/// Where a live link listener (Cadova Viewer) binds its socket, and where a sender
/// (e.g. Cadova) looks for one. Both sides compute this independently; there's no
/// discovery or registration step.
public enum LiveLinkEndpoint {
    /// Cadova Viewer is sandboxed, so it can't create a socket file under `/tmp` — its socket
    /// necessarily lives inside its own container (`~/Library/Containers/<bundle-id>/Data/LiveLink/`).
    /// This is that bundle identifier; there's no bundle-agnostic path both sides could reach instead.
    private static let viewerBundleIdentifier = "se.tomasf.CadovaViewer"

    /// Both `socketPath` and `statePath` live here, so they're created and removed together —
    /// `LiveLinkHost.start()`/`stop()` and `LiveLinkHostState.write(toFileAt:)` each create this
    /// directory on demand rather than assuming it exists.
    private static var directory: String {
        unsandboxedHomeDirectory + "/Library/Containers/\(viewerBundleIdentifier)/Data/LiveLink"
    }

    public static var socketPath: String {
        directory + "/link.sock"
    }

    /// Where the host declares its `LiveLinkHostState` (protocol compatibility, open document
    /// paths) — a sender reads this file directly instead of connecting to ask, so it can skip
    /// building and sending a message entirely when nothing would want it. Kept alongside
    /// `socketPath` so both files live and disappear together.
    public static var statePath: String {
        directory + "/host-state.json"
    }

    /// The user's real un-sandboxed home directory. Needed instead of `NSHomeDirectory()`
    /// which App Sandbox redirects to the calling app's own container when read from inside a
    /// sandboxed process. Reading straight from the user database instead resolves to the same
    /// real path (`/Users/<name>`) whether this runs from sandboxed Cadova Viewer or unsandboxed
    /// Cadova, which is what lets both sides agree on the same container-relative socket path.
    private static var unsandboxedHomeDirectory: String {
        guard let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir else {
            return NSHomeDirectory()
        }
        return String(cString: dir)
    }
}
