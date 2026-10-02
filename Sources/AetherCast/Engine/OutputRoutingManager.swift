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
    @Published public var isFOHFullscreenActive: Bool = false
    
    // Stage Foldback Monitor Settings
    @Published public var selectedStageScreenIndex: Int = 0
    @Published public var isStageFullscreenActive: Bool = false
    
    // Virtual Camera & NDI
    @Published public var isVirtualCameraActive: Bool = false
    @Published public var isNDIOutputActive: Bool = false
    @Published public var ndiChannelName: String = "AetherCast-PGM"
    
    // Fullscreen window references
    private var fohWindow: NSWindow?
    private var stageWindow: NSWindow?
    
    public init() {
        refreshScreens()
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
        if isFOHFullscreenActive {
            fohWindow?.close()
            fohWindow = nil
            isFOHFullscreenActive = false
        } else {
            let nsScreens = NSScreen.screens
            let targetScreen = (selectedFOHScreenIndex < nsScreens.count) ? nsScreens[selectedFOHScreenIndex] : NSScreen.main
            
            guard let screen = targetScreen else { return }
            
            let hosting = NSHostingController(rootView: FOHProjectorView(appState: appState))
            let window = NSWindow(contentViewController: hosting)
            window.styleMask = [.borderless]
            window.setFrame(screen.frame, display: true)
            window.level = .screenSaver
            window.isOpaque = true
            window.backgroundColor = .black
            window.makeKeyAndOrderFront(nil)
            
            self.fohWindow = window
            self.isFOHFullscreenActive = true
        }
    }
    
    public func toggleStageFullscreen(appState: AppState) {
        if isStageFullscreenActive {
            stageWindow?.close()
            stageWindow = nil
            isStageFullscreenActive = false
        } else {
            let nsScreens = NSScreen.screens
            let targetScreen = (selectedStageScreenIndex < nsScreens.count) ? nsScreens[selectedStageScreenIndex] : NSScreen.main
            
            guard let screen = targetScreen else { return }
            
            let hosting = NSHostingController(rootView: StageDisplayView(appState: appState).background(BroadcastColors.canvasBg))
            let window = NSWindow(contentViewController: hosting)
            window.styleMask = [.borderless]
            window.setFrame(screen.frame, display: true)
            window.level = .screenSaver
            window.isOpaque = true
            window.backgroundColor = .black
            window.makeKeyAndOrderFront(nil)
            
            self.stageWindow = window
            self.isStageFullscreenActive = true
        }
    }
    
    public func toggleVirtualCamera() {
        isVirtualCameraActive.toggle()
    }
    
    public func toggleNDI() {
        isNDIOutputActive.toggle()
    }
}
