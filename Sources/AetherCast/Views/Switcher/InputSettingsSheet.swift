import SwiftUI

public struct InputSettingsSheet: View {
    @Binding public var input: VideoInput
    @ObservedObject public var appState: AppState
    @Environment(\.dismiss) private var dismiss
    
    @State private var activeTab: Int = 0
    
    public init(input: Binding<VideoInput>, appState: AppState) {
        self._input = input
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header bar
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "gearshape.2.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("INPUT SETTINGS: [CH \(input.channelIndex)] \(input.name.uppercased())")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                Button("Done") {
                    dismiss()
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(BroadcastColors.cardBg)
                .foregroundColor(BroadcastColors.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(BroadcastColors.surfaceBg)
            
            Divider().background(BroadcastColors.borderMedium)
            
            // Tab Strip
            HStack(spacing: 4) {
                TabPill(title: "General", icon: "info.circle", isSelected: activeTab == 0) { activeTab = 0 }
                TabPill(title: "Color Adjust", icon: "slider.horizontal.3", isSelected: activeTab == 1) { activeTab = 1 }
                TabPill(title: "Position & Framing", icon: "aspectratio", isSelected: activeTab == 2) { activeTab = 2 }
                TabPill(title: "Audio Routing", icon: "waveform", isSelected: activeTab == 3) { activeTab = 3 }
                TabPill(title: "Chroma Key", icon: "person.crop.rectangle.fill", isSelected: activeTab == 4) { activeTab = 4 }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(BroadcastColors.panelBg)
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // Body Content
            HStack(alignment: .top, spacing: 14) {
                // Left 40%: Real-Time Live Inspector Preview
                VStack(alignment: .leading, spacing: 8) {
                    Text("PREVIEW")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    ZStack {
                        Color.black
                        InputRendererView(input: input, appState: appState, isProgramBus: false)
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderBright, lineWidth: 1.5)
                    )
                    
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("Resolution:")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(BroadcastColors.textMuted)
                            Spacer()
                            Text("\(Int(input.resolution.width)) x \(Int(input.resolution.height))")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BroadcastColors.textPrimary)
                        }
                        
                        HStack {
                            Text("Frame Rate:")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(BroadcastColors.textMuted)
                            Spacer()
                            Text(String(format: "%.1f FPS", input.fps))
                                .monospacedDigit()
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                        
                        HStack {
                            Text("Type:")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(BroadcastColors.textMuted)
                            Spacer()
                            Text(input.type.title)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                        
                        if input.type == .camera || input.type == .screen {
                            DeviceSourcePicker(input: $input)
                        }
                    }
                    .padding(8)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .frame(width: 260)
                
                Divider().background(BroadcastColors.borderSubtle)
                
                // Right 60%: Tab Settings Controls
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch activeTab {
                        case 0:
                            generalSettingsTab
                        case 1:
                            colorAdjustSettingsTab
                        case 2:
                            positionSettingsTab
                        case 3:
                            audioSettingsTab
                        case 4:
                            chromaKeyTab
                        default:
                            EmptyView()
                        }
                    }
                    .padding(12)
                }
            }
            .padding(12)
        }
        .frame(width: 720, height: 480)
        .background(BroadcastColors.canvasBg)
        .onDisappear {
            appState.triggerAutoSave()
        }
    }
    
    // TAB 0: GENERAL
    private var generalSettingsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Input Name / Label")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                TextField("Channel Name", text: $input.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(6)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Channel Number Keypad Shortcut")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Text("Assigned to Key [\(input.channelIndex)]")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            
            if let url = input.fileURL {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Source File Location")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    Text(url.path)
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textMuted)
                        .lineLimit(2)
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            
            if input.type == .webUrl {
                VStack(alignment: .leading, spacing: 6) {
                    Text("YouTube / Web Stream URL")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    HStack(spacing: 6) {
                        TextField("Paste YouTube or Stream Link", text: Binding(
                            get: { input.webURLString ?? "" },
                            set: { input.webURLString = $0 }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                        
                        Button {
                            if let paste = NSPasteboard.general.string(forType: .string) {
                                input.webURLString = paste.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "doc.on.clipboard")
                                Text("Paste")
                            }
                            .font(.system(size: 12, weight: .semibold))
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
                    
                    if let videoId = input.youtubeVideoId {
                        HStack(spacing: 6) {
                            Circle().fill(Color.red).frame(width: 6, height: 6)
                            Text("Detected YouTube Video [ID: \(videoId)]")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.red.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            
            Divider().background(BroadcastColors.borderSubtle).padding(.vertical, 4)
            
            // Delete Input Button
            Button(action: {
                let idToDelete = input.id
                dismiss()
                appState.removeInput(id: idToDelete)
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "trash.fill")
                    Text("Remove Input from Studio")
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(BroadcastColors.programRed)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(.plain)
        }
    }
    
    // TAB 1: COLOR ADJUSTMENTS
    private var colorAdjustSettingsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Brightness
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Brightness")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Spacer()
                    Text(String(format: "%.2f", input.brightness))
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Button("Reset") { input.brightness = 0.0 }
                        .font(.system(size: 12))
                        .buttonStyle(.plain)
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                Slider(value: $input.brightness, in: -0.5...0.5, step: 0.02)
                    .accentColor(BroadcastColors.accent)
            }
            
            // Contrast
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Contrast")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Spacer()
                    Text(String(format: "%.2f", input.contrast))
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Button("Reset") { input.contrast = 1.0 }
                        .font(.system(size: 12))
                        .buttonStyle(.plain)
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                Slider(value: $input.contrast, in: 0.5...2.0, step: 0.05)
                    .accentColor(BroadcastColors.accent)
            }
            
            // Saturation
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Saturation")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Spacer()
                    Text(String(format: "%.2f", input.saturation))
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Button("Reset") { input.saturation = 1.0 }
                        .font(.system(size: 12))
                        .buttonStyle(.plain)
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                Slider(value: $input.saturation, in: 0.0...2.0, step: 0.05)
                    .accentColor(BroadcastColors.accent)
            }
            
            Divider().background(BroadcastColors.borderSubtle)
            
            Button("Reset All Color Corrections") {
                input.brightness = 0.0
                input.contrast = 1.0
                input.saturation = 1.0
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(BroadcastColors.cardBg)
            .foregroundColor(BroadcastColors.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .buttonStyle(.plain)
        }
    }
    
    // TAB 2: POSITION & FRAMING
    private var positionSettingsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Aspect Ratio Mode
            VStack(alignment: .leading, spacing: 4) {
                Text("Aspect Ratio Handling")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Picker("Aspect Ratio", selection: $input.aspectRatioMode) {
                    ForEach(AspectRatioMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.menu)
            }
            
            // Zoom / Scale
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Digital Zoom")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Spacer()
                    Text(String(format: "%.1f%%", input.zoom * 100))
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Button("100%") { input.zoom = 1.0 }
                        .font(.system(size: 12))
                        .buttonStyle(.plain)
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                Slider(value: $input.zoom, in: 1.0...2.5, step: 0.05)
                    .accentColor(BroadcastColors.accent)
            }
            
            // Pan X & Y
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pan X")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Slider(value: $input.panX, in: -150...150, step: 5)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pan Y")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Slider(value: $input.panY, in: -150...150, step: 5)
                }
            }
            
            Button("Center Framing") {
                input.panX = 0
                input.panY = 0
                input.zoom = 1.0
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(BroadcastColors.cardBg)
            .foregroundColor(BroadcastColors.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .buttonStyle(.plain)
        }
    }
    
    // TAB 3: AUDIO ROUTING
    private var audioSettingsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $input.hasAudio) {
                Text("Enable Embedded Audio")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            .toggleStyle(.checkbox)
            
            Toggle(isOn: $input.audioFollowVideo) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Audio Follows Video (AFV)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text("Automatically unmute when switched to Program and mute when taken off air")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            .toggleStyle(.checkbox)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Input Gain")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Spacer()
                    Text(String(format: "%.1f dB", input.audioGain))
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                Slider(value: $input.audioGain, in: -30.0...12.0, step: 0.5)
                    .accentColor(BroadcastColors.accent)
            }
        }
    }
    
    // TAB 4: CHROMA KEY
    private var chromaKeyTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $input.isChromaKeyEnabled) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Enable GPU Chroma Key")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text("Removes solid green or blue backdrop for transparent overlays")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            .toggleStyle(.checkbox)
            
            if input.isChromaKeyEnabled {
                HStack(spacing: 12) {
                    Text("Preset Color:")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    Button("Green Screen") {
                        // Preset green
                    }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.8))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .buttonStyle(.plain)
                    
                    Button("Blue Screen") {
                        // Preset blue
                    }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.8))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// Tab Pill Button
public struct TabPill: View {
    public var title: String
    public var icon: String
    public var isSelected: Bool
    public var action: () -> Void
    
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
            .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Lets a camera or screen input switch to another device after it was added.
private struct DeviceSourcePicker: View {
    @Binding var input: VideoInput
    @ObservedObject private var hub = LiveSourceHub.shared
    
    var body: some View {
        Picker(input.type == .camera ? "Camera:" : "Display:", selection: Binding(
            get: { input.deviceID ?? "" },
            set: { input.deviceID = $0.isEmpty ? nil : $0 }
        )) {
            Text("Default").tag("")
            if input.type == .camera {
                ForEach(hub.cameras) { Text($0.localizedName).tag($0.id) }
            } else {
                ForEach(hub.displays) { Text($0.name).tag($0.id) }
            }
        }
        .font(.system(size: 12))
        .onAppear { hub.refreshDevices() }
    }
}
