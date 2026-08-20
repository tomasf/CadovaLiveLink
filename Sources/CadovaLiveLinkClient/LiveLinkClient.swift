import Foundation
import CadovaLiveLinkCore
import Darwin

/// Pushes a `LiveLinkMessage` to whatever is listening at the well-known live link socket
/// (e.g. Cadova Viewer's `LiveLinkHost`), if anything is. Best-effort: when nothing is
/// listening, `push` returns quickly without doing anything.
public enum LiveLinkClient {
    enum SocketFailure: Error {
        case connect(errno: Int32)
        case write(errno: Int32)
    }

    /// Bounds a write that never completes (e.g. a listener that accepted but isn't reading),
    /// enforced by the kernel via `SO_SNDTIMEO` rather than a client-side race, since there's no
    /// way to safely interrupt a blocking POSIX `write()` from another thread.
    private static let sendTimeout: TimeInterval = 3

    public static func push(_ message: LiveLinkMessage) async throws {
        guard !LiveLinkSettings.isDisabled else { return }
        guard FileManager.default.fileExists(atPath: LiveLinkEndpoint.socketPath) else { return }
        try await send(message)
    }

    private static func send(_ message: LiveLinkMessage) async throws {
        let frame = try LiveLinkFraming.makeFrame(for: message)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    try writeBlocking(frame)
                })
            }
        }
    }

    private static func writeBlocking(_ frame: Data) throws {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketFailure.connect(errno: errno) }
        defer { close(fd) }

        var sendTimeoutValue = timeval(tv_sec: Int(sendTimeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &sendTimeoutValue, socklen_t(MemoryLayout<timeval>.size))

        let path = LiveLinkEndpoint.socketPath
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        try LiveLinkSocketAddress.setPath(path, on: &addr)

        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                connect(fd, sockaddrPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else { throw SocketFailure.connect(errno: errno) }

        try frame.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                let n = write(fd, base + offset, raw.count - offset)
                if n < 0 {
                    if errno == EINTR { continue }
                    throw SocketFailure.write(errno: errno)
                }
                if n == 0 { break }
                offset += n
            }
        }
    }
}
