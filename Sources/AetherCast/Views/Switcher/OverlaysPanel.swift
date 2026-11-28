import SwiftUI

/// Everything that can sit on top of Program, each with a key that lights when it is on air.
struct OverlaysPanel: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @State private var isGraphicsManagerOpen = false

    private var anythingOn: Bool {
        appState.overlays.contains(where: \.isActive) || appState.graphics.contains(where: \.isOnAir)
    }

    var body: some View {
        VStack(spacing: 0) {
            SwitcherSectionHeader(title: "Overlays") {
                Button("Graphics…") { isGraphicsManagerOpen = true }
                    .buttonStyle(.consoleKey())
                    .help("Create name straps, logos and other graphics")
                Button("Clear All") { appState.clearAllOverlays() }
                    .buttonStyle(.consoleKey())
                    .disabled(!anythingOn)
                    .help("Take every overlay off Program (Esc)")
            }
            .controlSize(.regular)

            rows
        }
        .sheet(isPresented: $isGraphicsManagerOpen) {
            GraphicsManagerSheet(appState: appState)
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(appState.overlays) { overlay in
                if overlay.placement == .pictureInPicture {
                    pictureInPictureRow(overlay)
                } else {
                    row(overlay.name, isOn: overlay.isActive, toggle: { appState.toggleOverlay(overlay.id) }) {
                        Text(fusion.activeItem.map { "Shows \($0.title)" } ?? "Shows the live song or verse")
                            .lineLimit(1)
                    }
                }
            }
            ForEach(appState.graphics) { graphic in
                row(graphic.name, isOn: graphic.isOnAir, toggle: { appState.toggleGraphic(graphic.id) }) {
                    if let seconds = graphic.autoOffSeconds { Text("Turns off after \(seconds) seconds") }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func pictureInPictureRow(_ overlay: OverlayChannel) -> some View {
        let assigned = appState.inputs.first { $0.id == overlay.assignedInputId }
        return row(overlay.name, isOn: overlay.isActive, isEnabled: assigned != nil,
                   toggle: { appState.toggleOverlay(overlay.id) }) {
            Menu(assigned?.name ?? "Choose an input") {
                ForEach(appState.inputs) { input in
                    Button(input.name) { appState.assignPictureInPicture(inputId: input.id) }
                }
                if assigned != nil {
                    Divider()
                    Button("None") { appState.assignPictureInPicture(inputId: nil) }
                }
            }
            .menuStyle(.borderlessButton)
            .tint(BroadcastColors.textPrimary)
            .fixedSize()
            .disabled(appState.inputs.isEmpty)
            .help("Choosing an input doesn't put it on air. The On button does.")
        }
    }

    private func row<Detail: View>(_ name: String, isOn: Bool, isEnabled: Bool = true,
                                   toggle: @escaping () -> Void,
                                   @ViewBuilder detail: () -> Detail) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(AetherType.ui(13, isOn ? .semibold : .regular))
                    .foregroundColor(isOn ? BroadcastColors.overlayAmber : BroadcastColors.textPrimary)
                    .lineLimit(1)
                detail()
                    .font(AetherType.ui(11))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            Spacer(minLength: 8)
            Button(action: toggle) { Text(isOn ? "On" : "Off").frame(width: 34) }
                .buttonStyle(.consoleKey(lit: isOn ? BroadcastColors.overlayAmber : nil, height: 30))
                .disabled(!isEnabled)
                .help(isOn ? "Take \(name) off Program" : "Put \(name) on Program")
                .accessibilityLabel(name)
                .accessibilityValue(isOn ? "On" : "Off")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}
