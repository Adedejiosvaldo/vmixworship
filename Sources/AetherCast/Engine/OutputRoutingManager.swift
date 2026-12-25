import Foundation
import AppKit
import SwiftUI
import Combine

public struct DiscoveredScreen: Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let width: Int
    public let height: Int
    public let isMain: Bool
    
    public var label: String {
        "\(name) (\(width)x\(height))\(isMain ? " [Main]" : " [Secondary]")"
    }
}

public enum FOHSourceType: String, CaseIterable, Identifiable, Codable, Sendable {
    // Raw values are saved in setup files; change `title` for display, not these.
    case cleanSlides = "Clean Presentation (EasyWorship)"
    case programBus = "Master Program Mix (vMix + Lyrics)"
    case previewBus = "Preview Standby"
    
    public var id: String { rawValue }
    
    /// Label shown in the UI. The raw value is stored in setup files, so it stays unchanged.
    public var title: String {
        switch self {
        case .cleanSlides: return "Slides only"
        case .programBus: return "Program (switcher output)"
        case .previewBus: return "Preview"
        }
    }
    
    public var shortDescription: String {
        switch self {
        case .cleanSlides: return "Traditional congregation lyrics & scriptures only"
        case .programBus: return "Full broadcast composite (camera + graphics + switcher)"
        case .previewBus: return "Cued standby camera and slide preview"
        }
    }
}

@MainActor
public final class OutputRoutingManager: ObservableObject {
    public static let shared = OutputRoutingManager()
    
    // Connected Monitors
    @Published public private(set) var screens: [DiscoveredScreen] = []
    
    // FOH Projector Settings
    @Published public var fohSource: FOHSourceType = .cleanSlides
    @Published public var selectedFOHScreenIndex: Int = 0
    @Published public internal(set) var fohOutput: ScreenOutputState = .off
    public var isFOHFullscreenActive: Bool { fohOutput != .off }
    
    // Stage Foldback Monitor Settings
    @Published public var selectedStageScreenIndex: Int = 0
    @Published public private(set) var stageOutput: ScreenOutputState = .off
    public var isStageFullscreenActive: Bool { stageOutput != .off }
    
    // Virtual Camera & NDI
    @Published public var isVirtualCameraActive: Bool = false
    @Published public var isNDIOutputActive: Bool = false
    @Published public var ndiChannelName: String = "AetherCast-PGM"
    
    private var foh: FullscreenOutput?
    private var stage: FullscreenOutput?
    private var screenObserver: NSObjectProtocol?

    public init() {
        refreshScreens()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshScreens()
                if let foh = self.foh { self.fohOutput = foh.followScreen() }
                if let stage = self.stage { self.stageOutput = stage.followScreen() }
            }
        }
    }

    public func refreshScreens() {
        let nsScreens = NSScreen.screens
        self.screens = nsScreens.enumerated().map { index, screen in
            let frame = screen.frame
            let isMain = screen == NSScreen.main
            let name = screen.localizedName.isEmpty ? "Display \(index + 1)" : screen.localizedName
            return DiscoveredScreen(
                id: index,
                name: name,
                width: Int(frame.width),
                height: Int(frame.height),
                isMain: isMain
            )
        }
        
        // If secondary screen exists, default FOH projector to screen 2
        if screens.count > 1 && selectedFOHScreenIndex == 0 {
            selectedFOHScreenIndex = 1
        }
    }
    
    public func toggleFOHFullscreen(appState: AppState) {
        if let output = foh {
            output.close()
            foh = nil
            fohOutput = .off
        } else if let screen = screen(at: selectedFOHScreenIndex) {
            let output = FullscreenOutput(screen: screen, content: FOHProjectorView(appState: appState))
            foh = output
            fohOutput = output.followScreen()
        }
    }

    public func toggleStageFullscreen(appState: AppState) {
        if let output = stage {
            output.close()
            stage = nil
            stageOutput = .off
        } else if let screen = screen(at: selectedStageScreenIndex) {
            let output = FullscreenOutput(screen: screen,
                                          content: StageDisplayView(appState: appState, isOutput: true).background(OutputColors.background))
            stage = output
            stageOutput = output.followScreen()
        }
    }

    /// Opens the outputs that were on, each on the screen it was on. Returns any it couldn't,
    /// rather than covering the operator's screen with them.
    func reopen(projector: String?, stage stageName: String?, appState: AppState) -> [String] {
        refreshScreens()
        func index(_ name: String) -> Int? { ScreenMatch.index(id: nil, name: name, in: screens.map { (id: nil, name: $0.name) }) }
        var missing: [String] = []
        if let projector, foh == nil {
            if let i = index(projector) { selectedFOHScreenIndex = i; toggleFOHFullscreen(appState: appState) } else { missing.append("the projector") }
        }
        if let stageName, stage == nil {
            if let i = index(stageName) { selectedStageScreenIndex = i; toggleStageFullscreen(appState: appState) } else { missing.append("the stage display") }
        }
        return missing
    }

    private func screen(at index: Int) -> NSScreen? {
        NSScreen.screens.indices.contains(index) ? NSScreen.screens[index] : NSScreen.main
    }

    public func toggleVirtualCamera() {
        isVirtualCameraActive.toggle()
    }
    
    public func toggleNDI() {
        isNDIOutputActive.toggle()
    }
}

/// What a full-screen output is really doing.
public enum ScreenOutputState: Equatable, Sendable {
    case off
    /// On this screen now.
    case showing(String)
    /// Turned on, but this screen is unplugged. It comes back when the screen does.
    case disconnected(String)

    /// The screen it's meant to be on, plugged in or not.
    var screenName: String? {
        switch self {
        case .off: return nil
        case .showing(let name), .disconnected(let name): return name
        }
    }

    public var isShowing: Bool { if case .showing = self { return true } else { return false } }
}

/// A full-screen window tied to one screen. Left alone, macOS moves a window whose screen
/// was unplugged onto the operator's screen, where it would cover every control.
@MainActor
private final class FullscreenOutput {
    private let window: NSWindow
    private let screenID: CGDirectDisplayID?
    private let screenName: String

    init(screen: NSScreen, content: some View) {
        screenID = Self.id(of: screen)
        screenName = screen.localizedName
        window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.isReleasedWhenClosed = false // this class owns it
        window.styleMask = [.borderless]
        window.level = .screenSaver
        window.isOpaque = true
        window.backgroundColor = .black
    }

    /// Shows on its own screen, or hides if that screen is gone.
    func followScreen() -> ScreenOutputState {
        let screens = NSScreen.screens
        let connected = screens.map { (id: Self.id(of: $0), name: $0.localizedName) }
        guard let index = ScreenMatch.index(id: screenID, name: screenName, in: connected) else {
            window.orderOut(nil)
            return .disconnected(screenName)
        }
        window.setFrame(screens[index].frame, display: true)
        window.orderFrontRegardless()
        return .showing(screenName)
    }

    func close() { window.close() }

    private static func id(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

enum ScreenMatch {
    /// The same screen by its number, or by name if macOS gave it a new number when it was
    /// plugged back in. Two screens with that name are never guessed between.
    static func index(id: CGDirectDisplayID?, name: String, in screens: [(id: CGDirectDisplayID?, name: String)]) -> Int? {
        if let id, let same = screens.firstIndex(where: { $0.id == id && $0.name == name }) { return same }
        let named = screens.indices.filter { screens[$0].name == name }
        return named.count == 1 ? named[0] : nil
    }
}
