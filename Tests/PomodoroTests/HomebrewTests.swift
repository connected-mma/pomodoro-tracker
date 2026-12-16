import Testing
import Foundation
@testable import Pomodoro

/// Checks the Homebrew cask generator and the release script. The release script is only ever run with
/// --dry-run here, so a test run can never publish anything.
@Suite("Homebrew")
struct HomebrewTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static let sha = String(repeating: "ab12", count: 16)

    struct Output { let status: Int32; let out: String; let err: String }

    private func run(_ script: String, _ arguments: [String]) throws -> Output {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [Self.root.appendingPathComponent(script).path] + arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Output(status: process.terminationStatus,
                      out: String(data: outData, encoding: .utf8) ?? "",
                      err: String(data: errData, encoding: .utf8) ?? "")
    }

    private func cask(version: String = "1.0") throws -> String {
        let result = try run("cask.sh", [version, Self.sha])
        try #require(result.status == 0, "\(result.err)")
        return result.out
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    private func infoPlist() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appendingPathComponent("Resources/Info.plist"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    // MARK: cask content

    @Test func caskCarriesTheVersionAndChecksum() throws {
        let text = try cask(version: "2.3.1")
        #expect(text.contains(#"version "2.3.1""#))
        #expect(text.contains(#"sha256 "\#(Self.sha)""#))
        #expect(text.hasPrefix(#"cask "pomodoro" do"#))
    }

    @Test func caskDownloadsTheDmgThatPackageShProduces() throws {
        let text = try cask()
        #expect(text.contains("releases/download/v#{version}/Pomodoro-#{version}.dmg"))
        let package = try read("package.sh")
        #expect(package.contains(#"NAME="Pomodoro-$VERSION""#))
        #expect(package.contains(#""dist/$NAME.dmg""#))
        let release = try read("release.sh")
        #expect(release.contains(#"TAG="v$VERSION""#))
    }

    @Test func caskInstallsTheAppBundleTheBuildProduces() throws {
        #expect(try cask().contains(#"app "Pomodoro.app""#))
        #expect(try read("build.sh").contains(#"APP="Pomodoro.app""#))
    }

    @Test func caskMinimumMacOSMatchesTheApp() throws {
        let minimum = try #require(try infoPlist()["LSMinimumSystemVersion"] as? String)
        let expected = ["13": "ventura", "14": "sonoma", "15": "sequoia", "26": "tahoe"][String(minimum.split(separator: ".")[0])]
        let text = try cask()
        #expect(text.contains("depends_on macos: :\(try #require(expected))"))
        #expect(!text.contains(#"">= :"#), "uses the deprecated string comparison format")
    }

    @Test func caskClearsTheQuarantineFlagSoItOpensWithoutAPrompt() throws {
        let text = try cask()
        #expect(text.contains("postflight_steps do"))
        #expect(!text.contains("\n  postflight do"), "uses the deprecated postflight block")
        #expect(text.contains(#"run "/usr/bin/xattr""#))
        #expect(text.contains("com.apple.quarantine"))
        #expect(text.contains("{{appdir}}/Pomodoro.app"))
    }

    @Test func zapRemovesTheAppsRealDataLocations() throws {
        let text = try cask()
        let bundleID = try #require(try infoPlist()["CFBundleIdentifier"] as? String)
        #expect(text.contains("~/Library/Preferences/\(bundleID).plist"))
        #expect(text.contains("~/Library/Application Support/Pomodoro"))
        // The store really writes to Application Support/Pomodoro.
        let store = try read("Sources/Pomodoro/Store.swift")
        #expect(store.contains(#"appendingPathComponent("Pomodoro""#))
    }

    @Test func descriptionFollowsHomebrewStyle() throws {
        let line = try #require(try cask().split(separator: "\n").first { $0.contains("  desc ") })
        let desc = line.replacingOccurrences(of: "  desc ", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        #expect(!desc.lowercased().hasPrefix("pomodoro"), "brew style rejects descriptions that start with the cask name")
        #expect(!desc.hasSuffix("."), "brew style rejects a trailing period")
        #expect(desc.count <= 80)
    }

    @Test func caskIsValidRuby() throws {
        let text = try cask()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pomodoro-\(UUID().uuidString).rb")
        try text.write(to: file, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ruby")
        process.arguments = ["-c", file.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        #expect(process.terminationStatus == 0, "\(output)")
    }

    @Test func caskPointsAtTheRealRepository() throws {
        let text = try cask()
        #expect(text.contains("https://github.com/connected-mma/pomodoro-tracker"))
        #expect(try read("release.sh").contains(#"REPO="connected-mma/pomodoro-tracker""#))
    }

    // MARK: input validation

    struct BadInput: Sendable { let version: String; let sha: String; let label: String }
    static let badInputs: [BadInput] = [
        BadInput(version: "", sha: String(repeating: "a", count: 64), label: "empty version"),
        BadInput(version: "v1.0", sha: String(repeating: "a", count: 64), label: "v prefix"),
        BadInput(version: "1.0-beta", sha: String(repeating: "a", count: 64), label: "suffix"),
        BadInput(version: "1.0", sha: "", label: "empty sha"),
        BadInput(version: "1.0", sha: "abc123", label: "short sha"),
        BadInput(version: "1.0", sha: String(repeating: "A", count: 64), label: "uppercase sha"),
        BadInput(version: "1.0", sha: String(repeating: "g", count: 64), label: "non-hex sha"),
        BadInput(version: "1.0", sha: String(repeating: "a", count: 65), label: "long sha"),
    ]

    @Test(arguments: badInputs)
    func rejectsInvalidArguments(_ input: BadInput) throws {
        let result = try run("cask.sh", [input.version, input.sha])
        #expect(result.status != 0, "\(input.label) was accepted")
        #expect(result.out.isEmpty, "\(input.label) printed a cask")
        #expect(result.err.contains("error:"))
    }

    // MARK: release script (dry run only)

    @Test func dryRunExplainsThePlanAndSucceeds() throws {
        let version = try #require(try infoPlist()["CFBundleShortVersionString"] as? String)
        let result = try run("release.sh", ["--dry-run"])
        #expect(result.status == 0, "\(result.err)")
        #expect(result.out.contains("Dry run"))
        #expect(result.out.contains("v\(version)"))
        #expect(result.out.contains("connected-mma/homebrew-pomodoro"))
        #expect(result.out.contains("brew install --cask connected-mma/pomodoro/pomodoro"))
    }

    @Test func dryRunChangesNothing() throws {
        func state() throws -> String {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["-C", Self.root.path, "status", "--porcelain=v1", "--ignored"]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(data: data, encoding: .utf8) ?? ""
        }
        let before = try state()
        _ = try run("release.sh", ["--dry-run"])
        #expect(try state() == before)
    }

    @Test func caskOnlyDryRunExplainsAndChangesNothing() throws {
        let version = try #require(try infoPlist()["CFBundleShortVersionString"] as? String)
        let result = try run("release.sh", ["--cask-only", "--dry-run"])
        #expect(result.status == 0, "\(result.err)")
        #expect(result.out.contains("Cask only"))
        #expect(result.out.contains("v\(version)"))
        #expect(!result.out.contains("gh release create"))
    }

    @Test func unknownOptionsAreRejected() throws {
        let result = try run("release.sh", ["--bogus"])
        #expect(result.status != 0)
        #expect(result.err.contains("unknown option"))
    }

    @Test func caskOnlyModeReadsTheChecksumOfThePublishedRelease() throws {
        let script = try read("release.sh")
        #expect(script.contains("--cask-only"))
        #expect(script.contains(".dmg.sha256"))
        #expect(script.contains("does not exist"))
    }

    @Test func releaseScriptGuardsAgainstPublishingFromTheWrongState() throws {
        let script = try read("release.sh")
        #expect(script.contains(#"= "main""#))
        #expect(script.contains("git status --porcelain"))
        #expect(script.contains("origin/main"))
        #expect(script.contains("already exists"))
        #expect(script.contains("./test.sh"))
    }

    // MARK: README

    @Test func readmeDocumentsHomebrew() throws {
        let readme = try read("README.md")
        for expected in ["brew install --cask connected-mma/pomodoro/pomodoro", "brew upgrade --cask pomodoro",
                         "brew uninstall --cask --zap pomodoro", "./release.sh", "--cask-only", "./cask.sh", "homebrew-pomodoro"] {
            #expect(readme.contains(expected), "README is missing: \(expected)")
        }
    }

    @Test func readmeTapNameMatchesTheReleaseScript() throws {
        let release = try read("release.sh")
        #expect(release.contains(#"TAP="connected-mma/homebrew-pomodoro""#))
        #expect(try read("README.md").contains("connected-mma/pomodoro/pomodoro"))
    }
}
