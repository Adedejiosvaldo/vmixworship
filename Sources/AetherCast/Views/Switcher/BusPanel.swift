import SwiftUI

/// The slim strip under the pictures. Overlays on the left, slide controls on the right.
/// There is no Program or Preview key row: those buttons put the wrong input live too easily.
/// Program still changes from CUT, AUTO, the T-bar, a tile's Cut or play, or a double-click.
struct BusPanel: View {
    @ObservedObject var appState: AppState

    /// One row of keys, with the plate's own padding.
    static let height: CGFloat = 40
    private let keyHeight: CGFloat = 26

    var body: some View {
        HStack(spacing: 6) {
            legend("OVERLAYS", symbol: "square.3.layers.3d.down.right")
            overlays
            Spacer(minLength: 12)
            slides
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        .consolePlate()
    }

    private var overlays: some View {
        HStack(spacing: 4) {
            ForEach(appState.overlays) { overlay in
                if overlay.placement == .pictureInPicture {
                    pictureInPicture(overlay)
                } else {
                    Button(overlay.name) { appState.toggleOverlay(overlay.id) }
                        .buttonStyle(.consoleKey(lit: overlay.isActive ? Console.amber : nil, height: keyHeight))
                        .help("Show the live song or verse over Program")
                        .accessibilityValue(overlay.isActive ? "On" : "Off")
                }
            }
            hairline
            CaptionsKey(finder: VerseFinder.shared, height: keyHeight)
            graphics
            Button("Graphics…") { isGraphicsManagerOpen = true }
                .buttonStyle(.consoleKey(height: keyHeight))
                .help("Create name straps, logos and other graphics")
            Button("Clear") { appState.clearAllOverlays() }
                .buttonStyle(.consoleKey(height: keyHeight))
                .disabled(!anythingOn)
                .help("Take every overlay off Program (Esc)")
        }
        .sheet(isPresented: $isGraphicsManagerOpen) {
            GraphicsManagerSheet(appState: appState)
        }
    }

    /// On-air graphics stay in front. Past two, the rest go in a menu so the strip never grows a hole
    /// or pushes Hide Text off the screen.
    private var graphics: some View {
        let ordered = appState.graphics.sorted { $0.isOnAir && !$1.isOnAir }
        let shown = Array(ordered.prefix(2))
        let rest = Array(ordered.dropFirst(shown.count))
        return HStack(spacing: 4) {
            ForEach(shown) { graphicKey($0) }
            if !rest.isEmpty {
                Menu {
                    ForEach(rest) { graphic in
                        Button(graphic.isOnAir ? "\(graphic.name)  · On" : graphic.name) {
                            appState.toggleGraphic(graphic.id)
                        }
                    }
                } label: {
                    MenuLegend(title: "More (\(rest.count))")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.consoleKey(lit: rest.contains(where: \.isOnAir) ? Console.amber : nil, height: keyHeight))
                .help("Other graphics. Amber means one of them is on air.")
                .accessibilityLabel("More graphics, \(rest.count)")
            }
        }
    }

    private func graphicKey(_ graphic: Graphic) -> some View {
        Button(graphic.name) { appState.toggleGraphic(graphic.id) }
            .buttonStyle(.consoleKey(lit: graphic.isOnAir ? Console.amber : nil, height: keyHeight))
            .help(graphic.autoOffSeconds.map { "Turns off after \($0) seconds" } ?? "Click to show or hide")
            .accessibilityValue(graphic.isOnAir ? "On" : "Off")
    }

    /// Slide controls only. Labelled so nobody confuses them with Fade to Black.
    private var slides: some View {
        HStack(spacing: 4) {
            legend("SLIDES")
            Menu {
                ForEach(PresentationProjectionMode.allCases) { mode in
                    Button {
                        appState.fusion.projectionMode = mode
                    } label: {
                        if appState.fusion.projectionMode == mode {
                            Label(mode.rawValue, systemImage: "checkmark")
                        } else {
                            Text(mode.rawValue)
                        }
                    }
                }
            } label: {
                MenuLegend(title: appState.fusion.projectionMode.rawValue)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.consoleKey(height: keyHeight))
            .help("Where the slides go. This does not change Program.")
            .accessibilityLabel("Send slides to \(appState.fusion.projectionMode.rawValue)")

            Button(appState.fusion.isTextCleared ? "Text Hidden" : "Hide Text") {
                appState.fusion.isTextCleared.toggle()
            }
            .buttonStyle(.consoleKey(lit: appState.fusion.isTextCleared ? Console.selected : nil, height: keyHeight))
            .help("Hide the words on the slides. The picture stays. (⇧⌘C)")
            .accessibilityValue(appState.fusion.isTextCleared ? "Hidden" : "Showing")

            Button("Slides Black") { appState.fusion.isBlackout.toggle() }
                .buttonStyle(.consoleKey(lit: appState.fusion.isBlackout ? Console.red : nil, height: keyHeight))
                .help("Black the slides. Program stays up — this is not Fade to Black. (⌘K)")
                .accessibilityLabel("Slides black")
                .accessibilityValue(appState.fusion.isBlackout ? "On" : "Off")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var anythingOn: Bool {
        appState.overlays.contains(where: \.isActive) || appState.graphics.contains(where: \.isOnAir)
    }

    @State private var isGraphicsManagerOpen = false

    private var hairline: some View {
        Rectangle().fill(Console.edge).frame(width: 1, height: 18).padding(.horizontal, 2)
    }

    private func legend(_ title: String, symbol: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
            }
            Text(title).font(.system(size: 12, weight: .bold))
        }
        .foregroundColor(Console.textDim)
        .fixedSize()
        .accessibilityAddTraits(.isHeader)
    }

    private func pictureInPicture(_ overlay: OverlayChannel) -> some View {
        let assigned = appState.inputs.first { $0.id == overlay.assignedInputId }
        return HStack(spacing: 1) {
            Button { appState.toggleOverlay(overlay.id) } label: {
                Text(assigned.map { "PiP  \($0.name)" } ?? "PiP  No input")
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .buttonStyle(.consoleKey(lit: overlay.isActive ? Console.amber : nil, height: keyHeight, width: 168))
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

/// Captions on or off. They need the verse finder listening (Presentation → Bible → Listen).
private struct CaptionsKey: View {
    @ObservedObject var finder: VerseFinder
    var height: CGFloat

    var body: some View {
        Button("Captions") {
            finder.captionsOnAir.toggle()
            if finder.captionsOnAir && !finder.isListening { finder.startListening() }
        }
        .buttonStyle(.consoleKey(lit: finder.captionsOnAir ? Console.amber : nil, height: height))
        .help(finder.captionsOnAir ? "Live captions are on the stream. Click to take them off."
              : "Show live captions of the preacher's microphone on the stream and recording")
        .accessibilityValue(finder.captionsOnAir ? "On" : "Off")
    }
}
