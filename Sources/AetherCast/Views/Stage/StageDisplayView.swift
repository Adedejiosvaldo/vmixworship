import SwiftUI

public struct StageDisplayView: View {
    @ObservedObject public var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var alertInputText: String = ""
    
    /// The stage screen itself, without the operator's timer and message controls.
    public var isOutput = false

    public init(appState: AppState, isOutput: Bool = false) {
        self.appState = appState
        self.isOutput = isOutput
    }
    
    public var body: some View {
        if isOutput {
            // What the stage sees: the picture only, filling the screen.
            stagePicture
        } else {
            VStack(spacing: 12) {
                stagePicture
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(OutputColors.border, lineWidth: 1)
                    )
                controls
            }
            .padding(10)
            .studioCard()
        }
    }

    private var stagePicture: some View {
            // Stage Display Live Screen Canvas
            ZStack {
                Color.black
                
                VStack(spacing: 0) {
                    // TOP BAR: Clock & Countdown Timer
                    HStack(alignment: .center) {
                        // Digital Clock
                        HStack(spacing: 6) {
                            Image(systemName: "clock")
                                .foregroundColor(OutputColors.textMuted)
                            Text(appState.liveClock)
                                .monospacedDigit()
                                .font(.system(size: 26, weight: .bold))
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
                            .background(OutputColors.red)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        
                        Spacer()
                        
                        // Countdown Timer
                        HStack(spacing: 8) {
                            Text(appState.stageTimer.title.uppercased())
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(OutputColors.textMuted)
                            
                            Text(appState.stageTimer.formattedTime)
                                .monospacedDigit()
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(
                                    appState.stageTimer.isOvertime ? OutputColors.red :
                                    appState.stageTimer.remainingSeconds < appState.stageTimer.warningThresholdSeconds ? OutputColors.amber :
                                    OutputColors.green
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
                                    Text("NOW")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(OutputColors.textMuted)
                                    Spacer()
                                    if let badge = appState.fusion.activeSlide?.title {
                                        Text(badge.uppercased())
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(OutputColors.textSecondary)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 10)
                                
                                Spacer()
                                
                                Text(appState.fusion.activeSlide?.plainText ?? "No presentation slide currently live")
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
                                    Text("NEXT")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(OutputColors.textMuted)
                                    Spacer()
                                    if let nextSlide = appState.fusion.activeItem?.nextSlide {
                                        Text(nextSlide.title.uppercased())
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(OutputColors.textMuted)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 6)
                                
                                Spacer()
                                
                                Text(appState.fusion.activeItem?.nextSlide?.plainText ?? "(End of current item)")
                                    .font(.system(size: min(18, geo.size.height * 0.07), weight: .medium))
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(OutputColors.textSecondary)
                                    .padding(.horizontal, 24)
                                
                                Spacer()
                            }
                            .frame(height: geo.size.height * 0.35)
                            .background(Color(red: 0.05, green: 0.06, blue: 0.08))
                        }
                    }
                }
            }
            
    }

    private var controls: some View {
            // STAGE CONTROLS TOOLBAR
            HStack(spacing: 12) {
                // Timer controls
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BroadcastColors.accent)
                        Text("TIMER")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    
                    Button(action: {
                        appState.stageTimer.isRunning.toggle()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: appState.stageTimer.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 12))
                            Text(appState.stageTimer.isRunning ? "PAUSE" : "START")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            appState.stageTimer.isRunning ?
                            BroadcastColors.previewGreen.opacity(0.3) : BroadcastColors.surfaceBg
                        )
                        .foregroundColor(
                            appState.stageTimer.isRunning ?
                            BroadcastColors.previewGreen : BroadcastColors.textPrimary
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 3.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3.5)
                                .stroke(
                                    appState.stageTimer.isRunning ?
                                    BroadcastColors.previewGreen : BroadcastColors.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.broadcastPress(scale: 0.94))
                    
                    Button(action: {
                        appState.stageTimer.elapsedSeconds = 0
                    }) {
                        Text("Reset")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BroadcastColors.surfaceBg)
                            .foregroundColor(BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.broadcastPress(scale: 0.94))
                    
                    Button(action: {
                        appState.stageTimer.targetSeconds += 300
                    }) {
                        Text("+5 MIN")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BroadcastColors.surfaceBg)
                            .foregroundColor(BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.broadcastPress(scale: 0.94))
                }
                
                Divider().frame(height: 18).background(BroadcastColors.borderSubtle)
                
                // Stage Alert Dispatcher
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.bubble.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BroadcastColors.overlayAmber)
                        Text("ALERT")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    
                    TextField("Nursery or stage message", text: $alertInputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.canvasBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3.5)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                        .frame(width: 220)
                        .onAppear {
                            // Editing continues from whatever is on the stage screen.
                            if appState.stageAlert.isActive && alertInputText.isEmpty {
                                alertInputText = appState.stageAlert.message
                            }
                        }
                    
                    let trimmedMessage = alertInputText.trimmingCharacters(in: .whitespaces)
                    
                    if appState.stageAlert.isActive {
                        // While an alert is on the stage screen, Update replaces its text
                        // and Clear takes it off. They are separate actions on purpose:
                        // one toggle button used to swallow new messages instead of sending them.
                        Button(action: {
                            appState.stageAlert.message = trimmedMessage
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                Text("UPDATE")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BroadcastColors.surfaceBg)
                            .foregroundColor(BroadcastColors.overlayAmber)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke(BroadcastColors.overlayAmber.opacity(0.6), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.broadcastPress(scale: 0.94))
                        .disabled(trimmedMessage.isEmpty || trimmedMessage == appState.stageAlert.message)
                        .help("Replace the message currently on the stage screen")
                        
                        Button(action: {
                            appState.stageAlert.isActive = false
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark")
                                Text("CLEAR")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BroadcastColors.programRed)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke(Color.white.opacity(0.3), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.broadcastPress(scale: 0.94))
                        .help("Take the alert off the stage screen")
                    } else {
                        Button(action: {
                            appState.stageAlert.message = trimmedMessage
                            appState.stageAlert.isActive = true
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "paperplane.fill")
                                Text("SEND")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BroadcastColors.surfaceBg)
                            .foregroundColor(BroadcastColors.overlayAmber)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke(BroadcastColors.overlayAmber.opacity(0.6), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.broadcastPress(scale: 0.94))
                        .disabled(trimmedMessage.isEmpty)
                        .help("Show the message on the stage screen until cleared")
                    }
                }
                
                Spacer()
                
                // Popout Stage Window Button
                Button(action: {
                    openWindow(id: "stage-window")
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "macwindow.on.rectangle")
                            .font(.system(size: 12, weight: .bold))
                        Text("Open in Window")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 3.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress(scale: 0.94))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(BroadcastColors.chassisBezel)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
