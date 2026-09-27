import SwiftUI

public struct StageDisplayView: View {
    @ObservedObject public var appState: AppState
    @State private var alertInputText: String = "Parent of Baby #104 needed in nursery"
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 14) {
            // Stage Display Live Screen Canvas
            ZStack {
                Color.black
                
                VStack(spacing: 0) {
                    // TOP BAR: Clock & Countdown Timer
                    HStack(alignment: .center) {
                        // Digital Clock
                        HStack(spacing: 8) {
                            Image(systemName: "clock.fill")
                                .foregroundColor(BroadcastColors.cueCyan)
                            Text(appState.liveClock)
                                .font(.system(size: 28, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        
                        Spacer()
                        
                        // Stage Alert Pill (if active)
                        if appState.stageAlert.isActive && !appState.stageAlert.message.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.yellow)
                                Text(appState.stageAlert.message.uppercased())
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.programRed)
                            .clipShape(Capsule())
                            .shadow(color: BroadcastColors.programRed.opacity(0.8), radius: 6)
                        }
                        
                        Spacer()
                        
                        // Countdown Timer
                        HStack(spacing: 8) {
                            Text(appState.stageTimer.title.uppercased())
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textMuted)
                            
                            Text(appState.stageTimer.formattedTime)
                                .font(.system(size: 28, weight: .black, design: .monospaced))
                                .foregroundColor(
                                    appState.stageTimer.isOvertime ? BroadcastColors.programRed :
                                    appState.stageTimer.remainingSeconds < appState.stageTimer.warningThresholdSeconds ? BroadcastColors.overlayAmber :
                                    BroadcastColors.previewGreen
                                )
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(Color(red: 0.07, green: 0.08, blue: 0.11))
                    
                    Divider().background(Color.white.opacity(0.2))
                    
                    // MAIN CONTENT AREA: Current Slide & Next Slide
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            // Current Slide (Top 65%)
                            VStack(spacing: 8) {
                                HStack {
                                    Text("CURRENT SLIDE")
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundColor(BroadcastColors.cueCyan)
                                    Spacer()
                                    if let badge = appState.fusion.activeSlide?.title {
                                        Text(badge.uppercased())
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(BroadcastColors.scriptureGold)
                                    }
                                }
                                .padding(.horizontal, 24)
                                .padding(.top, 14)
                                
                                Spacer()
                                
                                Text(appState.fusion.activeSlide?.bodyText ?? "No presentation slide currently live")
                                    .font(.system(size: min(34, geo.size.height * 0.11), weight: .black, design: .rounded))
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(.white)
                                    .lineSpacing(6)
                                    .padding(.horizontal, 28)
                                
                                Spacer()
                            }
                            .frame(height: geo.size.height * 0.65)
                            
                            Divider().background(Color.white.opacity(0.2))
                            
                            // Next Slide (Bottom 35%)
                            VStack(spacing: 6) {
                                HStack {
                                    Text("NEXT SLIDE PREVIEW")
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundColor(BroadcastColors.overlayAmber)
                                    Spacer()
                                    if let nextSlide = appState.fusion.activeItem?.nextSlide {
                                        Text(nextSlide.title.uppercased())
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(BroadcastColors.textMuted)
                                    }
                                }
                                .padding(.horizontal, 24)
                                .padding(.top, 8)
                                
                                Spacer()
                                
                                Text(appState.fusion.activeItem?.nextSlide?.bodyText ?? "(End of current song / item)")
                                    .font(.system(size: min(20, geo.size.height * 0.07), weight: .semibold, design: .rounded))
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(BroadcastColors.textSecondary)
                                    .padding(.horizontal, 28)
                                
                                Spacer()
                            }
                            .frame(height: geo.size.height * 0.35)
                            .background(Color(red: 0.05, green: 0.06, blue: 0.08))
                        }
                    }
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BroadcastColors.borderMedium, lineWidth: 1)
            )
            
            // STAGE CONTROLS TOOLBAR
            HStack(spacing: 16) {
                // Timer controls
                HStack(spacing: 8) {
                    Text("TIMER:")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    Button(action: {
                        appState.stageTimer.isRunning.toggle()
                    }) {
                        Label(appState.stageTimer.isRunning ? "Pause" : "Start", systemImage: appState.stageTimer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.previewGreen, isActive: appState.stageTimer.isRunning))
                    
                    Button("Reset") {
                        appState.stageTimer.elapsedSeconds = 0
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardBg))
                    
                    Button("+5 Min") {
                        appState.stageTimer.targetSeconds += 300
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cueCyan))
                }
                
                Divider().frame(height: 20).background(BroadcastColors.borderSubtle)
                
                // Stage Alert Dispatcher
                HStack(spacing: 8) {
                    Text("STAGE ALERT:")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    TextField("Nursery / Stage message", text: $alertInputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                        .frame(width: 250)
                    
                    Button(action: {
                        appState.stageAlert.message = alertInputText
                        appState.stageAlert.isActive.toggle()
                    }) {
                        Text(appState.stageAlert.isActive ? "DISMISS ALERT" : "SEND ALERT")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.programRed, isActive: appState.stageAlert.isActive))
                }
                
                Spacer()
                
                // Popout Stage Window Button
                Button(action: {
                    appState.isStageWindowOpen = true
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "macwindow.on.rectangle")
                        Text("Popout Stage Window")
                    }
                    .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.worshipPurple))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .studioCard()
        }
        .padding(14)
        .studioCard()
    }
}
