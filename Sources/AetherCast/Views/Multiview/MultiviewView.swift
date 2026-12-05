import SwiftUI

public struct MultiviewView: View {
    @ObservedObject public var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    private var realFormatLabel: String {
        "\(Int(appState.broadcast.selectedResolution.height))p\(appState.broadcast.targetFps)"
    }

    public var body: some View {
        VStack(spacing: 8) {
            // TOP ROW: MASTER PREVIEW & PROGRAM MONITORS
            HStack(spacing: 8) {
                // PREVIEW (Left Standby Monitor)
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(BroadcastColors.previewGreen)
                            .frame(width: 6, height: 6)

                        Text("Preview")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(BroadcastColors.textSecondary)

                        Text(realFormatLabel)
                            .monospacedDigit()
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)

                        Spacer()

                        Text(appState.previewInput?.name ?? "Standby")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.panelBg)

                    ZStack {
                        Color.black
                        if let prv = appState.previewInput {
                            InputRendererView(input: prv, appState: appState, isProgramBus: false)
                        }
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(BroadcastColors.previewGreen.opacity(0.75), lineWidth: 1.5)
                )

                // PROGRAM (Right On-Air Monitor)
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(BroadcastColors.programRed)
                            .frame(width: 6, height: 6)

                        Text("Program")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(BroadcastColors.textSecondary)

                        Text(realFormatLabel)
                            .monospacedDigit()
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)

                        Spacer()

                        Text(appState.programInput?.name ?? "On Air")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.panelBg)
                    
                    ZStack {
                        Color.black
                        if let pgm = appState.programInput {
                            InputRendererView(input: pgm, appState: appState, isProgramBus: true)
                        }
                        
                        // Overlays
                        ForEach(appState.overlays) { overlay in
                            if overlay.isActive {
                                OverlayRenderLayer(overlay: overlay, appState: appState)
                            }
                        }
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.programRed, lineWidth: 2)
                )
            }
            .frame(maxHeight: .infinity)
            
            // BOTTOM 2 ROWS: 8 LIVE INPUT TILES
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(appState.inputs) { input in
                    MultiviewInputTile(input: input, appState: appState)
                }
            }
        }
        .padding(10)
        .background(Color(red: 0.04, green: 0.05, blue: 0.06).ignoresSafeArea())
    }
}

public struct MultiviewInputTile: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    
    private var isProgram: Bool { appState.programInputIndex == input.channelIndex }
    private var isPreview: Bool { appState.previewInputIndex == input.channelIndex }
    
    public var body: some View {
        Button(action: {
            appState.selectPreviewInput(input.channelIndex)
        }) {
            ZStack(alignment: .bottomLeading) {
                Color(white: 0.06)
                
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                // Bottom HUD Metadata Overlay
                HStack(spacing: 5) {
                    // Embossed Channel Index Badge
                    Text("\(input.channelIndex)")
                        .monospacedDigit()
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 16, height: 16)
                        .background(
                            isProgram ? BroadcastColors.programRed :
                            (isPreview ? BroadcastColors.previewGreen : Color.black.opacity(0.85))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.5)
                                .stroke(Color.white.opacity(0.3), lineWidth: 0.6)
                        )
                    
                    Text(input.name.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    Text(input.type.title.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.7))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.black.opacity(0.6))
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3.5)
                .background(
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(
                        isProgram ? BroadcastColors.programRed :
                        (isPreview ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle),
                        lineWidth: (isProgram || isPreview) ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Cue to Preview") {
                appState.selectPreviewInput(input.channelIndex)
            }
            Button("Cut to Program") {
                appState.selectProgramInput(input.channelIndex)
            }
        }
    }
}
