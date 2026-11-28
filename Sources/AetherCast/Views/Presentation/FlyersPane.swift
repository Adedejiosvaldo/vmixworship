import SwiftUI
import UniformTypeIdentifiers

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
    
    private var cuedIndex: Int? {
        fusion.cuedItem?.id == FlyerStore.itemID ? fusion.cuedSlideIndex : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibraryHeader {
                HStack(spacing: 10) {
                    Text("\(store.flyers.count) flyer\(store.flyers.count == 1 ? "" : "s")")
                        .font(AetherType.content(15, .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)

                    Spacer()

                    ScopeChip(title: "Every \(loopSeconds)s") {
                        ForEach([5, 8, 10, 15, 20, 30], id: \.self) { sec in
                            Button("Every \(sec) seconds") {
                                loopSeconds = sec
                                if isLooping { fusion.loopSeconds = sec }
                            }
                        }
                    }
                    .help("How long each flyer stays up when looping")

                    FooterButton(title: isLooping ? "Stop Loop" : "Loop All Live", primary: !isLooping, action: toggleLoop)
                        .disabled(store.flyers.count < 2)
                        .help("Show every flyer live, changing automatically (for before the service)")

                    FooterButton(title: "Add Flyers…", primary: false) { Task { await store.chooseAndAdd() } }
                }
            }

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            if store.flyers.isEmpty {
                LibraryEmptyState(
                    title: "No flyers yet",
                    detail: "Drop images or a PDF here. Each PDF page becomes its own flyer.",
                    actionTitle: "Add Flyers…"
                ) { Task { await store.chooseAndAdd() } }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 16) {
                        ForEach(Array(store.flyers.enumerated()), id: \.element) { index, url in
                            tile(url, index: index)
                        }
                    }
                    .padding(14)
                }
                .frame(maxHeight: .infinity)
            }

            LibraryFooter(
                label: isLooping ? "Looping flyers every \(loopSeconds)s" :
                    (cuedIndex.flatMap { i in store.flyers.indices.contains(i) ? store.flyers[i].deletingPathExtension().lastPathComponent : nil } ?? "No flyer selected"),
                isEmpty: cuedIndex == nil && !isLooping
            ) {
                Text("Click to preview · double-click to go live · drag to reorder")
                    .font(AetherType.ui(11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(BroadcastColors.brass, lineWidth: 2).opacity(isDropTargeted ? 1 : 0))
        .dropDestination(for: URL.self) { urls, _ in
            Task { await store.add(urls) }
            return true
        } isTargeted: { isDropTargeted = $0 }
    }

    private func tile(_ url: URL, index: Int) -> some View {
        let isCued = cuedIndex == index
        let isLive = fusion.activeItem?.id == FlyerStore.itemID && fusion.activeItem?.activeSlideIndex == index
        return VStack(alignment: .leading, spacing: 7) {
            ZStack {
                Color.black
                if let image = MediaImageCache.image(at: url) {
                    Image(nsImage: image).resizable().scaledToFit()
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isLive ? BroadcastColors.programRed : (isCued ? BroadcastColors.brass : BroadcastColors.borderSubtle),
                            lineWidth: isLive || isCued ? 2 : 1)
            )
            HStack(spacing: 6) {
                Text(url.deletingPathExtension().lastPathComponent)
                    .font(AetherType.content(14, isCued || isLive ? .semibold : .regular))
                    .foregroundColor(isCued || isLive ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                if isLive {
                    Text("Live").font(AetherType.ui(10, .semibold)).foregroundColor(BroadcastColors.programRed)
                } else if isCued {
                    Text("Preview").font(AetherType.ui(10, .semibold)).foregroundColor(BroadcastColors.brass)
                }
            }
        }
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
            Button("Go Live") { cue(index); appState.takeCued() }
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
