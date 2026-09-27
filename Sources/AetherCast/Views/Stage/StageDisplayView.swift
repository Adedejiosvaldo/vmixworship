import SwiftUI

public struct StageDisplayView: View {
    @ObservedObject public var appState: AppState
    @State private var alertInputText: String = "Parent of Baby #104 needed in nursery"
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 12) {
            // Stage Display Live Screen Canvas
            ZStack {
                Color.black
                
                VStack(spacing: 0) {
                    // TOP BAR: Clock & Countdown Timer
                    HStack(alignment: .center) {
                        // Digital Clock
                        HStack(spacing: 6) {
                            Image(systemName: "clock")
                                .foregroundColor(BroadcastColors.textMuted)
                            Text(appState.liveClock)
                                .font(.system(size: 26, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        
                        Spacer()
                        
                        // Stage Alert Pill (if active)
                        if appState.stageAlert.isActive && !appState.stageAlert.message.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.white)
                                Text(appState.stageAlert.message.uppercased())
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(BroadcastColors.programRed)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        
                        Spacer()
                        
                        // Countdown Timer
                        HStack(spacing: 8) {
                            Text(appState.stageTimer.title.uppercased())
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textMuted)
                            
                            Text(appState.stageTimer.formattedTime)
                                .font(.system(size: 26, weight: .bold, design: .monospaced))
                                .foregroundColor(
                                    appState.stageTimer.isOvertime ? BroadcastColors.programRed :
                                    appState.stageTimer.remainingSeconds < appState.stageTimer.warningThresholdSeconds ? BroadcastColors.overlayAmber :
                                    BroadcastColors.previewGreen
                                )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color(red: 0.08, green: 0.09, blue: 0.11))
                    
                    Divider().background(Color.white.opacity(0.15))
                    
                    // MAIN CONTENT AREA: Current Slide & Next Slide
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            // Current Slide (Top 65%)
                            VStack(spacing: 6) {
                                HStack {
                                    Text("CURRENT SLIDE")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundColor(BroadcastColors.textMuted)
                                    Spacer()
                                    if let badge = appState.fusion.activeSlide?.title {
                                        Text(badge.uppercased())
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(BroadcastColors.textSecondary)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 10)
                                
                                Spacer()
                                
                                Text(appState.fusion.activeSlide?.bodyText ?? "No presentation slide currently live")
                                    .font(.system(size: min(30, geo.size.height * 0.11), weight: .bold))
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(.white)
                                    .lineSpacing(6)
                                    .padding(.horizontal, 24)
                                
                                Spacer()
                            }
                            .frame(height: geo.size.height * 0.65)
                            
                            Divider().background(Color.white.opacity(0.15))
                            
                            // Next Slide (Bottom 35%)
                            VStack(spacing: 4) {
                                HStack {
                                    Text("NEXT SLIDE PREVIEW")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundColor(BroadcastColors.textMuted)
                                    Spacer()
                                    if let nextSlide = appState.fusion.activeItem?.nextSlide {
                                        Text(nextSlide.title.uppercased())
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundColor(BroadcastColors.textMuted)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 6)
                                
                                Spacer()
                                
                                Text(appState.fusion.activeItem?.nextSlide?.bodyText ?? "(End of current item)")
                                    .font(.system(size: min(18, geo.size.height * 0.07), weight: .medium))
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(BroadcastColors.textSecondary)
                                    .padding(.horizontal, 24)
                                
                                Spacer()
                            }
                            .frame(height: geo.size.height * 0.35)
                            .background(Color(red: 0.05, green: 0.06, blue: 0.08))
                        }
                    }
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BroadcastColors.borderMedium, lineWidth: 1)
            )
            
            // STAGE CONTROLS TOOLBAR
            HStack(spacing: 12) {
                // Timer controls
                HStack(spacing: 6) {
                    Text("TIMER:")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    Button(action: {
                        appState.stageTimer.isRunning.toggle()
                    }) {
                        Label(appState.stageTimer.isRunning ? "Pause" : "Start", systemImage: appState.stageTimer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardHover, isActive: appState.stageTimer.isRunning))
                    
                    Button("Reset") {
                        appState.stageTimer.elapsedSeconds = 0
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardBg))
                    
                    Button("+5 Min") {
                        appState.stageTimer.targetSeconds += 300
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardBg))
                }
                
                Divider().frame(height: 18).background(BroadcastColors.borderSubtle)
                
                // Stage Alert Dispatcher
                HStack(spacing: 6) {
                    Text("ALERT:")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    TextField("Nursery / Stage message", text: $alertInputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 10))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                        .frame(width: 220)
                    
                    Button(action: {
                        appState.stageAlert.message = alertInputText
                        appState.stageAlert.isActive.toggle()
                    }) {
                        Text(appState.stageAlert.isActive ? "DISMISS ALERT" : "SEND ALERT")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.programRed, isActive: appState.stageAlert.isActive))
                }
                
                Spacer()
                
                // Popout Stage Window Button
                Button(action: {
                    appState.isStageWindowOpen = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "macwindow.on.rectangle")
                        Text("Popout Window")
                    }
                    .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardBg))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .studioCard()
        }
        .padding(10)
        .studioCard()
    }
}
