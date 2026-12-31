import SwiftUI
import AVFoundation
import AppKit

/// Everything that can become an input, on one page. One click adds it, and the
/// window stays open so a whole setup can be added in one go.
public struct AddInputSheet: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var hub = LiveSourceHub.shared
    @Environment(\.dismiss) private var dismiss

    @State private var webLink = ""
    @State private var addedCount = 0
    @State private var lastAdded = ""

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Add Inputs")
                    .font(AetherType.content(22, .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                Text(appState.inputs.isEmpty
                     ? "Click Add on everything you need, then Done. The first one goes straight to Program."
                     : "Click Add on everything you need, then Done. What's live now won't change.")
                    .font(AetherType.ui(13))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.vertical, 18)

            Divider()

            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        cameras
                        screens
                        webVideo
                    }
                    .padding(22)
                }
                .frame(maxWidth: .infinity)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        slidesAndFiles
                        motionBackgrounds
                    }
                    .padding(22)
                }
                .frame(maxWidth: .infinity)
            }
            .background(BroadcastColors.canvasBg)

            Divider()

            HStack {
                Text(addedCount == 0 ? "Nothing added yet"
                     : "Added \(lastAdded)" + (addedCount > 1 ? " · \(addedCount) inputs so far" : ""))
                    .font(AetherType.ui(13))
                    .foregroundColor(addedCount == 0 ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.themed(.primary))
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
            }
            .padding(.horizontal, 22)
            .frame(height: 58)
        }
        .frame(width: 920, height: 660)
        .background(BroadcastColors.panelBg)
        .onAppear { hub.refreshDevices() }
    }

    // MARK: Cameras

    private var cameras: some View {
        section("Cameras", trailing: {
            Button("Refresh") { hub.refreshDevices() }
                .buttonStyle(.themed)
                .controlSize(.small)
                .help("Look again for cameras and screens")
        }) {
            if hub.cameraAccess == .denied || hub.cameraAccess == .restricted {
                note("AetherCast isn't allowed to use cameras.", isWarning: true)
                Button("Open Privacy Settings") { openPrivacySettings("Privacy_Camera") }
                    .buttonStyle(.themed)
            }
            if hub.cameras.isEmpty && hub.ndiSources.isEmpty {
                note("No cameras found. Plug one in, then click Refresh.")
            }
            ForEach(hub.cameras) { camera in
                row("video", camera.localizedName,
                    detail: camera.isDefault ? "This Mac's default camera" : nil,
                    isAdded: isAdded(.camera, camera.id)) {
                    add(camera.localizedName, .camera, deviceID: camera.id)
                }
            }
            ForEach(hub.ndiSources, id: \.self) { source in
                row("network", ndiName(source), detail: "NDI · \(source)", isAdded: isAdded(.ndi, source)) {
                    add(ndiName(source), .ndi, deviceID: source)
                }
            }
            if !hub.isNDIAvailable {
                note("For NDI® and NDI|HX network cameras, install NDI's free library. \(NDIRuntime.trademark)")
                HStack(spacing: 12) {
                    Button("Download from NDI") { NSWorkspace.shared.open(NDIRuntime.downloadURL) }
                        .buttonStyle(.themed)
                    Link("ndi.video", destination: NDIRuntime.websiteURL)
                }
            } else if hub.ndiSources.isEmpty {
                note("NDI and NDI|HX cameras on your network appear here. If one doesn't, add its address in Settings → NDI.")
            }
        }
    }

    /// "STUDIO-MAC (Camera 1)" → "Camera 1"
    private func ndiName(_ source: String) -> String {
        guard source.hasSuffix(")"), let short = source.split(separator: "(").last else { return source }
        return String(short.dropLast())
    }

    // MARK: Screens

    private var screens: some View {
        section("Screens") {
            if let error = hub.screenCaptureError {
                note(error, isWarning: true)
                Button("Open Privacy Settings") { openPrivacySettings("Privacy_ScreenCapture") }
                    .buttonStyle(.themed)
            } else if hub.displays.isEmpty {
                note("No screens found.")
            }
            ForEach(hub.displays) { display in
                row("display", display.name, detail: "\(display.width) × \(display.height)",
                    isAdded: isAdded(.screen, display.id)) {
                    add(display.name, .screen, deviceID: display.id)
                }
            }
            if !hub.displays.isEmpty { note("AetherCast's own windows are left out of the picture.") }
        }
    }

    // MARK: Web video

    private var webVideo: some View {
        section("Live stream or web page") {
            HStack(spacing: 8) {
                TextField("Paste a link", text: $webLink)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .onSubmit(addWebLink)
                Button("Add", action: addWebLink)
                    .buttonStyle(.themed)
                    .disabled(WebInputLink.normalized(webLink) == nil)
            }
            if !webLink.isEmpty && WebInputLink.normalized(webLink) == nil {
                note("That doesn't look like a web link. It should start with https://")
            }
            note(WebInputLink.soundNote)
        }
    }

    private func addWebLink() {
        guard let link = WebInputLink.normalized(webLink) else { return }
        let isYouTube = YouTubeURLParser.extractVideoId(from: link) != nil
        add(isYouTube ? "YouTube" : (URL(string: link)?.host ?? "Web Video"), .webUrl, webLink: link)
        webLink = ""
    }

    // MARK: Slides, files and tools

    private var slidesAndFiles: some View {
        section("Slides, files and tools") {
            row("rectangle.on.rectangle", "Slides", detail: "Your live songs and verses",
                isAdded: appState.inputs.contains { $0.type == .presentation }) {
                add("Slides", .presentation)
            }
            row("film", "Videos or pictures", detail: "Videos start when they go live.",
                buttonTitle: "Choose…") { chooseFiles() }
            row("timer", "Countdown", detail: "Repeating 5-minute countdown") {
                add("Countdown", .countdown, motionSeed: SyntheticPatternType.digitalCountdown.rawValue)
            }
            row("rectangle.fill", "Black", detail: "A plain black screen") { add("Black", .solidColor) }
            row("tv", "Colour bars", detail: "For checking screens and the stream") { add("Colour Bars", .colorBars) }
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.movie, .image]
        panel.prompt = "Add"
        panel.message = "Choose videos or pictures to add as inputs"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let kind = MediaLibrary.kind(of: url) else { continue }
            add(url.deletingPathExtension().lastPathComponent, kind == .image ? .image : .videoFile, file: url)
        }
    }

    // MARK: Motion backgrounds

    private var motionBackgrounds: some View {
        section("Motion backgrounds") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                ForEach(SyntheticPatternType.backgrounds) { pattern in
                    Button {
                        add(pattern.shortTitle, .motionLoop, motionSeed: pattern.rawValue)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            MotionBackgroundView(pattern: pattern, animated: false)
                                .aspectRatio(16/9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                            Text(pattern.shortTitle)
                                .font(AetherType.ui(12))
                                .foregroundColor(BroadcastColors.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.broadcastPress)
                    .help("Add \(pattern.shortTitle)")
                }
            }
        }
    }

    // MARK: Building blocks

    private func section<Trailing: View, Content: View>(
        _ title: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(AetherType.ui(13, .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                Spacer()
                trailing()
            }
            content()
        }
    }

    private func note(_ text: String, isWarning: Bool = false) -> some View {
        Text(text)
            .font(AetherType.ui(12))
            .foregroundColor(isWarning ? BroadcastColors.overlayAmber : BroadcastColors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ symbol: String, _ title: String, detail: String? = nil,
                     isAdded: Bool = false, buttonTitle: String = "Add",
                     action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundColor(BroadcastColors.textSecondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AetherType.ui(13, .medium))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                    .help(title)
                if let detail {
                    Text(detail)
                        .font(AetherType.ui(11))
                        .foregroundColor(BroadcastColors.textMuted)
                        .lineLimit(1)
                        .help(detail)
                }
            }
            Spacer(minLength: 6)
            // The same camera can be added twice, e.g. once wide and once zoomed in.
            Button(isAdded ? "Add Again" : buttonTitle, action: action)
                .buttonStyle(.themed)
                .controlSize(.regular)
                .fixedSize()
                .accessibilityLabel("\(isAdded ? "Add again" : buttonTitle): \(title)")
        }
        .padding(.vertical, 3)
    }

    private func isAdded(_ type: InputType, _ deviceID: String) -> Bool {
        appState.inputs.contains { $0.type == type && $0.deviceID == deviceID }
    }

    private func add(_ name: String, _ type: InputType, deviceID: String? = nil,
                     file: URL? = nil, webLink: String? = nil, motionSeed: Int = 0) {
        let unique = appState.uniqueInputName(name)
        if type == .screen { hub.allowAskingForScreens() }
        appState.addInput(VideoInput(
            channelIndex: appState.inputs.count + 1,
            name: unique, type: type, motionSeed: motionSeed,
            fileURL: file, webURLString: webLink, deviceID: deviceID
        ), preservePreview: true)
        addedCount += 1
        lastAdded = unique
    }

    private func openPrivacySettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Checks links for YouTube / web inputs.
enum WebInputLink {
    static let soundNote = "The picture goes to your projector, stream and recording. The sound plays from this Mac only, while it's live."

    /// A usable link, adding https:// when it was left off. Nil if it isn't a web address.
    static func normalized(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        let full = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = url.host, host.contains(".") || host == "localhost" else { return nil }
        return full
    }
}
