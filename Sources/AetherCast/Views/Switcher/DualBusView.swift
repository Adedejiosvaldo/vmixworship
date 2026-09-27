import SwiftUI

public struct DualBusView: View {
    @ObservedObject var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        HStack(spacing: 16) {
            // 1. PREVIEW MONITOR (Green Tally)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TallyBadge(state: .preview, channelIndex: appState.previewInputIndex)
                    if let prv = appState.previewInput {
                        Text(prv.name)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Text("STANDBY")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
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
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(BroadcastColors.previewGreen, lineWidth: 2)
                )
                .shadow(color: BroadcastColors.previewGreen.opacity(0.3), radius: 6)
            }
            .frame(maxWidth: .infinity)
            
            // 2. CENTER TRANSITION DESK & T-BAR
            VStack(spacing: 12) {
                // CUT Button
                Button(action: {
                    appState.performCut()
                }) {
                    Text("CUT")
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .frame(width: 80, height: 38)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.85, green: 0.15, blue: 0.2), Color(red: 0.6, green: 0.1, blue: 0.15)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                        .shadow(color: BroadcastColors.programRed.opacity(0.4), radius: 5)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])
                
                // AUTO Button (Fade)
                Button(action: {
                    appState.performAutoTransition()
                }) {
                    VStack(spacing: 1) {
                        Text("AUTO")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                        Text("\(Int(appState.transition.durationMs))ms")
                            .font(.system(size: 8, weight: .medium))
                    }
                    .frame(width: 80, height: 38)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.1, green: 0.7, blue: 0.35), Color(red: 0.05, green: 0.45, blue: 0.2)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .shadow(color: BroadcastColors.previewGreen.opacity(0.4), radius: 5)
                }
                .buttonStyle(.plain)
                
                // T-Bar Fader
                VStack(spacing: 4) {
                    TBarSlider(progress: $appState.tBarPosition) {
                        appState.performCut()
                    }
                    .frame(height: 90)
                    
                    Text("\(Int(appState.tBarPosition * 100))%")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(appState.tBarPosition > 0 ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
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
                        Image(systemName: appState.transition.type.iconName)
                            .font(.system(size: 9))
                        Text(appState.transition.type.shortName)
                            .font(.system(size: 9, weight: .bold))
                    }
                    .frame(width: 80, height: 24)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                
                // FTB (Fade to Black)
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.4)) {
                        appState.isFTB.toggle()
                    }
                }) {
                    Text("FTB")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .frame(width: 60, height: 22)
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
            .frame(width: 95)
            
            // 3. PROGRAM MONITOR (Red Tally - On Air)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TallyBadge(state: .program, channelIndex: appState.programInputIndex)
                    if let pgm = appState.programInput {
                        Text(pgm.name)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Circle()
                            .fill(BroadcastColors.programRed)
                            .frame(width: 7, height: 7)
                        Text("ON AIR")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                }
                
                // Program Screen Box with Dynamic Live Overlays
                ZStack {
                    Color.black
                    
                    if let pgm = appState.programInput {
                        InputRendererView(input: pgm, appState: appState, isProgramBus: true)
                    }
                    
                    // Cross-fade blend if T-Bar is actively dragged
                    if appState.tBarPosition > 0.0, let prv = appState.previewInput {
                        InputRendererView(input: prv, appState: appState, isProgramBus: false)
                            .opacity(appState.tBarPosition)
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
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(BroadcastColors.programRed, lineWidth: 2)
                )
                .shadow(color: BroadcastColors.programRed.opacity(0.35), radius: 7)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
        .studioCard()
    }
}

// Subview that renders any video input type
public struct InputRendererView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    public var isProgramBus: Bool
    
    public var body: some View {
        GeometryReader { geo in
            ZStack {
                switch input.type {
                case .camera:
                    // Simulated pro camera feed with cinematic gradient & live tally details
                    ZStack {
                        LinearGradient(
                            colors: [Color(red: 0.12, green: 0.14, blue: 0.18), Color(red: 0.05, green: 0.06, blue: 0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        
                        VStack(spacing: 8) {
                            Image(systemName: "video.fill")
                                .font(.system(size: 36))
                                .foregroundColor(Color.white.opacity(0.2))
                            Text(input.name.uppercased())
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(Color.white.opacity(0.5))
                            Text("1080p60 • AVFoundation UVC")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.3))
                        }
                    }
                    
                case .screen:
                    // Screen Capture simulation
                    ZStack {
                        Color(red: 0.08, green: 0.10, blue: 0.15)
                        VStack(spacing: 6) {
                            Image(systemName: "display")
                                .font(.system(size: 32))
                                .foregroundColor(BroadcastColors.cueCyan)
                            Text("ScreenCaptureKit Active")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                            Text("Display 1 (Apple Pro Display XDR)")
                                .font(.system(size: 9))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                    }
                    
                case .presentation:
                    // EasyWorship Slide Texture
                    SlideRendererView(fusion: appState.fusion, isLowerThirdOnly: false)
                    
                case .motionLoop:
                    let pattern = SyntheticPatternType(rawValue: input.motionSeed) ?? .celestialNebula
                    MotionBackgroundView(pattern: pattern, animated: true)
                    
                case .colorBars:
                    SMPTEColorBarsView()
                    
                case .media:
                    let pattern = SyntheticPatternType(rawValue: input.motionSeed) ?? .digitalCountdown
                    MotionBackgroundView(pattern: pattern, animated: true)
                    
                case .solidColor:
                    Color(red: 0.05, green: 0.05, blue: 0.1)
                }
            }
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
                    // Full-width broadcast lower-third
                    VStack {
                        Spacer()
                        BroadcastLowerThirdView(fusion: appState.fusion)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 20)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    
                case .lowerThirdSide:
                    // Side card lower third
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            BroadcastSideCardView(title: overlay.customTitle ?? "Announcement")
                                .padding(.trailing, 24)
                                .padding(.bottom, 20)
                        }
                    }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    
                case .pictureInPicture:
                    // Picture-in-picture box at top right
                    VStack {
                        HStack {
                            Spacer()
                            ZStack {
                                Color.black
                                Image(systemName: "person.wave.2.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(BroadcastColors.cueCyan)
                                VStack {
                                    Spacer()
                                    Text("ASL SIGNER")
                                        .font(.system(size: 8, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .background(Color.black.opacity(0.7))
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width: geo.size.width * 0.28, height: geo.size.height * 0.28)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(BroadcastColors.cueCyan, lineWidth: 2)
                            )
                            .shadow(radius: 6)
                            .padding(16)
                        }
                        Spacer()
                    }
                    .transition(.scale.combined(with: .opacity))
                    
                case .topBanner:
                    // Top News/Welcome Ticker
                    VStack {
                        HStack {
                            Image(systemName: "bell.badge.fill")
                                .foregroundColor(BroadcastColors.overlayAmber)
                            Text("WELCOME TO GRACE SANCTUARY • SUNDAY SERVICE • LIVE ON AIR")
                                .font(.system(size: 10, weight: .black))
                                .tracking(1)
                                .foregroundColor(.white)
                            Spacer()
                            Text(appState.liveClock)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.85))
                        .overlay(
                            Rectangle().fill(BroadcastColors.overlayAmber).frame(height: 2),
                            alignment: .bottom
                        )
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    
                case .splitScreen, .fullScreen:
                    EmptyView()
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: overlay.isActive)
        }
    }
}

// Gorgeous Broadcast Lower Third Bar
public struct BroadcastLowerThirdView: View {
    @ObservedObject public var fusion: FusionEngine
    
    public var body: some View {
        if !fusion.isTextCleared && !fusion.isBlackout && !fusion.lowerThirdTitle.isEmpty {
            HStack(alignment: .center, spacing: 14) {
                // Left Accent Pill
                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        LinearGradient(
                            colors: [BroadcastColors.cueCyan, BroadcastColors.worshipPurple],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 5)
                
                VStack(alignment: .leading, spacing: 4) {
                    if !fusion.lowerThirdBadge.isEmpty {
                        Text(fusion.lowerThirdBadge.uppercased())
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .tracking(1.5)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(BroadcastColors.worshipPurple.opacity(0.85))
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    
                    Text(fusion.lowerThirdTitle)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .shadow(color: Color.black.opacity(0.8), radius: 3, x: 0, y: 1)
                        .lineLimit(2)
                    
                    if !fusion.lowerThirdSubtitle.isEmpty {
                        Text(fusion.lowerThirdSubtitle)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(BroadcastColors.scriptureGold)
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(red: 0.06, green: 0.08, blue: 0.12).opacity(0.88))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.7), radius: 10, y: 4)
        }
    }
}

// Broadcast Side Card for DSK
public struct BroadcastSideCardView: View {
    public var title: String
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("CHURCH INFO")
                .font(.system(size: 8, weight: .black))
                .tracking(1)
                .foregroundColor(BroadcastColors.cueCyan)
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
            Text("www.gracesanctuary.org")
                .font(.system(size: 9))
                .foregroundColor(BroadcastColors.textMuted)
        }
        .padding(10)
        .background(Color.black.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
        )
    }
}
