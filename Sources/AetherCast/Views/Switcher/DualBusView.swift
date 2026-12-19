import SwiftUI
import AVFoundation

/// Preview and Program, side by side, as large as the window allows.
public struct DualBusView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var broadcast = BroadcastEngine.shared

    public init(appState: AppState) {
        self.appState = appState
    }

    static let headerHeight: CGFloat = 34
    static let inset: CGFloat = 8

    public var body: some View {
        HStack(spacing: 0) {
            monitor(bus: "PRV", input: appState.previewInput, fill: Console.green, line: Console.greenLine, isLive: false) {
                ZStack {
                    Color.black
                    if let preview = appState.previewInput {
                        InputRendererView(input: preview, appState: appState, isProgramBus: false)
                    }
                }
            }

            TransitionColumn(appState: appState)
                .frame(width: TransitionColumn.width)

            monitor(bus: "PGM", input: appState.programInput, fill: Console.red, line: Console.redLine, isLive: true) {
                ProgramOutputView(appState: appState)
            }
        }
        .consolePlate()
    }

    private func monitor<Picture: View>(bus: String, input: VideoInput?, fill: Color, line: Color, isLive: Bool,
                                        @ViewBuilder picture: () -> Picture) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TallyBadge(text: input.map { "\($0.channelIndex) \(bus)" } ?? bus, color: fill)
                    .accessibilityLabel(isLive ? "Program" : "Preview")
                Text(input?.name ?? "No input")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(input == nil ? Console.textDim : Console.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let input, input.type == .videoFile, !(isLive && appState.isFTB) {
                    VideoTransport(appState: appState, input: input, isLive: isLive)
                } else if isLive {
                    outputStatus
                }
            }
            .frame(height: Self.headerHeight)

            picture()
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Console.corner))
                .overlay(RoundedRectangle(cornerRadius: Console.corner).strokeBorder(line, lineWidth: 2))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, Self.inset)
        .padding(.bottom, Self.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The real output: black, on air, recording, and its true size and frame rate.
    private var outputStatus: some View {
        HStack(spacing: 8) {
            if appState.isFTB { Text("FADED TO BLACK").foregroundColor(Console.amberLine) }
            if broadcast.isStreaming { Text("ON AIR").foregroundColor(Console.redLine) }
            if broadcast.isRecording { Text("REC").foregroundColor(Console.redLine) }
            Text(verbatim: "\(Int(broadcast.selectedResolution.height))p\(broadcast.targetFps)")
                .monospacedDigit()
                .foregroundColor(Console.textDim)
        }
        .font(.system(size: 12, weight: .semibold))
        .lineLimit(1)
        .fixedSize()
    }
}

/// Play, restart, repeat and position for a video. Only Preview can be scrubbed, so a
/// stray drag can't jump the live picture; Program shows the time left instead.
private struct VideoTransport: View {
    @ObservedObject var appState: AppState
    let input: VideoInput
    let isLive: Bool
    @State private var scrub: Double?

    private var engine: VideoPlayerEngine { .shared }

    private func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let status = engine.status(for: input.id)
            HStack(spacing: 4) {
                key("backward.end.fill", "Back to the start") { engine.seek(input.id, to: 0) }
                key(status.isPlaying ? "pause.fill" : "play.fill", status.isPlaying ? "Pause" : "Play") {
                    engine.togglePlay(input.id)
                }
                key("repeat", input.isLooping ? "Repeat is on" : "Repeat is off",
                    lit: input.isLooping ? Console.selected : nil) { appState.toggleLooping(input.id) }
                if !isLive {
                    ConsoleScrubber(position: status.time, duration: status.duration, scrub: $scrub) {
                        engine.seek(input.id, to: $0)
                    }
                    .frame(minWidth: 50, maxWidth: 160)
                }
                Text(isLive ? "−\(clock(status.remaining))" : "\(clock(scrub ?? status.time)) / \(clock(status.duration))")
                    .monospacedDigit()
                    .font(.system(size: isLive ? 14 : 12, weight: .semibold))
                    .foregroundColor(isLive && !input.isLooping && status.remaining < 10 && status.duration > 0
                                     ? Console.amberLine : Console.text)
                    .fixedSize()
                    .help(isLive ? "Time left" : "Position and length")
            }
        }
    }

    private func key(_ symbol: String, _ help: String, lit: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 12) }
            .buttonStyle(.consoleKey(lit: lit, height: 22))
            .help(help)
            .accessibilityLabel(help)
    }
}

/// Between the pictures: choose a style and rate, then Cut or Auto, the fader, and FTB.
/// Style keys only select. Nothing changes on Program until Cut, Auto or the fader.
struct TransitionColumn: View {
    static let width: CGFloat = 144

    @ObservedObject var appState: AppState

    private static let styles: [(type: TransitionType, name: String)] = [
        (.fade, "MIX"), (.slideLeft, "SLIDE"), (.wipeLeft, "WIPE L"), (.wipeRight, "WIPE R"), (.zoom, "ZOOM")
    ]

    private var rates: [Double] {
        let standard: [Double] = [250, 500, 750, 1000, 1500, 2000]
        let current = appState.transition.durationMs
        return standard.contains(current) ? standard : (standard + [current]).sorted()
    }

    private func seconds(_ ms: Double) -> String { "\((ms / 1000).formatted()) s" }

    var body: some View {
        let isAuto = appState.transition.isAutoRunning
        let isReady = appState.previewInput != nil

        GeometryReader { geo in
            // Keys grow a little with the window; the fader stays short.
            let unit = min(34, max(24, geo.size.height / 14))
            VStack(spacing: 0) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible())], spacing: 4) {
                    ForEach(Self.styles, id: \.type) { style in
                        let isOn = appState.transition.type == style.type
                        Button(style.name) { appState.transition.type = style.type }
                            .buttonStyle(.consoleKey(lit: isOn ? Console.selected : nil, height: unit, fillsWidth: true))
                            .help("Use \(style.name.capitalized) for Auto and the T-bar")
                            .accessibilityLabel(style.name.capitalized)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                    let stingerOn = appState.transition.type == .stinger
                    Button("STINGER") {
                        if StingerClip.shared.isReady { appState.transition.type = .stinger }
                        else { Task { await StingerClip.chooseWithPanel() } }
                    }
                    .buttonStyle(.consoleKey(lit: stingerOn ? Console.selected : nil, height: unit, fillsWidth: true))
                    .help(StingerClip.shared.url.map { "Stinger: \($0.lastPathComponent). Right-click to change it." }
                          ?? "Choose a stinger video to play over the change")
                    .contextMenu {
                        Button("Choose Stinger Video…") { Task { await StingerClip.chooseWithPanel() } }
                        if StingerClip.shared.isReady { Button("Remove Stinger") { StingerClip.forget() } }
                    }
                    .accessibilityLabel("Stinger")
                    .accessibilityAddTraits(stingerOn ? .isSelected : [])
                    Menu {
                        Picker("Rate", selection: $appState.transition.durationMs) {
                            ForEach(rates, id: \.self) { Text(seconds($0)).tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        MenuLegend(title: seconds(appState.transition.durationMs))
                    }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .buttonStyle(.consoleKey(height: unit, fillsWidth: true))
                    .help("How long Auto takes")
                }
                // Never swap the effect halfway through a fade the audience is watching.
                .disabled(isAuto || appState.tBarPosition > 0)

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    Button("CUT") { appState.performCut() }
                        .buttonStyle(.consoleKey(height: unit * 1.8, fillsWidth: true, fontSize: 14, isPrimary: true))
                        .disabled(!isReady)
                        .help("Swap Preview and Program right away (Space)")
                        .accessibilityLabel("Cut")
                    Button("AUTO") { appState.performAutoTransition() }
                        .buttonStyle(.consoleKey(lit: isAuto ? Console.amber : nil, height: unit * 1.8, fillsWidth: true, fontSize: 14, isPrimary: true))
                        .disabled(isAuto || !isReady)
                        .help("Bring Preview in with the chosen style (⌘F)")
                        .accessibilityLabel("Auto")
                }

                TBarSlider(progress: $appState.tBarPosition) { appState.performCut() }
                    .frame(minHeight: 72, maxHeight: 150)
                    .padding(.top, 10)
                    .disabled(isAuto || !isReady)
                    .help("Pull down to bring Preview in by hand")

                Spacer(minLength: 10)

                // On its own at the bottom, away from everything pressed every minute.
                Button("FTB") { withAnimation(.easeInOut(duration: 0.25)) { appState.isFTB.toggle() } }
                    .buttonStyle(.consoleKey(lit: appState.isFTB ? Console.red : nil, height: unit * 1.3, fillsWidth: true, fontSize: 14))
                    .help(appState.isFTB ? "Bring the picture back for your audience (⇧⌘B)"
                                         : "Fade to black for your audience. You still see the picture. (⇧⌘B)")
                    .accessibilityLabel(appState.isFTB ? "Bring picture back from black" : "Fade to black")
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// The operator's view of the program bus: program input, transition and overlays.
/// During fade to black it keeps the picture, with a clear label, so the operator can
/// line up what comes next. The stream, recording and projector draw their own black.
public struct ProgramOutputView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        ZStack {
            Color.black
            
            GeometryReader { geo in
                let p = appState.tBarPosition
                let transType = appState.transition.type
                
                ZStack {
                    // Under: Current Program Feed
                    if let pgm = appState.programInput {
                        InputRendererView(input: pgm, appState: appState, isProgramBus: true)
                            .offset(x: transType == .slideLeft ? -geo.size.width * p : 0)
                            .scaleEffect(transType == .zoom ? max(0.7, 1.0 - 0.3 * p) : 1.0)
                            .opacity(transType == .fade ? (1.0 - p * 0.4) : 1.0)
                    }
                    
                    // Over: Incoming Preview Feed with real broadcast transition shaders
                    if p > 0.0, let prv = appState.previewInput {
                        Group {
                            switch transType {
                            case .cut:
                                if p >= 0.5 {
                                    InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                }
                            case .fade:
                                InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                    .opacity(p)
                            case .wipeLeft:
                                InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                    .clipShape(WipeClipShape(progress: p, fromLeft: false))
                            case .wipeRight:
                                InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                    .clipShape(WipeClipShape(progress: p, fromLeft: true))
                            case .slideLeft:
                                InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                    .offset(x: geo.size.width * (1.0 - p))
                            case .zoom:
                                InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                    .scaleEffect(0.3 + 0.7 * p)
                                    .opacity(p)
                            case .stinger where StingerClip.shared.isReady:
                                // The clip, over whichever picture is showing at this point.
                                ZStack {
                                    if p >= StingerClip.shared.cutPoint {
                                        InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                    }
                                    if let frame = StingerClip.shared.frame(at: p) {
                                        Image(decorative: frame, scale: 1).resizable()
                                    }
                                }
                            case .stinger:
                                ZStack {
                                    InputRendererView(input: prv, appState: appState, isProgramBus: false)
                                        .clipShape(WipeClipShape(progress: p, fromLeft: true))
                                    
                                    // Glowing broadcast slash chevron passing across screen
                                    Rectangle()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color.white, Color.white.opacity(0.6)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .frame(width: 8)
                                        .offset(x: -geo.size.width * 0.5 + geo.size.width * p)
                                        .shadow(color: Color.white.opacity(0.6), radius: 8)
                                }
                            }
                        }
                    }
                }
            }
            
            // Overlays rendered directly over Program
            ForEach(appState.overlays) { overlay in
                if overlay.isActive {
                    OverlayRenderLayer(overlay: overlay, appState: appState)
                }
            }
            
            GraphicsLayer(graphics: appState.graphics)
            CaptionLayer(finder: VerseFinder.shared, avoidsLowerThird: appState.isLowerThirdOnAir)
            
            if appState.isFTB {
                // Top left: clear of lower thirds, name straps and picture-in-picture.
                Text("Audience sees black")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundColor(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Console.amber)
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// Geometric Horizontal Wipe Clipping Shape
public struct WipeClipShape: Shape {
    public var progress: Double // 0.0 to 1.0
    public var fromLeft: Bool
    
    public var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let p = max(0.0, min(1.0, progress))
        if fromLeft {
            let width = rect.width * p
            path.addRect(CGRect(x: 0, y: 0, width: width, height: rect.height))
        } else {
            let width = rect.width * p
            path.addRect(CGRect(x: rect.width - width, y: 0, width: width, height: rect.height))
        }
        return path
    }
}

// Subview that renders any video input type (Real Camera, Real Video, or Motion Background)
public struct InputRendererView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    @ObservedObject private var hub = LiveSourceHub.shared
    public var isProgramBus: Bool
    @Environment(\.isOffscreenRender) private var isOffscreenRender
    
    public var body: some View {
        GeometryReader { geo in
            ZStack {
                switch input.type {
                case .camera, .screen, .ndi:
                    if let source = hub.source(for: input) {
                        FrameSourceView(source: source, fill: input.aspectRatioMode == .fill)
                    } else {
                        SourceUnavailableView(message: unavailableMessage)
                    }
                    
                case .videoFile:
                    if isOffscreenRender {
                        // Player layers can't be captured off-screen; draw the current decoded frame instead.
                        if let frame = VideoPlayerEngine.shared.currentFrame(for: input.id, url: input.fileURL) {
                            Image(decorative: frame, scale: 1.0, orientation: .up)
                                .resizable()
                                .aspectRatio(contentMode: input.aspectRatioMode == .fill ? .fill : .fit)
                        } else {
                            Color.black
                        }
                    } else if let url = input.fileURL, let player = VideoPlayerEngine.shared.player(for: input.id, url: url) {
                        VideoFilePlayerRepresentable(player: player, fill: input.aspectRatioMode == .fill)
                    } else {
                        MotionBackgroundView(pattern: .celestialNebula, animated: true)
                    }
                    
                case .presentation:
                    SlideRendererView(fusion: appState.fusion, destination: .stream)
                    
                case .motionLoop:
                    let pattern = SyntheticPatternType(rawValue: input.motionSeed) ?? .celestialNebula
                    MotionBackgroundView(pattern: pattern, animated: true)
                    
                case .colorBars:
                    SMPTEColorBarsView()
                    
                case .countdown:
                    MotionBackgroundView(pattern: .digitalCountdown, animated: true)
                    
                case .image:
                    if let url = input.fileURL, let image = MediaImageCache.image(at: url) {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: input.aspectRatioMode == .fill ? .fill : .fit)
                    } else {
                        Color.black
                    }
                    
                case .solidColor:
                    Color.black
                    
                case .webUrl:
                    // Web pages can't be drawn off-screen: SwiftUI would send a bright yellow
                    // "unavailable" frame to the stream, so send black instead.
                    if isOffscreenRender {
                        Color.black
                    } else {
                        WebVideoPlayerView(urlString: input.webURLString, isMuted: input.isMuted)
                    }
                }
            }
            .scaleEffect(input.zoom)
            // Pan is stored relative to a 640-pt-wide frame so every monitor and the output match.
            .offset(x: input.panX * geo.size.width / 640, y: input.panY * geo.size.width / 640)
            .brightness(input.brightness)
            .contrast(input.contrast)
            .saturation(input.saturation)
            .clipped()
        }
    }
}

extension InputRendererView {
    fileprivate var unavailableMessage: String {
        switch input.type {
        case .camera:
            switch hub.cameraAccess {
            case .denied, .restricted: return "Camera access is off. Allow it in System Settings → Privacy & Security → Camera."
            case .notDetermined: return "Waiting for camera permission…"
            default: return "No camera found. Connect one or pick another device in the input's settings."
            }
        case .ndi:
            return hub.isNDIAvailable
                ? "Waiting for NDI source \"\(input.deviceID ?? "")\"…"
                : "NDI's free library isn't installed. Get it in Settings → NDI."
        default:
            return hub.screenCaptureError ?? "No display found."
        }
    }
}

/// Shown in place of a live source that can't run (no permission, unplugged device).
struct SourceUnavailableView: View {
    let message: String
    
    var body: some View {
        ZStack {
            Color.black
            Text(message)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(10)
        }
    }
}

// Overlay render layer (lower third, picture-in-picture)
public struct OverlayRenderLayer: View {
    public var overlay: OverlayChannel
    @ObservedObject public var appState: AppState
    
    public var body: some View {
        GeometryReader { geo in
            Group {
                switch overlay.placement {
                case .lowerThird:
                    // When Program is already the full-screen slides, a lower third would just repeat them.
                    if appState.programInput?.type != .presentation {
                        BroadcastLowerThirdView(fusion: appState.fusion)
                            .transition(.asymmetric(
                                insertion: .move(edge: .leading).combined(with: .opacity),
                                removal: .move(edge: .bottom).combined(with: .opacity)
                            ))
                    }
                    
                case .pictureInPicture:
                    VStack {
                        HStack {
                            Spacer()
                            ZStack {
                                Color.black
                                if let input = appState.inputs.first(where: { $0.id == overlay.assignedInputId }) {
                                    InputRendererView(input: input, appState: appState, isProgramBus: true)
                                } else {
                                    Text("Choose a picture-in-picture input")
                                        .font(.system(size: 11))
                                        .foregroundColor(OutputColors.textSecondary)
                                }
                            }
                            .frame(width: geo.size.width * 0.26, height: geo.size.height * 0.26)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(OutputColors.border, lineWidth: 1.5)
                            )
                            .padding(14)
                        }
                        Spacer()
                    }
                    .transition(.scale.combined(with: .opacity))
                    
                case .lowerThirdSide, .topBanner, .splitScreen, .fullScreen:
                    EmptyView()
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: overlay.isActive)
        }
    }
}

/// Broadcast-grade lower third overlay for live lyrics and scripture.
/// Scaled proportionally to frame height so it appears crisp and identical across monitors, stream, and recording.
public struct BroadcastLowerThirdView: View {
    /// Enough for a four-line verse plus wrapping; words are never cut off before that.
    static let maxLines = 6

    /// Smaller text for longer words, so a whole section fits without growing past the lower third.
    static func textScale(for text: String) -> Double {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .reduce(0) { $0 + max(1, Int((Double($1.count) / 58).rounded(.up))) }
        return lines <= 3 ? 1 : max(0.62, 3.4 / Double(lines))
    }

    @ObservedObject public var fusion: FusionEngine
    // Position, size, reference and opacity are set from the Scriptures panel.
    @ObservedObject private var themes = ThemeStore.shared
    
    public init(fusion: FusionEngine) {
        self.fusion = fusion
    }
    
    public var body: some View {
        GeometryReader { geo in
            let style = themes.lowerThird
            let centered = style.position == .center
            let h = geo.size.height * style.size.scale
            let isScripture = fusion.activeItem?.type == .scripture
            let isSong = fusion.activeItem?.type == .song
            
            if !fusion.isTextCleared && !fusion.isBlackout && !fusion.lowerThirdTitle.isEmpty {
                VStack(alignment: centered ? .center : .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    
                    HStack(spacing: 0) {
                        // Left Accent Gradient Bar
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                LinearGradient(
                                    colors: isScripture ?
                                        [Color(red: 1.0, green: 0.82, blue: 0.38), Color(red: 0.90, green: 0.58, blue: 0.12)] :
                                    isSong ?
                                        [Color(red: 0.35, green: 0.78, blue: 1.0), Color(red: 0.15, green: 0.45, blue: 0.95)] :
                                        [Color(red: 0.85, green: 0.45, blue: 0.95), Color(red: 0.55, green: 0.20, blue: 0.85)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: max(3.5, h * 0.009))
                            .shadow(
                                color: (isScripture ? OutputColors.amber : OutputColors.accent).opacity(0.6),
                                radius: 4
                            )
                        
                        // Content Body
                        VStack(alignment: centered ? .center : .leading, spacing: h * 0.007) {
                            // Top Pill Badge (Category icon + passage/stanza)
                            if style.showsReference && !fusion.lowerThirdBadge.isEmpty {
                                HStack(spacing: 4) {
                                    Image(systemName: isScripture ? "book.pages.fill" : (isSong ? "music.note" : "sparkles"))
                                        .font(.system(size: h * 0.02, weight: .bold))
                                    
                                    Text(fusion.lowerThirdBadge.uppercased())
                                        .font(.system(size: h * 0.024, weight: .semibold))
                                        .tracking(h * 0.0015)
                                }
                                .foregroundColor(isScripture ? Color(red: 1.0, green: 0.88, blue: 0.55) : (isSong ? Color(red: 0.7, green: 0.9, blue: 1.0) : .white))
                                .padding(.horizontal, h * 0.015)
                                .padding(.vertical, h * 0.005)
                                .background(
                                    Capsule()
                                        .fill(
                                            (isScripture ? Color(red: 0.85, green: 0.55, blue: 0.15) :
                                             isSong ? Color(red: 0.15, green: 0.45, blue: 0.90) :
                                             Color.white.opacity(0.15)
                                            ).opacity(0.35)
                                        )
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(
                                            (isScripture ? Color(red: 1.0, green: 0.78, blue: 0.35) :
                                             isSong ? Color(red: 0.4, green: 0.75, blue: 1.0) :
                                             Color.white.opacity(0.3)
                                            ).opacity(0.5),
                                            lineWidth: 0.8
                                        )
                                )
                            }
                            
                            // Main Lyric / Scripture Text (Fades smoothly across verse changes)
                            Text(fusion.lowerThirdTitle)
                                .font(.system(size: h * 0.040 * Self.textScale(for: fusion.lowerThirdTitle), weight: .bold))
                                .foregroundColor(.white)
                                .lineSpacing(h * 0.006)
                                .multilineTextAlignment(centered ? .center : .leading)
                                .lineLimit(Self.maxLines)
                                .minimumScaleFactor(0.65)
                                .fixedSize(horizontal: false, vertical: true)
                                .shadow(color: Color.black.opacity(0.9), radius: h * 0.008, x: 0, y: h * 0.002)
                                .id(fusion.lowerThirdTitle)
                                .transition(.opacity.combined(with: .scale(scale: 0.99)))
                            
                            // Subtitle Footer (Song Title / Holy Bible Translation)
                            if style.showsReference && !fusion.lowerThirdSubtitle.isEmpty {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(Color.white.opacity(0.4))
                                        .frame(width: 3, height: 3)
                                    Text(fusion.lowerThirdSubtitle)
                                        .font(.system(size: h * 0.022, weight: .medium))
                                        .foregroundColor(.white.opacity(0.70))
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.horizontal, h * 0.026)
                        .padding(.vertical, h * 0.018)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: geo.size.width * (centered ? 0.82 : 0.76), alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: max(6, h * 0.012))
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.05, green: 0.06, blue: 0.08).opacity(style.opacity),
                                        Color(red: 0.03, green: 0.035, blue: 0.05).opacity(style.opacity * 0.92)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: max(6, h * 0.012)))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(6, h * 0.012))
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.6), radius: h * 0.025, x: 0, y: h * 0.008)
                    .padding(.leading, centered ? 0 : geo.size.width * 0.045)
                    .padding(.bottom, geo.size.height * 0.065)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: centered ? .bottom : .bottomLeading)
                .animation(.easeInOut(duration: 0.22), value: fusion.lowerThirdTitle)
            }
        }
    }
}

/// Live captions from the verse finder's listening, on the stream and recording only.
struct CaptionLayer: View {
    @ObservedObject var finder: VerseFinder
    /// Captions move to the top while a lower third is showing, so the two never overlap.
    var avoidsLowerThird = false

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            if finder.captionsOnAir, !finder.caption.isEmpty {
                VStack {
                    if !avoidsLowerThird { Spacer(minLength: 0) }
                    Text(finder.caption)
                        .font(.system(size: h * 0.042, weight: .semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, h * 0.025)
                        .padding(.vertical, h * 0.012)
                        .background(RoundedRectangle(cornerRadius: h * 0.008).fill(Color.black.opacity(0.78)))
                        .padding(.vertical, h * 0.05)
                    if avoidsLowerThird { Spacer(minLength: 0) }
                }
                .frame(width: geo.size.width, height: h)
                .animation(nil, value: finder.caption)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
