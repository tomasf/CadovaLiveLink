import Foundation

/// A model push sent from Cadova to a locally-listening consumer (e.g. Cadova Viewer),
/// carrying the same mesh/material data that's about to be written to a 3MF file, without
/// the zip/XML overhead of that file. See ``LiveLinkClient`` and ``LiveLinkHost``.
public struct LiveLinkMessage: Sendable, Codable {
    /// The value the sender puts in the 3MF Production Extension's `<build p:UUID="...">`
    /// attribute of the file it writes to `path`, so a receiver can recognize "this on-disk
    /// file is the one I already applied via the live link" without re-reading the file's content.
    /// It carries no meaning beyond that and is never compared across separate sender processes.
    public let buildUUID: UUID

    /// The absolute path of the file this message's content corresponds to.
    public let path: String

    /// One entry per part/object in the model.
    public let parts: [Part]

    /// Descriptive fields also written into the 3MF file's `<metadata>` elements, so a receiver
    /// applying this push doesn't have to fall back to stale or empty values until it next
    /// re-reads the file from disk.
    public let metadata: Metadata

    public init(buildUUID: UUID, path: String, parts: [Part], metadata: Metadata) {
        self.buildUUID = buildUUID
        self.path = path
        self.parts = parts
        self.metadata = metadata
    }

    public struct Part: Sendable {
        /// Matches the `partnumber` attribute the sender's `<item>` for this part will get in the
        /// 3MF file it's about to write, so a receiver can key persistent per-part state (visibility,
        /// selection) on something stable across both the live push and the file that follows it,
        /// rather than inventing its own identifier that would agree with neither.
        public let id: String

        public let name: String

        /// The raw value of Cadova's `PartSemantic` ("solid", "context", or "visual") — the same
        /// string written into a 3MF file's custom `cadova:semantic` item attribute, so a receiver
        /// parsing this sees exactly what it would see reading the file back. An unrecognized
        /// value should be treated the same way the 3MF reading path treats a missing attribute:
        /// default to "solid".
        public let semantic: String

        /// Flat vertex positions, 3 `Double`s (x, y, z) per vertex.
        public let vertices: [Double]

        /// Flat triangle vertex indices, 3 per triangle, indexing into `vertices`.
        public let triangles: [UInt32]

        /// One entry per triangle (parallel to `triangles`), indexing into `materials`.
        /// `-1` means "use `defaultMaterialIndex`".
        public let triangleMaterialIndices: [Int32]

        /// Index into `materials` used for triangles that don't specify their own, and for
        /// the part as a whole when it has no per-triangle materials. `nil` means no material.
        public let defaultMaterialIndex: Int32?

        /// The deduplicated palette of materials referenced by this part's triangles.
        public let materials: [MaterialEntry]

        public init(
            id: String,
            name: String,
            semantic: String,
            vertices: [Double],
            triangles: [UInt32],
            triangleMaterialIndices: [Int32],
            defaultMaterialIndex: Int32?,
            materials: [MaterialEntry]
        ) {
            self.id = id
            self.name = name
            self.semantic = semantic
            self.vertices = vertices
            self.triangles = triangles
            self.triangleMaterialIndices = triangleMaterialIndices
            self.defaultMaterialIndex = defaultMaterialIndex
            self.materials = materials
        }
    }

    public struct MaterialEntry: Sendable, Codable, Hashable {
        public let color: RGBA
        public let name: String?
        public let metallicness: Double?
        public let roughness: Double?

        public init(color: RGBA, name: String? = nil, metallicness: Double? = nil, roughness: Double? = nil) {
            self.color = color
            self.name = name
            self.metallicness = metallicness
            self.roughness = roughness
        }
    }

    public struct RGBA: Sendable, Codable, Hashable {
        public let red: UInt8
        public let green: UInt8
        public let blue: UInt8
        public let alpha: UInt8

        public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }
    }

    /// Mirrors Cadova's `Metadata` model option — the same six well-known 3MF metadata fields,
    /// each optional since none are required.
    public struct Metadata: Sendable, Codable {
        public let title: String?
        public let description: String?
        public let author: String?
        public let license: String?
        public let date: String?
        public let application: String?

        public init(
            title: String? = nil,
            description: String? = nil,
            author: String? = nil,
            license: String? = nil,
            date: String? = nil,
            application: String? = nil
        ) {
            self.title = title
            self.description = description
            self.author = author
            self.license = license
            self.date = date
            self.application = application
        }
    }
}
