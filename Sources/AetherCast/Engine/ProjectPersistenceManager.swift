import Foundation
import AppKit
import UniformTypeIdentifiers

public struct StudioPreset: Codable, Sendable {
    public var id: UUID
    public var name: String
    public var savedAt: Date
    public var version: Int
    
    // Switcher State
    public var inputs: [VideoInput]
    public var programInputIndex: Int
    public var previewInputIndex: Int
    public var transition: TransitionConfig
    public var tBarPosition: Double
    public var isFTB: Bool
    public var overlays: [OverlayChannel]
    
    // Switcher Behavior & Workspace
    public var doubleClickSendsToLive: Bool
    public var showQuickPresentationBar: Bool
    public var activeStudioTab: Int
    
    // Output Routing
    public var fohSource: FOHSourceType
    public var selectedFOHScreenIndex: Int
    public var selectedStageScreenIndex: Int
    public var isVirtualCameraActive: Bool
    public var isNDIOutputActive: Bool
    public var ndiChannelName: String
    
    /// Order of service. Optional so setup files saved before schedules were stored still open
    /// (they load with an empty schedule).
    public var schedule: [ScheduleItem]?
    /// Optional for older setup files.
    public var graphics: [Graphic]?
    /// Only in the automatic backup: the file this session was opened from or saved to.
    public var filePath: String?
    
    public init(
        id: UUID = UUID(),
        name: String = "Untitled Setup",
        savedAt: Date = Date(),
        version: Int = 1,
        inputs: [VideoInput] = [],
        programInputIndex: Int = 1,
        previewInputIndex: Int = 1,
        transition: TransitionConfig = TransitionConfig(type: .fade, durationMs: 500.0),
        tBarPosition: Double = 0.0,
        isFTB: Bool = false,
        overlays: [OverlayChannel] = [],
        doubleClickSendsToLive: Bool = true,
        showQuickPresentationBar: Bool = false,
        activeStudioTab: Int = 0,
        fohSource: FOHSourceType = .cleanSlides,
        selectedFOHScreenIndex: Int = 0,
        selectedStageScreenIndex: Int = 0,
        isVirtualCameraActive: Bool = false,
        isNDIOutputActive: Bool = false,
        ndiChannelName: String = "AetherCast-PGM",
        schedule: [ScheduleItem]? = nil,
        graphics: [Graphic]? = nil
    ) {
        self.id = id
        self.name = name
        self.savedAt = savedAt
        self.version = version
        self.inputs = inputs
        self.programInputIndex = programInputIndex
        self.previewInputIndex = previewInputIndex
        self.transition = transition
        self.tBarPosition = tBarPosition
        self.isFTB = isFTB
        self.overlays = overlays
        self.doubleClickSendsToLive = doubleClickSendsToLive
        self.showQuickPresentationBar = showQuickPresentationBar
        self.activeStudioTab = activeStudioTab
        self.fohSource = fohSource
        self.selectedFOHScreenIndex = selectedFOHScreenIndex
        self.selectedStageScreenIndex = selectedStageScreenIndex
        self.isVirtualCameraActive = isVirtualCameraActive
        self.isNDIOutputActive = isNDIOutputActive
        self.ndiChannelName = ndiChannelName
        self.schedule = schedule
        self.graphics = graphics
    }
}

@MainActor
public final class ProjectPersistenceManager: ObservableObject {
    public static let shared = ProjectPersistenceManager()
    
    @Published public private(set) var recentProjects: [URL] = []
    /// Setups in the AetherCast Setups folder, newest first.
    @Published public private(set) var savedSetups: [URL] = []
    private var activeObserver: NSObjectProtocol?
    @Published public private(set) var lastSavedTime: Date?
    @Published public private(set) var autoSaveStatus: String = "Ready"
    
    private let fileManager = FileManager.default
    
    private var appSupportDirectory: URL { AppStorageLocation.directory }
    
    public var defaultSetupsDirectory: URL {
        // Tests use a throwaway folder, never the operator's own setups.
        let parent = AppStorageLocation.isRunningTests
            ? appSupportDirectory : fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = parent.appendingPathComponent("AetherCast Setups", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }
    
    public static let aethercastType = UTType(filenameExtension: "aethercast") ?? UTType(exportedAs: "com.aethercast.setup", conformingTo: .data)

    public var autoSaveURL: URL {
        appSupportDirectory.appendingPathComponent("autosave.aethercast")
    }
    
    private var recentsFileURL: URL {
        appSupportDirectory.appendingPathComponent("recent_projects.json")
    }
    
    public init() {
        loadRecents()
        refreshSavedSetups()
        // Files may have been added, renamed or deleted in Finder.
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refreshSavedSetups() } }
    }

    public func refreshSavedSetups() {
        let files = (try? fileManager.contentsOfDirectory(
            at: defaultSetupsDirectory, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
        func modified(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        let found = files.filter { $0.pathExtension == "aethercast" }
            .map { (url: $0, date: modified($0)) }
            .sorted { $0.date > $1.date }
            .map(\.url)
        if found != savedSetups { savedSetups = found }
        let recent = recentProjects.filter { fileManager.fileExists(atPath: $0.path) }
        if recent != recentProjects { recentProjects = recent }
    }

    /// The file's name, plus its folder when another setup has the same name.
    func menuTitle(for url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        let all = Set((savedSetups + recentProjects).map(\.standardizedFileURL))
        let isShared = all.filter { $0.lastPathComponent == url.lastPathComponent }.count > 1
        return isShared ? "\(name) (\(url.deletingLastPathComponent().lastPathComponent))" : name
    }

    /// Reads a setup without changing anything.
    func readSetup(at url: URL) throws -> StudioPreset {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(StudioPreset.self, from: Data(contentsOf: url))
    }

    func noteOpened(_ url: URL) { addRecent(url: url) }

    func noteRenamed(from old: URL, to new: URL) {
        recentProjects.removeAll { $0.path == old.path }
        addRecent(url: new)
        refreshSavedSetups()
    }
    
    // Check if auto-save session exists
    public func hasAutoSave() -> Bool {
        fileManager.fileExists(atPath: autoSaveURL.path)
    }
    
    // Load last session auto-save
    public func loadAutoSave() -> StudioPreset? {
        guard hasAutoSave() else { return nil }
        do {
            let data = try Data(contentsOf: autoSaveURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let preset = try decoder.decode(StudioPreset.self, from: data)
            self.autoSaveStatus = "Auto-Restored"
            self.lastSavedTime = preset.savedAt
            return preset
        } catch {
            print("[ProjectPersistenceManager] Failed to load auto-save: \(error.localizedDescription)")
            return nil
        }
    }
    
    // Perform debounced background auto-save
    public func saveAutoSave(preset: StudioPreset) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(preset)
            try data.write(to: autoSaveURL, options: .atomic)
            self.lastSavedTime = Date()
            self.autoSaveStatus = "Auto-Saved"
        } catch {
            print("[ProjectPersistenceManager] Failed to write auto-save: \(error.localizedDescription)")
            self.autoSaveStatus = "Auto-Save Error"
        }
    }
    
    // Save to explicit file
    public func saveToFile(preset: StudioPreset, url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(preset)
        try data.write(to: url, options: .atomic)
        self.lastSavedTime = Date()
        self.autoSaveStatus = "Saved to File"
        addRecent(url: url)
        refreshSavedSetups()
    }
    
    // Load from explicit file
    public func loadFromFile(url: URL) throws -> StudioPreset {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let preset = try decoder.decode(StudioPreset.self, from: data)
        self.lastSavedTime = preset.savedAt
        self.autoSaveStatus = "Loaded \(preset.name)"
        addRecent(url: url)
        return preset
    }
    
    // Recents Management
    private func loadRecents() {
        guard fileManager.fileExists(atPath: recentsFileURL.path) else { return }
        do {
            let data = try Data(contentsOf: recentsFileURL)
            let paths = try JSONDecoder().decode([String].self, from: data)
            // Filter out files that don't exist, temporary files, autosaves, or non-aethercast files
            self.recentProjects = paths.compactMap { path -> URL? in
                let url = URL(fileURLWithPath: path)
                guard fileManager.fileExists(atPath: path),
                      path.hasSuffix(".aethercast"),
                      !path.contains("/autosave.aethercast"),
                      !path.contains("/tmp/"),
                      !path.contains("/var/folders/"), // macOS's temporary files
                      !path.contains("/.build/"),
                      !path.contains("/DerivedData/") else {
                    return nil
                }
                return url
            }
        } catch {
            print("[ProjectPersistenceManager] Failed to load recents: \(error)")
        }
    }
    
    private func addRecent(url: URL) {
        guard url.pathExtension == "aethercast",
              !url.path.contains("autosave.aethercast"),
              !url.path.contains("/tmp/"),
              !url.path.contains("/var/folders/"),
              !url.path.contains("/.build/") else {
            return
        }
        
        var list = recentProjects.filter { $0.path != url.path }
        list.insert(url, at: 0)
        if list.count > 10 {
            list = Array(list.prefix(10))
        }
        self.recentProjects = list
        
        let pathStrings = list.map { $0.path }
        if let data = try? JSONEncoder().encode(pathStrings) {
            try? data.write(to: recentsFileURL, options: .atomic)
        }
    }
    
    public func clearRecentProjects() {
        self.recentProjects = []
        try? fileManager.removeItem(at: recentsFileURL)
    }
    
    public func clearAutoSave() {
        try? fileManager.removeItem(at: autoSaveURL)
    }
}
