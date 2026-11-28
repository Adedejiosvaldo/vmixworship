import Foundation

/// Where AetherCast keeps its own files (session auto-save, songs, media list, flyers,
/// imported slides). Under tests this is a throwaway folder, so a test run can never
/// touch the operator's real service.
public enum AppStorageLocation {
    public static let isRunningTests: Bool = {
        let process = ProcessInfo.processInfo
        return process.processName == "xctest"
            || process.processName == "swiftpm-testing-helper"
            || process.environment["XCTestConfigurationFilePath"] != nil
            || process.arguments.contains { $0.contains(".xctest") }
            || Bundle.allBundles.contains { $0.bundlePath.hasSuffix(".xctest") }
    }()

    /// The AetherCast folder, created if needed.
    public static let directory: URL = {
        let base = isRunningTests
            ? FileManager.default.temporaryDirectory
                .appendingPathComponent("AetherCastTests-\(UUID().uuidString)", isDirectory: true)
            : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("AetherCast", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
}
