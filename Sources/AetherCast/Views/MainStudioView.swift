import SwiftUI
import AppKit

public struct MainStudioView: View {
    @ObservedObject public var appState: AppState
    @AppStorage("switcherSidePanel") private var isSwitcherSidePanelShown = true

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

    // TAB 0: SWITCHER — pictures, bus keys, then small inputs beside the audio strips
    private var liveStudioWorkspace: some View {
        GeometryReader { geo in
            let gap = Console.gap
            let width = geo.size.width - gap * 2
            let baseKey = min(50, max(34, geo.size.height * 0.048))
            let picture = ((width - TransitionColumn.width) / 2 - DualBusView.inset * 2) * 9 / 16
            let pictures = picture + DualBusView.headerHeight + DualBusView.inset
            // Pictures first, but always keep one row of inputs (and the audio strips) below.
            let room = geo.size.height - BusPanel.height(keyHeight: baseKey) - 222 - gap * 4
            let monitors = max(262, min(pictures, room))
            // Between one row of inputs and two, the bus keys grow into the spare height.
            let lower = geo.size.height - monitors - BusPanel.height(keyHeight: baseKey) - gap * 4
            let keyHeight = lower > 250 && lower < 395 ? min(66, baseKey + (lower - 250) / 2) : baseKey
            VStack(spacing: gap) {
                DualBusView(appState: appState)
                    .frame(height: monitors)
                BusPanel(appState: appState, keyHeight: keyHeight, overlayWidth: min(330, max(270, geo.size.width * 0.22)))
                HStack(spacing: gap) {
                    InputMatrixView(appState: appState)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if isSwitcherSidePanelShown {
                        AudioMixerPanel(audio: appState.audio, maxWidth: min(540, geo.size.width * 0.36))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .padding(gap)
        }
        .background(Console.ground)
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
    @ObservedObject private var broadcast = BroadcastEngine.shared
    @Environment(\.openWindow) private var openWindow

    init(appState: AppState) { self.appState = appState }

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .principal) { tabs }
                .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .primaryAction) { outputs }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .principal) { tabs }
            ToolbarItem(placement: .primaryAction) { outputs }
        }
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            tab("Switcher", .switcher)
            tab("Presentation", .presentation)
            if appState.isStageDisplayEnabled { tab("Stage", .stage) }
            tab("Settings", .settings)
        }
    }

    private func tab(_ title: String, _ tab: StudioTab) -> some View {
        let isOn = appState.activeStudioTab == tab.rawValue
        return Button { appState.activeStudioTab = tab.rawValue } label: {
            Text(title)
                .font(.system(size: 13, weight: isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: Console.corner).fill(isOn ? BroadcastColors.cardHover : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var outputs: some View {
        HStack(spacing: 4) {
            Menu {
                Button("Projector (Front of House)") { openWindow(id: "foh-window") }
                Button("Stage Monitor") { openWindow(id: "stage-window") }
                Button("Multiview") { openWindow(id: "multiview-window") }
                Divider()
                Button("Display Settings…") { appState.openSettings(.displays) }
            } label: {
                MenuLegend(title: "Screens")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.consoleKey())
            .fixedSize()
            .help("Open the projector, stage monitor or multiview window")

            Button { broadcast.toggleStreamingFromUI() } label: {
                Text(broadcast.isStreaming ? "On Air \(broadcast.formattedStreamTime)"
                     : (broadcast.isConnectingStream ? "Connecting…" : "Stream"))
                    .monospacedDigit()
            }
            .buttonStyle(.consoleKey(lit: broadcast.isStreaming ? Console.red
                                     : (broadcast.isConnectingStream ? Console.amber : nil)))
            .help(broadcast.isStreaming ? "Stop the live stream (⇧⌘L)" : "Start the live stream (⇧⌘L)")

            Button { broadcast.toggleRecordingFromUI() } label: {
                Text(broadcast.isRecording ? "Rec \(broadcast.formattedRecordTime)" : "Record")
                    .monospacedDigit()
            }
            .buttonStyle(.consoleKey(lit: broadcast.isRecording ? Console.red : nil))
            .help(broadcast.isRecording ? "Stop recording (⇧⌘R)" : "Start recording (⇧⌘R)")
        }
        .fixedSize()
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
