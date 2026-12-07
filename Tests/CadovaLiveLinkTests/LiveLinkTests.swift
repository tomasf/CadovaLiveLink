import Foundation
import Testing
import CadovaLiveLinkCore
@testable import CadovaLiveLinkClient

struct LiveLinkFramingTests {
    @Test func `round-trips a message through frame encode and decode`() throws {
        let message = LiveLinkMessage(
            buildUUID: UUID(),
            path: "/tmp/example.3mf",
            parts: [
                LiveLinkMessage.Part(
                    id: "body",
                    name: "Body",
                    semantic: "solid",
                    vertices: [0, 0, 0, 1, 0, 0, 0, 1, 0],
                    triangles: [0, 1, 2],
                    triangleMaterialIndices: [0],
                    defaultMaterialIndex: 0,
                    materials: [.init(color: .init(red: 255, green: 0, blue: 0, alpha: 255))]
                )
            ],
            metadata: .init(title: "Example")
        )

        let frame = try LiveLinkFraming.makeFrame(for: message)
        let header = frame.prefix(LiveLinkFraming.headerSize)
        let payloadLength = try LiveLinkFraming.parseHeader(Data(header))
        let payload = frame.suffix(from: frame.startIndex + LiveLinkFraming.headerSize)
        #expect(payload.count == payloadLength)

        let decoded = try LiveLinkFraming.decodeMessage(Data(payload))
        #expect(decoded.buildUUID == message.buildUUID)
        #expect(decoded.path == message.path)
        #expect(decoded.parts.count == 1)
        #expect(decoded.parts[0].id == message.parts[0].id)
        #expect(decoded.parts[0].vertices == message.parts[0].vertices)
        #expect(decoded.parts[0].triangles == message.parts[0].triangles)
        #expect(decoded.metadata.title == message.metadata.title)
    }

    @Test func `rejects a header with the wrong magic`() {
        var bytes = [UInt8](repeating: 0, count: LiveLinkFraming.headerSize)
        bytes[3] = 1 // corrupt the magic
        #expect(throws: LiveLinkError.self) {
            try LiveLinkFraming.parseHeader(Data(bytes))
        }
    }
}

struct LiveLinkHostStateTests {
    /// Fills in placeholder values for the fields a given test isn't exercising.
    static func makeState(protocolVersion: UInt32, minimumCompatibleProtocolVersion: UInt32, interestedPaths: [String]) -> LiveLinkHostState {
        LiveLinkHostState(
            protocolVersion: protocolVersion,
            minimumCompatibleProtocolVersion: minimumCompatibleProtocolVersion,
            interestedPaths: interestedPaths,
            bundleIdentifier: "se.tomasf.CadovaViewer",
            buildNumber: "1",
            processIdentifier: 1
        )
    }

    @Test func `accepts a sender version within the declared range`() {
        let state = Self.makeState(protocolVersion: 3, minimumCompatibleProtocolVersion: 1, interestedPaths: [])
        #expect(state.isCompatible(senderProtocolVersion: 1))
        #expect(state.isCompatible(senderProtocolVersion: 2))
        #expect(state.isCompatible(senderProtocolVersion: 3))
    }

    @Test func `rejects a sender version outside the declared range`() {
        let state = Self.makeState(protocolVersion: 3, minimumCompatibleProtocolVersion: 2, interestedPaths: [])
        #expect(!state.isCompatible(senderProtocolVersion: 1))
        #expect(!state.isCompatible(senderProtocolVersion: 4))
    }

    @Test func `round-trips through an atomic file write and read`() throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("livelink-state-test-\(UUID().uuidString)")
            .appendingPathComponent("livelink.state")
            .path
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }

        let state = Self.makeState(
            protocolVersion: 1,
            minimumCompatibleProtocolVersion: 1,
            interestedPaths: ["/tmp/a.3mf", "/tmp/b.3mf"]
        )
        try state.write(toFileAt: path)

        let decoded = LiveLinkHostState.read(fromFileAt: path)
        #expect(decoded == state)
    }

    @Test func `reading a missing file returns nil rather than throwing`() {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("livelink-state-does-not-exist-\(UUID().uuidString)")
            .path
        #expect(LiveLinkHostState.read(fromFileAt: path) == nil)
    }
}

struct LiveLinkClientTests {
    /// A listener at a private path that accepts one connection and closes it without reading.
    final class ClosingListener: @unchecked Sendable {
        let path: String
        private let fd: Int32

        init() throws {
            path = "/tmp/cadova-livelink-test-\(getpid()).sock"
            unlink(path)
            fd = socket(AF_UNIX, SOCK_STREAM, 0)
            var addr = sockaddr_un()
            addr.sun_family = sa_family_t(AF_UNIX)
            try LiveLinkSocketAddress.setPath(path, on: &addr)
            let bindResult = withUnsafePointer(to: &addr) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard bindResult == 0, listen(fd, 1) == 0 else { throw LiveLinkError.bindFailed(errno: errno) }

            let listenerFD = fd
            Thread.detachNewThread {
                let client = accept(listenerFD, nil, nil)
                if client >= 0 { close(client) }
            }
        }

        deinit {
            close(fd)
            unlink(path)
        }
    }

    @Test func `a host closing mid-frame fails the write instead of raising SIGPIPE`() throws {
        let listener = try ClosingListener()
        // Far larger than the socket buffer, so the write is still in progress when the
        // listener closes the connection
        let frame = Data(count: 16 << 20)

        // Before SO_NOSIGPIPE was set, this killed the test process with signal 13
        #expect {
            try LiveLinkClient.writeBlocking(frame, toSocketAt: listener.path)
        } throws: { error in
            guard case LiveLinkError.writeFailed = error else { return false }
            return true
        }
    }
}
