// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Pomodoro",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Pomodoro", path: "Sources/Pomodoro"),
        .testTarget(name: "PomodoroTests", dependencies: ["Pomodoro"], path: "Tests/PomodoroTests")
    ]
)
