import SwiftUI

/// Overlay toggles (lower third, picture-in-picture) and the slide controls for the Switcher.
public struct OverlayBar: View {
    @ObservedObject public var appState: AppState
    @State private var isGraphicsManagerOpen = false
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        HStack(spacing: 10) {
            // Overlays Label
            HStack(spacing: 4) {
                Image(systemName: "square.3.layers.3d.down.right")
                    .foregroundColor(BroadcastColors.textMuted)
                Text("OVERLAYS")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            
            ForEach(appState.overlays) { overlay in
                OverlayToggle(appState: appState, overlay: overlay)
            }
            
            Divider().frame(height: 18)
            
            // Saved graphics: one click puts each on or off air.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(appState.graphics) { graphic in
                        Button(action: { appState.toggleGraphic(graphic.id) }) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(graphic.isOnAir ? BroadcastColors.overlayAmber : Color.white.opacity(0.18))
                                    .frame(width: 6, height: 6)
                                Text(graphic.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(graphic.isOnAir ? .white : BroadcastColors.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 4).fill(graphic.isOnAir ? BroadcastColors.cardHover : BroadcastColors.cardBg))
                            .overlay(RoundedRectangle(cornerRadius: 4)
                                .stroke(graphic.isOnAir ? BroadcastColors.overlayAmber : BroadcastColors.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .help(graphic.autoOffSeconds.map { "Shows for \($0) s" } ?? "Click to show or hide")
                    }
                }
            }
            .frame(maxWidth: 360)
            
            Button(action: { isGraphicsManagerOpen = true }) {
                Label("Graphics…", systemImage: "rectangle.on.rectangle.angled")
            }
            .buttonStyle(BroadcastActionButtonStyle())
            .help("Create name straps, logo bugs and other graphics")
            .sheet(isPresented: $isGraphicsManagerOpen) {
                GraphicsManagerSheet(appState: appState)
            }
            
            // Clear all overlays
            Button(action: {
                appState.clearAllOverlays()
            }) {
                Text("Clear")
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            
            Spacer()
            
            // Presentation slide controls (affect the slides feed only, unlike FTB which blacks out Program)
            HStack(spacing: 6) {
                Text("SLIDES")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                
                // Projection Mode Picker
                Menu {
                    ForEach(PresentationProjectionMode.allCases) { mode in
                        Button(action: {
                            appState.fusion.projectionMode = mode
                        }) {
                            HStack {
                                Text(mode.rawValue)
                                if appState.fusion.projectionMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(appState.fusion.projectionMode.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                
                // CLEAR TEXT Button
                Button(action: {
                    appState.fusion.isTextCleared.toggle()
                }) {
                    Text("Hide Text")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(appState.fusion.isTextCleared ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                        .foregroundColor(appState.fusion.isTextCleared ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(appState.fusion.isTextCleared ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                
                // BLACKOUT Button
                Button(action: {
                    appState.fusion.isBlackout.toggle()
                }) {
                    Text("Black")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(appState.fusion.isBlackout ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .studioCard()
    }
}

/// One overlay's on/off control. Picture-in-picture also offers a menu to pick its input.
private struct OverlayToggle: View {
    @ObservedObject var appState: AppState
    let overlay: OverlayChannel
    
    private var assignedInput: VideoInput? {
        appState.inputs.first { $0.id == overlay.assignedInputId }
    }
    
    var body: some View {
        HStack(spacing: 0) {
            Button(action: { appState.toggleOverlay(overlay.id) }) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(overlay.isActive ? BroadcastColors.overlayAmber : Color.white.opacity(0.18))
                        .frame(width: 6, height: 6)
                    Text(overlay.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(overlay.isActive ? .white : BroadcastColors.textSecondary)
                    if overlay.placement == .pictureInPicture {
                        Text(assignedInput?.name ?? "No input")
                            .font(.system(size: 12))
                            .foregroundColor(BroadcastColors.textMuted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
            }
            .buttonStyle(.plain)
            .disabled(overlay.placement == .pictureInPicture && assignedInput == nil)
            .help(overlay.placement == .lowerThird
                  ? "Show the live lyric or scripture as a lower third over Program"
                  : "Show the chosen input in a corner of Program")
            
            if overlay.placement == .pictureInPicture {
                Menu {
                    ForEach(appState.inputs) { input in
                        Button(input.name) { appState.togglePictureInPicture(inputId: input.id) }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
                .help("Choose the picture-in-picture input")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(overlay.isActive ? BroadcastColors.cardHover : BroadcastColors.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(overlay.isActive ? BroadcastColors.overlayAmber : BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}
