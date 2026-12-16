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

    private static let scripts = ["build.sh", "package.sh", "install.sh", "install-app.sh", "test.sh"]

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

    @Test func installScriptChecksForTheToolchainAndInstallsToApplications() throws {
        let script = try read("install.sh")
        #expect(script.contains("xcode-select --install"))
        #expect(script.contains("/Applications/Pomodoro.app"))
    }

    @Test func distFolderIsNotCommitted() throws {
        #expect(try read(".gitignore").contains("dist/"))
    }

    // MARK: README

    @Test func readmeDocumentsEveryInstallPath() throws {
        let readme = try read("README.md")
        for expected in ["./package.sh", "./install.sh", "./install-app.sh", "./build.sh --universal",
                         "xcode-select --install", "Applications", ".dmg", "gh release create",
                         "gh auth login", "ssh other-mac.local", "scp dist/"] {
            #expect(readme.contains(expected), "README is missing: \(expected)")
        }
    }

    @Test func readmeExplainsTheFirstLaunchWarning() throws {
        let readme = try read("README.md")
        #expect(readme.contains("Open Anyway"))
        #expect(readme.contains("xattr -dr com.apple.quarantine"))
        #expect(readme.contains("not notarized"))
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

// MARK: - install-app.sh behaviour

/// Runs the real installer against a small signed stand-in app, in throwaway folders.
@Suite("install-app.sh")
struct InstallAppScriptTests {
    private static let script = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("install-app.sh")

    struct Result { let status: Int32; let output: String }

    private func makeTemp() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pomodoro-install-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @discardableResult
    private func run(_ launch: String, _ arguments: [String], environment: [String: String] = [:], input: URL? = nil) throws -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launch)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        if let input { process.standardInput = try FileHandle(forReadingFrom: input) }
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Result(status: process.terminationStatus, output: String(data: data, encoding: .utf8) ?? "")
    }

    /// A minimal, ad-hoc signed Pomodoro.app (the executable is a copy of /usr/bin/true).
    private func makeFakeApp(in directory: URL, sign: Bool = true) throws -> URL {
        let app = directory.appendingPathComponent("Pomodoro.app")
        let macOS = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: macOS.appendingPathComponent("Pomodoro"))
        let plist: [String: Any] = ["CFBundleExecutable": "Pomodoro", "CFBundleIdentifier": "com.test.fakepomodoro",
                                    "CFBundlePackageType": "APPL", "CFBundleName": "Pomodoro"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        if sign { try run("/usr/bin/codesign", ["--force", "--deep", "--sign", "-", app.path]) }
        return app
    }

    private func makeZip(of app: URL, in directory: URL) throws -> URL {
        let zip = directory.appendingPathComponent("Pomodoro-test.zip")
        let result = try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, zip.path])
        #expect(result.status == 0)
        return zip
    }

    private func install(_ file: URL, into destination: URL) throws -> Result {
        try run("/bin/bash", [Self.script.path, file.path],
                environment: ["INSTALL_DIR": destination.path, "POMODORO_NO_OPEN": "1"])
    }

    @Test func installsFromAZip() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let zip = try makeZip(of: try makeFakeApp(in: work), in: work)

        let result = try install(zip, into: dest)
        #expect(result.status == 0, "\(result.output)")
        let installed = dest.appendingPathComponent("Pomodoro.app")
        #expect(FileManager.default.isExecutableFile(atPath: installed.appendingPathComponent("Contents/MacOS/Pomodoro").path))
        #expect(try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", installed.path]).status == 0)
        #expect(result.output.contains("Installed"))
    }

    @Test func installsFromADiskImage() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let staging = work.appendingPathComponent("staging")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        _ = try makeFakeApp(in: staging)
        let dmg = work.appendingPathComponent("Pomodoro-test.dmg")
        let made = try run("/usr/bin/hdiutil", ["create", "-quiet", "-volname", "PomodoroTest", "-srcfolder", staging.path, "-format", "UDZO", dmg.path])
        try #require(made.status == 0, "\(made.output)")

        let result = try install(dmg, into: dest)
        #expect(result.status == 0, "\(result.output)")
        #expect(FileManager.default.fileExists(atPath: dest.appendingPathComponent("Pomodoro.app/Contents/Info.plist").path))
    }

    @Test func reinstallingReplacesTheOldVersion() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let zip = try makeZip(of: try makeFakeApp(in: work), in: work)
        #expect(try install(zip, into: dest).status == 0)

        let stray = dest.appendingPathComponent("Pomodoro.app/Contents/old-leftover.txt")
        try "old".write(to: stray, atomically: true, encoding: .utf8)
        #expect(try install(zip, into: dest).status == 0)
        #expect(!FileManager.default.fileExists(atPath: stray.path))
    }

    @Test func installedCopyHasNoQuarantineFlag() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let zip = try makeZip(of: try makeFakeApp(in: work), in: work)
        _ = try run("/usr/bin/xattr", ["-w", "com.apple.quarantine", "0083;5fd9a8c0;Safari;", zip.path])

        #expect(try install(zip, into: dest).status == 0)
        let attrs = try run("/usr/bin/xattr", [dest.appendingPathComponent("Pomodoro.app").path]).output
        #expect(!attrs.contains("com.apple.quarantine"))
    }

    @Test func missingFileFailsWithAClearMessage() throws {
        let dest = try makeTemp()
        let result = try install(URL(fileURLWithPath: "/no/such/Pomodoro.dmg"), into: dest)
        #expect(result.status != 0)
        #expect(result.output.contains("File not found"))
        #expect(!FileManager.default.fileExists(atPath: dest.appendingPathComponent("Pomodoro.app").path))
    }

    @Test func unsupportedFileTypeIsRejected() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let file = work.appendingPathComponent("notes.txt")
        try "hello".write(to: file, atomically: true, encoding: .utf8)
        let result = try install(file, into: dest)
        #expect(result.status != 0)
        #expect(result.output.contains("Unsupported file type"))
    }

    @Test func aZipWithoutTheAppIsRejected() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let folder = work.appendingPathComponent("Something")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "x".write(to: folder.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        let zip = work.appendingPathComponent("Pomodoro-empty.zip")
        _ = try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", folder.path, zip.path])

        let result = try install(zip, into: dest)
        #expect(result.status != 0)
        #expect(result.output.contains("Pomodoro.app was not found"))
    }

    @Test func anUnsignedOrDamagedAppIsNeverInstalled() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let zip = try makeZip(of: try makeFakeApp(in: work, sign: false), in: work)
        let result = try install(zip, into: dest)
        #expect(result.status != 0)
        #expect(result.output.contains("signature is invalid"))
        #expect(!FileManager.default.fileExists(atPath: dest.appendingPathComponent("Pomodoro.app").path))
    }

    @Test func aFailedInstallLeavesAnExistingInstallUntouched() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let good = try makeZip(of: try makeFakeApp(in: work), in: work)
        #expect(try install(good, into: dest).status == 0)

        let badWork = try makeTemp()
        let bad = try makeZip(of: try makeFakeApp(in: badWork, sign: false), in: badWork)
        #expect(try install(bad, into: dest).status != 0)
        #expect(try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", dest.appendingPathComponent("Pomodoro.app").path]).status == 0)
    }

    @Test func scriptWorksWhenPipedOverSSHStyleStdin() throws {
        let work = try makeTemp(), dest = try makeTemp()
        let zip = try makeZip(of: try makeFakeApp(in: work), in: work)
        let result = try run("/bin/bash", ["-s", "--", zip.path],
                             environment: ["INSTALL_DIR": dest.path, "POMODORO_NO_OPEN": "1"],
                             input: Self.script)
        #expect(result.status == 0, "\(result.output)")
        #expect(FileManager.default.fileExists(atPath: dest.appendingPathComponent("Pomodoro.app").path))
    }

    @Test func withoutAFileAndWithoutGHItExplainsWhatToDo() throws {
        let dest = try makeTemp()
        let emptyPath = try makeTemp()  // a PATH with no gh in it
        let result = try run("/bin/bash", [Self.script.path],
                             environment: ["INSTALL_DIR": dest.path, "POMODORO_NO_OPEN": "1",
                                           "PATH": "\(emptyPath.path):/usr/bin:/bin:/usr/sbin:/sbin"])
        #expect(result.status != 0)
        #expect(result.output.contains("GitHub CLI"))
    }
}
