import SwiftUI
import AVFoundation

public struct DualBusView: View {
    @ObservedObject var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        HStack(spacing: 12) {
            // 1. PREVIEW MONITOR (Green Tally - Standby)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    TallyBadge(state: .preview, channelIndex: appState.previewInputIndex)
                    if let prv = appState.previewInput {
                        Text(prv.name)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    Spacer()
                    Text("STANDBY")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BroadcastColors.previewGreen)
                }
                
                // Screen Box
                ZStack {
                    Color.black
                    if let prv = appState.previewInput {
                        InputRendererView(input: prv, appState: appState, isProgramBus: false)
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.previewGreen, lineWidth: 2)
                )
            }
            .frame(maxWidth: .infinity)
            
            // 2. CENTER TRANSITION DESK & T-BAR
            VStack(spacing: 10) {
                // CUT Button
                Button(action: {
                    appState.performCut()
                }) {
                    Text("CUT")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 76, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(BroadcastColors.cardHover)
                        )
                        .foregroundColor(.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderBright, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                
                // AUTO Button
                Button(action: {
                    appState.performAutoTransition()
                }) {
                    VStack(spacing: 1) {
                        Text("AUTO")
                            .font(.system(size: 11, weight: .bold))
                        Text("\(Int(appState.transition.durationMs))ms")
                            .monospacedDigit()
                            .font(.system(size: 11, weight: .medium))
                    }
                    .frame(width: 76, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(BroadcastColors.cardBg)
                    )
                    .foregroundColor(BroadcastColors.textPrimary)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                
                // T-Bar Fader
                VStack(spacing: 3) {
                    TBarSlider(progress: $appState.tBarPosition) {
                        appState.performCut()
                    }
                    .frame(height: 80)
                    
                    Text("\(Int(appState.tBarPosition * 100))%")
                        .monospacedDigit()
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                
                // Transition Type Picker
                Menu {
                    ForEach(TransitionType.allCases) { trans in
                        Button(action: {
                            appState.transition.type = trans
                        }) {
                            HStack {
                                Text(trans.rawValue)
                                if appState.transition.type == trans {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    Divider()
                    Button("250 ms") { appState.transition.durationMs = 250 }
                    Button("500 ms") { appState.transition.durationMs = 500 }
                    Button("750 ms") { appState.transition.durationMs = 750 }
                    Button("1000 ms") { appState.transition.durationMs = 1000 }
                } label: {
                    HStack(spacing: 3) {
                        Text(appState.transition.type.shortName)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .frame(width: 76, height: 22)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                
                // FTB Button
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        appState.isFTB.toggle()
                    }
                }) {
                    Text("FTB")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 56, height: 20)
                        .background(appState.isFTB ? BroadcastColors.programRed : Color.black.opacity(0.8))
                        .foregroundColor(appState.isFTB ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(appState.isFTB ? BroadcastColors.programRed : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .frame(width: 86)
            
            // 3. PROGRAM MONITOR (Red Tally - On Air)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    TallyBadge(state: .program, channelIndex: appState.programInputIndex)
                    if let pgm = appState.programInput {
                        Text(pgm.name)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Circle()
                            .fill(BroadcastColors.programRed)
                            .frame(width: 6, height: 6)
                        Text("ON AIR")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                }
                
                ProgramOutputView(appState: appState)
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.programRed, lineWidth: 2)
                    )
            }
            .frame(maxWidth: .infinity)
        }
        .padding(10)
        .studioCard()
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
    @ObservedObject private var captureManager = CaptureManager.shared
    public var isProgramBus: Bool
    @Environment(\.isOffscreenRender) private var isOffscreenRender
    
    public var body: some View {
        GeometryReader { geo in
            ZStack {
                switch input.type {
                case .camera:
                    // Priority 1: High-performance AVCaptureVideoDataOutput frame (simultaneous multi-view)
                    if let frame = captureManager.latestCameraFrame {
                        Image(decorative: frame, scale: 1.0, orientation: .up)
                            .resizable()
                            .aspectRatio(contentMode: input.aspectRatioMode == .fill ? .fill : .fit)
                    } else if input.channelIndex == 1 && captureManager.isCameraRunning {
                        CameraLiveFeedRepresentable(session: captureManager.captureSession)
                    } else {
                        // Dynamic 60fps moving broadcast sweep with running timecode
                        MotionBackgroundView(pattern: .broadcastCameraSweep, animated: true)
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
                    
                case .screen:
                    MotionBackgroundView(pattern: .broadcastCameraSweep, animated: true)
                    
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
                }
            }
            .scaleEffect(input.zoom)
            .offset(x: input.panX, y: input.panY)
            .brightness(input.brightness)
            .contrast(input.contrast)
            .saturation(input.saturation)
            .clipped()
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
                            .transition(.move(edge: .bottom).combined(with: .opacity))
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
            .animation(.easeInOut(duration: 0.25), value: overlay.isActive)
        }
    }
}

/// Broadcast lower third for the live lyric or scripture. Every size is a fraction of the
/// frame, so it looks the same on the Program monitor, in recordings and on the stream.
public struct BroadcastLowerThirdView: View {
    @ObservedObject public var fusion: FusionEngine
    
    public var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            if !fusion.isTextCleared && !fusion.isBlackout && !fusion.lowerThirdTitle.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(Color.white)
                            .frame(width: max(2, h * 0.007))
                        
                        VStack(alignment: .leading, spacing: h * 0.008) {
                            if !fusion.lowerThirdBadge.isEmpty {
                                Text(fusion.lowerThirdBadge.uppercased())
                                    .font(.system(size: h * 0.026, weight: .bold))
                                    .tracking(h * 0.002)
                                    .foregroundColor(.white.opacity(0.75))
                            }
                            Text(fusion.lowerThirdTitle)
                                .font(.system(size: h * 0.042, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(3)
                                .minimumScaleFactor(0.6)
                                .fixedSize(horizontal: false, vertical: true)
                            if !fusion.lowerThirdSubtitle.isEmpty {
                                Text(fusion.lowerThirdSubtitle)
                                    .font(.system(size: h * 0.024))
                                    .foregroundColor(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, h * 0.03)
                        .padding(.vertical, h * 0.022)
                    }
                    .fixedSize(horizontal: false, vertical: true) // hug the text; the bar must not stretch the box
                    .frame(maxWidth: geo.size.width * 0.72, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [Color.black.opacity(0.85), Color.black.opacity(0.6)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .shadow(color: .black.opacity(0.4), radius: h * 0.01)
                    .padding(.leading, geo.size.width * 0.05)
                    .padding(.bottom, h * 0.08)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
            }
        }
    }
}
