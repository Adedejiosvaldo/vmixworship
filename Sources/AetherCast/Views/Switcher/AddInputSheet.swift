import SwiftUI
import AVFoundation

public struct AddInputSheet: View {
    @ObservedObject public var appState: AppState
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedTab: Int = 0
    
    // Tab 1: Video File
    @State private var selectedVideoURL: URL?
    @State private var videoName: String = ""
    @State private var isVideoLooping: Bool = true
    
    // Tab 2: Camera / USB
    @ObservedObject private var captureManager = CaptureManager.shared
    @State private var selectedCameraId: String = ""
    @State private var selectedResolution: String = "1920x1080 @ 60 FPS"
    
    // Tab 3: Screen Capture
    @State private var screenTitle: String = "Main Desktop Display"
    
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
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "plus.square.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("ADD INPUT")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                Button("Cancel") {
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(BroadcastColors.cardBg)
                .foregroundColor(BroadcastColors.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(BroadcastColors.surfaceBg)
            
            Divider().background(BroadcastColors.borderMedium)
            
            // Tab sidebar + Detail layout
            HStack(spacing: 0) {
                // Sidebar tabs
                VStack(spacing: 2) {
                    SidebarTabItem(title: "Video File", icon: "film.fill", isSelected: selectedTab == 0) { selectedTab = 0 }
                    SidebarTabItem(title: "Camera / USB Capture", icon: "video.fill", isSelected: selectedTab == 1) { selectedTab = 1 }
                    SidebarTabItem(title: "Screen Capture", icon: "display", isSelected: selectedTab == 2) { selectedTab = 2 }
                    SidebarTabItem(title: "Presentation", icon: "book.closed.fill", isSelected: selectedTab == 3) { selectedTab = 3 }
                    SidebarTabItem(title: "YouTube / Web Stream", icon: "play.tv.fill", isSelected: selectedTab == 4) { selectedTab = 4 }
                    SidebarTabItem(title: "Color / Background", icon: "sparkles", isSelected: selectedTab == 5) { selectedTab = 5 }
                    Spacer()
                }
                .frame(width: 180)
                .padding(8)
                .background(BroadcastColors.panelBg)
                
                Divider().background(BroadcastColors.borderSubtle)
                
                // Content Pane
                VStack(alignment: .leading, spacing: 14) {
                    Group {
                        switch selectedTab {
                        case 0:
                            videoFileTabContent
                        case 1:
                            cameraUSBTabContent
                        case 2:
                            screenCaptureTabContent
                        case 3:
                            presentationTabContent
                        case 4:
                            streamTabContent
                        case 5:
                            colorGeneratorTabContent
                        default:
                            EmptyView()
                        }
                    }
                    
                    Spacer()
                    
                    Divider().background(BroadcastColors.borderSubtle)
                    
                    // Action Footer
                    HStack {
                        Spacer()
                        
                        Button("Cancel") {
                            dismiss()
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .buttonStyle(.plain)
                        
                        Button(action: {
                            commitAddInput()
                        }) {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                Text("OK: Add Input")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.programRed)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 6)
                }
                .padding(16)
                .background(BroadcastColors.canvasBg)
            }
        }
        .frame(width: 660, height: 440)
        .onAppear {
            captureManager.refreshDevices()
            if let first = captureManager.availableCameras.first {
                selectedCameraId = first.id
            }
        }
    }
    
    // TAB 0: VIDEO FILE
    private var videoFileTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Select a video (MP4, MOV, ProRes) or image (JPG, PNG, HEIC)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            HStack(spacing: 8) {
                Button(action: {
                    if let url = VideoPlayerEngine.shared.pickVideoFile() {
                        self.selectedVideoURL = url
                        self.videoName = url.deletingPathExtension().lastPathComponent
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.fill")
                        Text("Browse File...")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                
                if let url = selectedVideoURL {
                    Text(url.lastPathComponent)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textPrimary)
                        .lineLimit(1)
                } else {
                    Text("No file chosen")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            
            if selectedVideoURL != nil {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Input Title")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    TextField("Title", text: $videoName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                }
            }
            
            Toggle(isOn: $isVideoLooping) {
                Text("Automatically Loop Video Playback")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            .toggleStyle(.checkbox)
        }
    }
    
    // TAB 1: CAMERA / USB CAPTURE
    private var cameraUSBTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connected Hardware Cameras & USB Capture Devices")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Capture Device:")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Picker("Device", selection: $selectedCameraId) {
                    if captureManager.availableCameras.isEmpty {
                        Text("FaceTime HD Camera (Built-in)").tag("default")
                    } else {
                        ForEach(captureManager.availableCameras) { cam in
                            Text(cam.localizedName + (cam.isDefault ? " [Default]" : "")).tag(cam.id)
                        }
                    }
                }
                .pickerStyle(.menu)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Resolution & Frame Rate:")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Picker("Resolution", selection: $selectedResolution) {
                    Text("1920x1080 @ 60 FPS (FHD Broadcast)").tag("1920x1080 @ 60 FPS")
                    Text("1920x1080 @ 30 FPS").tag("1920x1080 @ 30 FPS")
                    Text("1280x720 @ 60 FPS (HD)").tag("1280x720 @ 60 FPS")
                    Text("3840x2160 @ 30 FPS (4K UHD)").tag("3840x2160 @ 30 FPS")
                }
                .pickerStyle(.menu)
            }
            
            Text("Supports all UVC Compliant USB dongles, Elgato CamLink 4K, Blackmagic UltraStudio, and Mac webcams.")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textMuted)
        }
    }
    
    // TAB 2: SCREEN CAPTURE
    private var screenCaptureTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Desktop & Window Capture (ScreenCaptureKit)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            Picker("Target Screen", selection: $screenTitle) {
                Text("Screen 1 - Main Desktop (1920x1080)").tag("Screen 1 - Main Desktop")
                Text("Screen 2 - Secondary Display / PowerPoint").tag("Screen 2 - Secondary Display")
                Text("Keynote / Presentation App Window").tag("Keynote App Window")
            }
            .pickerStyle(.menu)
        }
    }
    
    // TAB 3: PRESENTATION
    private var presentationTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Presentation Slides")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            Text("Adds the live slides from the Presentation tab (songs, scripture, announcements) as an input you can cut to.")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textSecondary)
        }
    }
    
    // TAB 4: YOUTUBE & WEB STREAM
    private var streamTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("YouTube & Web Video Stream (Sanctuary TV Ready)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Video / Stream Link (YouTube, Vimeo, MP4, HLS)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                HStack(spacing: 6) {
                    TextField("https://www.youtube.com/watch?v=... or https://youtu.be/...", text: $streamURL)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                    
                    Button {
                        if let paste = NSPasteboard.general.string(forType: .string) {
                            streamURL = paste.trimmingCharacters(in: .whitespacesAndNewlines)
                            if let videoId = YouTubeURLParser.extractVideoId(from: streamURL) {
                                if streamName.isEmpty || streamName == "YouTube Stream" {
                                    streamName = "YouTube (\(videoId.prefix(6))...)"
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.clipboard")
                            Text("Paste")
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            
            // Detection & Status Pill
            if let videoId = YouTubeURLParser.extractVideoId(from: streamURL) {
                HStack(spacing: 6) {
                    Circle().fill(Color.red).frame(width: 6, height: 6)
                    Text("YouTube Video Detected: ")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text("ID: \(videoId)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.red.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.red.opacity(0.3), lineWidth: 1)
                )
            } else if !streamURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(spacing: 6) {
                    Circle().fill(BroadcastColors.previewGreen).frame(width: 6, height: 6)
                    Text("Direct Web URL Stream")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BroadcastColors.previewGreen.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Input Name / Label")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                TextField("Label", text: $streamName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(6)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
        }
    }
    
    // TAB 5: COLOR & GENERATORS
    private var colorGeneratorTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Motion Background Generators & Color Mattes")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            Picker("Generator Type", selection: $generatorType) {
                Text("Motion Loop").tag(0)
                Text("Service Countdown").tag(1)
                Text("SMPTE Color Bars").tag(2)
                Text("Solid Matte").tag(3)
            }
            .pickerStyle(.segmented)
            
            if generatorType == 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Select Theme:")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    Picker("Theme", selection: $selectedMotionSeed) {
                        Text("Celestial Nebula").tag(0)
                        Text("Aurora Borealis").tag(1)
                        Text("Deep Ocean Waves").tag(2)
                        Text("Royal Purple Aura").tag(3)
                        Text("Golden Particles").tag(4)
                        Text("Starlight Cascade").tag(6)
                    }
                    .pickerStyle(.menu)
                }
            } else if generatorType == 3 {
                ColorPicker("Matte Color", selection: $solidColor)
            }
        }
    }
    
    // COMMIT LOGIC
    private func commitAddInput() {
        let newIndex = appState.inputs.count + 1
        var newInput: VideoInput
        
        switch selectedTab {
        case 0:
            // Video File
            let name = videoName.isEmpty ? "Video \(newIndex)" : videoName
            let isImage = selectedVideoURL.flatMap(MediaLibrary.kind(of:)) == .image
            newInput = VideoInput(
                channelIndex: newIndex,
                name: name,
                type: isImage ? .image : .videoFile,
                isLooping: isVideoLooping,
                fileURL: selectedVideoURL
            )
            
        case 1:
            // Camera / USB
            let chosenCam = captureManager.availableCameras.first(where: { $0.id == selectedCameraId })
            let name = chosenCam?.localizedName ?? "USB Camera \(newIndex)"
            newInput = VideoInput(
                channelIndex: newIndex,
                name: name,
                type: .camera
            )
            if !selectedCameraId.isEmpty {
                captureManager.selectCamera(id: selectedCameraId)
            }
            
        case 2:
            // Screen Capture
            newInput = VideoInput(
                channelIndex: newIndex,
                name: screenTitle,
                type: .screen
            )
            
        case 3:
            // Presentation
            newInput = VideoInput(
                channelIndex: newIndex,
                name: "Slides",
                type: .presentation
            )
            
        case 4:
            // YouTube / Web Stream
            let name = streamName.isEmpty ? "YouTube Stream" : streamName
            newInput = VideoInput(
                channelIndex: newIndex,
                name: name,
                type: .webUrl,
                webURLString: streamURL.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            
        case 5:
            // Color & Generator
            if generatorType == 0 {
                newInput = VideoInput(
                    channelIndex: newIndex,
                    name: "Motion Loop",
                    type: .motionLoop,
                    motionSeed: selectedMotionSeed
                )
            } else if generatorType == 1 {
                newInput = VideoInput(
                    channelIndex: newIndex,
                    name: "Countdown Timer",
                    type: .countdown,
                    motionSeed: 5
                )
            } else if generatorType == 2 {
                newInput = VideoInput(
                    channelIndex: newIndex,
                    name: "SMPTE Bars",
                    type: .colorBars
                )
            } else {
                newInput = VideoInput(
                    channelIndex: newIndex,
                    name: "Solid Matte",
                    type: .solidColor
                )
            }
            
        default:
            return
        }
        
        appState.addInput(newInput)
        dismiss()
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
                    .font(.system(size: 11))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
            .foregroundColor(isSelected ? .white : BroadcastColors.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
