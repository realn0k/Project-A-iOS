// swift-tools-version:5.9
import PackageDescription

// Only for tests: `Core` is plain Foundation code, so it can be checked on any computer with
// Swift, without a Mac. The app itself is built from project.yml.
let package = Package(
    name: "ProjectACore",
    targets: [
        .target(name: "ProjectACore", path: "Core"),
        .testTarget(name: "CoreTests", dependencies: ["ProjectACore"], path: "Tests/CoreTests"),
    ]
)
