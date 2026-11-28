import SwiftUI
import AppKit

public struct MainStudioView: View {
    @ObservedObject public var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            // 1. TOP HEADER BAR
            TopStudioToolbar(appState: appState)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // 2. CENTRAL WORKSPACE (Flush Split-Pane Architecture)
            Group {
                switch appState.activeStudioTab {
                case 0:
                    liveStudioWorkspace
                case 1:
                    PresentationWorkspaceView(appState: appState)
                case 2 where appState.isStageDisplayEnabled:
                    StageDisplayView(appState: appState)
                case 3:
                    SettingsView(appState: appState)
                default:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // 3. BOTTOM STATUS BAR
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

    // TAB 0: SWITCHER (Flush Split Panes)
    private var liveStudioWorkspace: some View {
        VStack(spacing: 0) {
            // Upper: Dual Bus Preview & Program Monitors
            DualBusView(appState: appState)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // Middle: Overlays & Slide Controls Strip
            OverlayBar(appState: appState)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // Lower: Inputs and Audio Mixer Split Pane
            HStack(alignment: .top, spacing: 0) {
                InputMatrixView(appState: appState)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(BroadcastColors.borderSubtle)
                    .frame(width: 1)

                AudioMixerPanel(audio: appState.audio)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

// MARK: - Title bar behaviour for the custom top bar

/// The app draws its own top bar where the macOS title bar would be, so this view
/// gives that bar's empty space real title-bar behaviour: drag to move, double-click
/// to zoom (honouring System Settings › Desktop & Dock › "Double-click a window's
/// title bar to…"), and a window that opens filling the screen.
public struct WindowAccessor: NSViewRepresentable {
    public init() {}
    public func makeNSView(context: Context) -> NSView { TitleBarAreaView() }
    public func updateNSView(_ nsView: NSView, context: Context) {}
}

final class TitleBarAreaView: NSView {
    private static var filledWindows = Set<ObjectIdentifier>()

    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2 {
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window.miniaturize(nil)
            case "None": break
            default: window.zoom(nil)
            }
        } else {
            window.performDrag(with: event)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.isMovableByWindowBackground = false
        window.collectionBehavior.insert(.fullScreenPrimary)
        // Open filling the screen, once per window (not on every layout pass).
        let id = ObjectIdentifier(window)
        guard !Self.filledWindows.contains(id) else { return }
        Self.filledWindows.insert(id)
        DispatchQueue.main.async {
            guard let screen = window.screen ?? NSScreen.main else { return }
            window.setFrame(screen.visibleFrame, display: true, animate: false)
        }
    }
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
            HStack(spacing: 5) {
                if isActive {
                    Circle()
                        .fill(BroadcastColors.previewGreen)
                        .frame(width: 5, height: 5)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .regular))
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isActive ? BroadcastColors.cardBg : Color.clear)
            )
            .foregroundColor(isActive ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(isActive ? BroadcastColors.borderMedium : BroadcastColors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.broadcastPress)
        .help(tooltip)
    }
}

// MARK: - Top Studio Toolbar (OpenCode-Style Minimalist Header)
public struct TopStudioToolbar: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @ObservedObject private var broadcast = BroadcastEngine.shared
    @ObservedObject private var audio = AudioMixerEngine.shared
    @Environment(\.openWindow) private var openWindow

    public var body: some View {
        HStack(spacing: 10) {
            // 1. TRAFFIC LIGHTS CLEARANCE
            Color.clear
                .frame(width: 68, height: 40)

            // 2. BREADCRUMB PROJECT SELECTOR (OpenCode style: "AetherCast / Project Name ⌄")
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
                Text("AetherCast  /  \(appState.currentProjectName)\(appState.hasUnsavedChanges ? " •" : "")")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Setup Presets: Save, Open, or Auto-Save your studio configuration")

            Spacer()

            // 3. CENTER WORKSPACE TABS
            HStack(spacing: 2) {
                TabButton(title: "Switcher", icon: "slider.horizontal.3", isSelected: appState.activeStudioTab == 0) {
                    appState.activeStudioTab = 0
                }
                TabButton(title: "Presentation", icon: "text.below.photo", isSelected: appState.activeStudioTab == 1) {
                    appState.activeStudioTab = 1
                }
                if appState.isStageDisplayEnabled {
                    TabButton(title: "Stage", icon: "tv", isSelected: appState.activeStudioTab == 2) {
                        appState.activeStudioTab = 2
                    }
                }
                TabButton(title: "Settings", icon: "gearshape", isSelected: appState.activeStudioTab == 3) {
                    appState.activeStudioTab = 3
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(BroadcastColors.canvasBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            .layoutPriority(3)

            Spacer()

            // 4. QUICK OUTPUT WINDOW LAUNCHERS
            HStack(spacing: 4) {
                OutputWindowLauncherButton(
                    title: "FOH",
                    icon: "display",
                    tooltip: "Open Front of House (FOH) Sanctuary Projector Window",
                    isActive: routing.isFOHFullscreenActive
                ) {
                    openWindow(id: "foh-window")
                }

                OutputWindowLauncherButton(
                    title: "Stage",
                    icon: "tv",
                    tooltip: "Open Stage Confidence Monitor Window",
                    isActive: routing.isStageFullscreenActive || appState.stageAlert.isActive
                ) {
                    openWindow(id: "stage-window")
                }

                OutputWindowLauncherButton(
                    title: "Multiview",
                    icon: "square.grid.3x3",
                    tooltip: "Open 9-Grid Broadcast Multiviewer Window",
                    isActive: false
                ) {
                    openWindow(id: "multiview-window")
                }

                Button(action: {
                    appState.openSettings(.displays)
                }) {
                    Image(systemName: "slider.horizontal.2.square")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.white.opacity(0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.broadcastPress)
                .help("Configure external displays and projector routing")
            }

            // 5. COMPACT MASTER LEVEL BAR
            HStack(spacing: 4) {
                VStack(spacing: 2) {
                    miniVUMeterBar(level: audio.masterPeakLeft)
                    miniVUMeterBar(level: audio.masterPeakRight)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(BroadcastColors.canvasBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            .help("Master Stereo Peak Meter")

            // 6. STREAM SWITCH
            Button(action: {
                broadcast.toggleStreaming()
            }) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(
                            broadcast.isStreaming ? Color.white :
                            broadcast.isConnectingStream ? BroadcastColors.overlayAmber :
                            BroadcastColors.programRed
                        )
                        .frame(width: 6, height: 6)

                    Text(broadcast.isStreaming ? "On Air · \(broadcast.formattedStreamTime)" : (broadcast.isConnectingStream ? "Connecting…" : "Stream"))
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(broadcast.isStreaming ? .white : BroadcastColors.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(
                            broadcast.isStreaming ? BroadcastColors.programRed :
                            broadcast.isConnectingStream ? BroadcastColors.overlayAmber.opacity(0.25) :
                            BroadcastColors.surfaceBg
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(
                            broadcast.isStreaming ? BroadcastColors.programRed :
                            broadcast.isConnectingStream ? BroadcastColors.overlayAmber :
                            BroadcastColors.borderMedium,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.broadcastPress)
            .help(broadcast.isStreaming ? "Stop Live Stream (⇧⌘L)" : "Start Live Stream (⇧⌘L)")

            // 7. RECORD SWITCH
            Button(action: {
                broadcast.toggleRecording()
            }) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(broadcast.isRecording ? Color.white : BroadcastColors.textMuted)
                        .frame(width: 6, height: 6)

                    Text(broadcast.isRecording ? "Rec · \(broadcast.formattedRecordTime)" : "Record")
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(broadcast.isRecording ? .white : BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.surfaceBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .buttonStyle(.broadcastPress)
            .help(broadcast.isRecording ? "Stop Master Recording (⇧⌘R)" : "Start Master Recording (⇧⌘R)")
        }
        .padding(.trailing, 12)
        .frame(height: 42)
        .background(WindowAccessor())   // above the fill, below the controls
        .background(BroadcastColors.panelBg)
    }

    private func miniVUMeterBar(level: Float) -> some View {
        let segs = 6
        return HStack(spacing: 1.5) {
            ForEach(0..<segs, id: \.self) { i in
                let thresh = Float(i + 1) / Float(segs)
                let isLit = level >= thresh
                Rectangle()
                    .fill(
                        isLit ?
                            (i == 5 ? BroadcastColors.vuRed : (i >= 4 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen)) :
                            Color.white.opacity(0.08)
                    )
                    .frame(width: 4, height: 3.5)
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
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .regular))
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 4.5)
                    .fill(isSelected ? BroadcastColors.cardBg : Color.clear)
            )
            .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
            .overlay(
                RoundedRectangle(cornerRadius: 4.5)
                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.broadcastPress)
    }
}

// Bottom status bar: clock, notices, what's live, CPU.
public struct BottomStatusBar: View {
    @ObservedObject public var appState: AppState

    public var body: some View {
        HStack(spacing: 12) {
            Text(appState.liveClock)
                .monospacedDigit()
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(BroadcastColors.textMuted)

            if let notice = appState.operatorNotice {
                HStack(spacing: 5) {
                    Image(systemName: notice.undoAvailable ? "arrow.uturn.backward" : "info.circle")
                        .font(.system(size: 11, weight: .medium))
                    Text(notice.undoAvailable ? "\(notice.message)  ⌘Z to undo" : notice.message)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundColor(BroadcastColors.textSecondary)
                .help(notice.message)
                .transition(.opacity)
            }

            Spacer()

            if let slide = appState.fusion.activeSlide, let item = appState.fusion.activeItem {
                HStack(spacing: 6) {
                    Circle().fill(BroadcastColors.programRed).frame(width: 5, height: 5)
                    Text("\(item.title) — \(slide.title)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text("CPU \(String(format: "%.0f%%", appState.broadcast.cpuUsagePercent))")
                .monospacedDigit()
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(BroadcastColors.textMuted)
                .help("AetherCast's processor use (100% = one core)")
        }
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(BroadcastColors.panelBg)
        .animation(.easeInOut(duration: 0.2), value: appState.operatorNotice)
    }
}
