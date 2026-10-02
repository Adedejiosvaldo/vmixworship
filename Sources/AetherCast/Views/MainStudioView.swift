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
                    // SWITCHER (inputs, overlays and audio mixer)
                    liveStudioWorkspace
                case 1:
                    PresentationWorkspaceView(appState: appState)
                case 2 where appState.isStageDisplayEnabled:
                    StageDisplayView(appState: appState)
                        .padding(10)
                case 3:
                    SettingsView(appState: appState)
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
        .alert("Output problem", isPresented: Binding(
            get: { appState.broadcast.lastError != nil },
            set: { if !$0 { appState.broadcast.lastError = nil } }
        )) {
            if appState.broadcast.lastError?.contains("Settings") == true {
                Button("Open Settings") {
                    appState.openSettings(appState.broadcast.lastError?.contains("Recording") == true ? .recording : .streaming)
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(appState.broadcast.lastError ?? "")
        }
    }
    
    // TAB 0: SWITCHER
    private var liveStudioWorkspace: some View {
        VStack(spacing: 8) {
            // Upper: Dual Bus Preview & Program Monitors
            DualBusView(appState: appState)
            
            // Middle: overlays and slide controls
            OverlayBar(appState: appState)
            
            // Lower: inputs and audio mixer side by side
            HStack(alignment: .top, spacing: 8) {
                InputMatrixView(appState: appState)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                
                AudioMixerPanel(audio: appState.audio)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(8)
    }
}

// Top Studio Toolbar
public struct TopStudioToolbar: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @ObservedObject private var broadcast = BroadcastEngine.shared
    
    public var body: some View {
        HStack(spacing: 10) {
            // Hardware Logo & Title
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.below.square.and.square.filled")
                    .font(.system(size: 15))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Text("AetherCast")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
            }
            
            Divider().frame(height: 20).background(BroadcastColors.borderSubtle)
            
            // PRESET & SETUP MENU
            Menu {
                Section("Setup & Presets") {
                    Button {
                        appState.newSetup()
                    } label: {
                        Label("New Setup (Blank)", systemImage: "plus.app")
                    }
                    
                    Button {
                        appState.openSetup()
                    } label: {
                        Label("Open Setup...", systemImage: "folder")
                    }
                    
                    Button {
                        appState.saveCurrentSetup()
                    } label: {
                        Label("Save Setup", systemImage: "square.and.arrow.down")
                    }
                    
                    Button {
                        appState.saveSetupAs()
                    } label: {
                        Label("Save Setup As...", systemImage: "square.and.arrow.down.fill")
                    }
                }
                
                Section("Templates") {
                    Button {
                        appState.loadDemoSetup()
                    } label: {
                        Label("Restore Church Sunday Template", systemImage: "sparkles")
                    }
                }
                
                if !appState.persistence.recentProjects.isEmpty {
                    Section("Recent Setups") {
                        ForEach(appState.persistence.recentProjects, id: \.self) { url in
                            Button(url.lastPathComponent) {
                                appState.openSetup(at: url)
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "folder.badge.gearshape")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 3) {
                            Text(appState.currentProjectName)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        
                        Text(appState.hasUnsavedChanges ? "Auto-Saving..." : appState.persistence.autoSaveStatus)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(appState.hasUnsavedChanges ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .help("Setup Presets: Save, Open, or Auto-Save your studio configuration")
            
            Spacer()
            
            // WORKSPACE TAB PICKER
            HStack(spacing: 2) {
                TabButton(title: "Switcher", icon: "slider.horizontal.3", isSelected: appState.activeStudioTab == 0) {
                    appState.activeStudioTab = 0
                }
                TabButton(title: "Presentation", icon: "book.closed.fill", isSelected: appState.activeStudioTab == 1) {
                    appState.activeStudioTab = 1
                }
                if appState.isStageDisplayEnabled {
                    TabButton(title: "Stage", icon: "tv.fill", isSelected: appState.activeStudioTab == 2) {
                        appState.activeStudioTab = 2
                    }
                }
                TabButton(title: "Settings", icon: "gearshape.fill", isSelected: appState.activeStudioTab == 3) {
                    appState.activeStudioTab = 3
                }
            }
            .padding(2)
            .background(BroadcastColors.canvasBg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            
            Spacer()
            
            // OUTPUT ROUTING HUB BUTTON
            Button(action: {
                appState.openSettings(.displays)
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.right.video.fill")
                        .font(.system(size: 11))
                        .foregroundColor(routing.isFOHFullscreenActive ? BroadcastColors.accent : BroadcastColors.textSecondary)
                    
                    Text("Outputs")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    
                    if routing.isFOHFullscreenActive {
                        Circle().fill(BroadcastColors.accent).frame(width: 5, height: 5)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(routing.isFOHFullscreenActive ? BroadcastColors.accent : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help("Projector and stage display settings")
            
            // STREAM BUTTON
            Button(action: {
                broadcast.toggleStreaming()
            }) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(appState.broadcast.isStreaming ? BroadcastColors.programRed : Color.white.opacity(0.3))
                        .frame(width: 6, height: 6)
                    
                    Text(broadcast.isStreaming ? "ON AIR \(broadcast.formattedStreamTime)" : (broadcast.isConnectingStream ? "Connecting…" : "Stream"))
                        .monospacedDigit()
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(appState.broadcast.isStreaming ? .white : BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            
            // RECORD BUTTON
            Button(action: {
                broadcast.toggleRecording()
            }) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(appState.broadcast.isRecording ? BroadcastColors.programRed : Color.white.opacity(0.3))
                        .frame(width: 6, height: 6)
                    
                    Text(broadcast.isRecording ? "REC \(broadcast.formattedRecordTime)" : "Record")
                        .monospacedDigit()
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(appState.broadcast.isRecording ? .white : BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(appState.broadcast.isRecording ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(appState.broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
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
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .bold : .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
            .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// Bottom Telemetry Status Bar
public struct BottomStatusBar: View {
    @ObservedObject public var appState: AppState
    
    public var body: some View {
        HStack(spacing: 12) {
            // Live Clock
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .foregroundColor(BroadcastColors.textMuted)
                Text(appState.liveClock)
                    .monospacedDigit()
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            
            Divider().frame(height: 12).background(BroadcastColors.borderSubtle)
            
            // CPU Load
            HStack(spacing: 4) {
                Text("CPU:")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1f%%", appState.broadcast.cpuUsagePercent))
                    .monospacedDigit()
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            
            Spacer()
            
            // Active slide indication
            if let slide = appState.fusion.activeSlide, let item = appState.fusion.activeItem {
                HStack(spacing: 5) {
                    Circle()
                        .fill(BroadcastColors.borderBright)
                        .frame(width: 5, height: 5)
                    Text("ACTIVE: \(item.title) - \(slide.title)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(BroadcastColors.panelBg)
    }
}
