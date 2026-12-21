// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TreewiseKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "TreewiseCore", targets: ["TreewiseCore"]),
        .library(name: "TreewiseFileSystem", targets: ["TreewiseFileSystem"]),
        .library(name: "TreewiseUI", targets: ["TreewiseUI"]),
        .library(name: "TreewiseTestSupport", targets: ["TreewiseTestSupport"]),
        .library(name: "TreewiseModuleInterface", targets: ["TreewiseModuleInterface"]),
        .library(name: "TreewiseModuleXPC", targets: ["TreewiseModuleXPC"]),
        .library(
            name: "TreewiseFileNamePatternsModule", targets: ["TreewiseFileNamePatternsModule"]),
    ],
    targets: [
        .target(name: "TreewiseCore", resources: [.process("Resources")]),
        .target(
            name: "TreewiseFileSystem",
            dependencies: ["TreewiseCore", "TreewiseModuleInterface"]
        ),
        .target(
            name: "TreewiseUI",
            dependencies: ["TreewiseCore", "TreewiseFileSystem", "TreewiseModuleInterface"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "TreewiseTestSupport",
            dependencies: ["TreewiseCore", "TreewiseModuleInterface"]
        ),
        .target(
            name: "TreewiseModuleInterface",
            dependencies: ["TreewiseCore"]
        ),
        .target(
            name: "TreewiseModuleXPC",
            dependencies: ["TreewiseCore", "TreewiseModuleInterface"]
        ),
        .testTarget(
            name: "TreewiseModuleXPCTests",
            dependencies: ["TreewiseModuleXPC"]
        ),
        .target(
            name: "TreewiseFileNamePatternsModule",
            dependencies: ["TreewiseCore", "TreewiseModuleInterface"]
        ),
        .testTarget(
            name: "TreewiseFileNamePatternsModuleTests",
            dependencies: [
                "TreewiseFileNamePatternsModule", "TreewiseCore", "TreewiseModuleInterface",
            ]
        ),
        .testTarget(
            name: "TreewiseModuleInterfaceTests",
            dependencies: ["TreewiseModuleInterface", "TreewiseCore"]
        ),
        .testTarget(
            name: "TreewiseCoreTests",
            dependencies: ["TreewiseCore", "TreewiseTestSupport"]
        ),
        .testTarget(
            name: "TreewiseFileSystemTests",
            dependencies: [
                "TreewiseFileSystem", "TreewiseTestSupport", "TreewiseFileNamePatternsModule",
                "TreewiseModuleInterface",
            ]
        ),
        .testTarget(
            name: "TreewiseUITests",
            dependencies: ["TreewiseUI", "TreewiseTestSupport", "TreewiseFileNamePatternsModule"]
        ),
        .testTarget(
            name: "TreewiseTestSupportTests",
            dependencies: ["TreewiseTestSupport"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
