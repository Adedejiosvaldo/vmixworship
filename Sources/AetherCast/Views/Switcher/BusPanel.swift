import SwiftUI

/// The control panel under the pictures: a Program row and a Preview row of input keys,
/// with the overlay keys beside them.
struct BusPanel: View {
    @ObservedObject var appState: AppState
    let keyHeight: CGFloat
    let overlayWidth: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            buses
            OverlayKeys(appState: appState, keyHeight: keyHeight)
                .frame(width: overlayWidth)
        }
        .padding(8)
        .frame(height: Self.height(keyHeight: keyHeight))
        .consolePlate()
    }

    /// Two rows of keys, the gap between them and the padding around them.
    static func height(keyHeight: CGFloat) -> CGFloat { keyHeight * 2 + 4 + 16 }

    private var buses: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("PGM").foregroundColor(Console.redLine).frame(height: keyHeight).accessibilityLabel("Program row")
                Text("PRV").foregroundColor(Console.greenLine).frame(height: keyHeight).accessibilityLabel("Preview row")
            }
            .font(.system(size: 12, weight: .bold))
            .fixedSize()

            GeometryReader { geo in
                // A full row even with few inputs, like a real panel. When there are more
                // than fit it scrolls, and half of the next key shows so that's obvious.
                let slots = max(8, appState.inputs.count, Int((geo.size.width + 4) / 100))
                let fitted = (geo.size.width - CGFloat(slots - 1) * 4) / CGFloat(slots)
                let shown = CGFloat(Int(geo.size.width / 62))
                let width = fitted >= 58 ? min(110, fitted) : (geo.size.width - shown * 4) / (shown + 0.5)
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        row(slots: slots, width: width, isProgram: true)
                        row(slots: slots, width: width, isProgram: false)
                    }
                }
            }
        }
    }

    private func row(slots: Int, width: CGFloat, isProgram: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<slots, id: \.self) { index in
                if appState.inputs.indices.contains(index) {
                    let input = appState.inputs[index]
                    let isOn = (isProgram ? appState.programInputIndex : appState.previewInputIndex) == index + 1
                    Button {
                        if isProgram {
                            appState.selectProgramInput(index + 1)
                        } else {
                            appState.selectPreviewInput(index + 1)
                        }
                    } label: {
                        VStack(spacing: 0) {
                            Text("\(index + 1)").font(.system(size: 14, weight: .bold))
                            Text(input.name)
                                .font(.system(size: 11, weight: .medium))
                                .truncationMode(.tail)
                        }
                    }
                    .buttonStyle(.consoleKey(lit: isOn ? (isProgram ? Console.red : Console.green) : nil,
                                             height: keyHeight, width: width))
                    .help(isProgram ? "Cut straight to \(input.name)" : "Put \(input.name) in Preview (\(index + 1))")
                    .accessibilityLabel("\(isProgram ? "Program" : "Preview") \(index + 1), \(input.name)")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                } else {
                    RoundedRectangle(cornerRadius: Console.corner)
                        .fill(Console.well)
                        .frame(width: width, height: keyHeight)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

/// Lower third, picture-in-picture and saved graphics. Yellow means on air.
private struct OverlayKeys: View {
    @ObservedObject var appState: AppState
    let keyHeight: CGFloat
    @State private var isGraphicsManagerOpen = false

    private var anythingOn: Bool {
        appState.overlays.contains(where: \.isActive) || appState.graphics.contains(where: \.isOnAir)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(appState.overlays) { overlay in
                    if overlay.placement == .pictureInPicture {
                        pictureInPicture(overlay)
                    } else {
                        Button(overlay.name) { appState.toggleOverlay(overlay.id) }
                            .buttonStyle(.consoleKey(lit: overlay.isActive ? Console.amber : nil,
                                                     height: keyHeight, fillsWidth: true))
                            .help("Show the live song or verse over Program")
                            .accessibilityValue(overlay.isActive ? "On" : "Off")
                    }
                }
            }
            HStack(spacing: 4) {
                if !appState.graphics.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(appState.graphics) { graphic in
                                Button(graphic.name) { appState.toggleGraphic(graphic.id) }
                                    .buttonStyle(.consoleKey(lit: graphic.isOnAir ? Console.amber : nil, height: keyHeight))
                                    .help(graphic.autoOffSeconds.map { "Turns off after \($0) seconds" } ?? "Click to show or hide")
                                    .accessibilityValue(graphic.isOnAir ? "On" : "Off")
                            }
                        }
                    }
                }
                Button("Graphics…") { isGraphicsManagerOpen = true }
                    .buttonStyle(.consoleKey(height: keyHeight, fillsWidth: appState.graphics.isEmpty))
                    .help("Create name straps, logos and other graphics")
                Button("Clear All") { appState.clearAllOverlays() }
                    .buttonStyle(.consoleKey(height: keyHeight, fillsWidth: appState.graphics.isEmpty))
                    .disabled(!anythingOn)
                    .help("Take every overlay off Program (Esc)")
            }
        }
        .sheet(isPresented: $isGraphicsManagerOpen) {
            GraphicsManagerSheet(appState: appState)
        }
    }

    private func pictureInPicture(_ overlay: OverlayChannel) -> some View {
        let assigned = appState.inputs.first { $0.id == overlay.assignedInputId }
        return HStack(spacing: 1) {
            Button { appState.toggleOverlay(overlay.id) } label: {
                VStack(spacing: 0) {
                    Text("PiP")
                    Text(assigned?.name ?? "Choose input").font(.system(size: 11))
                }
            }
            .buttonStyle(.consoleKey(lit: overlay.isActive ? Console.amber : nil, height: keyHeight, fillsWidth: true))
            .disabled(assigned == nil)
            .help("Show picture-in-picture over Program")
            .accessibilityLabel("Picture-in-picture, \(assigned?.name ?? "no input chosen")")
            .accessibilityValue(overlay.isActive ? "On" : "Off")

            Menu {
                ForEach(appState.inputs) { input in
                    Button(input.name) { appState.assignPictureInPicture(inputId: input.id) }
                }
                if assigned != nil {
                    Divider()
                    Button("None") { appState.assignPictureInPicture(inputId: nil) }
                }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.consoleKey(height: keyHeight, width: 24))
            .disabled(appState.inputs.isEmpty)
            .help("Choose the picture-in-picture input. This doesn't put it on air.")
            .accessibilityLabel("Choose picture-in-picture input")
        }
    }
}
