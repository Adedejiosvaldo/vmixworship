import SwiftUI

public struct MultiviewView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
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
                            .frame(width: 7, height: 7)
                            .shadow(color: BroadcastColors.tallyPreviewGlow, radius: 3)
                        
                        Text("PREVIEW")
                            .font(.system(size: 11, weight: .black))
                            .tracking(0.8)
                            .foregroundColor(BroadcastColors.previewGreen)
                        
                        Text("1080p59.94")
                            .monospacedDigit()
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(BroadcastColors.textMuted)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        
                        Spacer()
                        
                        Text(appState.previewInput?.name ?? "STANDBY")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.chassisBezel)
                    
                    ZStack {
                        Color.black
                        if let prv = appState.previewInput {
                            InputRendererView(input: prv, appState: appState, isProgramBus: false)
                        }
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.previewGreen, lineWidth: 2)
                )
                .shadow(color: BroadcastColors.tallyPreviewGlow.opacity(0.35), radius: 4)
                
                // PROGRAM (Right On-Air Monitor)
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(BroadcastColors.programRed)
                            .frame(width: 7, height: 7)
                            .shadow(color: BroadcastColors.tallyProgramGlow, radius: 4)
                        
                        Text("PROGRAM")
                            .font(.system(size: 11, weight: .black))
                            .tracking(0.8)
                            .foregroundColor(BroadcastColors.programRed)
                        
                        Text("1080p59.94")
                            .monospacedDigit()
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(BroadcastColors.textMuted)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        
                        Spacer()
                        
                        Text(appState.programInput?.name ?? "ON AIR")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.chassisBezel)
                    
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
                .shadow(color: BroadcastColors.tallyProgramGlow.opacity(0.4), radius: 5)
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
            appState.previewInputIndex = input.channelIndex
        }) {
            ZStack(alignment: .bottomLeading) {
                Color(white: 0.06)
                
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                // Bottom HUD Metadata Overlay
                HStack(spacing: 5) {
                    // Embossed Channel Index Badge
                    Text("\(input.channelIndex)")
                        .monospacedDigit()
                        .font(.system(size: 9.5, weight: .black))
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
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.3)
                        .foregroundColor(.white)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    Text(input.type.title.uppercased())
                        .font(.system(size: 8, weight: .bold))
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
            .shadow(
                color: isProgram ? BroadcastColors.tallyProgramGlow.opacity(0.4) :
                       (isPreview ? BroadcastColors.tallyPreviewGlow.opacity(0.3) : Color.clear),
                radius: 3
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Cue to Preview") {
                appState.previewInputIndex = input.channelIndex
            }
            Button("Cut to Program") {
                appState.programInputIndex = input.channelIndex
            }
        }
    }
}
