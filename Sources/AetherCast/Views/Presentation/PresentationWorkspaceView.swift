import SwiftUI

/// Presentation workspace: Schedule → Preview → Live across the top,
/// with the Songs / Scriptures / Media library underneath.
public struct PresentationWorkspaceView: View {
    @ObservedObject public var appState: AppState

    @State private var resourceTab: ResourceTab = .scriptures
    @State private var isAlertSheetOpen = false
    @State private var editorTarget: ScheduleEditorTarget?

    public enum ResourceTab: String, CaseIterable, Identifiable {
        case songs = "Songs"
        case scriptures = "Scriptures"
        case media = "Media"

        public var id: String { rawValue }

        public var icon: String {
            switch self {
            case .songs: return "music.note"
            case .scriptures: return "book.pages.fill"
            case .media: return "photo.on.rectangle"
            }
        }
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            PresentationToolbar(appState: appState, onOpenAlerts: { isAlertSheetOpen = true })

            Divider().background(BroadcastColors.borderMedium)

            // Drag the dividers to resize the columns and the library.
            VSplitView {
                HSplitView {
                    ScheduleColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                        .padding(4)
                        .frame(minWidth: 200, idealWidth: 260, maxWidth: 480)
                    PreviewColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                        .padding(4)
                        .frame(minWidth: 300, maxWidth: .infinity)
                    LiveColumn(appState: appState, fusion: appState.fusion)
                        .padding(4)
                        .frame(minWidth: 300, maxWidth: .infinity)
                }
                .padding(4)
                .frame(minHeight: 260, idealHeight: 480, maxHeight: .infinity)
                
                ResourceDock(appState: appState, selectedTab: $resourceTab)
                    .frame(minHeight: 150, idealHeight: 300, maxHeight: .infinity)
            }
        }
        .background(BroadcastColors.canvasBg)
        .sheet(isPresented: $isAlertSheetOpen) {
            StageAlertSheet(appState: appState)
        }
        .sheet(item: $editorTarget) { target in
            ScheduleItemEditor(fusion: appState.fusion, target: target)
        }
    }
}

// MARK: - Toolbar

private struct PresentationToolbar: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    var onOpenAlerts: () -> Void

    init(appState: AppState, onOpenAlerts: @escaping () -> Void) {
        self.appState = appState
        self.fusion = appState.fusion
        self.onOpenAlerts = onOpenAlerts
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(appState.currentProjectName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textPrimary)

            Spacer()

            Button(action: { fusion.goLive() }) {
                Label("Go Live", systemImage: "play.fill")
            }
            .buttonStyle(BroadcastActionButtonStyle(isDanger: true))
            .disabled(fusion.cuedItem == nil)
            .help("Take the cued slide live (Return)")

            if appState.isStageDisplayEnabled {
                toggle("Stage Alert", icon: "exclamationmark.bubble", isOn: appState.stageAlert.isActive, action: onOpenAlerts)
                    .help("Show a message on the stage display")
            }
            toggle("Logo", icon: "sparkles", isOn: fusion.isLogoActive) { fusion.isLogoActive.toggle() }
                .help("Show the logo slide instead of text")
            toggle("Black", icon: "rectangle.fill", isOn: fusion.isBlackout) { fusion.isBlackout.toggle() }
                .help("Black out the slides")
            toggle("Hide Text", icon: "textformat", isOn: fusion.isTextCleared) { fusion.isTextCleared.toggle() }
                .help("Hide text but keep the background (⇧⌘C)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(BroadcastColors.panelBg)
    }

    private func toggle(_ title: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
        }
        .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: isOn))
    }
}

// MARK: - Preview column (cued item)

private struct PreviewColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @Binding var editorTarget: ScheduleEditorTarget?

    private var cuedItem: ScheduleItem? { fusion.cuedItem }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Circle().fill(BroadcastColors.previewGreen).frame(width: 6, height: 6)
                Text("PREVIEW")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.previewGreen)
                Text(cuedItem?.title ?? "Nothing cued")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .lineLimit(1)
                Spacer()
                if let item = cuedItem, fusion.schedule.contains(where: { $0.id == item.id }) {
                    Button("Edit") { editorTarget = .edit(item) }
                        .buttonStyle(BroadcastActionButtonStyle())
                }
                stepButton("chevron.left", enabled: fusion.cuedSlideIndex > 0) {
                    if let item = cuedItem { fusion.cueSlide(item: item, slideIndex: fusion.cuedSlideIndex - 1) }
                }
                stepButton("chevron.right", enabled: (cuedItem?.slides.count ?? 0) > fusion.cuedSlideIndex + 1) {
                    if let item = cuedItem { fusion.cueSlide(item: item, slideIndex: fusion.cuedSlideIndex + 1) }
                }
            }
            .padding(.horizontal, 4)

            if let item = cuedItem {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                        ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                            SlideTileCell(slide: slide, index: index, isCued: fusion.cuedSlideIndex == index)
                                .onTapGesture(count: 2) {
                                    fusion.cueSlide(item: item, slideIndex: index)
                                    fusion.goLive()
                                }
                                .simultaneousGesture(TapGesture().onEnded {
                                    fusion.cueSlide(item: item, slideIndex: index)
                                })
                        }
                    }
                    .padding(4)
                }
                .frame(minHeight: 70, idealHeight: 150, maxHeight: .infinity)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            ZStack {
                Color.black
                if let slide = fusion.cuedSlide {
                    SlideCanvas(slide: slide, itemType: cuedItem?.type)
                } else {
                    Text("Click a schedule item or verse to cue it here")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .layoutPriority(1)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.previewGreen, lineWidth: 1.5))

            if let item = cuedItem {
                Text("Slide \(fusion.cuedSlideIndex + 1) of \(item.slides.count) · double-click a slide or press Return to go live")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(8)
        .studioCard()
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .padding(5)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct SlideTileCell: View {
    let slide: PresentationSlide
    let index: Int
    let isCued: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(slide.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isCued ? .white : BroadcastColors.textSecondary)
                    .lineLimit(1)
                Spacer()
                Text("\(index + 1)")
                    .monospacedDigit()
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            Text(slide.bodyText)
                .font(.system(size: 11))
                .foregroundColor(isCued ? .white : BroadcastColors.textMuted)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(6)
        .frame(height: 66)
        .background(isCued ? BroadcastColors.cardHover : BroadcastColors.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isCued ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle, lineWidth: isCued ? 1.5 : 1)
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Live column

private struct LiveColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Circle().fill(BroadcastColors.programRed).frame(width: 6, height: 6)
                Text("LIVE")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BroadcastColors.programRed)
                Text(fusion.activeItem?.title ?? "Nothing live")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .lineLimit(1)
                Spacer()
                Button(action: { fusion.previousSlide() }) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold)).padding(5)
                        .background(BroadcastColors.surfaceBg).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help("Previous slide (←)")
                Button(action: { fusion.nextSlide() }) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).padding(5)
                        .background(BroadcastColors.surfaceBg).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help("Next slide (→)")
            }
            .padding(.horizontal, 4)

            if let item = fusion.activeItem {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                let isCurrent = item.activeSlideIndex == index
                                HStack(alignment: .top, spacing: 6) {
                                    Text("\(index + 1)")
                                        .monospacedDigit()
                                        .font(.system(size: 11, weight: .semibold))
                                        .frame(width: 20, alignment: .trailing)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(slide.title)
                                            .font(.system(size: 11, weight: .semibold))
                                        Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                                            .font(.system(size: 11))
                                            .lineLimit(1)
                                            .opacity(0.8)
                                    }
                                    Spacer()
                                }
                                .foregroundColor(isCurrent ? .white : BroadcastColors.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 4).fill(isCurrent ? BroadcastColors.accent : Color.clear))
                                .contentShape(Rectangle())
                                .onTapGesture { fusion.selectSlide(item: item, slideIndex: index) }
                                .id(slide.id)
                            }
                        }
                        .padding(4)
                    }
                    .frame(minHeight: 70, idealHeight: 150, maxHeight: .infinity)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .onChange(of: fusion.activeSlide?.id) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }

            ZStack {
                Color.black
                SlideRendererView(fusion: fusion, destination: .projector)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .layoutPriority(1)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.programRed, lineWidth: 2))

            if let item = fusion.activeItem {
                Text("Slide \(item.activeSlideIndex + 1) of \(item.slides.count) · click a slide to jump to it")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(8)
        .studioCard()
    }
}

// MARK: - Stage alert

private struct StageAlertSheet: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var alertMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("STAGE ALERT")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)

            Text("Shows a banner on the stage display until cleared.")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textSecondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("Message")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(BroadcastColors.textSecondary)
                TextField("e.g. Parent of child #104 to the nursery", text: $alertMessage)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
            }

            HStack {
                if appState.stageAlert.isActive {
                    Button("Clear Active Alert") {
                        appState.stageAlert.isActive = false
                        dismiss()
                    }
                    .buttonStyle(BroadcastActionButtonStyle())
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(BroadcastActionButtonStyle())
                Button("Send Alert", action: send)
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: true))
                    .disabled(alertMessage.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(BroadcastColors.surfaceBg)
        .onAppear { alertMessage = appState.stageAlert.message }
    }

    private func send() {
        let message = alertMessage.trimmingCharacters(in: .whitespaces)
        guard !message.isEmpty else { return }
        appState.stageAlert = StageAlert(message: message, isActive: true, isUrgent: true)
        dismiss()
    }
}
