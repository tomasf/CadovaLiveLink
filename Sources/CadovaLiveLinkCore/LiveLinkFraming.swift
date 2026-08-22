import Foundation

/// Wire framing for a single `LiveLinkMessage`: a fixed 16-byte header (magic, protocol
/// version, payload length) followed by the encoded payload. Used by both `LiveLinkClient`
/// and `LiveLinkHost`, which speak over a stream-oriented Unix domain socket connection.
public enum LiveLinkFraming {
    static let magic: UInt32 = 0x4c4c_494e // "LLIN"

    /// The wire protocol version this build speaks. Also read by `LiveLinkHostState` (a host
    /// declares this as its own version; a sender compares its own copy against a host's declared
    /// compatible range) — public so both sides of that comparison can see the same value this
    /// framing actually enforces.
    public static let protocolVersion: UInt32 = 1
    public static let headerSize = 16

    public static func makeFrame(for message: LiveLinkMessage) throws -> Data {
        let payload = try PropertyListEncoder().encode(message)
        var frame = Data(capacity: headerSize + payload.count)
        frame.append(magic.bigEndianBytes)
        frame.append(protocolVersion.bigEndianBytes)
        frame.append(UInt64(payload.count).bigEndianBytes)
        frame.append(payload)
        return frame
    }

    /// Parses a `headerSize`-byte header, returning the length of the payload that follows.
    public static func parseHeader(_ data: Data) throws -> Int {
        let magicValue = UInt32(bigEndianData: data, at: 0)
        guard magicValue == magic else { throw LiveLinkError.invalidMagic }

        let versionValue = UInt32(bigEndianData: data, at: 4)
        guard versionValue == protocolVersion else { throw LiveLinkError.unsupportedVersion(versionValue) }

        return Int(UInt64(bigEndianData: data, at: 8))
    }

    public static func decodeMessage(_ data: Data) throws -> LiveLinkMessage {
        try PropertyListDecoder().decode(LiveLinkMessage.self, from: data)
    }
}

fileprivate extension FixedWidthInteger {
    var bigEndianBytes: Data {
        withUnsafeBytes(of: bigEndian) { Data($0) }
    }

    init(bigEndianData data: Data, at offset: Int) {
        let start = data.startIndex + offset
        let bytes = data[start ..< start + MemoryLayout<Self>.size]
        self.init(bigEndian: bytes.withUnsafeBytes { $0.loadUnaligned(as: Self.self) })
    }
}
