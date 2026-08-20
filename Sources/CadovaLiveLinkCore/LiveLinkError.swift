import Foundation

/// Every failure mode across the wire protocol, client, and host, in one place so callers only
/// need to handle a single error type regardless of which part of LiveLink they're using.
public enum LiveLinkError: Error {
    /// A frame's header didn't start with the expected magic bytes.
    case invalidMagic
    /// A frame's header declared a protocol version this build doesn't understand.
    case unsupportedVersion(UInt32)
    /// A socket path's UTF-8 byte count didn't fit in `sockaddr_un.sun_path`.
    case pathTooLong
    /// `LiveLinkClient` couldn't create or connect its socket to the host.
    case connectFailed(errno: Int32)
    /// `LiveLinkClient` couldn't write the frame to an already-connected socket.
    case writeFailed(errno: Int32)
    /// `LiveLinkHost` couldn't create, bind, or listen on its socket.
    case bindFailed(errno: Int32)
}
