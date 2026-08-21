import Foundation

/// Declares what a running LiveLink host (Cadova Viewer) currently cares about, written to
/// `LiveLinkEndpoint.statePath` by the host whenever its set of open documents changes, and read by
/// a sender before it does any real work. This exists so a sender can find out "is anyone watching
/// this path, and do we even speak compatible protocol versions" from a cheap local file read,
/// rather than connecting to ask and paying for a round trip on every push.
public struct LiveLinkHostState: Sendable, Codable, Equatable {
    /// The protocol version this host speaks, matching `LiveLinkFraming.protocolVersion` as
    /// compiled into the host's build.
    public let protocolVersion: UInt32

    /// The oldest sender protocol version this host still accepts. Lets a host's accepted range
    /// evolve independently of a sender's, without both needing to be rebuilt in lockstep.
    public let minimumCompatibleProtocolVersion: UInt32

    /// Absolute paths the host currently wants fresh pushes for, in the same form
    /// `LiveLinkMessage.path` carries (`URL.path(percentEncoded: false)`). What makes a path
    /// "interesting" is entirely up to the host (Cadova Viewer's is currently "has an open
    /// document for it") — a sender has no concept of documents, only paths it may or may not be
    /// worth building a message for.
    public let interestedPaths: [String]

    /// The host's bundle identifier, build number (`CFBundleVersion`), and process ID. Not used by
    /// any current logic — carried along because this kind of thing reliably turns out useful later
    /// for diagnosing or working around a specific host build's quirks (e.g. gating a workaround by
    /// build number, or telling a stale file left behind by a crashed process apart from a live one
    /// by checking whether `processIdentifier` still refers to a running process).
    public let bundleIdentifier: String
    public let buildNumber: String
    public let processIdentifier: Int32

    public init(
        protocolVersion: UInt32,
        minimumCompatibleProtocolVersion: UInt32,
        interestedPaths: [String],
        bundleIdentifier: String,
        buildNumber: String,
        processIdentifier: Int32
    ) {
        self.protocolVersion = protocolVersion
        self.minimumCompatibleProtocolVersion = minimumCompatibleProtocolVersion
        self.interestedPaths = interestedPaths
        self.bundleIdentifier = bundleIdentifier
        self.buildNumber = buildNumber
        self.processIdentifier = processIdentifier
    }

    /// Whether `senderProtocolVersion` falls within the range this host declares it accepts.
    public func isCompatible(senderProtocolVersion: UInt32) -> Bool {
        senderProtocolVersion >= minimumCompatibleProtocolVersion && senderProtocolVersion <= protocolVersion
    }

    /// Reads and decodes the state file at `path`. Returns `nil` if it's missing or unparseable —
    /// both are treated as "no declaration" by callers (fail open), not as errors, since an older
    /// host that never wrote this file is a perfectly normal case.
    public static func read(fromFileAt path: String) -> LiveLinkHostState? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONDecoder().decode(LiveLinkHostState.self, from: data)
    }

    /// Encodes and atomically writes this state to `path`, creating its containing directory if
    /// needed, so a concurrent reader never observes a partially written file.
    public func write(toFileAt path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: .atomic)
    }
}
