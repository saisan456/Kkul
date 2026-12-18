// swift-tools-version: 6.2
import Foundation
import PackageDescription

// Two builds from one codebase. Private/Course (git-ignored, the owner's own copy) adds a private
// grammar course next to the official list and defines PRIVATE_COURSE. Without that folder, or
// with KKUL_OFFICIAL_ONLY=1 (./build.sh --release always sets it), Kkul is official-only.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let privateCourse = root.appendingPathComponent("Private/Course").path
let officialOnly = ProcessInfo.processInfo.environment["KKUL_OFFICIAL_ONLY"].map { !["", "0"].contains($0) } ?? false
let withCourse = !officialOnly && FileManager.default.fileExists(atPath: privateCourse)

let courseTargets: [Target] = withCourse ? [.target(name: "PrivateCourse", path: "Private/Course")] : []
let courseDependency: [Target.Dependency] = withCourse ? ["PrivateCourse"] : []
let courseFlag: [SwiftSetting] = withCourse ? [.define("PRIVATE_COURSE")] : []

let package = Package(
    name: "Kkul",
    platforms: [.macOS(.v26)],
    targets: courseTargets + [
        // Kiwi, the Korean morphological analyzer (github.com/bab2min/Kiwi), as its official
        // prebuilt framework. tools/fetch-kiwi.sh downloads it, pinned and checksummed.
        .binaryTarget(name: "Kiwi", path: "Vendor/Kiwi.xcframework"),
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "KkulKit", dependencies: ["Kiwi"] + courseDependency, swiftSettings: courseFlag,
                linkerSettings: [.linkedLibrary("c++")]),
        .executableTarget(
            name: "Kkul",
            dependencies: ["KkulKit"],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)] + courseFlag
        ),
        .testTarget(name: "KkulKitTests", dependencies: ["KkulKit"], swiftSettings: courseFlag),
    ]
)
