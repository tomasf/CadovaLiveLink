// swift-tools-version:6.3
import PackageDescription

let package = Package(
    name: "CadovaLiveLink",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CadovaLiveLinkClient", targets: ["CadovaLiveLinkClient"]),
        .library(name: "CadovaLiveLinkServer", targets: ["CadovaLiveLinkServer"]),
    ],
    targets: [
        .target(name: "CadovaLiveLinkCore"),
        .target(name: "CadovaLiveLinkClient", dependencies: ["CadovaLiveLinkCore"]),
        .target(name: "CadovaLiveLinkServer", dependencies: ["CadovaLiveLinkCore"]),
        .testTarget(
            name: "CadovaLiveLinkTests",
            dependencies: ["CadovaLiveLinkCore", "CadovaLiveLinkClient", "CadovaLiveLinkServer"]
        ),
    ]
)
