import Foundation

/// Wire framing for a single `LiveLinkMessage`: a fixed 16-byte header (magic, protocol
/// version, payload length) followed by the encoded payload. Used by both `LiveLinkClient`
/// and `LiveLinkServer`, which speak over a stream-oriented Unix domain socket connection.
public enum LiveLinkFraming {
    static let magic: UInt32 = 0x4c4c_494e // "LLIN"
    static let protocolVersion: UInt32 = 1
    public static let headerSize = 16

    public enum FramingError: Error {
        case invalidMagic
        case unsupportedVersion(UInt32)
    }

    public static func makeFrame(for message: LiveLinkMessage) throws -> Data {
        let payload = try PropertyListEncoder().encode(message)
        var frame = Data(capacity: headerSize + payload.count)
        frame.append(bigEndianBytes(magic))
        frame.append(bigEndianBytes(protocolVersion))
        frame.append(bigEndianBytes(UInt64(payload.count)))
        frame.append(payload)
        return frame
    }

    /// Parses a `headerSize`-byte header, returning the length of the payload that follows.
    public static func parseHeader(_ data: Data) throws -> Int {
        let magicValue = readInteger(UInt32.self, data, at: 0)
        guard magicValue == magic else { throw FramingError.invalidMagic }

        let versionValue = readInteger(UInt32.self, data, at: 4)
        guard versionValue == protocolVersion else { throw FramingError.unsupportedVersion(versionValue) }

        return Int(readInteger(UInt64.self, data, at: 8))
    }

    public static func decodeMessage(_ data: Data) throws -> LiveLinkMessage {
        try PropertyListDecoder().decode(LiveLinkMessage.self, from: data)
    }

    private static func bigEndianBytes<T: FixedWidthInteger>(_ value: T) -> Data {
        withUnsafeBytes(of: value.bigEndian) { Data($0) }
    }

    private static func readInteger<T: FixedWidthInteger>(_ type: T.Type, _ data: Data, at offset: Int) -> T {
        let start = data.startIndex + offset
        let bytes = data[start ..< start + MemoryLayout<T>.size]
        return T(bigEndian: bytes.withUnsafeBytes { $0.loadUnaligned(as: T.self) })
    }
}
