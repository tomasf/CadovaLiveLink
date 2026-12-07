import Foundation
import CadovaLiveLinkCore
import Darwin

/// Pushes a `LiveLinkMessage` to whatever is listening at the well-known live link socket
/// (e.g. Cadova Viewer's `LiveLinkHost`), if anything is. Best-effort: when nothing is
/// listening, `push` returns quickly without doing anything.
public enum LiveLinkClient {
    /// Bounds a write that never completes (e.g. a listener that accepted but isn't reading),
    /// enforced by the kernel via `SO_SNDTIMEO` rather than a client-side race, since there's no
    /// way to safely interrupt a blocking POSIX `write()` from another thread.
    private static let sendTimeout: TimeInterval = 3

    public static func push(_ message: LiveLinkMessage) async throws {
        guard FileManager.default.fileExists(atPath: LiveLinkEndpoint.socketPath) else { return }
        try await send(message)
    }

    /// The host's declared state, read once and cached for the process's whole lifetime — not
    /// re-read per push. A build's set of pushes should see one consistent view of what the host
    /// wants, and re-reading per push would just be repeated file I/O for something that changes on
    /// human timescales (opening/closing a document), not build timescales.
    public static let hostState: LiveLinkHostState? = LiveLinkHostState.read(fromFileAt: LiveLinkEndpoint.statePath)

    /// Whether it's worth building and sending a message for `path` at all. A missing declaration
    /// (an older host, or one that hasn't written the file yet) fails open — assume interest rather
    /// than silently going quiet, since that's a strictly safe fallback to today's behavior. A
    /// present but version-incompatible or uninterested declaration says skip, before any of the
    /// real work (evaluating geometry into a wire message) happens.
    public static func isInterested(inPath path: String) -> Bool {
        guard let hostState else { return true }
        guard hostState.isCompatible(senderProtocolVersion: LiveLinkFraming.protocolVersion) else { return false }
        return hostState.interestedPaths.contains(path)
    }

    private static func send(_ message: LiveLinkMessage) async throws {
        let frame = try LiveLinkFraming.makeFrame(for: message)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    try writeBlocking(frame, toSocketAt: LiveLinkEndpoint.socketPath)
                })
            }
        }
    }

    internal static func writeBlocking(_ frame: Data, toSocketAt path: String) throws {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw LiveLinkError.connectFailed(errno: errno) }
        defer { close(fd) }

        var sendTimeoutValue = timeval(tv_sec: Int(sendTimeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &sendTimeoutValue, socklen_t(MemoryLayout<timeval>.size))

        // A host that closes the connection before reading the whole frame would otherwise
        // raise SIGPIPE on the next write and kill the sending process. With this set, the
        // write fails with EPIPE instead, which surfaces as `writeFailed`.
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        try LiveLinkSocketAddress.setPath(path, on: &addr)

        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                connect(fd, sockaddrPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else { throw LiveLinkError.connectFailed(errno: errno) }

        try frame.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                let n = write(fd, base + offset, raw.count - offset)
                if n < 0 {
                    if errno == EINTR { continue }
                    throw LiveLinkError.writeFailed(errno: errno)
                }
                if n == 0 { break }
                offset += n
            }
        }
    }
}
