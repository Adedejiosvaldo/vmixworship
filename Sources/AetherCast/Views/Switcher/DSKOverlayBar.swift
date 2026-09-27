import SwiftUI

public struct DSKOverlayBar: View {
    @ObservedObject public var appState: AppState
    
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
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            
            // DSK 1 - 4 Buttons
            HStack(spacing: 6) {
                ForEach(appState.overlays) { overlay in
                    Button(action: {
                        appState.toggleOverlay(overlay.id)
                    }) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(overlay.isActive ? BroadcastColors.overlayAmber : Color.white.opacity(0.18))
                                .frame(width: 6, height: 6)
                            
                            VStack(alignment: .leading, spacing: 0) {
                                Text("DSK \(overlay.id)")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundColor(overlay.isActive ? .white : BroadcastColors.textSecondary)
                                Text(overlay.placement.rawValue)
                                    .font(.system(size: 7))
                                    .foregroundColor(overlay.isActive ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(overlay.isActive ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(overlay.isActive ? BroadcastColors.overlayAmber : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            
            // Clear All DSK Button
            Button(action: {
                appState.clearAllOverlays()
            }) {
                Text("CLEAR ALL DSK")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            
            Spacer()
            
            // Presentation Modifiers
            HStack(spacing: 6) {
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
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                
                // CLEAR TEXT Button
                Button(action: {
                    appState.fusion.isTextCleared.toggle()
                }) {
                    Text("CLEAR TEXT")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(appState.fusion.isTextCleared ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                        .foregroundColor(appState.fusion.isTextCleared ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(appState.fusion.isTextCleared ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                
                // BLACKOUT Button
                Button(action: {
                    appState.fusion.isBlackout.toggle()
                }) {
                    Text("BLACKOUT")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(appState.fusion.isBlackout ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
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
