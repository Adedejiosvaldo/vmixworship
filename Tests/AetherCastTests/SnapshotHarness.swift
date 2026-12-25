import SwiftUI
import AppKit
import Testing

@testable import AetherCast

/// Draws as the active window, which is how the operator sees it. Some controls change
/// colour then, so an inactive snapshot can hide unreadable text.
final class ActiveWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

/// Renders the app's key surfaces via an in-process NSHostingView + cacheDisplay
/// so AppKit-backed controls (ScrollView, HSplitView, Menu, TextField) render
/// accurately without needing macOS Screen Recording permission.
@MainActor
func renderSnapshot(_ name: String, width: CGFloat = 1440, height: CGFloat = 900, titled: Bool = false, @ViewBuilder content: () -> some View) throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-snapshots", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    let scheme = AppTheme.current.colorScheme
    let appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
    let rootView = content()
        .frame(width: width, height: height)
        .tint(BroadcastColors.controlTint)
        .controlSize(TextSize.current == .standard ? .regular : .large)
        .preferredColorScheme(scheme)
        .environment(\.colorScheme, scheme)
        .environment(\.controlActiveState, .key)

    let hosting = NSHostingView(rootView: rootView)
    hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
    hosting.appearance = appearance
    hosting.sceneBridgingOptions = [.toolbars, .title]

    let window = ActiveWindow(
        contentRect: NSRect(x: -10000, y: -10000, width: width, height: height),
        styleMask: titled ? [.titled, .closable, .miniaturizable, .resizable] : [.borderless],
        backing: .buffered,
        defer: false
    )
    window.appearance = appearance
    if titled { window.titleVisibility = .hidden } // as in the app: the title is a toolbar menu
    window.contentView = hosting
    window.displayIfNeeded()
    hosting.layoutSubtreeIfNeeded()

    // Let onAppear / @State initializers settle one run-loop turn.
    RunLoop.main.run(until: Date().addingTimeInterval(0.08))
    hosting.layoutSubtreeIfNeeded()

    // Titled windows: capture the whole frame so the title bar and toolbar are included.
    let target: NSView = titled ? (window.contentView?.superview ?? hosting) : hosting
    target.layoutSubtreeIfNeeded()
    guard let rep = target.bitmapImageRepForCachingDisplay(in: target.bounds) else {
        Issue.record("Could not allocate bitmap rep for \(name)")
        return
    }
    target.cacheDisplay(in: target.bounds, to: rep)

    guard let png = rep.representation(using: .png, properties: [:]) else {
        Issue.record("Could not encode PNG for \(name)")
        return
    }
    try png.write(to: dir.appendingPathComponent("snap-\(name).png"))
    window.orderOut(nil)
}

@Test("Snapshot harness renders the key studio surfaces for visual review")
@MainActor
func testSnapshotHarness() throws {
    let state = AppState.shared

    state.inputs = [
        VideoInput(channelIndex: 1, name: "Cam 1 (Pulpit)", type: .motionLoop, motionSeed: 0),
        VideoInput(channelIndex: 2, name: "Cam 2 (Worship)", type: .motionLoop, motionSeed: 3),
        VideoInput(channelIndex: 3, name: "Screen / Keynote", type: .presentation),
        VideoInput(channelIndex: 4, name: "Countdown", type: .countdown, motionSeed: 5),
        VideoInput(channelIndex: 5, name: "SMPTE Bars", type: .colorBars)
    ]
    state.programInputIndex = 1
    state.previewInputIndex = 2
    state.isStageDisplayEnabled = true
    state.fusion.buildDefaultSchedule()
    if let first = state.fusion.schedule.first {
        state.fusion.cueSlide(item: first, slideIndex: 0)
    }
    if state.fusion.schedule.count > 1 {
        state.fusion.selectSlide(item: state.fusion.schedule[1], slideIndex: 0)
    }

    state.activeStudioTab = StudioTab.switcher.rawValue
    try renderSnapshot("switcher") { MainStudioView(appState: state) }

    state.activeStudioTab = StudioTab.presentation.rawValue
    try renderSnapshot("presentation") { MainStudioView(appState: state) }

    state.activeStudioTab = StudioTab.settings.rawValue
    try renderSnapshot("settings") { MainStudioView(appState: state) }

    for section in SettingsSection.allCases {
        state.settingsSection = section
        for theme in [AppTheme.dark, .light] {
            AppTheme.apply(theme)
            try renderSnapshot("settings-\(section)-\(theme.rawValue)", height: 1100) { MainStudioView(appState: state) }
        }
    }
    AppTheme.apply(.sanctuary)
    // Projecting, and the projector unplugged.
    let routing = OutputRoutingManager.shared
    state.settingsSection = .displays
    AppTheme.apply(.dark)
    routing.fohOutput = .showing("GoStream")
    try renderSnapshot("projecting", titled: true) { MainStudioView(appState: state) }
    routing.fohOutput = .disconnected("GoStream")
    try renderSnapshot("projector-lost", width: 1024, height: 680, titled: true) { MainStudioView(appState: state) }
    routing.fohOutput = .off
    AppTheme.apply(.sanctuary)
    state.settingsSection = .audio
    try renderSnapshot("settings-small", width: 1024, height: 680) { MainStudioView(appState: state) }

    for tab in [PresentationWorkspaceView.ResourceTab.songs, .media, .flyers] {
        try renderSnapshot("library-\(tab.rawValue.lowercased())", width: 820, height: 640) {
            ResourceDock(appState: state, selectedTab: .constant(tab))
        }
    }

    func renderInputSheets(_ suffix: String) throws {
        try renderSnapshot("add-input\(suffix)", width: 920, height: 660) { AddInputSheet(appState: state) }
        try renderSnapshot("input-settings\(suffix)", width: 920, height: 620) {
            InputSettingsSheet(input: .constant(state.inputs[0]), appState: state)
        }
    }
    try renderInputSheets("")
    for theme in [AppTheme.dark, .light] {
        AppTheme.apply(theme)
        try renderInputSheets("-\(theme.rawValue)")
    }
    AppTheme.apply(.sanctuary)

    try renderSnapshot("item-editor", width: 1080, height: 740) {
        ScheduleItemEditor(fusion: state.fusion, target: .new)
    }
    if let song = state.fusion.schedule.first(where: { $0.type == .song }) {
        try renderSnapshot("item-editor-song", width: 1080, height: 740) {
            ScheduleItemEditor(fusion: state.fusion, target: .edit(song))
        }
    }
    // Text formatting: each alignment and position, a big size, and the editor with custom text.
    let body = "Amazing grace, how sweet the sound\nThat saved a wretch like me"
    let styles: [SlideTextStyle] = [
        .standard,
        SlideTextStyle(fontName: "Georgia", sizeScale: 1.4, horizontal: .left, vertical: .top),
        SlideTextStyle(fontName: "Futura", sizeScale: 1, isBold: false, horizontal: .right, vertical: .bottom),
        SlideTextStyle(sizeScale: 2.5, horizontal: .left),
        SlideTextStyle(sizeScale: 0.5, vertical: .top),
        SlideTextStyle(fontName: "Avenir Next", sizeScale: 2, vertical: .bottom)
    ]
    try renderSnapshot("text-styles", width: 1200, height: 460) {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(390)), count: 3)) {
            ForEach(Array(styles.enumerated()), id: \.offset) { i, style in
                SlideCanvas(slide: PresentationSlide(title: "", bodyText: body, headerText: i == 1 ? "Verse 1" : nil,
                                                     footerText: i == 2 ? "John Newton" : nil, textStyle: style), itemType: .song)
                    .aspectRatio(16/9, contentMode: .fit)
            }
        }
    }
    let styled = ScheduleItem(title: "Amazing Grace", subtitle: "", type: .song, slides: [
        PresentationSlide(title: "Verse 1", bodyText: body, textStyle: styles[1]),
        PresentationSlide(title: "Verse 2", bodyText: body, textStyle: styles[1])
    ])
    var mixed = styled
    mixed.slides[1].textStyle = styles[2]
    for theme in [AppTheme.dark, .light] {
        AppTheme.apply(theme)
        try renderSnapshot("item-editor-styled-\(theme.rawValue)", width: 1080, height: 740) {
            ScheduleItemEditor(fusion: state.fusion, target: .edit(styled))
        }
    }
    AppTheme.apply(.dark)
    try renderSnapshot("item-editor-mixed", width: 1080, height: 740) {
        ScheduleItemEditor(fusion: state.fusion, target: .edit(mixed))
    }
    AppTheme.apply(.sanctuary)

    let saved = state.fusion.schedule
    state.fusion.schedule = []
    try renderSnapshot("schedule-empty", width: 300, height: 640) {
        ScheduleColumn(appState: state, fusion: state.fusion, editorTarget: .constant(nil))
    }
    state.fusion.schedule = saved

    // Whole window with the native toolbar, in each theme.
    state.activeStudioTab = StudioTab.presentation.rawValue
    for theme in AppTheme.allCases {
        AppTheme.apply(theme)
        try renderSnapshot("window-\(theme.rawValue)", titled: true) { MainStudioView(appState: state) }
    }
    try renderSnapshot("signature-themes", width: 1600, height: 1820) {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(Artwork.Design.allCases) { design in
                ThemeSample(theme: PresentationTheme(background: .artwork(Artwork(design, seed: 7)), textStyle: design.textStyle))
            }
        }
    }
    for theme in [AppTheme.dark, .light] {
        AppTheme.apply(theme)
        try renderSnapshot("theme-settings-\(theme.rawValue)", width: 900, height: 1500) {
            VStack(alignment: .leading, spacing: 18) { ThemeSettings(themes: .shared, media: .shared) }.padding(20)
                .background(BroadcastColors.canvasBg)
        }
    }

    // Phase 1 checks: the stage screen alone, and streaming with two destinations.
    try renderSnapshot("stage-output", width: 1280, height: 720) { StageDisplayView(appState: state, isOutput: true) }
    let savedDestinations = state.broadcast.destinations
    state.broadcast.destinations = [
        StreamDestination(name: "YouTube", platform: .youtube, streamKey: "abcd-1234"),
        StreamDestination(name: "Facebook", platform: .facebook, streamKey: ""),
        StreamDestination(name: "Studio SRT", platform: .customRTMP, serverURL: "srt://192.168.1.40:9000?streamid=church")
    ]
    state.settingsSection = .streaming
    state.activeStudioTab = StudioTab.settings.rawValue
    AppTheme.apply(.dark)
    try renderSnapshot("settings-streaming-destinations", height: 1100) { MainStudioView(appState: state) }
    state.broadcast.destinations = savedDestinations
    AppTheme.apply(.sanctuary)

    // Phase 2 checks: heard verses on the Bible page, and captions on Program.
    let finder = VerseFinder.shared
    finder.isListening = true
    finder.isFollowing = true
    finder.heard("turn with me to first Corinthians thirteen verses four to seven")
    finder.heard("and also John chapter three verse sixteen, for God so loved the world")
    finder.captionsOnAir = true
    AppTheme.apply(.dark)
    state.activeStudioTab = StudioTab.presentation.rawValue
    try renderSnapshot("verse-finder") { MainStudioView(appState: state) }
    state.activeStudioTab = StudioTab.switcher.rawValue
    try renderSnapshot("captions") { MainStudioView(appState: state) }
    finder.captionsOnAir = false
    finder.clearSuggestions()
    finder.isListening = false
    finder.isFollowing = false
    AppTheme.apply(.sanctuary)

    // Phase 4 checks: a two-language slide, the item editor's loop and countdown, the stinger key.
    try renderSnapshot("two-languages", width: 1280, height: 720) {
        SlideCanvas(slide: PresentationSlide(title: "Verse 1", bodyText: "Amazing grace, how sweet the sound\nThat saved a wretch like me\n//\nOore ofe, bi ohun re ti dun to\nTo gba eni bi emi la"), itemType: .song)
    }
    var notices = ScheduleItem(title: "Notices", subtitle: "", type: .media, slides: [
        PresentationSlide(title: "Slide 1", bodyText: "Welcome"), PresentationSlide(title: "Slide 2", bodyText: "Picnic next week")])
    notices.autoAdvanceSeconds = 8
    try renderSnapshot("item-editor-loop", width: 1080, height: 740) { ScheduleItemEditor(fusion: state.fusion, target: .edit(notices)) }
    let countdown = ScheduleItem(title: "Countdown to 10:00", subtitle: "Countdown", type: .countdown,
                                 slides: [PresentationSlide(title: "Countdown", bodyText: "Service starts soon", countdownToMinute: 600)])
    try renderSnapshot("item-editor-countdown", width: 1080, height: 740) { ScheduleItemEditor(fusion: state.fusion, target: .edit(countdown)) }

    // Phase 7 checks: a QR graphic over a frame, and camera controls.
    AppTheme.apply(.dark)
    var qr = Graphic.newQR()
    qr.kind = .qr(link: "https://example.church/give", caption: "Scan to give")
    qr.isOnAir = true
    try renderSnapshot("qr-graphic", width: 960, height: 540) {
        GraphicsLayer(graphics: [qr]).frame(width: 960, height: 540).background(Color(white: 0.25))
    }
    let camID = UUID()
    PTZControl.shared.setAddress(PTZAddress(host: "192.168.1.60"), for: camID)
    try renderSnapshot("ptz-controls", width: 400, height: 420) {
        PTZSection(inputID: camID, isLive: true).padding(20).frame(width: 380).background(BroadcastColors.canvasBg)
    }
    PTZControl.shared.setAddress(nil, for: camID)
    AppTheme.apply(.sanctuary)

    // Phase 5 checks: tone controls, and a channel set to Speech.
    AppTheme.apply(.dark)
    try renderSnapshot("tone-controls", width: 340, height: 340) {
        ToneControls(name: "Pulpit mic", settings: .constant(.speech)).padding(16).background(BroadcastColors.panelBg)
    }
    var custom = ChannelProcessing.off
    custom.compressor = true
    try renderSnapshot("tone-controls-custom", width: 340, height: 340) {
        ToneControls(name: "MacBook Pro Microphone", settings: .constant(custom)).padding(16).background(BroadcastColors.panelBg)
    }
    if let first = state.audio.channels.first {
        let saved = state.audio.processing(for: first.source)
        state.audio.setProcessing(.speech, for: first.source)
        state.activeStudioTab = StudioTab.switcher.rawValue
        try renderSnapshot("switcher-tone") { MainStudioView(appState: state) }
        state.audio.setProcessing(saved, for: first.source)
    }
    AppTheme.apply(.sanctuary)

    // Presentation bar: everything on, faded to black, slides on Program, and a running timer.
    for theme in [AppTheme.dark, .light] {
        AppTheme.apply(theme)
        state.fusion.isBlackout = true
        state.fusion.isTextCleared = true
        state.stageTimer.isRunning = true
        try renderSnapshot("bar-on-\(theme.rawValue)") { MainStudioView(appState: state) }
        try renderSnapshot("bar-on-small-\(theme.rawValue)", width: 1024, height: 680) { MainStudioView(appState: state) }
        state.fusion.isBlackout = false
        state.fusion.isTextCleared = false
        state.stageTimer.isRunning = false
        state.isFTB = true
        try renderSnapshot("bar-ftb-\(theme.rawValue)") { MainStudioView(appState: state) }
        state.isFTB = false
        state.programInputIndex = 3
        try renderSnapshot("bar-slides-\(theme.rawValue)") { MainStudioView(appState: state) }
        state.programInputIndex = 1
    }
    state.activeStudioTab = StudioTab.switcher.rawValue
    for theme in AppTheme.allCases {
        AppTheme.apply(theme)
        try renderSnapshot("switcher-\(theme.rawValue)") { MainStudioView(appState: state) }
    }
    AppTheme.apply(.sanctuary)
    try renderSnapshot("switcher-small", width: 1024, height: 680) { MainStudioView(appState: state) }

    // Few inputs, with a video in Preview: tiles grow, transport and sound controls show.
    let allInputs = state.inputs
    state.inputs = [allInputs[0], VideoInput(channelIndex: 2, name: "Welcome Video", type: .videoFile)]
    AppTheme.apply(.dark)
    try renderSnapshot("switcher-few", width: 1728, height: 1050) { MainStudioView(appState: state) }
    try renderSnapshot("switcher-few-small", width: 1024, height: 680) { MainStudioView(appState: state) }
    state.inputs = allInputs

    // A busy moment: transition half way, FTB, overlays on air, a graphic, a mute, 14 inputs with long names.
    let calm = (state.overlays, state.graphics, state.audio.isMasterMuted)
    state.inputs = allInputs + (6...14).map { VideoInput(channelIndex: $0, name: "Balcony Wide Camera \($0)", type: .colorBars) }
    state.assignPictureInPicture(inputId: state.inputs[2].id)
    state.togglePictureInPicture(inputId: state.inputs[2].id)
    var strap = Graphic.newLowerThird()
    strap.autoOffSeconds = nil
    strap.isOnAir = true
    state.graphics = [strap]
    state.audio.isMasterMuted = true
    state.isFTB = true
    state.tBarPosition = 0.5
    try renderSnapshot("switcher-busy", width: 1728, height: 1050) { MainStudioView(appState: state) }
    try renderSnapshot("switcher-busy-small", width: 1024, height: 680) { MainStudioView(appState: state) }
    state.tBarPosition = 0
    state.isFTB = false
    (state.overlays, state.graphics, state.audio.isMasterMuted) = calm
    AppTheme.apply(.sanctuary)
    state.inputs = allInputs
}


@Test("Glyph specimen renders the custom icon set")
@MainActor
func testGlyphSpecimen() throws {
    try renderSnapshot("glyphs", width: 1000, height: 260) {
        VStack(alignment: .leading, spacing: 22) {
            ForEach([14.0, 20.0, 32.0], id: \.self) { size in
                HStack(spacing: 22) {
                    ForEach(AetherGlyph.allCases, id: \.self) { g in
                        AetherIcon(g, size: size).foregroundColor(BroadcastColors.textPrimary)
                    }
                }
            }
            HStack(spacing: 22) {
                ForEach(AetherGlyph.allCases, id: \.self) { g in
                    Text(g.rawValue).font(.system(size: 8)).frame(width: 32).foregroundColor(BroadcastColors.textMuted)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(BroadcastColors.canvasBg)
    }
}
