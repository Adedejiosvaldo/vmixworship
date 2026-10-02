import Foundation
import SwiftUI
import Combine

@MainActor
public final class AppState: ObservableObject {
    public static let shared = AppState()
    
    // Project & Preset Persistence
    public let persistence = ProjectPersistenceManager.shared
    @Published public var currentProjectName: String = "Untitled Setup"
    @Published public var currentProjectURL: URL? = nil
    @Published public var hasUnsavedChanges: Bool = false
    private var autoSaveTask: Task<Void, Never>?
    
    // Video Inputs Matrix
    @Published public var inputs: [VideoInput] = []
    @Published public var programInputIndex: Int = 1 // 1-indexed (Cam 1)
    @Published public var previewInputIndex: Int = 2 // 1-indexed (Cam 2)
    
    // Transition Control
    @Published public var transition = TransitionConfig(type: .fade, durationMs: 500.0)
    @Published public var tBarPosition: Double = 0.0 // 0.0 (Preview) to 1.0 (Program)
    @Published public var isFTB: Bool = false // Fade to Black
    
    // Downstream Keyers (DSK 1-4) - All inactive by default
    @Published public var overlays: [OverlayChannel] = [
        OverlayChannel(id: 1, assignedInputId: nil, placement: .lowerThird, animation: .flyFromBottom, durationMs: 350, isActive: false, customTitle: "Auto Lyric / Scripture Lower Third"),
        OverlayChannel(id: 2, assignedInputId: nil, placement: .pictureInPicture, animation: .zoom, durationMs: 300, isActive: false, customTitle: "Sign Language / ASL PiP"),
        OverlayChannel(id: 3, assignedInputId: nil, placement: .topBanner, animation: .flyFromLeft, durationMs: 400, isActive: false, customTitle: "Welcome Banner Ticker"),
        OverlayChannel(id: 4, assignedInputId: nil, placement: .lowerThirdSide, animation: .fade, durationMs: 250, isActive: false, customTitle: "Church Logo Bug")
    ]
    
    // Stage Display & Timer State
    @Published public var stageTimer = StageCountdownTimer(title: "Sermon Countdown", targetSeconds: 1800, elapsedSeconds: 0, isRunning: true)
    @Published public var stageAlert = StageAlert(message: "Baby #104 needed in nursery", isActive: false, isUrgent: true)
    @Published public var liveClock: String = "10:30:00 AM"
    
    // Navigation / Workspace View Mode & Switcher Behavior
    @Published public var activeStudioTab: Int = 0 // 0: Live Studio, 1: EasyWorship Presentation, 2: Stage Display, 3: Audio Console, 4: Settings
    @Published public var showQuickPresentationBar: Bool = false // Collapsed by default for clean vMix switcher view
    @Published public var doubleClickSendsToLive: Bool = true // When true, double clicking input sends to Program immediately
    
    // Detachable Window Popups
    @Published public var isFOHWindowOpen: Bool = false
    @Published public var isStageWindowOpen: Bool = false
    @Published public var isMultiviewWindowOpen: Bool = false
    
    // Services reference
    public let fusion = FusionEngine.shared
    public let audio = AudioMixerEngine.shared
    public let broadcast = VideoToolboxEngine.shared
    public let compositor = MetalCompositor.shared
    
    private var clockTask: Task<Void, Never>?
    private var transitionTask: Task<Void, Never>?
    
    public init() {
        startClockLoop()
        
        // Auto-restore previous session if available; otherwise start with 0 inputs
        if let savedPreset = persistence.loadAutoSave() {
            applyPreset(savedPreset, isAutoSave: true)
        } else {
            // First time clean boot: 0 inputs, vMix default
            self.inputs = []
            self.programInputIndex = 1
            self.previewInputIndex = 1
        }
        
        OutputRoutingManager.shared.refreshScreens()
    }
    
    // MARK: - Auto-Save & Preset Management
    
    public func triggerAutoSave() {
        hasUnsavedChanges = true
        autoSaveTask?.cancel()
        autoSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms debounce
            guard let self = self, !Task.isCancelled else { return }
            let preset = self.buildCurrentPreset()
            self.persistence.saveAutoSave(preset: preset)
            self.hasUnsavedChanges = false
        }
    }
    
    public func buildCurrentPreset() -> StudioPreset {
        let routing = OutputRoutingManager.shared
        return StudioPreset(
            name: currentProjectName,
            savedAt: Date(),
            version: 1,
            inputs: inputs,
            programInputIndex: programInputIndex,
            previewInputIndex: previewInputIndex,
            transition: transition,
            tBarPosition: tBarPosition,
            isFTB: isFTB,
            overlays: overlays,
            doubleClickSendsToLive: doubleClickSendsToLive,
            showQuickPresentationBar: showQuickPresentationBar,
            activeStudioTab: activeStudioTab,
            fohSource: routing.fohSource,
            selectedFOHScreenIndex: routing.selectedFOHScreenIndex,
            selectedStageScreenIndex: routing.selectedStageScreenIndex,
            isVirtualCameraActive: routing.isVirtualCameraActive,
            isNDIOutputActive: routing.isNDIOutputActive,
            ndiChannelName: routing.ndiChannelName
        )
    }
    
    public func applyPreset(_ preset: StudioPreset, isAutoSave: Bool = false) {
        self.inputs = preset.inputs
        self.programInputIndex = max(1, min(preset.programInputIndex, max(1, preset.inputs.count)))
        self.previewInputIndex = max(1, min(preset.previewInputIndex, max(1, preset.inputs.count)))
        self.transition = preset.transition
        self.tBarPosition = preset.tBarPosition
        self.isFTB = preset.isFTB
        if !preset.overlays.isEmpty {
            self.overlays = preset.overlays
        }
        self.doubleClickSendsToLive = preset.doubleClickSendsToLive
        self.showQuickPresentationBar = preset.showQuickPresentationBar
        self.activeStudioTab = preset.activeStudioTab
        
        let routing = OutputRoutingManager.shared
        routing.fohSource = preset.fohSource
        routing.selectedFOHScreenIndex = preset.selectedFOHScreenIndex
        routing.selectedStageScreenIndex = preset.selectedStageScreenIndex
        routing.isVirtualCameraActive = preset.isVirtualCameraActive
        routing.isNDIOutputActive = preset.isNDIOutputActive
        routing.ndiChannelName = preset.ndiChannelName
        
        if !isAutoSave {
            self.currentProjectName = preset.name
            self.triggerAutoSave()
        }
    }
    
    public func newSetup() {
        self.inputs = []
        self.programInputIndex = 1
        self.previewInputIndex = 1
        self.clearAllOverlays()
        self.currentProjectName = "Untitled Setup"
        self.currentProjectURL = nil
        self.isFTB = false
        self.tBarPosition = 0.0
        self.triggerAutoSave()
    }
    
    public func saveCurrentSetup() {
        if let url = currentProjectURL {
            let preset = buildCurrentPreset()
            try? persistence.saveToFile(preset: preset, url: url)
            self.hasUnsavedChanges = false
        } else {
            saveSetupAs()
        }
    }
    
    public func saveSetupAs() {
        let defaultName = currentProjectName == "Untitled Setup" ? "Sunday Service Setup" : currentProjectName
        if let url = persistence.showSaveAsPanel(defaultName: defaultName) {
            var preset = buildCurrentPreset()
            preset.name = url.deletingPathExtension().lastPathComponent
            self.currentProjectName = preset.name
            self.currentProjectURL = url
            try? persistence.saveToFile(preset: preset, url: url)
            self.hasUnsavedChanges = false
            triggerAutoSave()
        }
    }
    
    public func openSetup() {
        if let url = persistence.showOpenPanel() {
            openSetup(at: url)
        }
    }
    
    public func openSetup(at url: URL) {
        do {
            let preset = try persistence.loadFromFile(url: url)
            self.currentProjectName = preset.name
            self.currentProjectURL = url
            applyPreset(preset)
        } catch {
            print("[AppState] Error opening preset: \(error.localizedDescription)")
        }
    }
    
    // Restore Church Template
    public func loadDemoSetup() {
        self.inputs = [
            VideoInput(channelIndex: 1, name: "Cam 1 (Pulpit)", type: .camera, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 2, name: "Cam 2 (Worship)", type: .camera, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 3, name: "Screen / Keynote", type: .screen, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 4, name: "EasyWorship Slide", type: .presentation, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 5, name: "Celestial Nebula", type: .motionLoop, resolution: CGSize(width: 1920, height: 1080), fps: 60.0, motionSeed: 0),
            VideoInput(channelIndex: 6, name: "Countdown Timer", type: .countdown, resolution: CGSize(width: 1920, height: 1080), fps: 60.0, motionSeed: 5),
            VideoInput(channelIndex: 7, name: "SMPTE Color Bars", type: .colorBars, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 8, name: "Royal Purple Aura", type: .motionLoop, resolution: CGSize(width: 1920, height: 1080), fps: 60.0, motionSeed: 3)
        ]
        self.programInputIndex = 1
        self.previewInputIndex = 2
        self.currentProjectName = "Church Sunday Preset"
        triggerAutoSave()
    }
    
    // MARK: - Input Management
    
    public func addInput(_ input: VideoInput) {
        var newInput = input
        newInput.channelIndex = inputs.count + 1
        inputs.append(newInput)
        
        if inputs.count == 1 {
            programInputIndex = 1
            previewInputIndex = 1
        } else if inputs.count == 2 {
            previewInputIndex = 2
        } else {
            selectPreviewInput(newInput.channelIndex)
        }
        triggerAutoSave()
    }
    
    // Remove Input and safely re-index channels & bus assignments
    public func removeInput(id: UUID) {
        guard let removeIdx = inputs.firstIndex(where: { $0.id == id }) else { return }
        let removedChannel = inputs[removeIdx].channelIndex
        inputs.remove(at: removeIdx)
        
        // Re-index remaining inputs sequentially
        for i in 0..<inputs.count {
            inputs[i].channelIndex = i + 1
        }
        
        // Safely adjust program and preview indices
        if inputs.isEmpty {
            programInputIndex = 1
            previewInputIndex = 1
        } else {
            if programInputIndex > inputs.count || programInputIndex == removedChannel {
                programInputIndex = max(1, min(programInputIndex, inputs.count))
            }
            if previewInputIndex > inputs.count || previewInputIndex == removedChannel {
                previewInputIndex = inputs.count >= 2 ? 2 : 1
            }
        }
        
        audio.handleAudioFollowVideo(activeProgramInputIndex: programInputIndex)
        triggerAutoSave()
    }
    
    // MARK: - Transitions
    
    public func performCut() {
        guard !inputs.isEmpty else { return }
        let oldProgram = programInputIndex
        programInputIndex = previewInputIndex
        previewInputIndex = oldProgram
        tBarPosition = 0.0
        
        audio.handleAudioFollowVideo(activeProgramInputIndex: programInputIndex)
    }
    
    public func performAutoTransition() {
        guard !inputs.isEmpty else { return }
        if transition.isAutoRunning { return }
        transition.isAutoRunning = true
        
        let steps = 30
        let intervalNs = UInt64((transition.durationMs / Double(steps)) * 1_000_000)
        
        transitionTask?.cancel()
        transitionTask = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: intervalNs)
                guard let self = self, !Task.isCancelled else { break }
                self.tBarPosition = Double(step) / Double(steps)
            }
            guard let self = self, !Task.isCancelled else { return }
            self.transition.isAutoRunning = false
            self.performCut()
            self.tBarPosition = 0.0
        }
    }
    
    // MARK: - Overlays
    
    public func toggleOverlay(_ channelId: Int) {
        if let idx = overlays.firstIndex(where: { $0.id == channelId }) {
            let willBeActive = !overlays[idx].isActive
            // Mutually exclusive: only one overlay can be applied at a time
            for i in 0..<overlays.count {
                overlays[i].isActive = false
            }
            overlays[idx].isActive = willBeActive
            triggerAutoSave()
        }
    }
    
    public func clearAllOverlays() {
        for i in 0..<overlays.count {
            overlays[i].isActive = false
        }
        triggerAutoSave()
    }
    
    public func projectScriptureLowerThird(_ verse: ScriptureVerse) {
        projectScriptureLowerThird([verse])
    }
    
    public func projectScriptureLowerThird(_ verses: [ScriptureVerse]) {
        fusion.presentQuickScripture(verses: verses)
        // Mutually exclusive: turn off other overlays
        for i in 0..<overlays.count {
            overlays[i].isActive = false
        }
        if !overlays.isEmpty {
            overlays[0].isActive = true
        }
    }
    
    public func projectScriptureFullScreen(_ verse: ScriptureVerse) {
        projectScriptureFullScreen([verse])
    }
    
    public func projectScriptureFullScreen(_ verses: [ScriptureVerse]) {
        fusion.presentQuickScripture(verses: verses)
        if let pIndex = inputs.firstIndex(where: { $0.type == .presentation }) {
            selectProgramInput(pIndex + 1)
        } else {
            // Auto-provision EasyWorship Slide input if none exists
            let presInput = VideoInput(
                channelIndex: inputs.count + 1,
                name: "EasyWorship Slide",
                type: .presentation
            )
            addInput(presInput)
            selectProgramInput(inputs.count)
        }
    }
    
    public func projectScripturePreview(_ verse: ScriptureVerse) {
        projectScripturePreview([verse])
    }
    
    public func projectScripturePreview(_ verses: [ScriptureVerse]) {
        fusion.presentQuickScripture(verses: verses)
        if let pIndex = inputs.firstIndex(where: { $0.type == .presentation }) {
            selectPreviewInput(pIndex + 1)
        } else {
            let presInput = VideoInput(
                channelIndex: inputs.count + 1,
                name: "EasyWorship Slide",
                type: .presentation
            )
            addInput(presInput)
            selectPreviewInput(inputs.count)
        }
    }
    
    public func projectSlideFullScreen(item: ScheduleItem, slideIndex: Int) {
        fusion.selectSlide(item: item, slideIndex: slideIndex)
        if let pIndex = inputs.firstIndex(where: { $0.type == .presentation }) {
            selectProgramInput(pIndex + 1)
        }
    }
    
    public func projectSlideLowerThird(item: ScheduleItem, slideIndex: Int) {
        fusion.selectSlide(item: item, slideIndex: slideIndex)
        // Mutually exclusive: turn off other overlays
        for i in 0..<overlays.count {
            overlays[i].isActive = false
        }
        if !overlays.isEmpty {
            overlays[0].isActive = true
        }
    }
    
    public func selectProgramInput(_ index: Int) {
        guard index >= 1 && index <= inputs.count else { return }
        programInputIndex = index
        audio.handleAudioFollowVideo(activeProgramInputIndex: index)
    }
    
    public func selectPreviewInput(_ index: Int) {
        guard index >= 1 && index <= inputs.count else { return }
        previewInputIndex = index
    }
    
    private func startClockLoop() {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        
        clockTask?.cancel()
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self = self else { break }
                self.liveClock = formatter.string(from: Date())
                
                if self.stageTimer.isRunning {
                    self.stageTimer.elapsedSeconds += 1
                }
            }
        }
    }
    
    public var programInput: VideoInput? {
        guard programInputIndex >= 1 && programInputIndex <= inputs.count else { return nil }
        return inputs[programInputIndex - 1]
    }
    
    public var previewInput: VideoInput? {
        guard previewInputIndex >= 1 && previewInputIndex <= inputs.count else { return nil }
        return inputs[previewInputIndex - 1]
    }
}
