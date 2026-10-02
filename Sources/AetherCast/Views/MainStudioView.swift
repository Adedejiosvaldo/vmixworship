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
                    // EASYWORSHIP SCRIPTURES STUDIO (Complete Offline Bible Workstation)
                    ScripturesWorkspaceView(appState: appState)
                case 3:
                    // STAGE DISPLAY / CONFIDENCE MONITOR
                    StageDisplayView(appState: appState)
                        .padding(10)
                case 4:
                    // AUDIO CONSOLE
                    AudioConsoleView(audio: appState.audio)
                        .padding(10)
                case 5:
                    // BROADCAST & HARDWARE ENCODERS & SWITCHER BEHAVIOR
                    BroadcastSettingsView(broadcast: appState.broadcast, compositor: appState.compositor, appState: appState)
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
        VStack(spacing: 8) {
            // Upper: Dual Bus Preview & Program Monitors
            DualBusView(appState: appState)
            
            // Middle: DSK 1-4 Overlays & EasyWorship Modifiers Bar
            DSKOverlayBar(appState: appState)
            
            // Lower: Live Input Matrix (Full width by default) + Optional Quick Lyrics Drawer
            HStack(alignment: .top, spacing: 8) {
                InputMatrixView(appState: appState)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                
                if appState.showQuickPresentationBar {
                    VStack(spacing: 6) {
                        SlideSelectorView(appState: appState)
                        HighSpeedScriptureBar(appState: appState)
                    }
                    .frame(width: 360)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(8)
    }
    
    // TAB 1: EASYWORSHIP SCHEDULE WORKSPACE
    private var presentationWorkspace: some View {
        HStack(spacing: 10) {
            ScheduleListView(fusion: appState.fusion)
                .frame(width: 270)
            
            VStack(spacing: 8) {
                SlideSelectorView(appState: appState)
                HighSpeedScriptureBar(appState: appState)
            }
            .frame(maxWidth: .infinity)
            
            SongManagerView(fusion: appState.fusion)
                .frame(width: 360)
        }
        .padding(10)
    }
}

// Top Studio Toolbar
public struct TopStudioToolbar: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @State private var isOutputSheetOpen: Bool = false
    
    public var body: some View {
        HStack(spacing: 10) {
            // Hardware Logo & Title
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.below.square.and.square.filled")
                    .font(.system(size: 15))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text("AETHERCAST")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        Text("PRO")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(BroadcastColors.surfaceBg)
                            .foregroundColor(BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    Text("BROADCAST & WORSHIP")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(BroadcastColors.textMuted)
                }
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
                        .font(.system(size: 9))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 3) {
                            Text(appState.currentProjectName)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            
                            Image(systemName: "chevron.down")
                                .font(.system(size: 7))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        
                        Text(appState.hasUnsavedChanges ? "Auto-Saving..." : appState.persistence.autoSaveStatus)
                            .font(.system(size: 7, weight: .medium, design: .monospaced))
                            .foregroundColor(appState.hasUnsavedChanges ? BroadcastColors.overlayAmber : BroadcastColors.previewGreen)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .help("Setup Presets: Save, Open, or Auto-Save your studio configuration")
            
            Divider().frame(height: 20).background(BroadcastColors.borderSubtle)
            
            // OUTPUT ROUTING HUB BUTTON
            Button(action: {
                isOutputSheetOpen = true
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.right.video.fill")
                        .font(.system(size: 9))
                        .foregroundColor(routing.isFOHFullscreenActive || routing.isVirtualCameraActive ? BroadcastColors.previewGreen : BroadcastColors.cueCyan)
                    
                    Text("OUTPUTS")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                    
                    if routing.isFOHFullscreenActive {
                        Circle().fill(BroadcastColors.previewGreen).frame(width: 5, height: 5)
                    }
                    if routing.isVirtualCameraActive {
                        Circle().fill(BroadcastColors.cueCyan).frame(width: 5, height: 5)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(routing.isFOHFullscreenActive ? BroadcastColors.previewGreen : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isOutputSheetOpen) {
                OutputSettingsSheet(appState: appState)
            }
            
            // STREAM BUTTON
            Button(action: {
                appState.broadcast.toggleStreaming()
            }) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(appState.broadcast.isStreaming ? BroadcastColors.programRed : Color.white.opacity(0.3))
                        .frame(width: 6, height: 6)
                    
                    Text(appState.broadcast.isStreaming ? "ON AIR \(appState.broadcast.telemetry.formattedStreamTime)" : "STREAM")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(appState.broadcast.isStreaming ? .white : BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            
            // RECORD BUTTON
            Button(action: {
                appState.broadcast.toggleRecording()
            }) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(appState.broadcast.isRecording ? BroadcastColors.programRed : Color.white.opacity(0.3))
                        .frame(width: 6, height: 6)
                    
                    Text(appState.broadcast.isRecording ? "REC \(appState.broadcast.telemetry.formattedRecordTime)" : "RECORD")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(appState.broadcast.isRecording ? .white : BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(appState.broadcast.isRecording ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(appState.broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            
            // QUICK BIBLE SHORTCUT BUTTON
            Button(action: {
                if appState.activeStudioTab == 2 {
                    appState.activeStudioTab = 0
                } else {
                    appState.activeStudioTab = 2
                }
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "book.pages.fill")
                        .font(.system(size: 9))
                        .foregroundColor(appState.activeStudioTab == 2 ? BroadcastColors.cueCyan : BroadcastColors.textSecondary)
                    Text("BIBLE")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(appState.activeStudioTab == 2 ? .white : BroadcastColors.textPrimary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(appState.activeStudioTab == 2 ? BroadcastColors.surfaceBg : BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(appState.activeStudioTab == 2 ? BroadcastColors.cueCyan : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help("Open dedicated Scriptures & Bible Studio (Cmd+B)")
            .keyboardShortcut("b", modifiers: [.command])
            
            Spacer()
            
            // WORKSPACE TAB PICKER
            HStack(spacing: 2) {
                TabButton(title: "Studio", icon: "slider.horizontal.3", isSelected: appState.activeStudioTab == 0) {
                    appState.activeStudioTab = 0
                }
                TabButton(title: "Worship Schedule", icon: "book.closed.fill", isSelected: appState.activeStudioTab == 1) {
                    appState.activeStudioTab = 1
                }
                TabButton(title: "Scriptures", icon: "book.pages.fill", isSelected: appState.activeStudioTab == 2) {
                    appState.activeStudioTab = 2
                }
                TabButton(title: "Stage Display", icon: "tv.fill", isSelected: appState.activeStudioTab == 3) {
                    appState.activeStudioTab = 3
                }
                TabButton(title: "Audio Mixer", icon: "speaker.wave.3.fill", isSelected: appState.activeStudioTab == 4) {
                    appState.activeStudioTab = 4
                }
                TabButton(title: "Settings", icon: "gearshape.fill", isSelected: appState.activeStudioTab == 5) {
                    appState.activeStudioTab = 5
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
                    .font(.system(size: 9))
                Text(title)
                    .font(.system(size: 10, weight: isSelected ? .bold : .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
            .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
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
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            
            Divider().frame(height: 12).background(BroadcastColors.borderSubtle)
            
            // Metal FPS
            HStack(spacing: 4) {
                Text("FPS:")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1f", appState.compositor.renderFPS))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            
            // GPU
            HStack(spacing: 4) {
                Text("GPU:")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1fms", appState.compositor.gpuTimeMs))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            
            // CPU Load
            HStack(spacing: 4) {
                Text("CPU:")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(String(format: "%.1f%%", appState.broadcast.telemetry.cpuUsagePercent))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            
            Spacer()
            
            // Active slide indication
            if let slide = appState.fusion.activeSlide, let item = appState.fusion.activeItem {
                HStack(spacing: 5) {
                    Circle()
                        .fill(BroadcastColors.borderBright)
                        .frame(width: 5, height: 5)
                    Text("ACTIVE: \(item.title) — \(slide.title)")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(BroadcastColors.panelBg)
    }
}
