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
    /// Different from the saved file. The session is always backed up automatically as well.
    @Published public var hasUnsavedChanges: Bool = false
    @Published var isRenamingSetup = false
    /// The contents last opened or saved, to tell whether anything has changed since.
    var savedContents: Data?
    var isSetupActionRunning = false
    var setupPrompts = SetupPrompts.onScreen
    private var autoSaveTask: Task<Void, Never>?
    
    // Video Inputs Matrix
    @Published public var inputs: [VideoInput] = []
    @Published public var programInputIndex: Int = 1 { // 1-indexed (Cam 1)
        // Whatever changes Program wins: a half-finished Auto must never cut again afterwards.
        didSet { if programInputIndex != oldValue { cancelTransition() } }
    }
    @Published public var previewInputIndex: Int = 2 // 1-indexed (Cam 2)
    /// The last non-presentation (camera/video/media) input that was live on Program,
    /// so returning from full-screen slides or switching to Lower Third restores the camera automatically.
    @Published public var lastVideoProgramInputId: UUID?
    
    // Transition Control
    @Published public var transition = TransitionConfig(type: .fade, durationMs: 500.0)
    @Published public var tBarPosition: Double = 0.0 // 0.0 (Preview) to 1.0 (Program)
    @Published public var isFTB: Bool = false // Fade to Black
    
    // Overlays drawn over Program: the live lyric/scripture lower third and a picture-in-picture input.
    @Published public var overlays: [OverlayChannel] = AppState.defaultOverlays
    
    /// Name straps, logo bugs and other graphics shown over Program.
    @Published public var graphics: [Graphic] = [] { didSet { graphicsChanged(from: oldValue) } }
    private var graphicTimers: [UUID: Task<Void, Never>] = [:]
    
    public static let defaultOverlays = [
        OverlayChannel(id: 1, assignedInputId: nil, placement: .lowerThird, animation: .flyFromBottom, durationMs: 350, isActive: false, customTitle: "Lower Third"),
        OverlayChannel(id: 2, assignedInputId: nil, placement: .pictureInPicture, animation: .zoom, durationMs: 300, isActive: false, customTitle: "Picture-in-Picture")
    ]
    
    // Stage Display & Timer State
    @Published public var stageTimer = StageCountdownTimer(title: "Sermon", targetSeconds: 1800, elapsedSeconds: 0, isRunning: false)
    @Published public var stageAlert = StageAlert(message: "", isActive: false, isUrgent: true)
    @Published public var liveClock: String = "10:30:00 AM"
    
    // Operator Feedback & Undo
    /// Transient message shown in the bottom status bar (auto-clears after a few seconds).
    @Published public var operatorNotice: OperatorNotice?
    /// The most recently removed video input, so ⌘Z can put it back exactly where it was.
    @Published public internal(set) var lastRemovedInput: RemovedInputSnapshot?
    private var noticeTask: Task<Void, Never>?
    
    // Navigation / Workspace View Mode & Switcher Behavior
    @Published public var activeStudioTab: Int = StudioTab.switcher.rawValue
    @Published public var settingsSection: SettingsSection = .check
    // Only read by the unused OutputSettingsSheet; delete together with that file.
    @Published public var isFOHWindowOpen: Bool = false
    @Published public var isStageWindowOpen: Bool = false
    /// The stage confidence monitor is opt-in (app-wide preference, off by default).
    @Published public var isStageDisplayEnabled: Bool = UserDefaults.standard.bool(forKey: "stageDisplayEnabled") {
        didSet {
            UserDefaults.standard.set(isStageDisplayEnabled, forKey: "stageDisplayEnabled")
            if !isStageDisplayEnabled && activeStudioTab == StudioTab.stage.rawValue {
                activeStudioTab = StudioTab.switcher.rawValue
            }
        }
    }
    @Published public var showQuickPresentationBar: Bool = false
    @Published public var doubleClickSendsToLive: Bool = true // When true, double clicking input sends to Program immediately
    
    // Detachable Window Popups
    
    // Services reference
    public let fusion: FusionEngine
    public let audio = AudioMixerEngine.shared
    public let broadcast = BroadcastEngine.shared
    
    private var clockTask: Task<Void, Never>?
    private var transitionTask: Task<Void, Never>?
    
    /// Tests pass their own engine, so they can run side by side.
    public init(fusion: FusionEngine = .shared) {
        self.fusion = fusion
        startClockLoop()
        
        // Auto-restore previous session if available; otherwise start with 0 inputs
        if let savedPreset = persistence.loadAutoSave() {
            applyPreset(savedPreset, isAutoSave: true)
            reconnectFile(from: savedPreset)
        } else {
            // First launch: start with no inputs
            self.inputs = []
            self.programInputIndex = 1
            self.previewInputIndex = 1
        }
        
        OutputRoutingManager.shared.refreshScreens()
        
        // Start and stop camera/screen captures as inputs are added or removed.
        // @Published fires before the property changes, so these must use the new list they
        // are given. Reading `self.inputs` here would always be one change behind.
        inputsObserver = $inputs
            .removeDuplicates { old, new in
                old.map { [$0.type.rawValue, $0.deviceID ?? ""] } == new.map { [$0.type.rawValue, $0.deviceID ?? ""] }
            }
            .sink { LiveSourceHub.shared.syncCaptures(inputs: $0) }
        videoAudioObserver = $inputs
            .removeDuplicates { old, new in
                old.filter { $0.type == .videoFile }.map { [$0.id.uuidString, $0.name] }
                    == new.filter { $0.type == .videoFile }.map { [$0.id.uuidString, $0.name] }
            }
            .sink { [weak self] in self?.audio.syncVideoChannels(inputs: $0) }
        
        // Videos play only while the audience can see them. Delivered on the next main-queue
        // turn, so a Cut or the end of an Auto is seen as one change, not as a gap that
        // would stop and rewind the incoming video.
        playbackObserver = Publishers.CombineLatest4($programInputIndex, $previewInputIndex,
                                                     $tBarPosition.map { $0 > 0 }.removeDuplicates(), $overlays)
            .combineLatest($inputs)
            .map { _ in () }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else { return }
                VideoPlayerEngine.shared.setNonLooping(Set(self.inputs.filter { !$0.isLooping }.map(\.id)))
                VideoPlayerEngine.shared.setOnAir(self.onAirVideoIDs)
                // Covers every way Program can change, including removing the live input.
                self.audio.handleAudioFollowVideo(programInputID: self.programInput?.id)
                self.releaseUnusedVideos()
            }

        // Schedule edits are part of the setup, so save them like any other change.
        // Songs that go live are remembered for the CCLI report (the real app only, not tests).
        if fusion === FusionEngine.shared {
            SongUsageLog.shared.watch(fusion)
            StingerClip.restore()
            UpdateChecker.shared.startAutomaticChecks()
        }
        scheduleObserver = fusion.$schedule
            .dropFirst()
            .sink { [weak self] _ in
                self?.triggerAutoSave()
                DispatchQueue.main.async { self?.releaseUnusedVideos() }
            }
        // So are these, whichever screen changed them.
        let routing = OutputRoutingManager.shared
        setupObserver = Publishers.MergeMany([
            $inputs.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            $graphics.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            $overlays.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            $doubleClickSendsToLive.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            $transition.map { "\($0.type.rawValue) \($0.durationMs)" }.removeDuplicates().dropFirst()
                .map { _ in () }.eraseToAnyPublisher(),
            routing.$fohSource.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            routing.$isNDIOutputActive.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            routing.$ndiChannelName.dropFirst().map { _ in () }.eraseToAnyPublisher()
        ]).sink { [weak self] in self?.triggerAutoSave() }
    }
    
    private var setupObserver: AnyCancellable?
    private var scheduleObserver: AnyCancellable?
    private var playbackObserver: AnyCancellable?
    private var inputsObserver: AnyCancellable?
    private var videoAudioObserver: AnyCancellable?
    
    // MARK: - Auto-Save & Preset Management
    
    /// Backs up the session shortly after a change. This is separate from saving the file.
    public func triggerAutoSave() {
        autoSaveTask?.cancel()
        autoSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms debounce
            guard let self = self, !Task.isCancelled else { return }
            self.saveSessionNow()
            self.refreshEdited()
        }
    }

    /// Backs up the session straight away (also when quitting).
    func saveSessionNow() {
        autoSaveTask?.cancel()
        var session = buildCurrentPreset()
        session.filePath = currentProjectURL?.path
        persistence.saveAutoSave(preset: session)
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
            ndiChannelName: routing.ndiChannelName,
            schedule: fusion.schedule,
            graphics: graphics
        )
    }
    
    public func applyPreset(_ preset: StudioPreset, isAutoSave: Bool = false) {
        self.inputs = preset.inputs
        self.programInputIndex = max(1, min(preset.programInputIndex, max(1, preset.inputs.count)))
        self.previewInputIndex = max(1, min(preset.previewInputIndex, max(1, preset.inputs.count)))
        cancelTransition()
        self.transition = preset.transition
        // A setup saved mid-transition must not reopen with Auto stuck or the fader halfway.
        self.transition.isAutoRunning = false
        self.tBarPosition = 0
        self.isFTB = preset.isFTB
        // Keep saved input assignments, but only for the overlay kinds that still exist.
        self.overlays = AppState.defaultOverlays.map { overlay in
            var merged = overlay
            if let saved = preset.overlays.first(where: { $0.placement == overlay.placement }) {
                merged.assignedInputId = saved.assignedInputId
            }
            return merged
        }
        self.doubleClickSendsToLive = preset.doubleClickSendsToLive
        self.showQuickPresentationBar = preset.showQuickPresentationBar
        self.activeStudioTab = preset.activeStudioTab
        fusion.loadSchedule(preset.schedule ?? [])
        self.graphics = preset.graphics ?? []
        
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
        cancelTransition()
        self.inputs = []
        self.programInputIndex = 1
        self.previewInputIndex = 1
        self.clearAllOverlays()
        self.overlays = AppState.defaultOverlays
        self.graphics = []
        self.currentProjectName = AppState.untitledName
        self.currentProjectURL = nil
        self.isFTB = false
        self.tBarPosition = 0.0
        fusion.loadSchedule([])
        self.triggerAutoSave()
    }
    
    // Restore Church Template
    /// Starts untitled, so saving can never overwrite the setup that was open before.
    public func loadDemoSetup() {
        let wasFTB = isFTB
        newSetup()
        isFTB = wasFTB
        self.inputs = [
            VideoInput(channelIndex: 1, name: "Cam 1 (Pulpit)", type: .camera, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 2, name: "Cam 2 (Worship)", type: .camera, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 3, name: "Screen / Keynote", type: .screen, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 4, name: "Slides", type: .presentation, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 5, name: "Celestial Nebula", type: .motionLoop, resolution: CGSize(width: 1920, height: 1080), fps: 60.0, motionSeed: 0),
            VideoInput(channelIndex: 6, name: "Countdown Timer", type: .countdown, resolution: CGSize(width: 1920, height: 1080), fps: 60.0, motionSeed: 5),
            VideoInput(channelIndex: 7, name: "SMPTE Color Bars", type: .colorBars, resolution: CGSize(width: 1920, height: 1080), fps: 60.0),
            VideoInput(channelIndex: 8, name: "Royal Purple Aura", type: .motionLoop, resolution: CGSize(width: 1920, height: 1080), fps: 60.0, motionSeed: 3)
        ]
        self.programInputIndex = 1
        self.previewInputIndex = 2
        fusion.buildDefaultSchedule()
        triggerAutoSave()
    }
    
    // MARK: - Input Management
    
    /// - Parameter preservePreview: when true, never move what's cued on Preview
    ///   (used by one-click add flows; safe because Program is untouched anyway).
    public func addInput(_ input: VideoInput, preservePreview: Bool = false) {
        var newInput = input
        newInput.channelIndex = inputs.count + 1
        inputs.append(newInput)
        
        if inputs.count == 1 {
            programInputIndex = 1
            previewInputIndex = 1
        } else if isTransitioning {
            // Added quietly: Preview is on air until the transition ends.
        } else if inputs.count == 2 {
            // With one input, Preview and Program are the same, so Cut would do nothing.
            previewInputIndex = 2
        } else if !preservePreview {
            selectPreviewInput(newInput.channelIndex)
        }
        triggerAutoSave()
    }

    /// "Slides", then "Slides 2", "Slides 3"…
    public func uniqueInputName(_ name: String) -> String {
        let taken = Set(inputs.map(\.name))
        guard taken.contains(name) else { return name }
        var number = 2
        while taken.contains("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
    
    /// Adds dropped video and image files as inputs. Returns how many were added.
    @discardableResult
    public func addInputs(fromFiles urls: [URL]) -> Int {
        var added = 0
        for url in urls {
            guard let kind = MediaLibrary.kind(of: url) else { continue }
            addInput(VideoInput(
                channelIndex: inputs.count + 1,
                name: url.deletingPathExtension().lastPathComponent,
                type: kind == .image ? .image : .videoFile,
                isLooping: true,
                fileURL: url
            ))
            added += 1
        }
        return added
    }
    
    /// Moves an input to another input's position, keeping Program/Preview on the same inputs.
    public func moveInput(id: UUID, to targetId: UUID) {
        guard id != targetId, !isLockedByTransition(),
              let from = inputs.firstIndex(where: { $0.id == id }),
              let to = inputs.firstIndex(where: { $0.id == targetId }) else { return }
        let programId = programInput?.id
        let previewId = previewInput?.id
        let moved = inputs.remove(at: from)
        inputs.insert(moved, at: to)
        for i in inputs.indices { inputs[i].channelIndex = i + 1 }
        if let idx = inputs.firstIndex(where: { $0.id == programId }) { programInputIndex = idx + 1 }
        if let idx = inputs.firstIndex(where: { $0.id == previewId }) { previewInputIndex = idx + 1 }
        triggerAutoSave()
    }
    
    // Remove Input and safely re-index channels & bus assignments.
    //
    // Bus fallback is predictable, never silent-but-arbitrary: the live input hands off to
    // the cued preview input; the cued preview falls back to whatever is live. The removal
    // is recorded so ⌘Z (undoLastRemoval) restores the exact previous state.
    /// Every video file a slide, theme or live item still uses.
    var videoMediaInUse: Set<URL> {
        var slides = fusion.schedule.flatMap(\.slides)
        slides += fusion.activeItem?.slides ?? []
        slides += fusion.cuedItem?.slides ?? []
        var backgrounds = slides.compactMap(\.background)
        backgrounds += [ThemeStore.shared.scripture.background, ThemeStore.shared.slides.background]
        return Set(backgrounds.compactMap { background -> URL? in
            switch background {
            case .video(let url), .feature(let url): return url
            default: return nil
            }
        })
    }

    func releaseUnusedVideos() {
        let videos = Dictionary(inputs.filter { $0.type == .videoFile }.map { ($0.id, $0.fileURL) }, uniquingKeysWith: { a, _ in a })
        VideoPlayerEngine.shared.release(keepingInputs: videos, media: videoMediaInUse)
    }

    public func removeInput(id: UUID) {
        guard let removeIdx = inputs.firstIndex(where: { $0.id == id }), !isLockedByTransition() else { return }
        let removed = inputs[removeIdx]
        let prevProgramId = programInput?.id
        let prevPreviewId = previewInput?.id
        let wasProgram = prevProgramId == removed.id
        let wasPreview = prevPreviewId == removed.id
        
        lastRemovedInput = RemovedInputSnapshot(
            input: removed, index: removeIdx,
            wasProgram: wasProgram, wasPreview: wasPreview, at: Date()
        )
        
        inputs.remove(at: removeIdx)
        
        // Re-index remaining inputs sequentially
        for i in 0..<inputs.count {
            inputs[i].channelIndex = i + 1
        }
        
        // A picture-in-picture showing this input releases it instead of keeping a dead assignment.
        if let pip = overlays.firstIndex(where: { $0.placement == .pictureInPicture && $0.assignedInputId == removed.id }) {
            overlays[pip].assignedInputId = nil
            overlays[pip].isActive = false
        }
        
        if inputs.isEmpty {
            programInputIndex = 1
            previewInputIndex = 1
        } else {
            // Program stays on the same input when it survives; otherwise it takes the cued
            // preview (the operator's standby), or the first remaining input.
            if let pid = prevProgramId, let idx = inputs.firstIndex(where: { $0.id == pid }) {
                programInputIndex = idx + 1
            } else if let cueIdx = prevPreviewId.flatMap({ pid in inputs.firstIndex(where: { $0.id == pid }) }) {
                programInputIndex = cueIdx + 1
            } else {
                programInputIndex = 1
            }
            // Preview stays on the same input when it survives; otherwise it cues what is now live.
            if let pid = prevPreviewId, let idx = inputs.firstIndex(where: { $0.id == pid }) {
                previewInputIndex = idx + 1
            } else {
                previewInputIndex = programInputIndex
            }
        }
        
        audio.handleAudioFollowVideo(programInputID: programInput?.id)
        triggerAutoSave()
        
        if wasProgram {
            let fallbackName = programInput?.name ?? ""
            showNotice(OperatorNotice(
                message: "Removed “\(removed.name)” — Program fell back to \(fallbackName.isEmpty ? "the first input" : "“\(fallbackName)”").",
                undoAvailable: true
            ))
        } else {
            showNotice(OperatorNotice(message: "Removed “\(removed.name)”.", undoAvailable: true))
        }
    }
    
    /// Puts back the most recent removal (a video input or a schedule item),
    /// restoring the exact Program/Preview/live state it had before.
    public func undoLastRemoval() {
        let inputAt = lastRemovedInput?.at ?? .distantPast
        let itemAt = fusion.lastRemovedItem?.at ?? .distantPast
        
        if inputAt >= itemAt {
            guard let snap = lastRemovedInput, !isLockedByTransition() else { return }
            // The other bus stays on the same input it was showing before the restore.
            let prevProgramId = programInput?.id
            let prevPreviewId = previewInput?.id
            
            inputs.insert(snap.input, at: min(snap.index, inputs.count))
            for i in inputs.indices { inputs[i].channelIndex = i + 1 }
            
            if let idx = inputs.firstIndex(where: { $0.id == snap.input.id }) {
                if snap.wasProgram { programInputIndex = idx + 1 }
                if snap.wasPreview { previewInputIndex = idx + 1 }
            }
            if !snap.wasProgram, let pid = prevProgramId, let idx = inputs.firstIndex(where: { $0.id == pid }) {
                programInputIndex = idx + 1
            }
            if !snap.wasPreview, let pid = prevPreviewId, let idx = inputs.firstIndex(where: { $0.id == pid }) {
                previewInputIndex = idx + 1
            }
            lastRemovedInput = nil
            audio.handleAudioFollowVideo(programInputID: programInput?.id)
            triggerAutoSave()
            showNotice(OperatorNotice(message: "Restored “\(snap.input.name)”.", undoAvailable: false))
        } else if let name = fusion.restoreRemovedItem() {
            triggerAutoSave()
            showNotice(OperatorNotice(message: "Restored “\(name)” to the service order.", undoAvailable: false))
        }
    }
    
    /// Shows a transient message in the bottom status bar; it clears itself after a few seconds.
    public func showNotice(_ notice: OperatorNotice) {
        operatorNotice = notice
        noticeTask?.cancel()
        guard !notice.message.isEmpty else { return }
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self, !Task.isCancelled else { return }
            if self.operatorNotice == notice { self.operatorNotice = nil }
        }
    }
    
    // MARK: - Transitions
    
    public func performCut() {
        guard !inputs.isEmpty else { return }
        cancelTransition()
        let oldProgram = programInputIndex
        programInputIndex = previewInputIndex
        previewInputIndex = oldProgram
        tBarPosition = 0.0
        if let pgm = programInput, pgm.type != .presentation {
            lastVideoProgramInputId = pgm.id
        }
        
        audio.handleAudioFollowVideo(programInputID: programInput?.id)
    }
    
    /// Video inputs the audience can see: Program, the incoming picture during a
    /// transition, and an active picture-in-picture.
    public var onAirVideoIDs: Set<UUID> {
        var visible = [programInput]
        if tBarPosition > 0 { visible.append(previewInput) }
        for overlay in overlays where overlay.isActive && overlay.placement == .pictureInPicture {
            visible.append(inputs.first { $0.id == overlay.assignedInputId })
        }
        return Set(visible.compactMap { $0 }.filter { $0.type == .videoFile }.map(\.id))
    }

    /// Starts a video from its first frame as it goes live.
    public func playLive(_ input: VideoInput) {
        guard input.type == .videoFile else { return }
        VideoPlayerEngine.shared.playFromStart(input.id, url: input.fileURL)
        takeInputLive(input.channelIndex)
    }

    public func toggleLooping(_ id: UUID) {
        guard let index = inputs.firstIndex(where: { $0.id == id }) else { return }
        inputs[index].isLooping.toggle()
        triggerAutoSave()
    }

    /// True while the audience can see the Preview picture coming in.
    public var isTransitioning: Bool { transition.isAutoRunning || tBarPosition > 0 }

    /// The audience can see this input now: Program, the incoming side of a transition, or PiP.
    public func isOnAir(_ input: VideoInput) -> Bool {
        programInput?.id == input.id || (isTransitioning && previewInput?.id == input.id) || isPictureInPicture(input.id)
    }

    /// During a transition Preview is on air, so changing it, or the order of the inputs,
    /// would jump the live picture. Says why instead of doing nothing silently.
    private func isLockedByTransition() -> Bool {
        guard isTransitioning else { return false }
        showNotice(OperatorNotice(message: "Finish the transition first. Preview is on air until it ends.", undoAvailable: false))
        return true
    }

    /// Stops a running Auto and puts the fader back, without changing Program.
    private func cancelTransition() {
        transitionTask?.cancel()
        transitionTask = nil
        if transition.isAutoRunning { transition.isAutoRunning = false }
        if tBarPosition != 0 { tBarPosition = 0 }
    }

    /// Takes an input straight to Program; what was live moves to Preview, so Cut goes back to it.
    public func takeInputLive(_ index: Int) {
        guard index >= 1 && index <= inputs.count, index != programInputIndex else { return }
        let oldProgram = programInputIndex
        selectProgramInput(index)
        selectPreviewInput(oldProgram)
    }

    /// Chooses the picture-in-picture input without putting it on air.
    /// If it is already on air, the picture changes to the new input.
    public func assignPictureInPicture(inputId: UUID?) {
        guard let idx = overlays.firstIndex(where: { $0.placement == .pictureInPicture }) else { return }
        overlays[idx].assignedInputId = inputId
        if inputId == nil { overlays[idx].isActive = false }
        triggerAutoSave()
    }

    public func performAutoTransition() {
        guard !inputs.isEmpty else { return }
        if transition.isAutoRunning { return }
        transition.isAutoRunning = true
        
        let start = tBarPosition // carry on from a half-pulled fader instead of jumping back
        // A stinger takes as long as its clip, one step per frame so none are skipped.
        let duration = transition.type == .stinger ? (StingerClip.shared.durationMs ?? transition.durationMs) : transition.durationMs
        let steps = transition.type == .stinger ? max(30, Int(duration / 1000 * 30)) : 30
        let intervalNs = UInt64((duration / Double(steps)) * 1_000_000)
        
        transitionTask?.cancel()
        transitionTask = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: intervalNs)
                guard let self = self, !Task.isCancelled else { break }
                self.tBarPosition = start + (1 - start) * Double(step) / Double(steps)
            }
            guard let self = self, !Task.isCancelled else { return }
            self.transition.isAutoRunning = false
            self.performCut()
            self.tBarPosition = 0.0
        }
    }
    
    public func openSettings(_ section: SettingsSection) {
        settingsSection = section
        activeStudioTab = StudioTab.settings.rawValue
    }
    
    // MARK: - Overlays
    
    public func toggleOverlay(_ channelId: Int) {
        if let idx = overlays.firstIndex(where: { $0.id == channelId }) {
            overlays[idx].isActive.toggle()
            triggerAutoSave()
        }
    }
    
    public func isPictureInPicture(_ inputId: UUID) -> Bool {
        overlays.contains { $0.placement == .pictureInPicture && $0.isActive && $0.assignedInputId == inputId }
    }
    
    /// Puts an input in the picture-in-picture overlay, or takes it out if it's already there.
    public func togglePictureInPicture(inputId: UUID?) {
        guard let idx = overlays.firstIndex(where: { $0.placement == .pictureInPicture }) else { return }
        if let inputId, overlays[idx].assignedInputId != inputId || !overlays[idx].isActive {
            overlays[idx].assignedInputId = inputId
            overlays[idx].isActive = true
        } else {
            overlays[idx].isActive = false
        }
        triggerAutoSave()
    }
    
    public func toggleGraphic(_ id: UUID) {
        guard let idx = graphics.firstIndex(where: { $0.id == id }) else { return }
        graphics[idx].isOnAir.toggle()
    }
    
    /// Saves edits and starts/cancels auto-off timers for graphics that went on or off air.
    private func graphicsChanged(from old: [Graphic]) {
        for graphic in graphics {
            let wasOn = old.first { $0.id == graphic.id }?.isOnAir ?? false
            if graphic.isOnAir && !wasOn, let seconds = graphic.autoOffSeconds {
                graphicTimers[graphic.id]?.cancel()
                graphicTimers[graphic.id] = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                    guard !Task.isCancelled, let self, let i = self.graphics.firstIndex(where: { $0.id == graphic.id }) else { return }
                    self.graphics[i].isOnAir = false
                }
            } else if !graphic.isOnAir && wasOn {
                graphicTimers[graphic.id]?.cancel()
                graphicTimers[graphic.id] = nil
            }
        }
        // On-air state isn't saved, so only save when the graphics themselves changed.
        let strip: ([Graphic]) -> [Graphic] = { $0.map { var g = $0; g.isOnAir = false; return g } }
        if strip(graphics) != strip(old) { triggerAutoSave() }
    }
    
    public func clearAllOverlays() {
        for i in graphics.indices where graphics[i].isOnAir { graphics[i].isOnAir = false }
        for i in 0..<overlays.count {
            overlays[i].isActive = false
        }
        triggerAutoSave()
    }
    
    public func projectScriptureLowerThird(_ verse: ScriptureVerse) {
        projectScriptureLowerThird([verse])
    }
    
    /// Puts scripture over Program as a lower third (cutting back to the live camera/video input
    /// automatically if Program was showing full-screen slides), starting at `startIndex`.
    public func projectScriptureLowerThird(_ verses: [ScriptureVerse], startIndex: Int = 0) {
        fusion.presentQuickScripture(verses: verses, startIndex: startIndex)
        if programInput?.type == .presentation {
            returnToVideo(keepLowerThird: true)
        } else {
            setLowerThird(true)
        }
    }
    
    public var isLowerThirdOnAir: Bool {
        overlays.contains { $0.placement == .lowerThird && $0.isActive }
    }
    
    /// The lower third is hidden while Program shows the full-screen slides.
    public var isLowerThirdHiddenBySlides: Bool {
        programInput?.type == .presentation
    }
    
    /// All non-presentation video/camera/media inputs available to cut back to from the Presentation tab.
    public var videoInputs: [VideoInput] {
        inputs.filter { $0.type != .presentation }
    }
    
    /// The camera or video input that should take Program when leaving full-screen slides.
    public var returnVideoInput: VideoInput? {
        // A camera already on the stream is the answer — never guess past it.
        if let pgm = programInput, pgm.type != .presentation {
            return pgm
        }
        if let lastId = lastVideoProgramInputId,
           let match = inputs.first(where: { $0.id == lastId && $0.type != .presentation }) {
            return match
        }
        if let prv = previewInput, prv.type != .presentation {
            return prv
        }
        return inputs.first(where: { $0.type != .presentation })
    }
    
    /// True while the stream shows presentation content: full-screen slides or a lower third.
    public var isStreamShowingPresentation: Bool {
        programInput?.type == .presentation || (isLowerThirdOnAir && fusion.activeItem != nil)
    }

    /// "I'm done with the words": stream back to the last camera, lower third off.
    /// The projector is deliberately left alone (Blackout / Hide Text handle that).
    public func backToCamera() {
        returnToVideo(keepLowerThird: false)
    }

    /// Cuts Program from full-screen slides back to the active camera/video input without
    /// requiring the operator to leave the Presentation tab.
    public func returnToVideo(keepLowerThird: Bool = false) {
        if let target = returnVideoInput {
            selectProgramInput(target.channelIndex)
        }
        setLowerThird(keepLowerThird)
    }
    
    /// Updates the Scripture display mode (Full Screen vs. Lower Third) and immediately
    /// switches the live output if scripture is currently on air — no second tap needed.
    public func applyScriptureSendMode(_ mode: ScriptureSendMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: "scriptureSendMode")
        guard fusion.activeItem?.type == .scripture else { return }
        switch mode {
        case .lowerThird:
            returnToVideo(keepLowerThird: true)
        case .fullScreen:
            setLowerThird(false)
            showSlidesOnProgram()
        }
    }
    
    public func setLowerThird(_ active: Bool) {
        if let idx = overlays.firstIndex(where: { $0.placement == .lowerThird }) {
            overlays[idx].isActive = active
        }
    }
    
    public func projectScriptureFullScreen(_ verse: ScriptureVerse) {
        projectScriptureFullScreen([verse])
    }
    
    /// Puts scripture live on the slides input, starting at `startIndex`; the arrow keys
    /// then step through the remaining verses.
    public func projectScriptureFullScreen(_ verses: [ScriptureVerse], startIndex: Int = 0) {
        fusion.presentQuickScripture(verses: verses, startIndex: startIndex)
        setLowerThird(false)
        showSlidesOnProgram()
    }
    
    public func projectScripturePreview(_ verse: ScriptureVerse) {
        projectScripturePreview([verse])
    }
    
    /// Cues scripture in the presentation Preview without changing what is live.
    public func projectScripturePreview(_ verses: [ScriptureVerse], startIndex: Int = 0) {
        guard let item = ScheduleItem.scripture(verses) else { return }
        fusion.cueSlide(item: item, slideIndex: max(0, min(startIndex, item.slides.count - 1)))
    }
    
    /// Takes whatever is cued in Preview live. Scripture follows the Full Screen / Lower Third
    /// choice; everything else (flyers, songs, slides) goes full screen.
    public func takeCued() {
        guard let cued = fusion.cuedItem else { return }
        let asLowerThird = cued.type == .scripture
            && UserDefaults.standard.string(forKey: "scriptureSendMode") == ScriptureSendMode.lowerThird.rawValue
        fusion.goLive()
        if asLowerThird {
            if programInput?.type == .presentation {
                returnToVideo(keepLowerThird: true)
            } else {
                setLowerThird(true)
            }
        } else {
            setLowerThird(false)
            showSlidesOnProgram()
        }
    }
    
    /// Cuts the slides input to Program, remembering the prior video/camera input so the
    /// operator can return to video in one click from the Presentation tab.
    public func showSlidesOnProgram() {
        // Remember what's live so returning to video is one click; don't clobber cued preview.
        let prevPreviewId = previewInput?.id
        if let current = programInput, current.type != .presentation {
            lastVideoProgramInputId = current.id
        }
        if let pIndex = inputs.firstIndex(where: { $0.type == .presentation }) {
            selectProgramInput(pIndex + 1)
        } else {
            addInput(VideoInput(channelIndex: inputs.count + 1, name: "Slides", type: .presentation))
            selectProgramInput(inputs.count)
        }
        // Never leave Preview sitting on the slides input we just took; restore what was cued.
        if previewInput?.type == .presentation || previewInputIndex == programInputIndex {
            if let pid = prevPreviewId, pid != programInput?.id,
               let idx = inputs.firstIndex(where: { $0.id == pid && $0.type != .presentation }) {
                previewInputIndex = idx + 1
            } else if let vid = returnVideoInput {
                previewInputIndex = vid.channelIndex
            }
        }
    }
    
    public func projectSlideFullScreen(item: ScheduleItem, slideIndex: Int) {
        fusion.selectSlide(item: item, slideIndex: slideIndex)
        showSlidesOnProgram()
    }
    
    public func projectSlideLowerThird(item: ScheduleItem, slideIndex: Int) {
        fusion.selectSlide(item: item, slideIndex: slideIndex)
        if programInput?.type == .presentation {
            returnToVideo(keepLowerThird: true)
        } else {
            setLowerThird(true)
        }
    }
    
    public func selectProgramInput(_ index: Int) {
        guard index >= 1 && index <= inputs.count else { return }
        if let current = programInput, current.type != .presentation, inputs[index - 1].type == .presentation {
            lastVideoProgramInputId = current.id
        } else if inputs[index - 1].type != .presentation {
            lastVideoProgramInputId = inputs[index - 1].id
        }
        programInputIndex = index
        audio.handleAudioFollowVideo(programInputID: programInput?.id)
    }
    
    public func selectPreviewInput(_ index: Int) {
        guard index >= 1 && index <= inputs.count, index != previewInputIndex, !isLockedByTransition() else { return }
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

public enum StudioTab: Int {
    case switcher = 0
    case presentation = 1
    case stage = 2
    case settings = 3
}

/// A transient message for the operator, shown in the bottom status bar.
public struct OperatorNotice: Equatable, Sendable {
    public var message: String
    public var undoAvailable: Bool
    
    public init(message: String, undoAvailable: Bool = false) {
        self.message = message
        self.undoAvailable = undoAvailable
    }
}

/// What `removeInput` took out, so ⌘Z can restore the exact bus state.
public struct RemovedInputSnapshot: Sendable {
    public let input: VideoInput
    public let index: Int
    public let wasProgram: Bool
    public let wasPreview: Bool
    public let at: Date
}

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case check = "Service Check"
    case general = "General"
    case audio = "Audio"
    case video = "Video Quality"
    case ndi = "NDI"
    case displays = "Screens"
    case streaming = "Streaming"
    case recording = "Recording"
    case themes = "Slide Themes"
    case library = "Songs & Files"
    case remote = "Remote Control"

    public var id: String { rawValue }

    /// The sidebar, in the order a service is set up.
    static let groups: [(title: String?, sections: [SettingsSection])] = [
        (nil, [.check, .general]),
        ("Sound and picture", [.audio, .video, .ndi]),
        ("Where it goes", [.displays, .streaming, .recording]),
        ("Slides", [.themes, .library]),
        ("Other devices", [.remote])
    ]

    public var icon: String {
        switch self {
        case .check: return "checklist"
        case .general: return "gearshape"
        case .audio: return "speaker.wave.2"
        case .video: return "film"
        case .ndi: return "network"
        case .displays: return "display.2"
        case .streaming: return "antenna.radiowaves.left.and.right"
        case .recording: return "record.circle"
        case .themes: return "paintpalette"
        case .library: return "books.vertical"
        case .remote: return "iphone"
        }
    }

    var summary: String {
        switch self {
        case .check: return "What's ready for the service, and what still needs you."
        case .general: return "How AetherCast looks and behaves on this Mac."
        case .audio: return "The sound that goes to your stream and recording."
        case .video: return "Picture size and quality for streaming and recording."
        case .ndi: return "Cameras and video over your network, including NDI|HX cameras."
        case .displays: return "The projector and the stage screen."
        case .streaming: return "Where your live stream goes."
        case .recording: return "Where recordings are saved."
        case .themes: return "The logo, and the normal look of your slides."
        case .library: return "Share songs between computers, and move services between them."
        case .remote: return "Control the service from a phone, Stream Deck or another computer."
        }
    }
}
