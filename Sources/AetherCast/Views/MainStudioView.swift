import SwiftUI

public struct MainStudioView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // 1. TOP HEADER TOOLBAR
            TopStudioToolbar(appState: appState)
            
            Divider().background(BroadcastColors.borderMedium)
            
            // 2. CENTRAL WORKSPACE BASED ON TAB
            Group {
                switch appState.activeStudioTab {
                case 0:
                    // LIVE STUDIO (vMix Switcher + EasyWorship Intertwined)
                    liveStudioWorkspace
                case 1:
                    // EASYWORSHIP PRESENTATION MANAGER
                    presentationWorkspace
                case 2:
                    // STAGE DISPLAY / CONFIDENCE MONITOR
                    StageDisplayView(appState: appState)
                        .padding(12)
                case 3:
                    // AUDIO CONSOLE
                    AudioConsoleView(audio: appState.audio)
                        .padding(12)
                case 4:
                    // BROADCAST & HARDWARE ENCODERS
                    BroadcastSettingsView(broadcast: appState.broadcast, compositor: appState.compositor)
                default:
                    EmptyView()
                }
            }
            .frame(maxHeight: .infinity)
            
            Divider().background(BroadcastColors.borderMedium)
            
            // 3. BOTTOM TELEMETRY STATUS BAR
            BottomStatusBar(appState: appState)
        }
        .background(BroadcastColors.canvasBg)
    }
    
    // TAB 0: LIVE STUDIO INTERTWINED WORKSPACE
    private var liveStudioWorkspace: some View {
        VStack(spacing: 10) {
            // Upper: Dual Bus Preview & Program Monitors
            DualBusView(appState: appState)
            
            // Middle: DSK 1-4 Overlays & EasyWorship Modifiers Bar
            DSKOverlayBar(appState: appState)
            
            // Lower: Split between Live Input Matrix & Quick Slide Selector
            HStack(alignment: .top, spacing: 10) {
                // Left 55%: Live Input Switcher Matrix
                InputMatrixView(appState: appState)
                    .frame(maxWidth: .infinity)
                
                // Right 45%: EasyWorship Quick Slide / Scripture Navigation
                VStack(spacing: 8) {
                    SlideSelectorView(fusion: appState.fusion)
                    ScriptureQuickBar(fusion: appState.fusion)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(10)
    }
    
    // TAB 1: EASYWORSHIP SCHEDULE WORKSPACE
    private var presentationWorkspace: some View {
        HStack(spacing: 12) {
            ScheduleListView(fusion: appState.fusion)
                .frame(width: 280)
            
            VStack(spacing: 12) {
                SlideSelectorView(fusion: appState.fusion)
                ScriptureQuickBar(fusion: appState.fusion)
            }
            .frame(maxWidth: .infinity)
            
            SongManagerView(fusion: appState.fusion)
                .frame(width: 380)
        }
        .padding(12)
    }
}

// Top Studio Toolbar
public struct TopStudioToolbar: View {
    @ObservedObject public var appState: AppState
    
    public var body: some View {
        HStack(spacing: 14) {
            // Brand Logo & Unified Badge
            HStack(spacing: 8) {
                Image(systemName: "wave.3.forward.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(BroadcastColors.cueCyan)
                
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text("AETHERCAST")
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                        Text("STUDIO")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.cueCyan)
                    }
                    Text("vMix + EasyWorship Unified Suite")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            
            Divider().frame(height: 24).background(BroadcastColors.borderSubtle)
            
            // STREAM BUTTON
            Button(action: {
                appState.broadcast.toggleStreaming()
            }) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.broadcast.isStreaming ? BroadcastColors.programRed : Color.white.opacity(0.3))
                        .frame(width: 8, height: 8)
                        .shadow(color: appState.broadcast.isStreaming ? BroadcastColors.programRed : .clear, radius: 4)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        Text(appState.broadcast.isStreaming ? "STREAMING" : "STREAM")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                        if appState.broadcast.isStreaming {
                            Text(appState.broadcast.telemetry.formattedStreamTime)
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.programRed)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(appState.broadcast.isStreaming ? BroadcastColors.programRed.opacity(0.2) : BroadcastColors.cardBg)
                .foregroundColor(appState.broadcast.isStreaming ? .white : BroadcastColors.textSecondary)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            
            // RECORD BUTTON
            Button(action: {
                appState.broadcast.toggleRecording()
            }) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.broadcast.isRecording ? BroadcastColors.programRed : Color.white.opacity(0.3))
                        .frame(width: 8, height: 8)
                        .shadow(color: appState.broadcast.isRecording ? BroadcastColors.programRed : .clear, radius: 4)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        Text(appState.broadcast.isRecording ? "RECORDING" : "RECORD")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                        if appState.broadcast.isRecording {
                            Text(appState.broadcast.telemetry.formattedRecordTime)
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.programRed)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(appState.broadcast.isRecording ? BroadcastColors.programRed.opacity(0.2) : BroadcastColors.cardBg)
                .foregroundColor(appState.broadcast.isRecording ? .white : BroadcastColors.textSecondary)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(appState.broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            
            Spacer()
            
            // WORKSPACE TAB PICKER
            HStack(spacing: 4) {
                TabButton(title: "Live Studio", icon: "slider.horizontal.3", isSelected: appState.activeStudioTab == 0) {
                    appState.activeStudioTab = 0
                }
                TabButton(title: "Worship Schedule", icon: "book.closed.fill", isSelected: appState.activeStudioTab == 1) {
                    appState.activeStudioTab = 1
                }
                TabButton(title: "Stage Display", icon: "tv.fill", isSelected: appState.activeStudioTab == 2) {
                    appState.activeStudioTab = 2
                }
                TabButton(title: "Audio Mixer", icon: "speaker.wave.3.fill", isSelected: appState.activeStudioTab == 3) {
                    appState.activeStudioTab = 3
                }
                TabButton(title: "Encoders", icon: "gearshape.fill", isSelected: appState.activeStudioTab == 4) {
                    appState.activeStudioTab = 4
                }
            }
            .padding(3)
            .background(BroadcastColors.panelBg)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            
            Spacer()
            
            // EXTERNAL WINDOW POPOUT BUTTONS
            HStack(spacing: 6) {
                // FOH Projector Window
                Button(action: {
                    appState.isFOHWindowOpen.toggle()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "projector.fill")
                        Text("FOH")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(appState.isFOHWindowOpen ? BroadcastColors.worshipPurple : BroadcastColors.cardBg)
                    .foregroundColor(appState.isFOHWindowOpen ? .white : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                
                // Stage Display Window
                Button(action: {
                    appState.isStageWindowOpen.toggle()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "tv")
                        Text("STAGE")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(appState.isStageWindowOpen ? BroadcastColors.cueCyan : BroadcastColors.cardBg)
                    .foregroundColor(appState.isStageWindowOpen ? .black : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                
                // Multiview Window
                Button(action: {
                    appState.isMultiviewWindowOpen.toggle()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "square.grid.2x2")
                        Text("MULTIVIEW")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(appState.isMultiviewWindowOpen ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                    .foregroundColor(appState.isMultiviewWindowOpen ? .black : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(BroadcastColors.panelBg)
    }
}

public struct TabButton: View {
    public var title: String
    public var icon: String
    public var isSelected: Bool
    public var action: () -> Void
    
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .bold : .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
            .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.borderBright : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// Bottom Telemetry Status Bar
public struct BottomStatusBar: View {
    @ObservedObject public var appState: AppState
    
    public var body: some View {
        HStack(spacing: 16) {
            // Live Clock
            HStack(spacing: 5) {
                Image(systemName: "clock")
                    .foregroundColor(BroadcastColors.cueCyan)
                Text(appState.liveClock)
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
            }
            
            Divider().frame(height: 14).background(BroadcastColors.borderSubtle)
            
            // Metal FPS
            HStack(spacing: 4) {
                Text("METAL:")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1f FPS", appState.compositor.renderFPS))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.previewGreen)
            }
            
            // GPU Engine Time
            HStack(spacing: 4) {
                Text("GPU:")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1f ms", appState.compositor.gpuTimeMs))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.cueCyan)
            }
            
            // CPU Load
            HStack(spacing: 4) {
                Text("CPU:")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1f%%", appState.broadcast.telemetry.cpuUsagePercent))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            
            // Bitrate if streaming
            if appState.broadcast.isStreaming {
                Divider().frame(height: 14).background(BroadcastColors.borderSubtle)
                HStack(spacing: 4) {
                    Text("BITRATE:")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    Text("\(appState.broadcast.telemetry.liveBitrateKbps) kbps")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.programRed)
                }
            }
            
            Spacer()
            
            // Active slide indication
            if let slide = appState.fusion.activeSlide, let item = appState.fusion.activeItem {
                HStack(spacing: 6) {
                    Circle()
                        .fill(BroadcastColors.worshipPurple)
                        .frame(width: 6, height: 6)
                    Text("ON AIR: \(item.title) — \(slide.title)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
        .background(BroadcastColors.panelBg)
    }
}
