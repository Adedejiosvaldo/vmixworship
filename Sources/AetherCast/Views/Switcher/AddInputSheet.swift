import SwiftUI
import AVFoundation
import AppKit

/// Modal sheet for adding a new video input — OpenCode-style monochrome layout,
/// one-click adds for everything that doesn't need configuration, validation
/// so no broken empty input can ever be created.
public struct AddInputSheet: View {
    @ObservedObject public var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: Int = 0

    // Tab 1: Video File
    @State private var selectedVideoURL: URL?
    @State private var videoName: String = ""
    @State private var isVideoLooping: Bool = true

    // Tab 2: Camera / USB
    @ObservedObject private var hub = LiveSourceHub.shared
    @State private var selectedCameraId: String = ""
    @State private var selectedDisplayId: String = ""
    @State private var selectedResolution: String = "1920x1080 @ 60 FPS"

    // Tab 4: Web Stream / YouTube
    @State private var streamURL: String = ""
    @State private var streamName: String = "YouTube Stream"

    // Tab 5: Color & Generator
    @State private var selectedMotionSeed: Int = 0
    @State private var solidColor: Color = Color.black
    @State private var generatorType: Int = 0 // 0: Motion Loop, 1: Countdown, 2: SMPTE, 3: Solid Color

    public init(appState: AppState) {
        self.appState = appState
    }

    // MARK: - Validation

    private var canCommit: Bool {
        switch selectedTab {
        case 0: return selectedVideoURL != nil                       // no empty video inputs
        case 4: return !streamURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        default: return true
        }
    }

    private var hasDefaultableSelection: Bool {
        switch selectedTab {
        case 1: return !hub.cameras.isEmpty
        default: return true
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Add Input")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)

                Spacer()

                Button("Cancel") { dismiss() }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(BroadcastColors.panelBg)

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            HStack(spacing: 0) {
                // Sidebar tabs
                VStack(spacing: 2) {
                    SidebarTabItem(title: "Video File", icon: "film", isSelected: selectedTab == 0) { selectedTab = 0 }
                    SidebarTabItem(title: "Camera / USB", icon: "video", isSelected: selectedTab == 1) { selectedTab = 1 }
                    SidebarTabItem(title: "Screen Capture", icon: "display", isSelected: selectedTab == 2) { selectedTab = 2 }
                    SidebarTabItem(title: "Presentation", icon: "book.closed", isSelected: selectedTab == 3) { selectedTab = 3 }
                    SidebarTabItem(title: "YouTube / Web", icon: "play.tv", isSelected: selectedTab == 4) { selectedTab = 4 }
                    SidebarTabItem(title: "Color / Background", icon: "sparkles", isSelected: selectedTab == 5) { selectedTab = 5 }
                    Spacer()
                }
                .padding(8)
                .frame(width: 178)
                .background(BroadcastColors.panelBg)

                Rectangle().fill(BroadcastColors.borderSubtle).frame(width: 1)

                // Content Pane
                VStack(alignment: .leading, spacing: 14) {
                    Group {
                        switch selectedTab {
                        case 0: videoFileTabContent
                        case 1: cameraUSBTabContent
                        case 2: screenCaptureTabContent
                        case 3: presentationTabContent
                        case 4: streamTabContent
                        case 5: colorGeneratorTabContent
                        default: EmptyView()
                        }
                    }

                    Spacer(minLength: 0)

                    Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

                    // Action Footer
                    HStack(spacing: 8) {
                        Spacer()

                        Button("Cancel") { dismiss() }
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.surfaceBg)
                            .foregroundColor(BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .buttonStyle(.plain)

                        Button(action: { commitAddInput() }) {
                            HStack(spacing: 5) {
                                Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                                Text("Add Input").font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(canCommit ? BroadcastColors.primaryActionBg : BroadcastColors.surfaceBg)
                            .foregroundColor(canCommit ? BroadcastColors.primaryActionFg : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                        .disabled(!canCommit)
                    }
                    .padding(.top, 4)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(BroadcastColors.canvasBg)
            }
        }
        .frame(width: 660, height: 440)
        .background(BroadcastColors.canvasBg)
        .onAppear {
            hub.refreshDevices()
            selectedCameraId = hub.cameras.first(where: \.isDefault)?.id ?? hub.cameras.first?.id ?? ""
            if selectedDisplayId.isEmpty { selectedDisplayId = hub.displays.first?.id ?? "" }
        }
    }

    // MARK: - TAB 0: VIDEO FILE
    private var videoFileTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Video (MP4, MOV, ProRes) or image (JPG, PNG, HEIC)")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)

            HStack(spacing: 8) {
                Button(action: { openVideoPanel() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder").font(.system(size: 11))
                        Text(selectedVideoURL == nil ? "Choose File…" : "Choose Another…")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)

                if let url = selectedVideoURL {
                    Text(url.lastPathComponent)
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textPrimary)
                        .lineLimit(1)
                } else {
                    Text("No file chosen")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }

            if selectedVideoURL != nil {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Input name")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textMuted)
                    TextField("Title", text: $videoName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                }

                Toggle(isOn: $isVideoLooping) {
                    Text("Loop playback")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .toggleStyle(.checkbox)

                // 1-click: skip the form entirely.
                Button(action: { commitVideoFileOneClick() }) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle").font(.system(size: 12, weight: .semibold))
                        Text("Add as Input Now").font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(BroadcastColors.primaryActionBg)
                    .foregroundColor(BroadcastColors.primaryActionFg)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .help("Add the chosen file immediately and close")
            }

            // Drag-free fallback: drag files anywhere onto the Inputs pane.
            Text("Tip: you can also drop video and image files straight onto the Inputs pane.")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textMuted)
        }
    }

    // MARK: - TAB 1: CAMERA / USB
    private var cameraUSBTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("USB cameras, capture cards, iPhone (Continuity), NDI sources")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)

            if hub.cameras.isEmpty && hub.ndiSources.isEmpty {
                Text("No cameras found. Connect one or refresh.")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textMuted)
            }

            // 1-click adds — one tap adds and closes. No form to fill.
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(hub.cameras) { cam in
                        oneClickRow(
                            title: cam.localizedName + (cam.isDefault ? "  (default)" : ""),
                            icon: "video"
                        ) {
                            addAndDismiss(VideoInput(
                                channelIndex: appState.inputs.count + 1,
                                name: cam.localizedName,
                                type: .camera,
                                deviceID: cam.id
                            ))
                        }
                    }

                    ForEach(hub.ndiSources, id: \.self) { source in
                        let short = source.split(separator: "(").last.map { String($0.dropLast()) } ?? source
                        oneClickRow(title: source, icon: "antenna.radiowaves.left.and.right") {
                            addAndDismiss(VideoInput(
                                channelIndex: appState.inputs.count + 1,
                                name: short, type: .ndi, deviceID: source
                            ))
                        }
                    }
                }
            }
            .frame(maxHeight: 180)

            HStack(spacing: 8) {
                Spacer()
                Button("Refresh") { hub.refreshDevices() }
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                    .buttonStyle(.plain)
            }

            Text(hub.isNDIAvailable
                 ? "Tip: pick a device above for a single click."
                 : "Install the free NDI Tools from ndi.video to add NDI cameras and apps.")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textMuted)
        }
    }

    // MARK: - TAB 2: SCREEN CAPTURE
    private var screenCaptureTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Desktop & window capture (ScreenCaptureKit)")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)

            // 1-click adds per display.
            VStack(spacing: 6) {
                if hub.displays.isEmpty {
                    Text("No displays available").font(.system(size: 12)).foregroundColor(BroadcastColors.textMuted)
                }
                ForEach(hub.displays) { display in
                    oneClickRow(title: "\(display.name) (\(display.width)×\(display.height))", icon: "display") {
                        addAndDismiss(VideoInput(
                            channelIndex: appState.inputs.count + 1,
                            name: display.name, type: .screen, deviceID: display.id
                        ))
                    }
                }
            }

            Text(hub.screenCaptureError ?? "AetherCast's own windows are hidden. macOS asks for Screen Recording permission once.")
                .font(.system(size: 11))
                .foregroundColor(hub.screenCaptureError == nil ? BroadcastColors.textMuted : BroadcastColors.overlayAmber)
        }
    }

    // MARK: - TAB 3: PRESENTATION
    private var presentationTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Live songs, scripture and announcements as a video input")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)

            oneClickRow(title: "Add Slides input", icon: "book.closed") {
                addAndDismiss(VideoInput(channelIndex: appState.inputs.count + 1, name: "Slides", type: .presentation))
            }
        }
    }

    // MARK: - TAB 4: YOUTUBE & WEB STREAM
    private var streamTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Video / stream link (YouTube, Vimeo, MP4, HLS)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textMuted)

                HStack(spacing: 6) {
                    TextField("https://www.youtube.com/watch?v=… or https://youtu.be/…", text: $streamURL)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))

                    Button {
                        if let paste = NSPasteboard.general.string(forType: .string) {
                            streamURL = paste.trimmingCharacters(in: .whitespacesAndNewlines)
                            if let videoId = YouTubeURLParser.extractVideoId(from: streamURL) {
                                if streamName.isEmpty || streamName == "YouTube Stream" {
                                    streamName = "YouTube (\(videoId.prefix(6))…)"
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.clipboard").font(.system(size: 11))
                            Text("Paste").font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(BroadcastColors.surfaceBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let videoId = YouTubeURLParser.extractVideoId(from: streamURL) {
                HStack(spacing: 6) {
                    Circle().fill(BroadcastColors.previewGreen).frame(width: 6, height: 6)
                    Text("YouTube video · \(videoId)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            } else if !streamURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(spacing: 6) {
                    Circle().fill(BroadcastColors.previewGreen).frame(width: 6, height: 6)
                    Text("Direct web URL").font(.system(size: 11, weight: .medium)).foregroundColor(BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Input name / label")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textMuted)
                TextField("Label", text: $streamName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(6)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
            }

            if canCommit {
                Button(action: { commitAddInput() }) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle").font(.system(size: 12, weight: .semibold))
                        Text("Add as Input Now").font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(BroadcastColors.primaryActionBg)
                    .foregroundColor(BroadcastColors.primaryActionFg)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - TAB 5: COLOR & GENERATORS
    private var colorGeneratorTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Motion backgrounds & mattes")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)

            // 1-click adds — no need to touch the footer button.
            HStack(spacing: 6) {
                quickGenerator("Motion Loop", icon: "sparkles") { addMotionLoop() }
                quickGenerator("Countdown", icon: "timer") {
                    addAndDismiss(VideoInput(channelIndex: appState.inputs.count + 1, name: "Countdown Timer", type: .countdown, motionSeed: 5))
                }
                quickGenerator("SMPTE Bars", icon: "rectangle.grid.3x2") {
                    addAndDismiss(VideoInput(channelIndex: appState.inputs.count + 1, name: "SMPTE Bars", type: .colorBars))
                }
                quickGenerator("Black Matte", icon: "square.fill") {
                    addAndDismiss(VideoInput(channelIndex: appState.inputs.count + 1, name: "Black", type: .solidColor))
                }
            }

            Picker("Generator type", selection: $generatorType) {
                Text("Motion Loop").tag(0)
                Text("Service Countdown").tag(1)
                Text("SMPTE Color Bars").tag(2)
                Text("Solid Matte").tag(3)
            }
            .pickerStyle(.segmented)

            if generatorType == 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Theme")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textMuted)
                    Picker("Theme", selection: $selectedMotionSeed) {
                        Text("Celestial Nebula").tag(0)
                        Text("Aurora Borealis").tag(1)
                        Text("Deep Ocean Waves").tag(2)
                        Text("Royal Purple Aura").tag(3)
                        Text("Golden Particles").tag(4)
                        Text("Starlight Cascade").tag(6)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
            } else if generatorType == 3 {
                ColorPicker("Matte color", selection: $solidColor)
            }
        }
    }

    // MARK: - Shared one-click building blocks

    private func oneClickRow(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12)).frame(width: 18).foregroundColor(BroadcastColors.textMuted)
                Text(title).font(.system(size: 12)).foregroundColor(BroadcastColors.textPrimary).lineLimit(1)
                Spacer()
                HStack(spacing: 3) {
                    Image(systemName: "plus").font(.system(size: 9, weight: .bold))
                    Text("Add").font(.system(size: 10, weight: .medium))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(BroadcastColors.primaryActionBg)
                .foregroundColor(BroadcastColors.primaryActionFg)
                .clipShape(RoundedRectangle(cornerRadius: 3.5))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(BroadcastColors.surfaceBg)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func quickGenerator(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 13))
                Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(BroadcastColors.surfaceBg)
            .foregroundColor(BroadcastColors.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - COMMIT LOGIC

    private func addAndDismiss(_ input: VideoInput) {
        appState.addInput(input, preservePreview: true)
        dismiss()
    }

    private func addMotionLoop() {
        addAndDismiss(VideoInput(channelIndex: appState.inputs.count + 1, name: "Motion Loop", type: .motionLoop, motionSeed: selectedMotionSeed))
    }

    private func commitVideoFileOneClick() {
        guard let url = selectedVideoURL else { return }
        let name = videoName.trimmingCharacters(in: .whitespaces).isEmpty
            ? url.deletingPathExtension().lastPathComponent
            : videoName
        let isImage = MediaLibrary.kind(of: url) == .image
        addAndDismiss(VideoInput(
            channelIndex: appState.inputs.count + 1,
            name: name,
            type: isImage ? .image : .videoFile,
            isLooping: isVideoLooping,
            fileURL: url
        ))
    }

    /// Native multi-file panel; picked video/image files are added immediately.
    private func openVideoPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.movie, .image]
        panel.message = "Choose a video (MP4, MOV, ProRes) or image (JPG, PNG, HEIC)"
        guard panel.runModal() == .OK else { return }
        // One file → let the user confirm name first; many files → add all at once.
        if panel.urls.count == 1, let url = panel.urls.first {
            selectedVideoURL = url
            videoName = url.deletingPathExtension().lastPathComponent
        } else if panel.urls.count > 1 {
            appState.addInputs(fromFiles: panel.urls)
            dismiss()
        }
    }

    private func commitAddInput() {
        let newIndex = appState.inputs.count + 1
        var newInput: VideoInput

        switch selectedTab {
        case 0:
            // Video File — never create an empty/broken video input.
            guard let url = selectedVideoURL else { return }
            let name = videoName.trimmingCharacters(in: .whitespaces).isEmpty
                ? url.deletingPathExtension().lastPathComponent
                : videoName
            let isImage = MediaLibrary.kind(of: url) == .image
            newInput = VideoInput(
                channelIndex: newIndex,
                name: name,
                type: isImage ? .image : .videoFile,
                isLooping: isVideoLooping,
                fileURL: url
            )

        case 1:
            // Camera / USB
            if selectedCameraId.hasPrefix("ndi:") {
                let source = String(selectedCameraId.dropFirst(4))
                let short = source.split(separator: "(").last.map { String($0.dropLast()) } ?? source
                newInput = VideoInput(channelIndex: newIndex, name: short, type: .ndi, deviceID: source)
            } else {
                let chosenCam = hub.cameras.first(where: { $0.id == selectedCameraId })
                let name = chosenCam?.localizedName ?? "Camera \(newIndex)"
                newInput = VideoInput(
                    channelIndex: newIndex,
                    name: name,
                    type: .camera,
                    deviceID: selectedCameraId.isEmpty ? nil : selectedCameraId
                )
            }

        case 2:
            // Screen Capture
            let display = hub.displays.first(where: { $0.id == selectedDisplayId })
            newInput = VideoInput(
                channelIndex: newIndex,
                name: display?.name ?? "Screen",
                type: .screen,
                deviceID: display?.id
            )

        case 3:
            // Presentation
            newInput = VideoInput(channelIndex: newIndex, name: "Slides", type: .presentation)

        case 4:
            // YouTube / Web Stream — never create an empty URL input.
            let trimmed = streamURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let name = streamName.trimmingCharacters(in: .whitespaces).isEmpty ? "Web Stream" : streamName
            newInput = VideoInput(channelIndex: newIndex, name: name, type: .webUrl, webURLString: trimmed)

        case 5:
            // Color & Generator
            if generatorType == 0 {
                newInput = VideoInput(channelIndex: newIndex, name: "Motion Loop", type: .motionLoop, motionSeed: selectedMotionSeed)
            } else if generatorType == 1 {
                newInput = VideoInput(channelIndex: newIndex, name: "Countdown Timer", type: .countdown, motionSeed: 5)
            } else if generatorType == 2 {
                newInput = VideoInput(channelIndex: newIndex, name: "SMPTE Bars", type: .colorBars)
            } else {
                newInput = VideoInput(channelIndex: newIndex, name: "Solid Matte", type: .solidColor)
            }

        default:
            return
        }

        addAndDismiss(newInput)
    }
}

// Sidebar Tab Item for Add Input Sheet
public struct SidebarTabItem: View {
    public var title: String
    public var icon: String
    public var isSelected: Bool
    public var action: () -> Void

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .frame(width: 16)
                    .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                    .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 4.5)
                    .fill(isSelected ? BroadcastColors.cardBg : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4.5)
                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
