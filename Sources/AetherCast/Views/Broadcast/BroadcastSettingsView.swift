import SwiftUI

public struct BroadcastSettingsView: View {
    @ObservedObject public var broadcast: VideoToolboxEngine
    @ObservedObject public var compositor: MetalCompositor
    @ObservedObject public var appState: AppState
    
    public init(broadcast: VideoToolboxEngine, compositor: MetalCompositor, appState: AppState = AppState.shared) {
        self.broadcast = broadcast
        self.compositor = compositor
        self.appState = appState
    }
    
    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 0. SWITCHER & OPERATOR CONTROLS
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "hand.tap.fill")
                            .foregroundColor(BroadcastColors.cueCyan)
                        Text("SWITCHER INPUT & OPERATOR BEHAVIOR")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $appState.doubleClickSendsToLive) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Double-Click Input to Send Directly to Live (Program)")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(BroadcastColors.textPrimary)
                                Text("Single-clicking any input sends it to Preview. Double-clicking immediately cuts/takes it to Program on air.")
                                    .font(.system(size: 9))
                                    .foregroundColor(BroadcastColors.textMuted)
                            }
                        }
                        .toggleStyle(.checkbox)
                        
                        Divider().background(BroadcastColors.borderSubtle)
                        
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.shield.fill")
                                .foregroundColor(BroadcastColors.previewGreen)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Mutually Exclusive DSK Overlays")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(BroadcastColors.textPrimary)
                                Text("Active: Only one overlay can be on air at a time (activating another overlay cleanly clears the previous one).")
                                    .font(.system(size: 9))
                                    .foregroundColor(BroadcastColors.textMuted)
                            }
                        }
                    }
                    .padding(10)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .padding(14)
                .studioCard()
                
                // 1. HARDWARE ENCODER & ENGINE
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "cpu.fill")
                            .foregroundColor(BroadcastColors.cueCyan)
                        Text("VIDEOTOOLBOX HARDWARE ENCODER")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                        Spacer()
                        Text("APPLE SILICON MEDIA ENGINE ACTIVE")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.previewGreen)
                    }
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        // Codec
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Hardware Codec")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            Picker("Codec", selection: $broadcast.selectedCodec) {
                                ForEach(EncoderCodec.allCases) { codec in
                                    Text(codec.rawValue).tag(codec)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                        
                        // Resolution
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Output Resolution")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            Picker("Resolution", selection: $broadcast.selectedResolution) {
                                ForEach(VideoResolution.allCases) { res in
                                    Text(res.rawValue).tag(res)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                        
                        // Bitrate
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Streaming Bitrate: \(broadcast.targetBitrateKbps) kbps")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            Slider(value: Binding(
                                get: { Double(broadcast.targetBitrateKbps) },
                                set: { broadcast.targetBitrateKbps = Int($0) }
                            ), in: 2000...15000, step: 500)
                            .accentColor(BroadcastColors.cueCyan)
                        }
                        
                        // Frame rate
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Frame Rate: \(broadcast.targetFps) FPS")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            Picker("FPS", selection: $broadcast.targetFps) {
                                Text("60 FPS").tag(60)
                                Text("30 FPS").tag(30)
                                Text("59.94 NTSC").tag(59)
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                }
                .padding(14)
                .studioCard()
                
                // 2. LIVE STREAMING DESTINATION
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundColor(BroadcastColors.programRed)
                        Text("LIVE STREAMING (RTMP / SRT)")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                        Spacer()
                        
                        // Stream Toggle Button
                        Button(action: {
                            broadcast.toggleStreaming()
                        }) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(broadcast.isStreaming ? BroadcastColors.programRed : Color.white.opacity(0.3))
                                    .frame(width: 8, height: 8)
                                Text(broadcast.isStreaming ? "STOP STREAM" : "START STREAM")
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.cardBg)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Platform:")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                                .frame(width: 80, alignment: .leading)
                            
                            Picker("Platform", selection: $broadcast.streamPlatform) {
                                ForEach(StreamPlatform.allCases) { plat in
                                    Text(plat.rawValue).tag(plat)
                                }
                            }
                            .pickerStyle(.menu)
                            .onChange(of: broadcast.streamPlatform) { _, newPlat in
                                broadcast.serverURL = newPlat.defaultServerURL
                            }
                        }
                        
                        HStack {
                            Text("Server URL:")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                                .frame(width: 80, alignment: .leading)
                            
                            TextField("RTMP / SRT URL", text: $broadcast.serverURL)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11, design: .monospaced))
                                .padding(6)
                                .background(BroadcastColors.surfaceBg)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                                )
                        }
                        
                        HStack {
                            Text("Stream Key:")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                                .frame(width: 80, alignment: .leading)
                            
                            SecureField("Stream Key", text: $broadcast.streamKey)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11, design: .monospaced))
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
                .padding(14)
                .studioCard()
                
                // 3. MASTER LOCAL RECORDING
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "record.circle.fill")
                            .foregroundColor(BroadcastColors.programRed)
                        Text("MASTER DISK RECORDING")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                        Spacer()
                        
                        // Record Toggle Button
                        Button(action: {
                            broadcast.toggleRecording()
                        }) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(broadcast.isRecording ? BroadcastColors.programRed : Color.white.opacity(0.3))
                                    .frame(width: 8, height: 8)
                                Text(broadcast.isRecording ? "STOP RECORDING" : "START RECORDING")
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.cardBg)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    HStack {
                        Text("Save Path:")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .frame(width: 80, alignment: .leading)
                        
                        TextField("Folder path", text: $broadcast.recordingFilePath)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11, design: .monospaced))
                            .padding(6)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                            )
                    }
                }
                .padding(14)
                .studioCard()
            }
            .padding(16)
        }
    }
}
