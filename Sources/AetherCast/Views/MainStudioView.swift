import SwiftUI
import AppKit

public struct MainStudioView: View {
    @ObservedObject public var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            // CENTRAL WORKSPACE (Flush Split-Pane Architecture)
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

            // BOTTOM STATUS BAR
            BottomStatusBar(appState: appState)
        }
        .background(BroadcastColors.canvasBg)
        .background(WindowAccessor())
        .navigationTitle(appState.currentProjectName)
        .navigationSubtitle(appState.hasUnsavedChanges ? "Edited" : "")
        .toolbarTitleMenu { SetupMenuItems(appState: appState) }
        .toolbar { StudioToolbar(appState: appState) }
        .toolbarBackground(BroadcastColors.panelBg, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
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

// MARK: - Window setup

/// Opens the main window filling the screen (once per window) and allows real full screen.
/// Drag, double-click to zoom and the green button come from the native title bar.
public struct WindowAccessor: NSViewRepresentable {
    public init() {}
    public func makeNSView(context: Context) -> NSView { WindowSetupView() }
    public func updateNSView(_ nsView: NSView, context: Context) {}
}

final class WindowSetupView: NSView {
    private static var filledWindows = Set<ObjectIdentifier>()

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.collectionBehavior.insert(.fullScreenPrimary)
        let id = ObjectIdentifier(window)
        guard !Self.filledWindows.contains(id) else { return }
        Self.filledWindows.insert(id)
        DispatchQueue.main.async {
            guard let screen = window.screen ?? NSScreen.main else { return }
            window.setFrame(screen.visibleFrame, display: true, animate: false)
        }
    }
}

// MARK: - Native window toolbar

/// The Setup menu, shown from the window title (click the title's chevron).
struct SetupMenuItems: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Button("New Setup") { appState.newSetup() }
        Button("Open Setup…") { appState.openSetup() }
        Button("Save Setup") { appState.saveCurrentSetup() }
        Button("Save Setup As…") { appState.saveSetupAs() }
        Divider()
        Button("Restore Sunday Template") { appState.loadDemoSetup() }
        Button("Show Setups in Finder") { NSWorkspace.shared.open(appState.persistence.defaultSetupsDirectory) }
        if !appState.persistence.recentProjects.isEmpty {
            Divider()
            Menu("Open Recent") {
                ForEach(appState.persistence.recentProjects, id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { appState.openSetup(at: url) }
                }
                Divider()
                Button("Clear Menu") { appState.persistence.clearRecentProjects() }
            }
        }
    }
}

struct StudioToolbar: ToolbarContent {
    @ObservedObject var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @ObservedObject private var broadcast = BroadcastEngine.shared
    @Environment(\.openWindow) private var openWindow

    init(appState: AppState) { self.appState = appState }

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Workspace", selection: $appState.activeStudioTab) {
                Text("Switcher").tag(0)
                Text("Presentation").tag(1)
                if appState.isStageDisplayEnabled { Text("Stage").tag(2) }
                Text("Settings").tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Switch workspace")
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button("Projector (Front of House)") { openWindow(id: "foh-window") }
                Button("Stage Monitor") { openWindow(id: "stage-window") }
                Button("Multiview") { openWindow(id: "multiview-window") }
                Divider()
                Button("Display Settings…") { appState.openSettings(.displays) }
            } label: {
                Label("Screens", systemImage: routing.isFOHFullscreenActive ? "display.2" : "display")
            }
            .help("Open the projector, stage monitor or multiview window")

            MasterMeter()
                .help("Master level")

            Button(action: { broadcast.toggleStreaming() }) {
                Label(broadcast.isStreaming ? "On Air \(broadcast.formattedStreamTime)" :
                        (broadcast.isConnectingStream ? "Connecting…" : "Stream"),
                      systemImage: "dot.radiowaves.left.and.right")
                    .labelStyle(.titleAndIcon)
                    .monospacedDigit()
                    .foregroundStyle(broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.textPrimary)
            }
            .help(broadcast.isStreaming ? "Stop the live stream (⇧⌘L)" : "Start the live stream (⇧⌘L)")

            Button(action: { broadcast.toggleRecording() }) {
                Label(broadcast.isRecording ? "Rec \(broadcast.formattedRecordTime)" : "Record",
                      systemImage: broadcast.isRecording ? "record.circle.fill" : "record.circle")
                    .labelStyle(.titleAndIcon)
                    .monospacedDigit()
                    .foregroundStyle(broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.textPrimary)
            }
            .help(broadcast.isRecording ? "Stop recording (⇧⌘R)" : "Start recording (⇧⌘R)")
        }
    }
}

/// Two thin stereo bars, sized for the toolbar.
private struct MasterMeter: View {
    @ObservedObject private var audio = AudioMixerEngine.shared

    var body: some View {
        VStack(spacing: 3) {
            bar(audio.masterPeakLeft)
            bar(audio.masterPeakRight)
        }
        .frame(width: 44)
        .padding(.horizontal, 4)
        .accessibilityLabel("Master level")
    }

    private func bar(_ level: Float) -> some View {
        GeometryReader { geo in
            let l = CGFloat(min(max(level, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(BroadcastColors.track)
                Capsule()
                    .fill(l > 0.9 ? BroadcastColors.vuRed : (l > 0.7 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen))
                    .frame(width: geo.size.width * l)
            }
        }
        .frame(height: 3)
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
