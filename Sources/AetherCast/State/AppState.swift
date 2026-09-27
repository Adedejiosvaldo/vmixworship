import Foundation
import SwiftUI
import Combine

@MainActor
public final class AppState: ObservableObject {
    public static let shared = AppState()
    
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
        setupDefaultInputs()
        startClockLoop()
    }
    
    private func setupDefaultInputs() {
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
    }
    
    // Cut Transition
    public func performCut() {
        let oldProgram = programInputIndex
        programInputIndex = previewInputIndex
        previewInputIndex = oldProgram
        tBarPosition = 0.0
        
        audio.handleAudioFollowVideo(activeProgramInputIndex: programInputIndex)
    }
    
    // Auto Transition (Fade / Wipe / Slide / Zoom / Stinger)
    public func performAutoTransition() {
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
    
    public func toggleOverlay(_ channelId: Int) {
        if let idx = overlays.firstIndex(where: { $0.id == channelId }) {
            let willBeActive = !overlays[idx].isActive
            // Mutually exclusive: only one overlay can be applied at a time
            for i in 0..<overlays.count {
                overlays[i].isActive = false
            }
            overlays[idx].isActive = willBeActive
        }
    }
    
    public func clearAllOverlays() {
        for i in 0..<overlays.count {
            overlays[i].isActive = false
        }
    }
    
    public func projectScriptureLowerThird(_ verse: ScriptureVerse) {
        fusion.presentQuickScripture(verse: verse)
        // Mutually exclusive: turn off other overlays
        for i in 0..<overlays.count {
            overlays[i].isActive = false
        }
        if !overlays.isEmpty {
            overlays[0].isActive = true
        }
    }
    
    public func projectScriptureFullScreen(_ verse: ScriptureVerse) {
        fusion.presentQuickScripture(verse: verse)
        if let pIndex = inputs.firstIndex(where: { $0.type == .presentation }) {
            selectProgramInput(pIndex + 1)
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
