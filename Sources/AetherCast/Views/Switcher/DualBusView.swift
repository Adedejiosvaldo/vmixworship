import SwiftUI
import AVFoundation

public struct DualBusView: View {
    @ObservedObject var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        HStack(spacing: 14) {
            // 1. PREVIEW MONITOR (Calibrated Broadcast Standby Display)
            VStack(alignment: .leading, spacing: 6) {
                // Monitor Header Bar
                HStack(spacing: 6) {
                    TallyBadge(state: .preview, channelIndex: appState.previewInputIndex)
                    if let prv = appState.previewInput {
                        Text(prv.name)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(BroadcastColors.textPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                    // Signal Format Tag & Standby Status
                    HStack(spacing: 4) {
                        Text("1080p59.94")
                            .monospacedDigit()
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        
                        Circle()
                            .fill(BroadcastColors.previewGreen)
                            .frame(width: 5, height: 5)
                        
                        Text("STANDBY")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BroadcastColors.previewGreen)
                    }
                }
                
                // Screen Box with Inner Bezel & HUD Telemetry Overlay
                ZStack(alignment: .bottom) {
                    Color.black
                    if let prv = appState.previewInput {
                        InputRendererView(input: prv, appState: appState, isProgramBus: false)
                    }
                    
                    // Inset Monitor Telemetry Strip
                    HStack {
                        HStack(spacing: 4) {
                            Text("16:9")
                                .font(.system(size: 11, weight: .bold))
                            if let prv = appState.previewInput {
                                Text("•")
                                Text(prv.type.title.uppercased())
                                    .font(.system(size: 11, weight: .semibold))
                            }
                        }
                        .foregroundColor(Color.white.opacity(0.7))
                        
                        Spacer()
                        
                        Text("PREVIEW")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(BroadcastColors.previewGreen.opacity(0.9))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        LinearGradient(
                            colors: [Color.black.opacity(0.75), Color.black.opacity(0.2)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(BroadcastColors.previewGreen, lineWidth: 1.5)
                )
            }
            .frame(maxWidth: .infinity)
            
            // 2. CENTER TRANSITION DESK & PHYSICAL T-BAR
            VStack(spacing: 8) {
                // 2x2 Quick Transition Bus (MIX | WIPE / SLIDE | CUT)
                VStack(spacing: 3) {
                    HStack(spacing: 3) {
                        transitionBusButton(title: "MIX", type: .fade)
                        transitionBusButton(title: "WIPE", type: .wipeLeft)
                    }
                    HStack(spacing: 3) {
                        transitionBusButton(title: "SLIDE", type: .slideLeft)
                        transitionBusButton(title: "CUT", type: .cut)
                    }
                }
                .padding(.horizontal, 4)
                
                // CUT Button (ATEM Translucent Pushbutton)
                Button(action: {
                    appState.performCut()
                }) {
                    BroadcastHardwareKeycap(
                        isActive: false,
                        activeColor: BroadcastColors.cardHover,
                        cornerRadius: 4
                    ) {
                        VStack(spacing: 1) {
                            Text("CUT")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Text("Cut")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                        .frame(width: 88, height: 34)
                    }
                }
                .buttonStyle(.broadcastPress(scale: 0.96))
                .help("Instant Hard Cut transition (Spacebar)")
                
                // AUTO Button (Illuminated Translucent Keycap)
                Button(action: {
                    appState.performAutoTransition()
                }) {
                    BroadcastHardwareKeycap(
                        isActive: appState.tBarPosition > 0.0,
                        activeColor: BroadcastColors.overlayAmber,
                        cornerRadius: 4
                    ) {
                        VStack(spacing: 1) {
                            Text("AUTO")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(appState.tBarPosition > 0.0 ? .black : .white)
                            Text("\(Int(appState.transition.durationMs))ms")
                                .monospacedDigit()
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(appState.tBarPosition > 0.0 ? .black.opacity(0.8) : BroadcastColors.textSecondary)
                        }
                        .frame(width: 88, height: 34)
                    }
                }
                .buttonStyle(.broadcastPress(scale: 0.96))
                .help("Smooth Auto Transition (Return)")
                
                // Hardware T-Bar Fader Assembly
                VStack(spacing: 3) {
                    TBarSlider(progress: $appState.tBarPosition) {
                        appState.performCut()
                    }
                    .frame(height: 86)
                    
                    Text("\(Int(appState.tBarPosition * 100))%")
                        .monospacedDigit()
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(appState.tBarPosition > 0 ? BroadcastColors.overlayAmber : BroadcastColors.textMuted)
                }
                
                // Fade To Black (FTB) Emergency Guarded Switch
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        appState.isFTB.toggle()
                    }
                }) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(appState.isFTB ? Color.white : BroadcastColors.programRed)
                            .frame(width: 4, height: 4)
                        Text("FTB")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .frame(width: 64, height: 21)
                    .background(
                        RoundedRectangle(cornerRadius: 3.5)
                            .fill(appState.isFTB ? BroadcastColors.programRed : Color.black.opacity(0.85))
                    )
                    .foregroundColor(appState.isFTB ? .white : BroadcastColors.textMuted)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5)
                            .stroke(appState.isFTB ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress(scale: 0.95))
                .help("Fade To Black master blackout safety switch")
            }
            .frame(width: 104)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(red: 0.07, green: 0.075, blue: 0.085))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            
            // 3. PROGRAM MONITOR (Calibrated Broadcast On-Air Display)
            VStack(alignment: .leading, spacing: 6) {
                // Monitor Header Bar
                HStack(spacing: 6) {
                    TallyBadge(state: .program, channelIndex: appState.programInputIndex)
                    if let pgm = appState.programInput {
                        Text(pgm.name)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(BroadcastColors.textPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                    // Signal Format Tag & On-Air Status with Pulse Dot
                    HStack(spacing: 4) {
                        Text("1080p59.94")
                            .monospacedDigit()
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        
                        Circle()
                            .fill(BroadcastColors.programRed)
                            .frame(width: 5.5, height: 5.5)
                        
                        Text("ON AIR")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                }
                
                // Screen Box with Inner Bezel & HUD Telemetry Overlay
                ZStack(alignment: .bottom) {
                    ProgramOutputView(appState: appState)
                    
                    // Inset Monitor Telemetry Strip
                    HStack {
                        HStack(spacing: 4) {
                            Text("16:9")
                                .font(.system(size: 11, weight: .bold))
                            Text("•")
                            Text("PROGRAM")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(Color.white.opacity(0.7))
                        
                        Spacer()
                        
                        Text(appState.liveClock)
                            .monospacedDigit()
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        LinearGradient(
                            colors: [Color.black.opacity(0.75), Color.black.opacity(0.2)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(BroadcastColors.programRed, lineWidth: 1.5)
                )
            }
            .frame(maxWidth: .infinity)
        }
        .padding(10)
        .studioCard()
    }
    
    // Quick transition type bus button helper
    private func transitionBusButton(title: String, type: TransitionType) -> some View {
        let isSelected = appState.transition.type == type
        return Button(action: {
            appState.transition.type = type
        }) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .black : .bold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity)
                .frame(height: 18)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(isSelected ? BroadcastColors.accent : Color.white.opacity(0.04))
                )
                .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(isSelected ? BroadcastColors.accent.opacity(0.8) : BroadcastColors.borderSubtle, lineWidth: 0.6)
                )
        }
        .buttonStyle(.broadcastPress(scale: 0.95))
    }
}

/// The program bus composition: program input, transition, overlays and FTB.
/// Used by the on-screen Program monitor and by the recorder/streamer, so what is
/// recorded and streamed is exactly what the operator sees.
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
            
            // FTB Blackout
            if appState.isFTB {
                Color.black
                    .transition(.opacity)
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
                        VideoFilePlayerRepresentable(player: player)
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
                    Color(red: 0.05, green: 0.05, blue: 0.08)
                    
                case .webUrl:
                    WebVideoPlayerView(urlString: input.webURLString, isMuted: input.isMuted)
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
                : "NDI isn't installed. Install the free NDI Tools from ndi.video, then reopen AetherCast."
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
                                        .foregroundColor(BroadcastColors.textSecondary)
                                }
                            }
                            .frame(width: geo.size.width * 0.26, height: geo.size.height * 0.26)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(BroadcastColors.borderBright, lineWidth: 1.5)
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
                                color: (isScripture ? BroadcastColors.overlayAmber : BroadcastColors.accent).opacity(0.6),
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
                                .font(.system(size: h * 0.040, weight: .bold))
                                .foregroundColor(.white)
                                .lineSpacing(h * 0.006)
                                .multilineTextAlignment(centered ? .center : .leading)
                                .lineLimit(3)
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
