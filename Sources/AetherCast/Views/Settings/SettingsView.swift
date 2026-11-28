import SwiftUI
import AVFoundation

/// Settings, grouped into categories with a sidebar.
public struct SettingsView: View {
    @ObservedObject public var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(SettingsSection.allCases) { section in
                    Button(action: { appState.settingsSection = section }) {
                        Label(section.rawValue, systemImage: section.icon)
                            .font(.system(size: 12, weight: appState.settingsSection == section ? .semibold : .regular))
                            .foregroundColor(appState.settingsSection == section ? .white : BroadcastColors.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(appState.settingsSection == section ? BroadcastColors.accent : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(8)
            .frame(width: 190)
            .background(BroadcastColors.panelBg)

            Divider().background(BroadcastColors.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(appState.settingsSection.rawValue)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)

                    switch appState.settingsSection {
                    case .general: GeneralSettings(appState: appState)
                    case .video: VideoSettings(broadcast: appState.broadcast)
                    case .audio: AudioSettings(audio: AudioMixerEngine.shared)
                    case .streaming: StreamingSettings(broadcast: appState.broadcast)
                    case .recording: RecordingSettings(broadcast: appState.broadcast)
                    case .displays: DisplaySettings(appState: appState)
                    case .remote: RemoteLinkSettings(link: AetherLink.shared)
                    case .library: LibrarySyncSettings(sync: LibrarySync.shared)
                    case .themes: ThemeSettings(themes: ThemeStore.shared, media: MediaLibrary.shared)
                    }
                }
                .padding(24)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(BroadcastColors.canvasBg)
    }
}

// MARK: - Shared building blocks

/// A titled group of settings rows.
struct SettingsGroup<Content: View>: View {
    let title: String
    var footnote: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .studioCard()
            if let footnote {
                Text(footnote)
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
        }
    }
}

/// Label on the left, control on the right.
struct SettingsRow<Control: View>: View {
    let label: String
    var detail: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textPrimary)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

// MARK: - Library & Sync

private struct LibrarySyncSettings: View {
    @ObservedObject var sync: LibrarySync

    var body: some View {
        SettingsGroup(title: "Shared song library",
                      footnote: "Keep the library in a folder that iCloud Drive, OneDrive, Dropbox or a network share syncs, and every AetherCast computer, Mac or Windows, gets the same songs. Edits merge; the newest change wins. Service files you export go in its Services folder.") {
            SettingsRow(label: "Folder", detail: sync.folder?.path ?? "Not shared") {
                HStack {
                    Button(sync.folder == nil ? "Choose Folder…" : "Change…") { sync.chooseFolder() }
                    if sync.folder != nil {
                        Button("Sync Now") { sync.syncNow() }
                        Button("Stop Sharing") { sync.stopSharing() }
                    }
                }
            }
            if !sync.status.isEmpty {
                Text(sync.status).font(.system(size: 12)).foregroundColor(BroadcastColors.textSecondary)
            }
        }
        SettingsGroup(title: "Files", footnote: "Service and library files open in AetherCast on Mac and Windows.") {
            HStack {
                Button("Open Service File…") { Interchange.importServiceWithPanel(AppState.shared) }
                Button("Export Service File…") { Interchange.exportServiceWithPanel(AppState.shared) }
                Button("Import Song Library…") { Interchange.importLibraryWithPanel() }
                Button("Export Song Library…") { Interchange.exportLibraryWithPanel() }
            }
        }
    }
}

// MARK: - Remote & Link

/// Phone remote, Companion / Stream Deck access, and linked desks (docs/AETHERLINK.md).
private struct RemoteLinkSettings: View {
    @ObservedObject var link: AetherLink
    @State private var followAddress = ""
    @State private var followPin = ""
    @State private var followName = ""

    var body: some View {
        SettingsGroup(title: "Phone remote",
                      footnote: "Anyone on this network with the PIN can move slides, switch inputs and run the stage timer. Companion and Stream Deck use the same address.") {
            SettingsRow(label: "Let phones and other desks connect") {
                Toggle("", isOn: Binding(get: { link.enabled }, set: { link.enabled = $0; link.applyServer() }))
                    .toggleStyle(.switch).labelsHidden()
            }
            SettingsRow(label: "Desk name", detail: "Shown on phones and to other desks.") {
                TextField(link.displayName, text: $link.deskName, onCommit: { link.applyServer() })
                    .textFieldStyle(.roundedBorder).frame(width: 220)
            }
            SettingsRow(label: "Port") {
                TextField("7420", value: $link.port, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder).frame(width: 90)
                    .onSubmit { link.applyServer() }
            }
            SettingsRow(label: "PIN") {
                HStack {
                    Text(link.pin).font(.system(size: 16, weight: .semibold, design: .monospaced)).foregroundColor(.white)
                    Button("New PIN") { link.newPin() }
                }
            }
            if link.running, let first = link.remoteURLs.first {
                HStack(alignment: .top, spacing: 16) {
                    if let qr = link.qrImage(for: first) {
                        Image(nsImage: qr).interpolation(.none).resizable().frame(width: 132, height: 132)
                            .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Scan with a phone on the same Wi-Fi, or open:")
                            .font(.system(size: 12)).foregroundColor(BroadcastColors.textSecondary)
                        ForEach(link.remoteURLs, id: \.self) { url in
                            Text(url).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).foregroundColor(.white)
                        }
                    }
                }
            } else if let error = link.errorText {
                Text(error).font(.system(size: 12)).foregroundColor(BroadcastColors.programRed)
            } else if link.enabled {
                Text("Starting…").font(.system(size: 12)).foregroundColor(BroadcastColors.textSecondary)
            }
        }
        SettingsGroup(title: "Follow another desk",
                      footnote: "Linked desks run one show: this Mac shows the lead desk's live slide on its projector, stream and stage display, and its arrow keys and clicker move the lead. Video and audio stay separate.") {
            if link.isFollowing {
                HStack {
                    Circle().fill(link.followConnected ? BroadcastColors.previewGreen : BroadcastColors.overlayAmber).frame(width: 8, height: 8)
                    Text(link.followConnected ? "Following \(link.leadName.isEmpty ? link.leadURL : link.leadName)" : link.followStatus)
                        .font(.system(size: 12)).foregroundColor(.white)
                    Spacer()
                    Button("Copy Service from Lead") { Task { await link.copyServiceFromLead() } }
                    Button("Stop Following") { link.stopFollowing() }
                }
            } else {
                HStack {
                    Button(link.isSearching ? "Looking…" : "Find Desks on This Network") { link.discover() }
                        .disabled(link.isSearching)
                    Spacer()
                }
                ForEach(link.peers) { peer in
                    HStack {
                        Text(peer.name).foregroundColor(.white)
                        Text("\(peer.platform == "macos" ? "Mac" : peer.platform == "windows" ? "Windows" : peer.platform) · \(peer.url)")
                            .font(.system(size: 11)).foregroundColor(BroadcastColors.textSecondary)
                        Spacer()
                        Button("Use") { followAddress = peer.url; followName = peer.name }
                    }
                }
                HStack {
                    TextField("http://192.168.1.20:7420", text: $followAddress).textFieldStyle(.roundedBorder)
                    TextField("PIN", text: $followPin).textFieldStyle(.roundedBorder).frame(width: 70)
                    Button("Follow") { link.follow(url: followAddress, pin: followPin, name: followName) }
                        .disabled(followAddress.isEmpty || followPin.isEmpty)
                }
            }
        }
        .onAppear {
            if followAddress.isEmpty { followAddress = link.leadURL }
            if followPin.isEmpty { followPin = link.leadPin }
        }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @ObservedObject var appState: AppState
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.sanctuary.rawValue
    @AppStorage(TextSize.storageKey) private var sizeRaw = TextSize.large.rawValue

    var body: some View {
        SettingsGroup(title: "Appearance",
                      footnote: "Changes this window only. The projector, stage monitor and stream are never affected.") {
            SettingsRow(label: "Theme",
                        detail: "Sanctuary is warm with brass highlights. Black and Light are neutral.") {
                Picker("", selection: $themeRaw) {
                    ForEach(AppTheme.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(label: "Text size",
                        detail: "Makes the operator screen easier to read from a distance.") {
                Picker("", selection: $sizeRaw) {
                    ForEach(TextSize.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        SettingsGroup(title: "Switcher") {
            SettingsRow(label: "Double-click an input to take it live",
                        detail: "Single-click always sends an input to Preview.") {
                Toggle("", isOn: $appState.doubleClickSendsToLive).toggleStyle(.switch).labelsHidden()
            }
        }
        SettingsGroup(title: "Keyboard shortcuts",
                      footnote: "Shortcuts are ignored while you're typing in a text field.") {
            shortcut("Space", "Cut Preview to Program")
            shortcut("1 – 9", "Put that input in Preview (Switcher)")
            shortcut("Return", "Go live with the cued slide (Presentation)")
            shortcut("← →", "Previous / next live slide")
            shortcut("Esc", "Clear all overlays")
            shortcut("⇧⌘C", "Hide or show slide text")
            shortcut("⇧⌘L / ⇧⌘R", "Start or stop streaming / recording")
        }
    }

    private func shortcut(_ keys: String, _ action: String) -> some View {
        HStack {
            Text(keys)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
                .frame(width: 110, alignment: .leading)
            Text(action)
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)
        }
    }
}

// MARK: - Video

private struct VideoSettings: View {
    @ObservedObject var broadcast: BroadcastEngine

    var body: some View {
        SettingsGroup(title: "Output",
                      footnote: "Applies to both recording and streaming. Changes take effect the next time you start an output.") {
            SettingsRow(label: "Resolution") {
                Picker("", selection: $broadcast.selectedResolution) {
                    ForEach(VideoResolution.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260)
            }
            SettingsRow(label: "Frame rate") {
                Picker("", selection: $broadcast.targetFps) {
                    ForEach(BroadcastEngine.supportedFrameRates, id: \.self) { Text("\($0) fps").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
            }
            SettingsRow(label: "Recording codec", detail: "Streams always use H.264.") {
                Picker("", selection: $broadcast.selectedCodec) {
                    ForEach(EncoderCodec.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260)
            }
        }
        .disabled(broadcast.isRecording || broadcast.isStreaming)
    }
}

// MARK: - Audio

private struct AudioSettings: View {
    @ObservedObject var audio: AudioMixerEngine
    
    var body: some View {
        SettingsGroup(title: "Input",
                      footnote: "Connect your sound desk's stream/aux output to this interface. Each video input adds its own channel to the mixer.") {
            SettingsRow(label: "Audio interface") {
                HStack {
                    Picker("", selection: Binding(
                        get: { audio.inputDeviceUID ?? "" },
                        set: { audio.inputDeviceUID = $0.isEmpty ? nil : $0 }
                    )) {
                        Text("System default").tag("")
                        ForEach(audio.inputDevices) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                    Button(action: { audio.refreshDevices() }) { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.plain)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .help("Look for newly connected audio devices")
                }
            }
            SettingsRow(label: "Microphone access", detail: accessDetail) {
                switch audio.microphoneAccess {
                case .notDetermined:
                    Button("Allow") { audio.requestMicrophoneAccess() }
                        .buttonStyle(BroadcastActionButtonStyle())
                case .denied, .restricted:
                    Button("Open Privacy Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(BroadcastActionButtonStyle())
                default:
                    Text("Allowed").font(.system(size: 12)).foregroundColor(BroadcastColors.textSecondary)
                }
            }
        }
        
        SettingsGroup(title: "Program mix",
                      footnote: "The mix (faders, mutes, delay) is what gets recorded and streamed.") {
            SettingsRow(label: "Audio delay", detail: "Delays sound to line up with the picture if lips look out of sync.") {
                HStack {
                    Slider(value: $audio.delayMs, in: 0...500, step: 10).frame(width: 200)
                    Text("\(Int(audio.delayMs)) ms")
                        .monospacedDigit()
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .frame(width: 60, alignment: .trailing)
                }
            }
            SettingsRow(label: "Listen on this Mac",
                        detail: "Plays the program mix through this Mac's speakers or headphones. Use headphones near a live mic to avoid feedback.") {
                Toggle("", isOn: $audio.isMonitoring).toggleStyle(.switch).labelsHidden()
            }
        }
    }
    
    private var accessDetail: String {
        switch audio.microphoneAccess {
        case .authorized: return "The audio interface is in the mix."
        case .notDetermined: return "Needed to hear the audio interface."
        default: return "Without access the mix only contains video soundtracks."
        }
    }
}

// MARK: - Streaming

private struct StreamingSettings: View {
    @ObservedObject var broadcast: BroadcastEngine
    @State private var isKeyVisible = false

    var body: some View {
        SettingsGroup(title: "Destination",
                      footnote: "Find the server URL and stream key in your platform's live dashboard (e.g. YouTube Studio → Go Live → Stream).") {
            SettingsRow(label: "Platform") {
                Picker("", selection: $broadcast.streamPlatform) {
                    ForEach(StreamPlatform.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260)
                .onChange(of: broadcast.streamPlatform) { _, platform in
                    broadcast.serverURL = platform.defaultServerURL
                }
            }
            SettingsRow(label: "Server URL") {
                TextField("rtmp://…", text: $broadcast.serverURL)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 320)
            }
            SettingsRow(label: "Stream key", detail: "Required. Keep this private: anyone with it can stream to your channel.") {
                HStack(spacing: 6) {
                    Group {
                        if isKeyVisible {
                            TextField("Paste your stream key", text: $broadcast.streamKey)
                        } else {
                            SecureField("Paste your stream key", text: $broadcast.streamKey)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 280)
                    Button(action: { isKeyVisible.toggle() }) {
                        Image(systemName: isKeyVisible ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .help(isKeyVisible ? "Hide key" : "Show key")
                }
            }
        }
        .disabled(broadcast.isStreaming || broadcast.isConnectingStream)

        SettingsGroup(title: "Quality") {
            SettingsRow(label: "Video bitrate", detail: "6,000 kbps suits 1080p on most connections.") {
                HStack {
                    Slider(value: Binding(
                        get: { Double(broadcast.targetBitrateKbps) },
                        set: { broadcast.targetBitrateKbps = Int($0 / 500) * 500 }
                    ), in: 1500...12000)
                    .frame(width: 200)
                    Text("\(broadcast.targetBitrateKbps) kbps")
                        .monospacedDigit()
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .frame(width: 90, alignment: .trailing)
                }
            }
        }
        .disabled(broadcast.isStreaming || broadcast.isConnectingStream)

        HStack {
            Button(broadcast.isStreaming ? "Stop Stream" : (broadcast.isConnectingStream ? "Connecting…" : "Go Live")) {
                broadcast.toggleStreamingFromUI()
            }
            .buttonStyle(BroadcastActionButtonStyle(isDanger: true))
            .disabled(!broadcast.canStream)
            if !broadcast.canStream {
                Text("Add a server URL and stream key to go live.")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
        }
    }
}

// MARK: - Recording

private struct RecordingSettings: View {
    @ObservedObject var broadcast: BroadcastEngine

    var body: some View {
        SettingsGroup(title: "Location",
                      footnote: "Recordings are saved as QuickTime movies named with the date and time.") {
            SettingsRow(label: "Save recordings to",
                        detail: broadcast.recordingFolder?.path ?? "Not set. You'll be asked when you first record.") {
                Button("Choose…") { broadcast.chooseRecordingFolder() }
                    .buttonStyle(BroadcastActionButtonStyle())
                    .disabled(broadcast.isRecording)
            }
            if let url = broadcast.lastRecordingURL {
                SettingsRow(label: "Last recording", detail: url.lastPathComponent) {
                    Button("Show in Finder") { broadcast.revealLastRecording() }
                        .buttonStyle(BroadcastActionButtonStyle())
                }
            }
        }
    }
}

// MARK: - Displays

private struct DisplaySettings: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        SettingsGroup(title: "Projector", footnote: routing.fohSource.shortDescription) {
            screenPicker(selection: $routing.selectedFOHScreenIndex)
            SettingsRow(label: "Show") {
                Picker("", selection: $routing.fohSource) {
                    ForEach(FOHSourceType.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260)
            }
            HStack {
                Button(routing.isFOHFullscreenActive ? "Stop Projecting" : "Project Full Screen") {
                    routing.toggleFOHFullscreen(appState: appState)
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: !routing.isFOHFullscreenActive, isDanger: routing.isFOHFullscreenActive))
                Button("Open in a Window") { openWindow(id: "foh-window") }
                    .buttonStyle(BroadcastActionButtonStyle())
            }
        }

        SettingsGroup(title: "NDI output",
                      footnote: NDIRuntime.shared.isAvailable
                        ? "Sends Program (video and audio) on your network for OBS, vMix, another AetherCast or an NDI monitor. NDI® is a registered trademark of Vizrt NDI AB."
                        : "Install the free NDI Tools from ndi.video to send Program over your network, then reopen AetherCast.") {
            SettingsRow(label: "Send Program as NDI") {
                Toggle("", isOn: $routing.isNDIOutputActive).toggleStyle(.switch).labelsHidden()
                    .disabled(!NDIRuntime.shared.isAvailable)
            }
            SettingsRow(label: "Source name") {
                TextField("AetherCast-PGM", text: $routing.ndiChannelName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                    .disabled(!NDIRuntime.shared.isAvailable)
            }
        }
        
        SettingsGroup(title: "Stage display",
                      footnote: "A confidence monitor for the stage: current and next slide, clock, timer and alerts.") {
            SettingsRow(label: "Use a stage display", detail: "Adds the Stage tab and stage output.") {
                Toggle("", isOn: $appState.isStageDisplayEnabled).toggleStyle(.switch).labelsHidden()
            }
            if appState.isStageDisplayEnabled {
                screenPicker(selection: $routing.selectedStageScreenIndex)
                HStack {
                    Button(routing.isStageFullscreenActive ? "Stop Stage Display" : "Show Full Screen") {
                        routing.toggleStageFullscreen(appState: appState)
                    }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: !routing.isStageFullscreenActive, isDanger: routing.isStageFullscreenActive))
                    Button("Open in a Window") { openWindow(id: "stage-window") }
                        .buttonStyle(BroadcastActionButtonStyle())
                }
            }
        }
    }

    private func screenPicker(selection: Binding<Int>) -> some View {
        SettingsRow(label: "Display") {
            HStack {
                Picker("", selection: selection) {
                    ForEach(routing.screens) { Text($0.label).tag($0.id) }
                }
                .labelsHidden()
                .frame(width: 260)
                Button(action: { routing.refreshScreens() }) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .foregroundColor(BroadcastColors.textSecondary)
                .help("Look for newly connected displays")
            }
        }
    }
}
