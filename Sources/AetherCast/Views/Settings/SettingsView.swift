import SwiftUI
import AVFoundation

/// Settings: grouped pages in a sidebar, using the app theme and Text Size throughout.
public struct SettingsView: View {
    @ObservedObject public var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: $appState.settingsSection)
            Rectangle().fill(BroadcastColors.borderSubtle).frame(width: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(appState.settingsSection.rawValue)
                            .font(AetherType.ui(22, .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text(appState.settingsSection.summary).settingsNote()
                    }
                    page
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: 840, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .id(appState.settingsSection) // each page opens at its top
        }
        .buttonStyle(.themed)
        .foregroundColor(BroadcastColors.textPrimary)
        .background(BroadcastColors.canvasBg)
    }

    @ViewBuilder private var page: some View {
        switch appState.settingsSection {
        case .check: ServiceCheck(appState: appState, broadcast: appState.broadcast)
        case .general: GeneralSettings(appState: appState)
        case .audio: AudioSettings(audio: AudioMixerEngine.shared)
        case .video: VideoSettings(broadcast: appState.broadcast)
        case .ndi: NDISettings()
        case .displays: DisplaySettings(appState: appState)
        case .streaming: StreamingSettings(broadcast: appState.broadcast)
        case .recording: RecordingSettings(broadcast: appState.broadcast)
        case .themes: ThemeSettings(themes: ThemeStore.shared, media: MediaLibrary.shared)
        case .library: LibrarySyncSettings(sync: LibrarySync.shared)
        case .remote: RemoteLinkSettings(link: AetherLink.shared)
        }
    }
}

private struct SettingsSidebar: View {
    @Binding var selection: SettingsSection

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(SettingsSection.groups.enumerated()), id: \.offset) { index, group in
                    if let title = group.title {
                        Text(title)
                            .font(AetherType.ui(12, .semibold))
                            .foregroundColor(BroadcastColors.textMuted)
                            .padding(.horizontal, 10)
                            .padding(.top, 16)
                            .padding(.bottom, 4)
                    }
                    ForEach(group.sections) { row($0) }
                }
            }
            .padding(10)
        }
        .frame(width: 230)
        .background(BroadcastColors.panelBg)
    }

    private func row(_ section: SettingsSection) -> some View {
        let isOn = selection == section
        return Button { selection = section } label: {
            HStack(spacing: 10) {
                Image(systemName: section.icon)
                    .font(.system(size: 14))
                    .foregroundColor(isOn ? BroadcastColors.brass : BroadcastColors.textSecondary)
                    .frame(width: 22) // every label starts at the same place
                Text(section.rawValue)
                    .font(AetherType.ui(13, isOn ? .semibold : .regular))
                    .foregroundColor(BroadcastColors.textPrimary)
                Spacer(minLength: 0)
                if section == .audio { SoundProblemMark() }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? BroadcastColors.brassSoft : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Separate, so meter updates don't redraw the whole sidebar.
private struct SoundProblemMark: View {
    @ObservedObject private var audio = AudioMixerEngine.shared

    var body: some View {
        if audio.problem != nil {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(AetherType.ui(13))
                .foregroundColor(Console.amberLine)
                .accessibilityLabel("Needs attention")
        }
    }
}

// MARK: - Shared building blocks

extension Text {
    /// Explanations and other secondary text.
    func settingsNote() -> some View {
        font(AetherType.ui(12))
            .foregroundColor(BroadcastColors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A titled group of settings, with a line between its rows.
struct SettingsGroup<Content: View>: View {
    let title: String
    var footnote: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AetherType.ui(14, .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            _VariadicView.Tree(DividedRows()) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(BroadcastColors.panelBg))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(BroadcastColors.borderMedium, lineWidth: 1))
            if let footnote { Text(footnote).settingsNote().padding(.horizontal, 2) }
        }
    }

    private struct DividedRows: _VariadicView_UnaryViewRoot {
        func body(children: _VariadicView.Children) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(children) { child in
                    child
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if child.id != children.last?.id {
                        Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1).padding(.leading, 16)
                    }
                }
            }
        }
    }
}

/// Label on the left (its explanation wraps), control on the right.
struct SettingsRow<Control: View>: View {
    let label: String
    var detail: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            words.frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
            control.layoutPriority(1)
        }
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(AetherType.ui(13, .medium))
                .foregroundColor(BroadcastColors.textPrimary)
            if let detail { Text(detail).settingsNote() }
        }
    }
}

/// Something is wrong, in plain words.
private struct SettingsWarning: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Console.amberLine)
            Text(text)
                .font(AetherType.ui(13, .medium))
                .foregroundColor(BroadcastColors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Service Check

/// What's really ready, read from the app as it is now. Nothing here changes what's live.
private struct ServiceCheck: View {
    @ObservedObject var appState: AppState
    @ObservedObject var broadcast: BroadcastEngine
    @ObservedObject private var routing = OutputRoutingManager.shared
    @ObservedObject private var hub = LiveSourceHub.shared

    private enum Mark {
        case ready, attention, off

        var symbol: String {
            switch self {
            case .ready: return "checkmark.circle.fill"
            case .attention: return "exclamationmark.triangle.fill"
            case .off: return "circle"
            }
        }
        var color: Color {
            switch self {
            case .ready: return Console.greenLine
            case .attention: return Console.amberLine
            case .off: return BroadcastColors.textMuted
            }
        }
        var spoken: String { self == .ready ? "Ready" : (self == .attention ? "Needs attention" : "Not set up") }
    }

    var body: some View {
        SettingsGroup(title: "Coming in") {
            SoundCheck()
            row("Cameras and video", cameras.0, cameras.1) {
                Button("Open Switcher") { appState.activeStudioTab = StudioTab.switcher.rawValue }
            }
        }
        SettingsGroup(title: "Going out",
                      footnote: "Streaming isn't tested until you start it. Try a private or unlisted stream before Sunday.") {
            row("Projector", projector.0, projector.1) { open(.displays) }
            row("Streaming", streaming.0, streaming.1) { open(.streaming) }
            row("Recording", recording.0, recording.1) { open(.recording) }
        }
    }

    private func open(_ section: SettingsSection) -> some View {
        Button("Open \(section.rawValue)") { appState.settingsSection = section }
    }

    private func row<Action: View>(_ title: String, _ mark: Mark, _ detail: String, @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 14) {
            Image(systemName: mark.symbol)
                .font(.system(size: 18))
                .foregroundColor(mark.color)
                .frame(width: 24)
                .accessibilityLabel(mark.spoken)
            SettingsRow(label: title, detail: detail) { action() }
        }
    }

    private var cameras: (Mark, String) {
        let live = appState.inputs.filter { [.camera, .ndi, .screen].contains($0.type) }
        if live.contains(where: { $0.type == .camera }), hub.cameraAccess != .authorized {
            return (.attention, "AetherCast isn't allowed to use cameras. Allow it in System Settings → Privacy & Security → Camera.")
        }
        if live.contains(where: { $0.type == .ndi }), !hub.isNDIAvailable {
            return (.attention, "You have an NDI input, but NDI's library isn't installed. See Settings → NDI.")
        }
        if let missing = live.first(where: { input in
            input.type == .camera && input.deviceID != nil && !hub.cameras.contains { $0.id == input.deviceID }
        }) {
            return (.attention, "\(missing.name) isn't connected.")
        }
        return live.isEmpty ? (.off, "No camera has been added.") : (.ready, live.map(\.name).joined(separator: ", "))
    }

    private var projector: (Mark, String) {
        let name = routing.screens.first { $0.id == routing.selectedFOHScreenIndex }?.name ?? "the projector"
        switch routing.fohOutput {
        case .showing(let screen): return (.ready, "Projecting on \(screen).")
        case .disconnected(let screen): return (.attention, "\(screen) is disconnected, so nothing is showing. Plug it back in.")
        case .off: break
        }
        if routing.screens.count < 2 { return (.attention, "Only one screen is connected. Plug in the projector.") }
        return (.off, "Not showing yet. It will use \(name).")
    }

    private var streaming: (Mark, String) {
        if broadcast.isReconnecting { return (.attention, "Reconnecting. Check the internet connection.") }
        if broadcast.isStreaming { return (.ready, "Streaming now.") }
        let ready = broadcast.readyDestinations.map(\.name)
        if ready.isEmpty { return (.off, "Add where to stream, with its stream key.") }
        return (.ready, "Ready for \(ready.joined(separator: " and ")).")
    }

    private var recording: (Mark, String) {
        guard let folder = broadcast.recordingFolder else { return (.off, "You'll be asked for a folder the first time you record.") }
        guard FileManager.default.isWritableFile(atPath: folder.path) else {
            return (.attention, "Can't save to \(folder.lastPathComponent). Choose another folder.")
        }
        guard let free = RecordingSettings.freeSpace(folder) else { return (.ready, "Saves to \(folder.lastPathComponent).") }
        let space = ByteCountFormatter.string(fromByteCount: free, countStyle: .file)
        return free < 20_000_000_000
            ? (.attention, "Only \(space) free where recordings are saved.")
            : (.ready, "Saves to \(folder.lastPathComponent). \(space) free.")
    }

    /// Sound, with a real level, so you can speak and see it move.
    private struct SoundCheck: View {
        @ObservedObject private var audio = AudioMixerEngine.shared
        @State private var heard = SoundHeard()

        var body: some View {
            let isOutMuted = audio.isMasterMuted || audio.masterVolume < 0.01
            let mark: Mark = audio.problem != nil || isOutMuted ? .attention : heard.isHeard ? .ready : .off
            HStack(spacing: 14) {
                Image(systemName: mark.symbol)
                    .font(.system(size: 18))
                    .foregroundColor(mark.color)
                    .frame(width: 24)
                    .accessibilityLabel(mark.spoken)
                SettingsRow(label: "Sound", detail: audio.problem
                            ?? (isOutMuted ? "Main is muted or turned all the way down, so nothing goes out."
                                : heard.isHeard ? "Hearing sound. This is the level going to your stream and recording."
                                : "Nothing heard yet. Speak or play something.")) {
                    HStack(spacing: 12) {
                        ConsoleMeter(level: max(audio.masterPeakLeft, audio.masterPeakRight)).frame(width: 150)
                        Button("Open Audio") { AppState.shared.settingsSection = .audio }
                    }
                }
            }
            // Checked on a clock too, because silence sends no changes.
            .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { now in
                heard.update(max(audio.masterPeakLeft, audio.masterPeakRight), now: now)
            }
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
                Text(sync.status).settingsNote()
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
        SettingsGroup(title: "Songs from other software",
                      footnote: "OpenLyrics (.xml, from OpenLP and others), CCLI SongSelect (.usr or the lyrics .txt), plain text with Verse 1 / Chorus headings, or an EasyWorship 6 or 7 library: choose its Songs.db. Songs already in your library aren't added twice.") {
            SettingsRow(label: "Import songs", detail: "One or more files, or a library") {
                Button("Import Songs…") { SongImport.importWithPanel() }
            }
        }
        SongUseSettings(log: SongUsageLog.shared)
        BibleSettings(online: OnlineBibles.shared)
        PlanningCenterSettings(center: PlanningCenter.shared)
    }
}

/// Which songs were used, for the CCLI report.
private struct SongUseSettings: View {
    @ObservedObject var log: SongUsageLog
    @State private var start = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
    @State private var end = Date()

    var body: some View {
        SettingsGroup(title: "Song use for CCLI",
                      footnote: "A song counts once per day, when it first goes live. Export a report for your CCLI copy reporting.") {
            SettingsRow(label: "Record songs as they go live") {
                Toggle("", isOn: $log.isRecording).toggleStyle(.switch).labelsHidden()
            }
            SettingsRow(label: "Report", detail: "\(log.report(from: start, to: end).count) songs in these dates") {
                HStack {
                    DatePicker("From", selection: $start, displayedComponents: .date).labelsHidden()
                    Text("to").settingsNote()
                    DatePicker("To", selection: $end, displayedComponents: .date).labelsHidden()
                    Button("Export…") { log.exportWithPanel(from: start, to: end) }
                }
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
                Toggle("Let phones and other desks connect", isOn: Binding(get: { link.enabled }, set: { link.enabled = $0; link.applyServer() }))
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
            SettingsRow(label: "PIN", detail: "Each phone uses it once to pair. Bitfocus Companion and linked desks use it every time. After 5 wrong tries, that device waits 10 minutes.") {
                HStack {
                    Text(link.pin).font(.system(size: 16, weight: .semibold, design: .monospaced)).foregroundColor(BroadcastColors.textPrimary)
                    Button("New PIN") { link.newPin() }
                }
            }
            SettingsRow(label: "Paired phones",
                        detail: link.pairedDevices.isEmpty ? "None yet." : link.pairedDevices.map(\.name).joined(separator: ", ")) {
                Button("Forget Paired Phones") { link.forgetPairedDevices() }
                    .disabled(link.pairedDevices.isEmpty)
                    .help("Every phone will need the PIN again. Do this if a phone is lost or someone shouldn't have access.")
            }
            if link.running, let first = link.remoteURLs.first {
                HStack(alignment: .top, spacing: 16) {
                    if let qr = link.qrImage(for: first) {
                        Image(nsImage: qr).interpolation(.none).resizable().frame(width: 132, height: 132)
                            .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Scan with a phone on the same Wi-Fi, or open:")
                            .settingsNote()
                        ForEach(link.remoteURLs, id: \.self) { url in
                            Text(url).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).foregroundColor(BroadcastColors.textPrimary)
                        }
                    }
                }
            } else if let error = link.errorText {
                Text(error).font(AetherType.ui(13)).foregroundColor(Console.redLine)
            } else if link.enabled {
                Text("Starting…").settingsNote()
            }
        }
        SettingsGroup(title: "Follow another desk",
                      footnote: "Linked desks run one show: this Mac shows the lead desk's live slide on its projector, stream and stage display, and its arrow keys and clicker move the lead. Video and audio stay separate.") {
            if link.isFollowing {
                HStack {
                    Circle().fill(link.followConnected ? BroadcastColors.previewGreen : BroadcastColors.overlayAmber).frame(width: 8, height: 8)
                    Text(link.followConnected ? "Following \(link.leadName.isEmpty ? link.leadURL : link.leadName)" : link.followStatus)
                        .font(AetherType.ui(13)).foregroundColor(BroadcastColors.textPrimary)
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
                        Text(peer.name).foregroundColor(BroadcastColors.textPrimary)
                        Text("\(peer.platform == "macos" ? "Mac" : peer.platform == "windows" ? "Windows" : peer.platform) · \(peer.url)")
                            .settingsNote()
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
                Picker("Theme", selection: $themeRaw) {
                    ForEach(AppTheme.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(label: "Text size",
                        detail: "Makes the operator screen easier to read from a distance.") {
                Picker("Text size", selection: $sizeRaw) {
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
                Toggle("Double-click an input to take it live", isOn: $appState.doubleClickSendsToLive).toggleStyle(.switch).labelsHidden()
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
        UpdateSettings(updates: UpdateChecker.shared)
    }

    private func shortcut(_ keys: String, _ action: String) -> some View {
        HStack {
            Text(keys)
                .font(AetherType.ui(13, .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
                .frame(width: 150, alignment: .leading)
            Text(action)
                .settingsNote()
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
                Picker("Resolution", selection: $broadcast.selectedResolution) {
                    ForEach(VideoResolution.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260, alignment: .trailing)
            }
            SettingsRow(label: "Frame rate") {
                Picker("Frame rate", selection: $broadcast.targetFps) {
                    ForEach(BroadcastEngine.supportedFrameRates, id: \.self) { Text("\($0) fps").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200, alignment: .trailing)
            }
            SettingsRow(label: "Recording codec", detail: "Streams always use H.264.") {
                Picker("Recording codec", selection: $broadcast.selectedCodec) {
                    ForEach(EncoderCodec.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260, alignment: .trailing)
            }
        }
        .disabled(broadcast.isRecording || broadcast.isStreaming)
    }
}

// MARK: - Audio

private struct AudioSettings: View {
    @ObservedObject var audio: AudioMixerEngine

    private var deviceChannel: AudioChannel? {
        audio.channels.first { if case .device = $0.source { return true } else { return false } }
    }

    var body: some View {
        SettingsGroup(title: "Microphone or sound desk",
                      footnote: "For the best sound, connect your sound desk's stream or aux output to a USB audio interface. While you're streaming or recording, AetherCast never moves to another microphone by itself.") {
            if let problem = audio.problem { SettingsWarning(text: problem) }
            SettingsRow(label: "Use") {
                Picker("Microphone or sound desk", selection: Binding(
                    get: { audio.inputDeviceUID ?? "" },
                    set: { audio.inputDeviceUID = $0.isEmpty ? nil : $0 }
                )) {
                    Text("This Mac's default").tag("")
                    ForEach(audio.inputDevices) { Text($0.name).tag($0.id) }
                    if let chosen = audio.inputDeviceUID, !audio.inputDevices.contains(where: { $0.id == chosen }) {
                        Text("Chosen device (not connected)").tag(chosen)
                    }
                }
                .labelsHidden()
                .frame(width: 280, alignment: .trailing)
            }
            switch audio.microphoneAccess {
            case .authorized:
                if let channel = deviceChannel {
                    SettingsRow(label: "Level", detail: channel.isMuted ? "\(channel.name) is muted in the Switcher."
                                : "Speak into it. The bar should move.") {
                        ConsoleMeter(level: max(channel.peakLevelLeft, channel.peakLevelRight)).frame(width: 280)
                    }
                }
            case .notDetermined:
                SettingsRow(label: "Permission", detail: "macOS needs your OK before AetherCast can hear it.") {
                    Button("Allow Microphone") { audio.requestMicrophoneAccess() }
                }
            default:
                SettingsRow(label: "Permission", detail: "Without it, only the sound of videos and NDI can be heard.") {
                    Button("Open Privacy Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        }

        SettingsGroup(title: "What you send out",
                      footnote: "Faders, mutes and the delay all change what your stream and recording get.") {
            SettingsRow(label: "Level", detail: "Everything mixed together.") {
                ConsoleMeter(level: max(audio.masterPeakLeft, audio.masterPeakRight)).frame(width: 280)
            }
            SettingsRow(label: "Delay", detail: "Raise this if you hear words before you see lips move.") {
                HStack {
                    Slider(value: $audio.delayMs, in: 0...500, step: 10) { Text("Delay") }
                        .labelsHidden()
                        .frame(width: 200, alignment: .trailing)
                    Text("\(Int(audio.delayMs)) ms").monospacedDigit().font(AetherType.ui(13)).frame(width: 72, alignment: .trailing)
                }
            }
            SettingsRow(label: "Listen on this Mac",
                        detail: "Use headphones. Speakers near a live microphone can squeal.") {
                Toggle("Listen on this Mac", isOn: $audio.isMonitoring).toggleStyle(.switch).labelsHidden()
            }
        }
    }
}

// MARK: - NDI

private struct NDISettings: View {
    @ObservedObject private var hub = LiveSourceHub.shared
    @ObservedObject private var routing = OutputRoutingManager.shared

    var body: some View {
        let isInstalled = hub.isNDIAvailable
        SettingsGroup(title: "NDI® on this Mac", footnote: NDIRuntime.trademark) {
            if isInstalled {
                SettingsRow(label: "Installed", detail: "Version \(NDIRuntime.shared.version ?? "unknown")") {
                    Link("ndi.video", destination: NDIRuntime.websiteURL)
                }
            } else {
                SettingsRow(label: "NDI's free library isn't installed",
                            detail: "NDI Tools doesn't include the copy other apps can use. Download it from NDI, run the installer, then reopen AetherCast.") {
                    HStack(spacing: 8) {
                        Button("Download from NDI") { NSWorkspace.shared.open(NDIRuntime.downloadURL) }
                            .buttonStyle(.themed(.primary))
                        Link("ndi.video", destination: NDIRuntime.websiteURL)
                    }
                }
            }
        }

        SettingsGroup(title: "Cameras and video coming in",
                      footnote: "NDI|HX cameras appear in this list with full NDI ones. An NDI input's sound starts muted, so a camera's own microphone can't join your mix by accident. Unmute it on the Switcher.") {
            if hub.ndiSources.isEmpty {
                Text(isInstalled ? "Nothing found yet. Check that the camera is on, uses the same network, and has NDI turned on."
                     : "Cameras will appear here once NDI's library is installed.").settingsNote()
            }
            ForEach(hub.ndiSources, id: \.self) { source in
                let isAdded = AppState.shared.inputs.contains { $0.type == .ndi && $0.deviceID == source }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    SettingsRow(label: source, detail: isAdded ? hub.ndiStatusText(source) : "Found. Add it from the Switcher → Add Input.") {
                        EmptyView()
                    }
                }
            }
            SettingsRow(label: "Camera addresses",
                        detail: "Only if a camera doesn't appear. Type its IP address. Separate several with commas.") {
                TextField("192.168.1.50", text: $hub.ndiAddresses)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 280)
                    .disabled(!isInstalled)
                    .accessibilityLabel("Camera addresses")
            }
        }

        SettingsGroup(title: "Send Program to other apps",
                      footnote: "Sends your live picture and sound as full NDI. Sending NDI|HX needs a paid licence from NDI, so AetherCast doesn't offer it.") {
            SettingsRow(label: "Send Program as NDI") {
                Toggle("Send Program as NDI", isOn: $routing.isNDIOutputActive).toggleStyle(.switch).labelsHidden()
            }
            SettingsRow(label: "Name", detail: "What other apps will see.") {
                TextField("AetherCast-PGM", text: $routing.ndiChannelName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 280)
                    .accessibilityLabel("NDI name")
            }
        }
        .disabled(!isInstalled)
    }
}

// MARK: - Streaming

private struct StreamingSettings: View {
    @ObservedObject var broadcast: BroadcastEngine

    var body: some View {
        SettingsGroup(title: "Destinations",
                      footnote: "Program goes to every destination that's on. Each one encodes separately, so more destinations use more of your Mac and your upload. Find the server and stream key in your platform's live dashboard (for YouTube: YouTube Studio → Go Live → Stream).") {
            ForEach($broadcast.destinations) { $destination in
                DestinationEditor(destination: $destination,
                                  session: broadcast.sessions.first { $0.id == destination.id },
                                  onRemove: { broadcast.destinations.removeAll { $0.id == destination.id } })
            }
            HStack {
                Menu("Add Destination") {
                    ForEach(StreamPlatform.allCases) { platform in
                        Button(platform.title) { broadcast.destinations.append(StreamDestination(platform: platform)) }
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.themed)
                .fixedSize()
                if broadcast.destinations.isEmpty { Text("Nothing set up yet.").settingsNote() }
                Spacer()
            }
            .padding(12)
        }
        .disabled(broadcast.isStreamOn)

        SettingsGroup(title: "If the connection drops",
                      footnote: "AetherCast keeps trying: after 2, 4, 8 and 15 seconds, then every 30 seconds, until it's back or you stop it. Stream turns amber meanwhile. Recording carries on.") {
            EmptyView()
        }

        SettingsGroup(title: "Quality") {
            SettingsRow(label: "Video bitrate", detail: "6,000 kbps suits 1080p on most connections. With several destinations, your upload needs this much for each.") {
                HStack {
                    Slider(value: Binding(
                        get: { Double(broadcast.targetBitrateKbps) },
                        set: { broadcast.targetBitrateKbps = Int($0 / 500) * 500 }
                    ), in: 1500...12000)
                    .frame(width: 200)
                    Text("\(broadcast.targetBitrateKbps) kbps")
                        .monospacedDigit()
                        .settingsNote()
                        .frame(width: 90, alignment: .trailing)
                }
            }
        }
        .disabled(broadcast.isStreamOn)

        Text(broadcast.isStreamOn ? "Stop the stream to change these settings."
             : (broadcast.canStream ? "Ready. Start and stop with Stream, at the top right of the window."
                : "Add a destination with its stream key. Then use Stream, at the top right of the window."))
            .settingsNote()
    }
}

/// One destination: on/off, name, platform, server and key.
private struct DestinationEditor: View {
    @Binding var destination: StreamDestination
    var session: StreamSession?
    var onRemove: () -> Void
    @State private var isKeyVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Toggle(isOn: $destination.isEnabled) { EmptyView() }
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel("Stream to \(destination.name)")
                TextField("Name", text: $destination.name)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                Picker("Platform", selection: $destination.platform) {
                    ForEach(StreamPlatform.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 250)
                .onChange(of: destination.platform) { old, platform in
                    destination.serverURL = platform.defaultServerURL
                    if destination.name == old.shortName { destination.name = platform.shortName }
                }
                Spacer()
                Button("Remove", role: .destructive, action: onRemove)
                    .buttonStyle(.themed)
            }
            HStack(spacing: 10) {
                TextField("rtmp://, rtmps:// or srt://", text: $destination.serverURL)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 300)
                Group {
                    if isKeyVisible {
                        TextField(keyPrompt, text: $destination.streamKey)
                    } else {
                        SecureField(keyPrompt, text: $destination.streamKey)
                    }
                }
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
                Button(action: { isKeyVisible.toggle() }) {
                    Image(systemName: isKeyVisible ? "eye.slash" : "eye")
                }
                .help(isKeyVisible ? "Hide key" : "Show key")
                .accessibilityLabel(isKeyVisible ? "Hide stream key" : "Show stream key")
            }
            if let session, session.state != .idle {
                Text(session.statusText).settingsNote()
            } else if destination.isEnabled, let problem = destination.problem {
                Text(problem).settingsNote()
            } else {
                Text(destination.protocolKind == .srt ? "SRT. Put any stream ID or passphrase in the address."
                     : "Keep the stream key private: anyone with it can stream to your channel.").settingsNote()
            }
        }
        .padding(12)
    }

    private var keyPrompt: String { destination.protocolKind == .srt ? "Not needed for SRT" : "Stream key" }
}

// MARK: - Recording

private struct RecordingSettings: View {
    @ObservedObject var broadcast: BroadcastEngine

    static func freeSpace(_ folder: URL) -> Int64? {
        try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
    }

    var body: some View {
        SettingsGroup(title: "Folder",
                      footnote: "Recordings are saved as QuickTime movies named with the date and time.") {
            SettingsRow(label: "Save recordings to",
                        detail: broadcast.recordingFolder?.path ?? "Not set. You'll be asked when you first record.") {
                Button("Choose…") { broadcast.chooseRecordingFolder() }
                    .disabled(broadcast.isRecording)
            }
            if let folder = broadcast.recordingFolder, let free = Self.freeSpace(folder) {
                SettingsRow(label: "Free space") {
                    Text(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)).font(AetherType.ui(13))
                }
            }
            if let url = broadcast.lastRecordingURL {
                SettingsRow(label: "Last recording", detail: url.lastPathComponent) {
                    Button("Show in Finder") { broadcast.revealLastRecording() }
                }
            }
        }
    }
}

// MARK: - Displays

/// Red while a screen is really showing, amber if it was unplugged.
private struct LiveScreenRow: View {
    let output: ScreenOutputState
    let verb: String

    var body: some View {
        switch output {
        case .off:
            EmptyView()
        case .showing(let name):
            HStack(spacing: 10) {
                Circle().fill(Color.white).frame(width: 9, height: 9)
                Text("\(verb) on \(name)")
                    .font(AetherType.ui(14, .semibold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Console.red))
            .accessibilityElement(children: .combine)
        case .disconnected(let name):
            SettingsWarning(text: "\(name) is disconnected, so nothing is showing. It comes back by itself when you plug it in.")
        }
    }
}

private struct DisplaySettings: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        SettingsGroup(title: "Projector", footnote: routing.fohSource.shortDescription) {
            if routing.isFOHFullscreenActive { LiveScreenRow(output: routing.fohOutput, verb: "Projecting") }
            screenPicker(selection: $routing.selectedFOHScreenIndex)
            SettingsRow(label: "Show") {
                Picker("Show", selection: $routing.fohSource) {
                    ForEach(FOHSourceType.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 260, alignment: .trailing)
            }
            HStack {
                Button(routing.isFOHFullscreenActive ? "Stop Projecting" : "Project Full Screen") {
                    routing.toggleFOHFullscreen(appState: appState)
                }
                .buttonStyle(.themed(routing.isFOHFullscreenActive ? .live : .primary))
                Button("Open in a Window") { openWindow(id: "foh-window") }
            }
        }

        SettingsGroup(title: "Stage display",
                      footnote: "A confidence monitor for the stage: current and next slide, clock, timer and alerts.") {
            SettingsRow(label: "Use a stage display", detail: "Adds the Stage tab and stage output.") {
                Toggle("Use a stage display", isOn: $appState.isStageDisplayEnabled).toggleStyle(.switch).labelsHidden()
            }
            if appState.isStageDisplayEnabled {
                if routing.isStageFullscreenActive { LiveScreenRow(output: routing.stageOutput, verb: "Showing") }
                screenPicker(selection: $routing.selectedStageScreenIndex)
                HStack {
                    Button(routing.isStageFullscreenActive ? "Stop Stage Display" : "Show Full Screen") {
                        routing.toggleStageFullscreen(appState: appState)
                    }
                    .buttonStyle(.themed(routing.isStageFullscreenActive ? .live : .primary))
                    Button("Open in a Window") { openWindow(id: "stage-window") }
                }
            }
        }
    }

    private func screenPicker(selection: Binding<Int>) -> some View {
        SettingsRow(label: "Screen") {
            HStack {
                Picker("Screen", selection: selection) {
                    ForEach(routing.screens) { Text($0.label).tag($0.id) }
                }
                .labelsHidden()
                .frame(width: 260, alignment: .trailing)
                Button(action: { routing.refreshScreens() }) {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Look for newly connected screens")
                .accessibilityLabel("Look for newly connected screens")
            }
        }
    }
}

/// Bibles beyond the 11 bundled ones: files the church owns, or API.Bible with its own key.
private struct BibleSettings: View {
    @ObservedObject var online: OnlineBibles
    @State private var installed = BibleLibrary.shared.translations

    var body: some View {
        SettingsGroup(title: "More Bibles",
                      footnote: "Only add Bibles your church owns or is licensed to use. NIV, ESV, NKJV, MSG and other copyrighted versions need permission from their publishers; API.Bible shows only those your key is licensed for. Online chapters are fetched when you open them and aren't saved. API.Bible asks web apps to report what's shown; if you use copyrighted versions, check with support@api.bible that AetherCast's use is fine.") {
            ForEach(installed, id: \.code) { bible in
                SettingsRow(label: "\(bible.code)  \(bible.name)", detail: bible.kind == "online" ? "Online, from API.Bible" : "Imported file") {
                    Button("Remove") { BibleLibrary.shared.remove(code: bible.code); installed = BibleLibrary.shared.translations }
                }
            }
            SettingsRow(label: "Import a Bible file", detail: "Zefania XML or OSIS") {
                Button("Import Bible…") { BibleLibrary.shared.importWithPanel(); installed = BibleLibrary.shared.translations }
            }
            SettingsRow(label: "API.Bible key", detail: "Free for churches at api.bible") {
                HStack {
                    SecureField("Key", text: $online.apiKey).textFieldStyle(.roundedBorder).frame(width: 220)
                    Button("Show Bibles") { online.loadAvailable() }
                        .disabled(online.apiKey.trimmingCharacters(in: .whitespaces).isEmpty || online.isBusy)
                }
            }
            if let problem = online.problem {
                Text(problem).settingsNote().padding(.horizontal, 12).padding(.bottom, 10)
            }
            if !online.available.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(online.available) { bible in
                            HStack {
                                Text("\(bible.abbreviation)  \(bible.name)").lineLimit(1)
                                Text(bible.language).settingsNote()
                                Spacer()
                                Button("Add") { online.add(bible); installed = BibleLibrary.shared.translations }
                                    .disabled(installed.contains { $0.code == bible.abbreviation.uppercased() })
                            }
                        }
                    }
                    .padding(12)
                }
                .frame(maxHeight: 220)
            }
        }
    }
}

/// Tells the operator about new versions. Nothing installs by itself.
private struct UpdateSettings: View {
    @ObservedObject var updates: UpdateChecker

    var body: some View {
        SettingsGroup(title: "Updates",
                      footnote: "AetherCast asks GitHub once a day and tells you when a new version is out, never during a service. Nothing installs by itself: you download it and drag it into Applications when you're ready.") {
            SettingsRow(label: "This version", detail: status) {
                switch updates.status {
                case .available(let release):
                    Button("Download \(release.version)") { updates.download(release) }
                        .buttonStyle(.themed(.primary))
                default:
                    Button("Check Now") { Task { await updates.check() } }
                        .disabled(updates.status == .checking || updates.currentVersion == nil)
                }
            }
            SettingsRow(label: "Check automatically", detail: "Once a day, only while nothing is live.") {
                Toggle("Check automatically", isOn: $updates.checksAutomatically).toggleStyle(.switch).labelsHidden()
            }
        }
    }

    private var status: String {
        let version = updates.currentVersion.map { "Version \($0)" } ?? "A development build"
        switch updates.status {
        case .idle: return version
        case .checking: return "\(version). Checking…"
        case .upToDate: return "\(version). This is the newest."
        case .available(let release): return "\(version). \(release.version) is available."
        case .failed(let problem): return "\(version). \(problem)"
        }
    }
}
