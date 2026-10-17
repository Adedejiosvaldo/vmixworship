import SwiftUI
import UniformTypeIdentifiers

/// Large, flat button used by the Flyers pane.
struct OperatorButtonStyle: ButtonStyle {
    var fill: Color
    @Environment(\.isEnabled) private var isEnabled
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(RoundedRectangle(cornerRadius: 8).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12)))
            .opacity(!isEnabled ? 0.35 : (configuration.isPressed ? 0.75 : 1))
    }
}

// MARK: - Flyers

/// Flyers library in the Presentation tab: click to preview, double-click or Go Live to show,
/// or loop them all live before the service.
struct FlyersPane: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @ObservedObject var store: FlyerStore
    @State private var loopSeconds = 10
    @State private var isDropTargeted = false
    
    private var isLooping: Bool { fusion.loopSeconds != nil && fusion.activeItem?.id == FlyerStore.itemID }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button(action: { Task { await store.chooseAndAdd() } }) {
                    Label("Add Flyers…", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                }
                .buttonStyle(OperatorButtonStyle(fill: BroadcastColors.cardHover))
                
                Divider().frame(height: 22)
                
                Button(action: toggleLoop) {
                    Label(isLooping ? "Stop Loop" : "Loop All Live", systemImage: isLooping ? "stop.fill" : "repeat")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                }
                .buttonStyle(OperatorButtonStyle(fill: isLooping ? BroadcastColors.programRed : BroadcastColors.cardHover))
                .disabled(store.flyers.count < 2)
                .help("Show every flyer live, changing automatically (for before the service)")
                
                Picker("every", selection: $loopSeconds) {
                    ForEach([5, 8, 10, 15, 20, 30], id: \.self) { Text("\($0) seconds").tag($0) }
                }
                .font(.system(size: 13))
                .frame(width: 180)
                .onChange(of: loopSeconds) { _, seconds in if isLooping { fusion.loopSeconds = seconds } }
                
                Spacer()
                Text("Click to preview · double-click to take live · drag to reorder")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            .padding(12)
            
            if store.flyers.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 28))
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("Drop flyer images or a PDF here")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text("Each PDF page becomes its own flyer.")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                        ForEach(Array(store.flyers.enumerated()), id: \.element) { index, url in
                            tile(url, index: index)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(BroadcastColors.accent, lineWidth: 2).opacity(isDropTargeted ? 1 : 0))
        .dropDestination(for: URL.self) { urls, _ in
            Task { await store.add(urls) }
            return true
        } isTargeted: { isDropTargeted = $0 }
    }
    
    private func tile(_ url: URL, index: Int) -> some View {
        let isCued = fusion.cuedItem?.id == FlyerStore.itemID && fusion.cuedSlideIndex == index
        let isLive = fusion.activeItem?.id == FlyerStore.itemID && fusion.activeItem?.activeSlideIndex == index
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Color.black
                if let image = MediaImageCache.image(at: url) {
                    Image(nsImage: image).resizable().scaledToFit()
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(url.deletingPathExtension().lastPathComponent)
                .font(.system(size: 13))
                .foregroundColor(BroadcastColors.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(BroadcastColors.surfaceBg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(
            isLive ? BroadcastColors.programRed : (isCued ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle),
            lineWidth: isLive || isCued ? 3 : 1))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { cue(index); appState.takeCued() }
        .simultaneousGesture(TapGesture().onEnded { cue(index) })
        .draggable(url.absoluteString)
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first.flatMap(URL.init(string:)),
                  let from = store.flyers.firstIndex(of: dragged) else { return false }
            store.move(from: IndexSet(integer: from), to: index > from ? index + 1 : index)
            return true
        }
        .contextMenu {
            Button("Take Live") { cue(index); appState.takeCued() }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Remove Flyer", role: .destructive) { store.remove(url) }
        }
    }
    
    private func cue(_ index: Int) {
        fusion.cueSlide(item: store.item, slideIndex: index)
    }
    
    private func toggleLoop() {
        if isLooping {
            fusion.loopSeconds = nil
        } else {
            cue(0)
            appState.takeCued()
            fusion.loopSeconds = loopSeconds
        }
    }
}
