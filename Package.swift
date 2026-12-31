// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ScreenPen",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "ScreenPenCore"),
        .executableTarget(name: "ScreenPen", dependencies: ["ScreenPenCore"]),
        // Plain executable, because XCTest does not ship with the Command Line Tools.
        .executableTarget(name: "ScreenPenChecks", dependencies: ["ScreenPenCore"]),
    ]
)
