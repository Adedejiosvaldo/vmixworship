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
            Text("Overlays")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(BroadcastColors.textMuted)

            ForEach(appState.overlays) { overlay in
                OverlayToggle(appState: appState, overlay: overlay)
            }

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(width: 1, height: 16)

            // Saved graphics: one click puts each on or off air.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(appState.graphics) { graphic in
                        Button(action: { appState.toggleGraphic(graphic.id) }) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(graphic.isOnAir ? BroadcastColors.overlayAmber : Color.white.opacity(0.2))
                                    .frame(width: 5.5, height: 5.5)
                                Text(graphic.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(graphic.isOnAir ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .fill(graphic.isOnAir ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .stroke(graphic.isOnAir ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(graphic.autoOffSeconds.map { "Shows for \($0) s" } ?? "Click to show or hide")
                    }
                }
            }
            .frame(maxWidth: 340)

            Button(action: { isGraphicsManagerOpen = true }) {
                Text("Graphics…")
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .help("Create name straps, logo bugs and other graphics")
            .sheet(isPresented: $isGraphicsManagerOpen) {
                GraphicsManagerSheet(appState: appState)
            }

            Button(action: {
                appState.clearAllOverlays()
            }) {
                Text("Clear All")
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .help("Clear all active overlays and graphics (Esc)")

            Spacer()

            // Presentation slide controls
            HStack(spacing: 6) {
                Text("Slides")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textMuted)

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
                    Text(appState.fusion.projectionMode.rawValue)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 4.5))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )

                Button(action: {
                    appState.fusion.isTextCleared.toggle()
                }) {
                    HStack(spacing: 5) {
                        if appState.fusion.isTextCleared {
                            Circle()
                                .fill(BroadcastColors.overlayAmber)
                                .frame(width: 5, height: 5)
                        }
                        Text("Hide Text")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(appState.fusion.isTextCleared ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
                    .foregroundColor(appState.fusion.isTextCleared ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5)
                            .stroke(appState.fusion.isTextCleared ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Button(action: {
                    appState.fusion.isBlackout.toggle()
                }) {
                    HStack(spacing: 5) {
                        if appState.fusion.isBlackout {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 5, height: 5)
                        }
                        Text("Blackout")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.surfaceBg)
                    .foregroundColor(appState.fusion.isBlackout ? .white : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5)
                            .stroke(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(BroadcastColors.panelBg)
    }
}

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
                        .fill(overlay.isActive ? BroadcastColors.overlayAmber : Color.white.opacity(0.2))
                        .frame(width: 5.5, height: 5.5)
                    Text(overlay.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(overlay.isActive ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    if overlay.placement == .pictureInPicture {
                        Text(assignedInput?.name ?? "No input")
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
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
                        .font(.system(size: 9))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 20)
                .help("Choose the picture-in-picture input")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 4.5)
                .fill(overlay.isActive ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 4.5)
                .stroke(overlay.isActive ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}
