import SwiftUI
import UniformTypeIdentifiers

/// Create and edit graphics (name straps, logo bugs). Changes save with the setup.
struct GraphicsManagerSheet: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedId: UUID?
    
    private var selectedIndex: Int? { appState.graphics.firstIndex { $0.id == selectedId } }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Graphics")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
            Divider()
            HStack(spacing: 0) {
                list
                Divider()
                if let index = selectedIndex {
                    GraphicEditor(graphic: $appState.graphics[index], isOnAir: appState.graphics[index].isOnAir) {
                        appState.toggleGraphic(appState.graphics[index].id)
                    }
                } else {
                    Text(appState.graphics.isEmpty
                         ? "Add a name strap for speakers, or an image such as your church logo."
                         : "Select a graphic to edit it.")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(width: 860, height: 560)
        .background(BroadcastColors.panelBg)
        .onAppear { selectedId = appState.graphics.first?.id }
    }
    
    private var list: some View {
        VStack(spacing: 0) {
            List(selection: $selectedId) {
                ForEach(appState.graphics) { graphic in
                    HStack {
                        Image(systemName: graphic.symbol)
                        Text(graphic.name).lineLimit(1)
                        Spacer()
                        if graphic.isOnAir {
                            Circle().fill(BroadcastColors.overlayAmber).frame(width: 6, height: 6)
                        }
                    }
                    .tag(graphic.id)
                    .contextMenu {
                        Button("Duplicate") { duplicate(graphic) }
                        Button("Delete", role: .destructive) { delete(graphic.id) }
                    }
                }
                .onMove { appState.graphics.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 6) {
                Button(action: add(.newLowerThird())) { Label("Name Strap", systemImage: "plus") }
                Button(action: addImage) { Label("Image…", systemImage: "plus") }
                Button(action: add(.newQR())) { Label("QR", systemImage: "plus") }
                    .help("A QR code for giving, a connect card or sermon notes")
                Spacer()
                Button(action: { if let id = selectedId { delete(id) } }) { Image(systemName: "trash") }
                    .disabled(selectedId == nil)
                    .help("Delete graphic")
            }
            .buttonStyle(BroadcastActionButtonStyle())
            .padding(8)
        }
        .frame(width: 260)
    }
    
    private func add(_ graphic: Graphic) -> () -> Void {
        return {
            appState.graphics.append(graphic)
            selectedId = graphic.id
        }
    }
    
    private func addImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a logo or graphic. PNGs keep their transparent background."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        add(.newImage(url))()
    }
    
    private func duplicate(_ graphic: Graphic) {
        var copy = graphic
        copy.id = UUID()
        copy.name += " copy"
        copy.isOnAir = false
        add(copy)()
    }
    
    private func delete(_ id: UUID) {
        appState.graphics.removeAll { $0.id == id }
        selectedId = appState.graphics.first?.id
    }
}

private struct GraphicEditor: View {
    @Binding var graphic: Graphic
    let isOnAir: Bool
    let onToggle: () -> Void
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Live preview over a neutral frame
                ZStack {
                    LinearGradient(colors: [Color(white: 0.32), Color(white: 0.14)], startPoint: .top, endPoint: .bottom)
                    GraphicsLayer(graphics: [{ var g = graphic; g.isOnAir = true; return g }()])
                }
                .aspectRatio(16/9, contentMode: .fit)
                .frame(maxWidth: 520)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                
                HStack {
                    Button(isOnAir ? "Take Off Air" : "Put On Air", action: onToggle)
                        .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.overlayAmber, isActive: isOnAir))
                    Text(isOnAir ? "On air" : "Off air")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                
                field("Name in the switcher") {
                    TextField("e.g. Pastor name, Church logo", text: $graphic.name).textFieldStyle(.roundedBorder)
                }
                
                switch graphic.kind {
                case .lowerThird(let title, let subtitle):
                    HStack(spacing: 10) {
                        field("Title") {
                            TextField("Name", text: Binding(
                                get: { title },
                                set: { graphic.kind = .lowerThird(title: $0, subtitle: subtitle) }
                            )).textFieldStyle(.roundedBorder)
                        }
                        field("Subtitle") {
                            TextField("Role or detail", text: Binding(
                                get: { subtitle },
                                set: { graphic.kind = .lowerThird(title: title, subtitle: $0) }
                            )).textFieldStyle(.roundedBorder)
                        }
                    }
                case .qr(let link, let caption):
                    HStack(alignment: .top, spacing: 10) {
                        field("Link") {
                            TextField("https://", text: Binding(
                                get: { link },
                                set: { graphic.kind = .qr(link: $0, caption: caption) }
                            )).textFieldStyle(.roundedBorder)
                        }
                        field("Words under it") {
                            TextField("e.g. Scan to give", text: Binding(
                                get: { caption },
                                set: { graphic.kind = .qr(link: link, caption: $0) }
                            )).textFieldStyle(.roundedBorder)
                        }
                    }
                    if link.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Add the link people should open. Nothing shows until there is one.")
                            .font(.system(size: 12)).foregroundColor(BroadcastColors.textSecondary)
                    } else if QRCode.image(link) == nil {
                        Text("That's too long for a QR code. Use a shorter link.")
                            .font(.system(size: 12)).foregroundColor(BroadcastColors.textSecondary)
                    }
                case .image(let url):
                    field("Image") {
                        HStack {
                            Text(url.lastPathComponent).font(.system(size: 12)).lineLimit(1)
                            Button("Change…") {
                                let panel = NSOpenPanel()
                                panel.allowedContentTypes = [.image]
                                if panel.runModal() == .OK, let new = panel.url { graphic.kind = .image(new) }
                            }
                            .buttonStyle(BroadcastActionButtonStyle())
                        }
                    }
                }
                
                HStack(alignment: .top, spacing: 24) {
                    field("Position") { positionGrid }
                    VStack(alignment: .leading, spacing: 12) {
                        field("Size") {
                            Slider(value: $graphic.size, in: graphicSizeRange).frame(width: 220)
                        }
                        field("Opacity") {
                            Slider(value: $graphic.opacity, in: 0.2...1).frame(width: 220)
                        }
                        field("Show for") {
                            Picker("", selection: $graphic.autoOffSeconds) {
                                Text("Until turned off").tag(Int?.none)
                                ForEach([5, 8, 10, 15, 30, 60], id: \.self) { Text("\($0) seconds").tag(Optional($0)) }
                            }
                            .labelsHidden()
                            .frame(width: 220)
                        }
                    }
                }
            }
            .padding(16)
        }
    }
    
    private var graphicSizeRange: ClosedRange<Double> {
        if case .image = graphic.kind { return 0.04...0.6 }
        if case .qr = graphic.kind { return 0.08...0.4 }
        return 0.6...1.6
    }
    
    private var positionGrid: some View {
        let positions = GraphicPosition.allCases
        return VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { col in
                        let position = positions[row * 3 + col]
                        Button(action: { graphic.position = position }) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(graphic.position == position ? BroadcastColors.accent : BroadcastColors.surfaceBg)
                                .frame(width: 38, height: 22)
                                .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderMedium))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
    
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
            content()
        }
    }
}
