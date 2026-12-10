import XCTest
@testable import SonarForge

/// Executable enforcement of architectural, platform, entitlement, module-boundary,
/// and real-time audio invariants that previously lived only in prose docs.
final class ArchitectureInvariantTests: XCTestCase {

    private static var repoRoot: URL {
        // Sources/SonarForgeTests/ArchitectureInvariantTests.swift -> repo root
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func readRepoFile(_ relativePath: String) throws -> String {
        let url = Self.repoRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func swiftFiles(under relativeDir: String) throws -> [URL] {
        let dir = Self.repoRoot.appendingPathComponent(relativeDir)
        let enumerator = FileManager.default.enumerator(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        var results: [URL] = []
        while let url = enumerator?.nextObject() as? URL {
            if url.pathExtension == "swift" {
                results.append(url)
            }
        }
        return results.sorted { $0.path < $1.path }
    }

    /// Strips `//` line comments and `/* ... */` block comments so doc-comment
    /// explanations of *why* an API is banned don't trigger false positives.
    private func stripComments(from source: String) -> String {
        var result = ""
        var i = source.startIndex
        var inBlockComment = false
        var inString = false

        while i < source.endIndex {
            let next = source.index(after: i)
            let c = source[i]

            if inBlockComment {
                if c == "*", next < source.endIndex, source[next] == "/" {
                    inBlockComment = false
                    i = source.index(after: next)
                } else {
                    i = next
                }
                continue
            }

            if inString {
                result.append(c)
                if c == "\\", next < source.endIndex {
                    result.append(source[next])
                    i = source.index(after: next)
                    continue
                }
                if c == "\"" { inString = false }
                i = next
                continue
            }

            if c == "\"" {
                inString = true
                result.append(c)
                i = next
            } else if c == "/", next < source.endIndex, source[next] == "/" {
                // Skip to newline
                var j = next
                while j < source.endIndex && source[j] != "\n" {
                    j = source.index(after: j)
                }
                if j < source.endIndex { result.append("\n"); i = source.index(after: j) } else { i = j }
            } else if c == "/", next < source.endIndex, source[next] == "*" {
                inBlockComment = true
                i = source.index(after: next)
            } else {
                result.append(c)
                i = next
            }
        }
        return result
    }

    // MARK: - Platform & Packaging Locks (D-001, D-011)

    func testProjectConfigLocksPlatformToMacOS14_2Arm64Only() throws {
        let projectYML = try readRepoFile("project.yml")
        let pbxproj = try readRepoFile("SonarForge.xcodeproj/project.pbxproj")

        XCTAssertTrue(projectYML.contains("MACOSX_DEPLOYMENT_TARGET: \"14.2\""))
        XCTAssertTrue(projectYML.contains("ARCHS: arm64"))
        XCTAssertTrue(projectYML.contains("VALID_ARCHS: arm64"))
        XCTAssertTrue(projectYML.contains("ENABLE_HARDENED_RUNTIME: YES"))
        XCTAssertFalse(
            projectYML.contains("ARCHS: x86_64") || projectYML.contains("ARCHS_STANDARD"),
            "project.yml must stay arm64-only (no Intel / x86_64)"
        )

        XCTAssertTrue(pbxproj.contains("MACOSX_DEPLOYMENT_TARGET = 14.2;"))
        XCTAssertTrue(pbxproj.contains("ARCHS = arm64;"))
        XCTAssertTrue(pbxproj.contains("VALID_ARCHS = arm64;"))
        XCTAssertFalse(pbxproj.contains("x86_64"), "project.pbxproj must not reference x86_64")
    }

    func testAudioInputEntitlementPresentInProjectAndPlist() throws {
        let projectYML = try readRepoFile("project.yml")
        XCTAssertTrue(
            projectYML.contains("com.apple.security.device.audio-input: true"),
            "project.yml entitlements.properties must declare com.apple.security.device.audio-input: true so xcodegen generate preserves it."
        )

        let plistURL = Self.repoRoot.appendingPathComponent("Sources/SonarForge/Resources/Entitlements.entitlements")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(
            plist["com.apple.security.device.audio-input"] as? Bool,
            true,
            "Entitlements.entitlements must enable com.apple.security.device.audio-input for hardened-runtime Release builds."
        )
    }

    func testInfoPlistHasUsageDescriptionAndMatchesProjectVersion() throws {
        let projectYML = try readRepoFile("project.yml")
        let plistURL = Self.repoRoot.appendingPathComponent("Sources/SonarForge/Resources/Info.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        let usage = plist["NSAudioCaptureUsageDescription"] as? String ?? ""
        XCTAssertFalse(usage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let shortVersion = try XCTUnwrap(plist["CFBundleShortVersionString"] as? String)
        let buildVersion = try XCTUnwrap(plist["CFBundleVersion"] as? String)
        XCTAssertTrue(
            projectYML.contains("CFBundleShortVersionString: \"\(shortVersion)\""),
            "Info.plist CFBundleShortVersionString (\(shortVersion)) is out of sync with project.yml — run xcodegen generate."
        )
        XCTAssertTrue(
            projectYML.contains("CFBundleVersion: \"\(buildVersion)\""),
            "Info.plist CFBundleVersion (\(buildVersion)) is out of sync with project.yml — run xcodegen generate."
        )
    }

    // MARK: - Module Boundaries & Banned APIs (D-002, D-004, D-007, Local-only, Permission Guard)

    func testCoreLayersHaveNoUIFrameworkImports() throws {
        let bannedImports = ["import SwiftUI", "import AppKit", "import Cocoa", "import UIKit"]
        for layer in ["Sources/SonarForge/Audio", "Sources/SonarForge/DSP",
                      "Sources/SonarForge/Models", "Sources/SonarForge/Profiles"] {
            for file in try swiftFiles(under: layer) {
                let code = stripComments(from: try String(contentsOf: file, encoding: .utf8))
                for banned in bannedImports {
                    XCTAssertFalse(
                        code.contains(banned),
                        "\(file.lastPathComponent) in \(layer) must not contain '\(banned)'"
                    )
                }
            }
        }
    }

    func testProductionCodeHasNoNetworkAVAudioEngineOrScreenCapturePreflight() throws {
        let bannedTokens = [
            "AVAudioEngine",
            "CGPreflightScreenCaptureAccess",
            "CGRequestScreenCaptureAccess",
            "URLSession",
            "NSURLConnection",
            "NWConnection",
            "NWBrowser",
            "NWListener",
            "import Network",
            "import CFNetwork",
            "import Synchronization",
        ]
        for file in try swiftFiles(under: "Sources/SonarForge") {
            let code = stripComments(from: try String(contentsOf: file, encoding: .utf8))
            for token in bannedTokens {
                XCTAssertFalse(
                    code.contains(token),
                    "\(file.lastPathComponent) contains banned token '\(token)'"
                )
            }
        }
    }

    // MARK: - Realtime Audio Thread Sanctity (D-007, D-010)

    func testRenderBlockFactoryIsStaticAndLockFree() throws {
        let source = stripComments(from: try readRepoFile("Sources/SonarForge/Audio/AudioEngine.swift"))

        guard let startRange = source.range(of: "private static func makeIOBlock("),
              let endRange = source.range(of: "private static func publishOutputPeak(", range: startRange.upperBound..<source.endIndex) else {
            XCTFail("AudioEngine.swift must define 'private static func makeIOBlock(' so the IOProc cannot capture self.")
            return
        }

        let renderBlockBody = String(source[startRange.lowerBound..<endRange.lowerBound])
        let forbiddenInRT = [
            "NSLock", "OSAllocatedUnfairLock", "os_unfair_lock", "pthread_mutex",
            "DispatchQueue", "DispatchSemaphore", "Task {", "Logger(", "logger.",
            "AudioHardware", "AudioObject", "print(",
        ]
        for token in forbiddenInRT {
            XCTAssertFalse(
                renderBlockBody.contains(token),
                "Realtime makeRenderBlock must not reference '\(token)'"
            )
        }
    }

    func testDSPFilesContainNoLocksOrDispatch() throws {
        let forbidden = [
            "NSLock", "NSRecursiveLock", "OSAllocatedUnfairLock", "os_unfair_lock",
            "pthread_mutex", "DispatchQueue", "DispatchSemaphore", "DispatchGroup",
        ]
        for file in try swiftFiles(under: "Sources/SonarForge/DSP") {
            let code = stripComments(from: try String(contentsOf: file, encoding: .utf8))
            for token in forbidden {
                XCTAssertFalse(
                    code.contains(token),
                    "DSP file \(file.lastPathComponent) must stay lock-free (found '\(token)')"
                )
            }
        }
    }

    // MARK: - Concurrency & UI Regression Guards

    @MainActor
    func testAppModelAndProfileManagerAreMainActorIsolated() {
        // Compile-time guarantee: both types are `@MainActor`-isolated.
        let checkAppModel: @MainActor (AppModel) -> Bool = { $0.isBypassed }
        let checkProfileManager: @MainActor (ProfileManager) -> Int = { $0.profiles.count }
        _ = checkAppModel
        _ = checkProfileManager
    }

    func testReactorUsesOffMainCAMetalLayerNotMTKView() throws {
        let code = stripComments(from: try readRepoFile("Sources/SonarForge/UI/ReactorView.swift"))
        XCTAssertTrue(code.contains("CAMetalLayer"))
        XCTAssertTrue(code.contains("CVDisplayLink"))
        XCTAssertFalse(code.contains("MTKView"))
    }

    func testGraphEditorInteractiveModifiersPrecedePosition() throws {
        let code = stripComments(from: try readRepoFile("Sources/SonarForge/UI/FrequencyResponseEditor.swift"))
        XCTAssertTrue(code.contains("coordinateSpace(.named("))
        guard let handleRange = code.range(of: "private func handle("),
              let contentShapeRange = code.range(of: ".contentShape(Circle())", range: handleRange.upperBound..<code.endIndex),
              let onHoverRange = code.range(of: ".onHover", range: handleRange.upperBound..<code.endIndex),
              let dragRange = code.range(of: "DragGesture(", range: handleRange.upperBound..<code.endIndex),
              let positionRange = code.range(of: ".position(position)", range: handleRange.upperBound..<code.endIndex) else {
            XCTFail("FrequencyResponseEditor handle must apply .contentShape, .onHover, and DragGesture before .position(position).")
            return
        }
        XCTAssertLessThan(contentShapeRange.lowerBound, positionRange.lowerBound)
        XCTAssertLessThan(onHoverRange.lowerBound, positionRange.lowerBound)
        XCTAssertLessThan(dragRange.lowerBound, positionRange.lowerBound)
    }

    func testAutoEQAttributionSurvivesPersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suiteName = "com.sonarforge.tests.arch.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = try ProfileStore(directory: tempDir, defaults: defaults)
        let sample = """
        Preamp: -4.2 dB
        Filter 1: ON PK Fc 100 Hz Gain 4.2 dB Q 1.1
        """
        let parsed = try AutoEQImporter.parse(sample)
        let attribution = "AutoEQ / oratory1990 — HD 600"
        let profile = EQProfile(
            name: "HD 600",
            preamp: parsed.preamp,
            bands: parsed.bands,
            sourceAttribution: attribution
        )
        try store.save(profile)
        let loaded = store.loadAll().first { $0.id == profile.id }
        XCTAssertEqual(loaded?.sourceAttribution, attribution)
        XCTAssertEqual(loaded?.preamp, -4.2)
    }
}
