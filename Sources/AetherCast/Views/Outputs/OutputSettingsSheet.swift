import SwiftUI

public struct OutputSettingsSheet: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedSection: Int = 0
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.right.video.fill")
                        .foregroundColor(BroadcastColors.programRed)
                    Text("OUTPUT & BROADCAST ROUTING MANAGER")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                Button("Done") {
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(BroadcastColors.cardBg)
                .foregroundColor(BroadcastColors.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(BroadcastColors.surfaceBg)
            
            Divider().background(BroadcastColors.borderMedium)
            
            // Sub-nav tabs
            HStack(spacing: 2) {
                OutputTabItem(title: "Sanctuary Projector (FOH)", icon: "projector.fill", isSelected: selectedSection == 0) { selectedSection = 0 }
                OutputTabItem(title: "Stage Foldback Display", icon: "tv.fill", isSelected: selectedSection == 1) { selectedSection = 1 }
                OutputTabItem(title: "Virtual Camera (Zoom/OBS)", icon: "video.badge.waveform.fill", isSelected: selectedSection == 2) { selectedSection = 2 }
                OutputTabItem(title: "Live Stream & Recording", icon: "antenna.radiowaves.left.and.right", isSelected: selectedSection == 3) { selectedSection = 3 }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(BroadcastColors.panelBg)
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedSection {
                    case 0:
                        sanctuaryProjectorSection
                    case 1:
                        stageDisplaySection
                    case 2:
                        virtualCameraSection
                    case 3:
                        liveStreamRecordingSection
                    default:
                        EmptyView()
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 720, height: 480)
        .background(BroadcastColors.canvasBg)
        .onAppear {
            routing.refreshScreens()
        }
    }
    
    // SECTION 0: SANCTUARY PROJECTOR (FOH)
    private var sanctuaryProjectorSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Front-of-House (FOH) Sanctuary Projector")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            Text("Route live video, slides, or camera feeds to external projectors, TVs, or video walls connected to your Mac.")
                .font(.system(size: 10))
                .foregroundColor(BroadcastColors.textMuted)
            
            // Target Physical Screen Picker
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Target Physical Display:")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    Spacer()
                    
                    Button("Refresh Displays") {
                        routing.refreshScreens()
                    }
                    .font(.system(size: 9))
                    .foregroundColor(BroadcastColors.cueCyan)
                    .buttonStyle(.plain)
                }
                
                Picker("Physical Display", selection: $routing.selectedFOHScreenIndex) {
                    ForEach(routing.screens) { screen in
                        Text(screen.label).tag(screen.id)
                    }
                }
                .pickerStyle(.menu)
            }
            .padding(10)
            .studioCard()
            
            // Source Routing (Clean Slides vs Program Mix vs Preview)
            VStack(alignment: .leading, spacing: 8) {
                Text("Video Source Routing:")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Picker("Source", selection: $routing.fohSource) {
                    ForEach(FOHSourceType.allCases) { source in
                        Text(source.rawValue).tag(source)
                    }
                }
                .pickerStyle(.segmented)
                
                Text(routing.fohSource.shortDescription)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(BroadcastColors.cueCyan)
            }
            .padding(10)
            .studioCard()
            
            // Launch Controls
            HStack(spacing: 12) {
                Button(action: {
                    routing.toggleFOHFullscreen(appState: appState)
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: routing.isFOHFullscreenActive ? "xmark.circle.fill" : "play.display")
                        Text(routing.isFOHFullscreenActive ? "Stop Fullscreen Projection" : "Project Fullscreen on Display")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(routing.isFOHFullscreenActive ? BroadcastColors.programRed : Color(red: 0.12, green: 0.35, blue: 0.22))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    appState.isFOHWindowOpen.toggle()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "macwindow.on.rectangle")
                        Text("Open Floating Window")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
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
    }
    
    // SECTION 1: STAGE DISPLAY / FOLDBACK
    private var stageDisplaySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Stage Foldback / Confidence Monitor")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            Text("Dedicated stage monitor display showing singers and pastors: current lyrics, next slide preview, stage countdown timer, live clock, and nursery alerts.")
                .font(.system(size: 10))
                .foregroundColor(BroadcastColors.textMuted)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Target Stage Display:")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Picker("Stage Screen", selection: $routing.selectedStageScreenIndex) {
                    ForEach(routing.screens) { screen in
                        Text(screen.label).tag(screen.id)
                    }
                }
                .pickerStyle(.menu)
            }
            .padding(10)
            .studioCard()
            
            HStack(spacing: 12) {
                Button(action: {
                    routing.toggleStageFullscreen(appState: appState)
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: routing.isStageFullscreenActive ? "xmark.circle.fill" : "tv.fill")
                        Text(routing.isStageFullscreenActive ? "Stop Stage Projection" : "Project Stage Display Fullscreen")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(routing.isStageFullscreenActive ? BroadcastColors.programRed : BroadcastColors.cardBg)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    appState.isStageWindowOpen.toggle()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "macwindow.on.rectangle")
                        Text("Open Floating Window")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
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
    }
    
    // SECTION 2: VIRTUAL CAMERA
    private var virtualCameraSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Virtual Camera Output (Zoom, Teams, OBS)")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            Text("Exposes the 1080p60 Program mix as a virtual webcam driver on macOS. Any video calling app (Zoom, Teams, Google Meet) can select 'AetherCast Virtual Camera' as its video source.")
                .font(.system(size: 10))
                .foregroundColor(BroadcastColors.textMuted)
            
            HStack(spacing: 12) {
                Button(action: {
                    routing.toggleVirtualCamera()
                }) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(routing.isVirtualCameraActive ? BroadcastColors.previewGreen : Color.white.opacity(0.3))
                            .frame(width: 8, height: 8)
                        Text(routing.isVirtualCameraActive ? "Stop Virtual Camera" : "Start Virtual Camera")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(routing.isVirtualCameraActive ? Color(red: 0.12, green: 0.35, blue: 0.22) : BroadcastColors.cardBg)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                
                Text(routing.isVirtualCameraActive ? "VIRTUAL CAMERA ACTIVE — Streaming Program to system apps" : "INACTIVE")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(routing.isVirtualCameraActive ? BroadcastColors.previewGreen : BroadcastColors.textMuted)
            }
            .padding(12)
            .studioCard()
        }
    }
    
    // SECTION 3: LIVE STREAM & RECORDING
    private var liveStreamRecordingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Live Stream (RTMP/SRT) & Disk Recording")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            
            HStack(spacing: 16) {
                // Live Stream Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundColor(BroadcastColors.programRed)
                        Text("RTMP / SRT STREAM")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    
                    Text("Destination: \(appState.broadcast.streamPlatform.rawValue)")
                        .font(.system(size: 10))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    Text("Bitrate: \(appState.broadcast.targetBitrateKbps) kbps • 60 FPS")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    Button(action: {
                        appState.broadcast.toggleStreaming()
                    }) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(appState.broadcast.isStreaming ? BroadcastColors.programRed : Color.white.opacity(0.3))
                                .frame(width: 6, height: 6)
                            Text(appState.broadcast.isStreaming ? "STOP STREAM" : "START STREAM")
                        }
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .studioCard()
                .frame(maxWidth: .infinity)
                
                // Master Recording Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "record.circle.fill")
                            .foregroundColor(BroadcastColors.programRed)
                        Text("MASTER RECORDING")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    
                    Text("Format: ProRes 422 / H.264 MP4")
                        .font(.system(size: 10))
                        .foregroundColor(BroadcastColors.textSecondary)
                    
                    Text(appState.broadcast.isRecording ? "Duration: \(appState.broadcast.telemetry.formattedRecordTime)" : "Status: Ready")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    Button(action: {
                        appState.broadcast.toggleRecording()
                    }) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(appState.broadcast.isRecording ? BroadcastColors.programRed : Color.white.opacity(0.3))
                                .frame(width: 6, height: 6)
                            Text(appState.broadcast.isRecording ? "STOP RECORDING" : "RECORD TO DISK")
                        }
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(appState.broadcast.isRecording ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .studioCard()
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// Sub Tab Item
public struct OutputTabItem: View {
    public var title: String
    public var icon: String
    public var isSelected: Bool
    public var action: () -> Void
    
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                Text(title)
                    .font(.system(size: 10, weight: isSelected ? .bold : .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
            .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
