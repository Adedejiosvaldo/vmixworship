import SwiftUI
import AppKit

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

// MARK: - Native Window Accessor (Enables background dragging without intercepting button clicks)
public struct WindowAccessor: NSViewRepresentable {
    public init() {}
    public func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                window.isMovableByWindowBackground = true
            }
        }
        return view
    }
    public func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Quick Output Window Launcher Button
public struct OutputWindowLauncherButton: View {
    public var title: String
    public var icon: String
    public var tooltip: String
    public var isActive: Bool = false
    public var action: () -> Void
    
    public init(title: String, icon: String, tooltip: String, isActive: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tooltip = tooltip
        self.isActive = isActive
        self.action = action
    }
    
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if isActive {
                    Circle()
                        .fill(BroadcastColors.accent)
                        .frame(width: 3.5, height: 3.5)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 3.5)
                    .fill(isActive ? BroadcastColors.accent.opacity(0.18) : Color.white.opacity(0.04))
            )
            .foregroundColor(isActive ? .white : BroadcastColors.textSecondary)
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .stroke(isActive ? BroadcastColors.accent.opacity(0.4) : BroadcastColors.borderSubtle, lineWidth: 0.5)
            )
        }
        .buttonStyle(.broadcastPress(scale: 0.96))
        .help(tooltip)
    }
}

// MARK: - Top Studio Toolbar (Precision Broadcast Console)
public struct TopStudioToolbar: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @ObservedObject private var broadcast = BroadcastEngine.shared
    @ObservedObject private var audio = AudioMixerEngine.shared
    @Environment(\.openWindow) private var openWindow
    
    public var body: some View {
        HStack(spacing: 8) {
            // 1. TRAFFIC LIGHTS CLEARANCE (macOS Close / Minimize / Zoom)
            Color.clear
                .frame(width: 70, height: 38)
            
            Divider()
                .frame(height: 18)
                .background(BroadcastColors.borderMedium)
            
            Text("AetherCast")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .fixedSize()
            
            // 3. PRESET & SETUP MENU BADGE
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
                        
                        Button {
                            NSWorkspace.shared.open(appState.persistence.defaultSetupsDirectory)
                        } label: {
                            Label("Open Setups Folder in Finder", systemImage: "folder.badge.gearshape")
                        }
                    }
                    
                    if !appState.persistence.recentProjects.isEmpty {
                        Section("Recent Setups") {
                            ForEach(appState.persistence.recentProjects, id: \.self) { url in
                                Button(url.lastPathComponent) {
                                    appState.openSetup(at: url)
                                }
                            }
                            
                            Divider()
                            
                            Button(role: .destructive) {
                                appState.persistence.clearRecentProjects()
                            } label: {
                                Label("Clear Recent Setups", systemImage: "trash")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 12))
                            .foregroundColor(BroadcastColors.textSecondary)
                        
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 3) {
                                Text(appState.currentProjectName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(BroadcastColors.textMuted)
                            }
                            
                            HStack(spacing: 3.5) {
                                Circle()
                                    .fill(appState.hasUnsavedChanges ? BroadcastColors.overlayAmber : BroadcastColors.previewGreen.opacity(0.85))
                                    .frame(width: 4, height: 4)
                                Text(appState.hasUnsavedChanges ? "Unsaved" : appState.persistence.autoSaveStatus)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(appState.hasUnsavedChanges ? BroadcastColors.overlayAmber : BroadcastColors.textMuted)
                            }
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.white.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                .help("Setup Presets: Save, Open, or Auto-Save your studio configuration")
                
                Spacer()
                
                // 4. CENTER RECESSED WORKSPACE CONSOLE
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
                .padding(2.5)
                .background(
                    RoundedRectangle(cornerRadius: 6.5)
                        .fill(Color(red: 0.065, green: 0.068, blue: 0.078))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6.5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )
                .layoutPriority(3)
                
                Spacer()
                
                // 5. QUICK OUTPUT WINDOW LAUNCHERS DOCK
                HStack(spacing: 3) {
                    // FOH Projector Window
                    OutputWindowLauncherButton(
                        title: "FOH",
                        icon: "display",
                        tooltip: "Open Front of House (FOH) Sanctuary Projector Window",
                        isActive: routing.isFOHFullscreenActive
                    ) {
                        openWindow(id: "foh-window")
                    }
                    
                    // Stage Display Window
                    OutputWindowLauncherButton(
                        title: "Stage",
                        icon: "tv",
                        tooltip: "Open Stage Confidence Monitor Window",
                        isActive: routing.isStageFullscreenActive || appState.stageAlert.isActive
                    ) {
                        openWindow(id: "stage-window")
                    }
                    
                    // 9-Grid Multiviewer Window
                    OutputWindowLauncherButton(
                        title: "MULTI",
                        icon: "square.grid.3x3.fill",
                        tooltip: "Open 9-Grid Broadcast Multiviewer Window",
                        isActive: false
                    ) {
                        openWindow(id: "multiview-window")
                    }
                    
                    // Displays Routing Settings Shortcut
                    Button(action: {
                        appState.openSettings(.displays)
                    }) {
                        Image(systemName: "slider.horizontal.2.square")
                            .font(.system(size: 12))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .frame(width: 20, height: 21)
                            .background(Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderSubtle, lineWidth: 0.5))
                    }
                    .buttonStyle(.broadcastPress(scale: 0.95))
                    .help("Configure external displays and projector routing")
                }
                .padding(2.5)
                .background(
                    RoundedRectangle(cornerRadius: 6.0)
                        .fill(Color(red: 0.065, green: 0.068, blue: 0.078))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6.0)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )
                
                Divider()
                    .frame(height: 18)
                    .background(BroadcastColors.borderMedium)
                
                // 5.5 LIVE STEREO MASTER VU MINI-METERS
                HStack(spacing: 3) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("L")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BroadcastColors.textMuted)
                        Text("R")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                    VStack(spacing: 2) {
                        miniVUMeterBar(level: audio.masterPeakLeft)
                        miniVUMeterBar(level: audio.masterPeakRight)
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3.5)
                .background(Color(red: 0.065, green: 0.068, blue: 0.078))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                .help("Live Master Stereo Output Peak Meter")
                
                // 6. ILLUMINATED TACTILE STREAM SWITCH
                Button(action: {
                    broadcast.toggleStreaming()
                }) {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(broadcast.isStreaming ? Color.white : (broadcast.isConnectingStream ? BroadcastColors.overlayAmber : BroadcastColors.programRed.opacity(0.7)))
                                .frame(width: 6, height: 6)
                            if broadcast.isStreaming {
                                Circle()
                                    .stroke(Color.white.opacity(0.5), lineWidth: 1.5)
                                    .frame(width: 10, height: 10)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 0) {
                            Text(broadcast.isStreaming ? "ON AIR" : (broadcast.isConnectingStream ? "CONNECTING" : "STREAM"))
                                .font(.system(size: 12, weight: .semibold))
                            if broadcast.isStreaming {
                                Text(broadcast.formattedStreamTime)
                                    .monospacedDigit()
                                    .font(.system(size: 12, weight: .bold))
                            }
                        }
                        .foregroundColor(broadcast.isStreaming ? .white : BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(
                                broadcast.isStreaming ? BroadcastColors.programRed :
                                broadcast.isConnectingStream ? BroadcastColors.overlayAmber :
                                BroadcastColors.cardBg
                            )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(
                                broadcast.isStreaming ? BroadcastColors.programRed :
                                broadcast.isConnectingStream ? BroadcastColors.overlayAmber :
                                BroadcastColors.borderMedium,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.broadcastPress(scale: 0.96))
                .help(broadcast.isStreaming ? "Stop Live Stream (⇧⌘L)" : "Start Live Stream (⇧⌘L)")
                
                // 7. ILLUMINATED TACTILE RECORD SWITCH
                Button(action: {
                    broadcast.toggleRecording()
                }) {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(broadcast.isRecording ? Color.white : BroadcastColors.programRed.opacity(0.7))
                                .frame(width: 6, height: 6)
                            if broadcast.isRecording {
                                Circle()
                                    .stroke(Color.white.opacity(0.5), lineWidth: 1.5)
                                    .frame(width: 10, height: 10)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 0) {
                            Text(broadcast.isRecording ? "REC" : "RECORD")
                                .font(.system(size: 12, weight: .semibold))
                            if broadcast.isRecording {
                                Text(broadcast.formattedRecordTime)
                                    .monospacedDigit()
                                    .font(.system(size: 12, weight: .bold))
                            }
                        }
                        .foregroundColor(broadcast.isRecording ? .white : BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(
                                broadcast.isRecording ? BroadcastColors.programRed :
                                BroadcastColors.cardBg
                            )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress(scale: 0.96))
                .help(broadcast.isRecording ? "Stop Master Recording (⇧⌘R)" : "Start Master Recording (⇧⌘R)")
        }
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(BroadcastColors.panelBg)
        .background(WindowAccessor())
        .overlay(
            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1),
            alignment: .bottom
        )
    }
    
    // Mini 6-segment horizontal VU meter bar helper
    private func miniVUMeterBar(level: Float) -> some View {
        let segs = 6
        return HStack(spacing: 1) {
            ForEach(0..<segs, id: \.self) { i in
                let thresh = Float(i + 1) / Float(segs)
                let isLit = level >= thresh
                Rectangle()
                    .fill(
                        isLit ?
                            (i == 5 ? BroadcastColors.vuRed : (i >= 4 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen)) :
                            Color.white.opacity(0.06)
                    )
                    .frame(width: 4, height: 4)
            }
        }
    }
}

public struct TabButton: View {
    public var title: String
    public var icon: String
    public var isSelected: Bool
    public var action: () -> Void
    
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isSelected ? BroadcastColors.cardBg : Color.clear)
            )
            .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.borderBright : Color.clear, lineWidth: 0.8)
            )
            .overlay(
                // Active top neon illumination accent
                Rectangle()
                    .fill(isSelected ? BroadcastColors.accent : Color.clear)
                    .frame(height: 2),
                alignment: .top
            )
        }
        .buttonStyle(.broadcastPress(scale: 0.97))
    }
}

// Bottom status bar: clock, what's live, CPU. Only real values.
public struct BottomStatusBar: View {
    @ObservedObject public var appState: AppState
    
    public var body: some View {
        HStack(spacing: 12) {
            Text(appState.liveClock)
                .monospacedDigit()
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            // Transient operator notices (removals, fallbacks, undo hints). Amber:
            // the color the app already uses for "overlay state changed, check it".
            if let notice = appState.operatorNotice {
                HStack(spacing: 5) {
                    Image(systemName: notice.undoAvailable ? "arrow.uturn.backward" : "info.circle")
                        .font(.system(size: 12, weight: .semibold))
                    Text(notice.undoAvailable ? "\(notice.message)  ⌘Z to undo" : notice.message)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundColor(BroadcastColors.overlayAmber)
                .help(notice.message)
                .transition(.opacity)
            }
            
            Spacer()
            
            if let slide = appState.fusion.activeSlide, let item = appState.fusion.activeItem {
                HStack(spacing: 6) {
                    Circle().fill(BroadcastColors.programRed).frame(width: 6, height: 6)
                    Text("Live: \(item.title) — \(slide.title)")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textPrimary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            Text("CPU \(String(format: "%.0f%%", appState.broadcast.cpuUsagePercent))")
                .monospacedDigit()
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)
                .help("AetherCast's processor use (100% = one core)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(BroadcastColors.panelBg)
        .overlay(Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1), alignment: .top)
        .animation(.easeInOut(duration: 0.2), value: appState.operatorNotice)
    }
}
