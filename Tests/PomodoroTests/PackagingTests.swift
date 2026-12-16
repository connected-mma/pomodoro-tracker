import Testing
import Foundation
@testable import Pomodoro

/// Guards the files that decide whether the app installs and launches on another Mac.
@Suite("Packaging")
struct PackagingTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    private func infoPlist() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appendingPathComponent("Resources/Info.plist"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    // MARK: Info.plist

    @Test func appIdentityIsComplete() throws {
        let plist = try infoPlist()
        #expect(plist["CFBundleExecutable"] as? String == "Pomodoro")
        #expect(plist["CFBundleName"] as? String == "Pomodoro")
        #expect(plist["CFBundlePackageType"] as? String == "APPL")
        let identifier = try #require(plist["CFBundleIdentifier"] as? String)
        #expect(identifier.split(separator: ".").count >= 3)
        #expect(identifier == identifier.lowercased())
    }

    @Test func versionLooksLikeAVersionNumber() throws {
        let plist = try infoPlist()
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            let version = try #require(plist[key] as? String)
            #expect(version.range(of: #"^\d+(\.\d+)*$"#, options: .regularExpression) != nil, "\(key) = \(version)")
        }
    }

    @Test func iconIsDeclaredAndPresent() throws {
        let plist = try infoPlist()
        #expect(plist["CFBundleIconFile"] as? String == "AppIcon")
        #expect(FileManager.default.fileExists(atPath: Self.root.appendingPathComponent("Resources/AppIcon.icns").path))
    }

    @Test func itIsARegularDockAppNotAMenuBarOnlyAgent() throws {
        let plist = try infoPlist()
        #expect(plist["LSUIElement"] == nil)
    }

    @Test func minimumMacOSMatchesThePackageManifest() throws {
        let plist = try infoPlist()
        let manifest = try read("Package.swift")
        let match = try #require(manifest.range(of: #"\.macOS\(\.v(\d+)\)"#, options: .regularExpression))
        let major = manifest[match].filter(\.isNumber)
        #expect(plist["LSMinimumSystemVersion"] as? String == "\(major).0")
    }

    // MARK: Scripts

    private static let scripts = ["build.sh", "package.sh", "cask.sh", "release.sh", "test.sh"]

    @Test(arguments: scripts)
    func scriptIsExecutableAndHasValidSyntax(_ name: String) throws {
        let url = Self.root.appendingPathComponent(name)
        #expect(FileManager.default.isExecutableFile(atPath: url.path), "\(name) is not executable")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-n", url.path]
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        #expect(process.terminationStatus == 0, "\(name): \(message)")
    }

    @Test func packageScriptProducesTheArtifactsTheDocsPromise() throws {
        let script = try read("package.sh")
        #expect(script.contains("--universal"))
        #expect(script.contains(".dmg"))
        #expect(script.contains(".zip"))
        #expect(script.contains("sha256"))
        #expect(script.contains("ln -s /Applications"))
        #expect(script.contains("codesign --verify"))
    }

    @Test func buildScriptSupportsAUniversalBuild() throws {
        let script = try read("build.sh")
        #expect(script.contains("--arch arm64 --arch x86_64"))
        #expect(script.contains("codesign"))
    }

    @Test func distFolderIsNotCommitted() throws {
        #expect(try read(".gitignore").contains("dist/"))
    }

    // MARK: README

    @Test func readmeInstallsOnlyThroughHomebrew() throws {
        let readme = try read("README.md")
        #expect(readme.contains("brew install --cask connected-mma/pomodoro/pomodoro"))
        for removed in ["install-app.sh", "./install.sh", "Open Anyway", "Option 2", "scp dist/", "drag **Pomodoro**"] {
            #expect(!readme.contains(removed), "README still mentions another install route: \(removed)")
        }
    }

    @Test func noOtherInstallScriptsRemain() {
        for name in ["install.sh", "install-app.sh"] {
            #expect(!FileManager.default.fileExists(atPath: Self.root.appendingPathComponent(name).path), "\(name) should not exist")
        }
    }

    @Test func readmeStatesTheRealMinimumMacOS() throws {
        let readme = try read("README.md")
        let plist = try infoPlist()
        let minimum = try #require(plist["LSMinimumSystemVersion"] as? String)
        let major = minimum.split(separator: ".").first.map(String.init) ?? ""
        #expect(readme.contains("macOS \(major)"))
    }

    @Test func readmeMentionsAppleSiliconAndIntel() throws {
        let readme = try read("README.md")
        #expect(readme.contains("Apple Silicon") && readme.contains("Intel"))
    }

    @Test func readmeScriptReferencesAllExist() throws {
        let readme = try read("README.md")
        let pattern = try NSRegularExpression(pattern: #"\./([a-z]+\.sh)"#)
        let range = NSRange(readme.startIndex..., in: readme)
        let referenced = Set(pattern.matches(in: readme, range: range).compactMap { match -> String? in
            Range(match.range(at: 1), in: readme).map { String(readme[$0]) }
        })
        #expect(!referenced.isEmpty)
        for name in referenced {
            #expect(FileManager.default.fileExists(atPath: Self.root.appendingPathComponent(name).path), "README mentions missing \(name)")
        }
    }
}
