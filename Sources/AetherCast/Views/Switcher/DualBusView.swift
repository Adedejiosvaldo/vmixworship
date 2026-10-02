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
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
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
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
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
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .frame(width: 76, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(BroadcastColors.cardHover)
                        )
                        .foregroundColor(.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderBright, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])
                
                // AUTO Button
                Button(action: {
                    appState.performAutoTransition()
                }) {
                    VStack(spacing: 1) {
                        Text("AUTO")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                        Text("\(Int(appState.transition.durationMs))ms")
                            .font(.system(size: 8, weight: .medium))
                    }
                    .frame(width: 76, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 3)
                            .fill(BroadcastColors.cardBg)
                    )
                    .foregroundColor(BroadcastColors.textPrimary)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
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
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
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
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .frame(width: 76, height: 22)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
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
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .frame(width: 56, height: 20)
                        .background(appState.isFTB ? BroadcastColors.programRed : Color.black.opacity(0.8))
                        .foregroundColor(appState.isFTB ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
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
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                }
                
                // Program Screen Box with Dynamic Transitions & Overlays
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
                                                        colors: [BroadcastColors.cueCyan, BroadcastColors.programRed, Color.white],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .frame(width: 8)
                                                .offset(x: -geo.size.width * 0.5 + geo.size.width * p)
                                                .shadow(color: BroadcastColors.cueCyan, radius: 8)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // DSK Overlays rendering directly over Program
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
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.programRed, lineWidth: 2)
                )
            }
            .frame(maxWidth: .infinity)
        }
        .padding(10)
        .studioCard()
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
                    if let url = input.fileURL, let player = VideoPlayerEngine.shared.player(for: input.id, url: url) {
                        VideoFilePlayerRepresentable(player: player)
                    } else {
                        MotionBackgroundView(pattern: .celestialNebula, animated: true)
                    }
                    
                case .screen:
                    MotionBackgroundView(pattern: .broadcastCameraSweep, animated: true)
                    
                case .presentation:
                    SlideRendererView(fusion: appState.fusion, isLowerThirdOnly: false)
                    
                case .motionLoop:
                    let pattern = SyntheticPatternType(rawValue: input.motionSeed) ?? .celestialNebula
                    MotionBackgroundView(pattern: pattern, animated: true)
                    
                case .colorBars:
                    SMPTEColorBarsView()
                    
                case .countdown:
                    MotionBackgroundView(pattern: .digitalCountdown, animated: true)
                    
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

// Overlay Render Layer for DSK 1-4
public struct OverlayRenderLayer: View {
    public var overlay: OverlayChannel
    @ObservedObject public var appState: AppState
    
    public var body: some View {
        GeometryReader { geo in
            Group {
                switch overlay.placement {
                case .lowerThird:
                    VStack {
                        Spacer()
                        BroadcastLowerThirdView(fusion: appState.fusion)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    
                case .lowerThirdSide:
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            BroadcastSideCardView(title: overlay.customTitle ?? "Church Announcement")
                                .padding(.trailing, 20)
                                .padding(.bottom, 16)
                        }
                    }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    
                case .pictureInPicture:
                    VStack {
                        HStack {
                            Spacer()
                            ZStack {
                                Color.black
                                MotionBackgroundView(pattern: .broadcastCameraSweep, animated: true)
                                VStack {
                                    Spacer()
                                    Text("ASL SIGNER")
                                        .font(.system(size: 8, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .background(Color.black.opacity(0.7))
                                        .foregroundColor(.white)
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
                    
                case .topBanner:
                    VStack {
                        HStack {
                            Text("GRACE SANCTUARY • LIVE SERVICE")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1)
                                .foregroundColor(.white)
                            Spacer()
                            Text(appState.liveClock)
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.9))
                        .overlay(
                            Rectangle().fill(BroadcastColors.borderMedium).frame(height: 1),
                            alignment: .bottom
                        )
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    
                case .splitScreen, .fullScreen:
                    EmptyView()
                }
            }
            .animation(.easeInOut(duration: 0.25), value: overlay.isActive)
        }
    }
}

// Sleek Professional Frosted Broadcast Lower Third
public struct BroadcastLowerThirdView: View {
    @ObservedObject public var fusion: FusionEngine
    
    public var body: some View {
        if !fusion.isTextCleared && !fusion.isBlackout && !fusion.lowerThirdTitle.isEmpty {
            HStack(alignment: .center, spacing: 12) {
                // Subtle accent bar
                RoundedRectangle(cornerRadius: 1)
                    .fill(BroadcastColors.borderBright)
                    .frame(width: 3)
                
                VStack(alignment: .leading, spacing: 3) {
                    if !fusion.lowerThirdBadge.isEmpty {
                        Text(fusion.lowerThirdBadge.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.2)
                            .foregroundColor(BroadcastColors.textSecondary)
                    }
                    
                    Text(fusion.lowerThirdTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .shadow(color: Color.black.opacity(0.8), radius: 2)
                        .lineLimit(2)
                    
                    if !fusion.lowerThirdSubtitle.isEmpty {
                        Text(fusion.lowerThirdSubtitle)
                            .font(.system(size: 10, weight: .regular))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BroadcastColors.borderMedium, lineWidth: 1)
            )
        }
    }
}

// Broadcast Side Card for DSK
public struct BroadcastSideCardView: View {
    public var title: String
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("NOTICE")
                .font(.system(size: 8, weight: .bold))
                .tracking(1)
                .foregroundColor(BroadcastColors.textMuted)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white)
        }
        .padding(8)
        .background(Color.black.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
        )
    }
}
