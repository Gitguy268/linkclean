// swift-tools-version: 6.0
import PackageDescription

// ONNX Runtime comes from scripts/fetch.sh (Vendor/ is not in git). The dev rpath lets `swift test`
// find the dylib; scripts/bundle.sh swaps it for @executable_path/../Frameworks in the app.
let ortLib = "\(Context.packageDirectory)/Vendor/onnxruntime/lib"

let package = Package(
    name: "LinkClean",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CORT", path: "Sources/CORT"),
        .target(
            name: "LinkCleanCore",
            dependencies: ["CORT"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "\(ortLib)/libonnxruntime.1.dylib", "-Xlinker", "-rpath", "-Xlinker", ortLib])]
        ),
        .executableTarget(name: "LinkClean", dependencies: ["LinkCleanCore"]),
        .testTarget(name: "LinkCleanCoreTests", dependencies: ["LinkCleanCore"]),
    ]
)
