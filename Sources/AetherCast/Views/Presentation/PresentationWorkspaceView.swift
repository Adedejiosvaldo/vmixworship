import SwiftUI

/// Presentation workspace: Schedule → Preview → Live across the top,
/// with the Songs / Scriptures / Media library underneath.
public struct PresentationWorkspaceView: View {
    @ObservedObject public var appState: AppState

    @State private var resourceTab: ResourceTab = .scriptures
    @State private var isAlertSheetOpen = false
    @State private var editorTarget: ScheduleEditorTarget?

    public enum ResourceTab: String, CaseIterable, Identifiable {
        case scriptures = "Bible"
        case songs = "Songs"
        case media = "Media"
        case flyers = "Flyers"

        public var id: String { rawValue }

        public var glyph: AetherGlyph {
            switch self {
            case .songs: return .song
            case .scriptures: return .scripture
            case .media: return .media
            case .flyers: return .slides
            }
        }

        public var icon: String {
            switch self {
            case .songs: return "music.note"
            case .scriptures: return "book.closed"
            case .media: return "photo.on.rectangle"
            case .flyers: return "doc.richtext"
            }
        }
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            PresentationToolbar(appState: appState, onOpenAlerts: { isAlertSheetOpen = true })

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            // Bulletin | Bible & library | what the room sees
            HSplitView {
                ScheduleColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                    .frame(minWidth: 210, idealWidth: 240, maxWidth: 360)

                ResourceDock(appState: appState, selectedTab: $resourceTab)
                    .frame(minWidth: 460, maxWidth: .infinity)

                VSplitView {
                    LiveColumn(appState: appState, fusion: appState.fusion)
                        .frame(minHeight: 340, idealHeight: 560)
                    PreviewColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                        .frame(minHeight: 200, idealHeight: 320)
                }
                .frame(minWidth: 340, idealWidth: 420, maxWidth: 600)
            }
            .frame(maxHeight: .infinity)

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            ProgramBusStrip(appState: appState, fusion: appState.fusion)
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

// MARK: - Presentation Toolbar

/// Four things a volunteer reaches for mid-service, plus one Go Live. Everything
/// rarer lives in the More menu. Text labels only — no icon on every button.
private struct PresentationToolbar: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    var onOpenAlerts: () -> Void

    init(appState: AppState, onOpenAlerts: @escaping () -> Void) {
        self.appState = appState
        self.fusion = appState.fusion
        self.onOpenAlerts = onOpenAlerts
    }

    private var lowerThirdOn: Bool {
        appState.isLowerThirdOnAir && appState.programInput?.type != .presentation
    }

    var body: some View {
        HStack(spacing: 8) {
            // What the room is seeing, in words.
            HStack(spacing: 8) {
                AetherIcon(.live, size: 12)
                    .foregroundColor(fusion.activeItem != nil ? BroadcastColors.programRed : BroadcastColors.textMuted)
                if let active = fusion.activeItem {
                    Text(active.title)
                        .font(AetherType.content(14, .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)
                        .lineLimit(1)
                    Text(active.currentSlide?.title ?? "")
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .lineLimit(1)
                } else {
                    Text("Nothing on the projector")
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }

            Spacer()

            ToolbarToggle(title: "Lower Third", isOn: lowerThirdOn, onColor: BroadcastColors.brass) {
                if appState.programInput?.type == .presentation {
                    appState.returnToVideo(keepLowerThird: true)
                } else {
                    appState.setLowerThird(!appState.isLowerThirdOnAir)
                }
            }
            .help("Show the live words over the camera on the stream")

            ToolbarToggle(title: "Hide Text", isOn: fusion.isTextCleared, onColor: BroadcastColors.brass) {
                fusion.isTextCleared.toggle()
            }
            .help("Keep the background, hide the words (⇧⌘C)")

            ToolbarToggle(title: "Blackout", isOn: fusion.isBlackout, onColor: BroadcastColors.programRed) {
                fusion.isBlackout.toggle()
            }
            .help("Black the projector (⌘K)")

            Menu {
                Button(fusion.isLogoActive ? "Hide Logo" : "Show Logo") { fusion.isLogoActive.toggle() }
                if appState.isStageDisplayEnabled {
                    Button(appState.stageAlert.isActive ? "Stage Message…  (showing)" : "Stage Message…") { onOpenAlerts() }
                }
            } label: {
                Text("More")
                    .font(AetherType.ui(12, .medium))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .padding(.horizontal, 6)

            Rectangle().fill(BroadcastColors.borderMedium).frame(width: 1, height: 18)

            Button(action: { appState.takeCued() }) {
                HStack(spacing: 7) {
                    Text("Go Live")
                        .font(AetherType.ui(13, .semibold))
                    Text("↩")
                        .font(AetherType.ui(11))
                        .opacity(0.55)
                }
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(fusion.cuedItem != nil ? BroadcastColors.primaryActionBg : BroadcastColors.surfaceBg)
                )
                .foregroundColor(fusion.cuedItem != nil ? BroadcastColors.primaryActionFg : BroadcastColors.textMuted)
            }
            .buttonStyle(.broadcastPress)
            .disabled(fusion.cuedItem == nil)
            .help("Put the cued slide on the projector (Return)")
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(BroadcastColors.panelBg)
    }
}

/// Text-only toggle. Off: quiet label. On: tinted fill and a coloured label.
private struct ToolbarToggle: View {
    let title: String
    let isOn: Bool
    let onColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AetherType.ui(12, isOn ? .semibold : .medium))
                .foregroundColor(isOn ? onColor : BroadcastColors.textSecondary)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isOn ? onColor.opacity(0.14) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.broadcastPress)
    }
}

// MARK: - Program Bus Strip

/// The cameras, always one click away without leaving Presentation.
private struct ProgramBusStrip: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine

    var body: some View {
        HStack(spacing: 6) {
            Text("Stream & recording")
                .font(AetherType.ui(11, .medium))
                .foregroundColor(BroadcastColors.textMuted)
                .padding(.trailing, 4)

            if let slides = appState.inputs.first(where: { $0.type == .presentation }) {
                busKey(slides, label: "Slides", glyph: .slides)
            }
            ForEach(appState.videoInputs.prefix(6)) { input in
                busKey(input, label: input.name, glyph: input.type == .screen ? .screen : (input.type == .camera || input.type == .ndi ? .camera : .media))
            }

            Spacer()

            if appState.programInput?.type == .presentation, let cam = appState.returnVideoInput {
                Button(action: { appState.returnToVideo(keepLowerThird: fusion.activeItem != nil) }) {
                    Text(fusion.activeItem != nil ? "Back to \(cam.name) with lower third" : "Back to \(cam.name)")
                        .font(AetherType.ui(12, .medium))
                        .foregroundColor(BroadcastColors.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.cardBg))
                }
                .buttonStyle(.broadcastPress)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(BroadcastColors.panelBg)
    }

    private func busKey(_ input: VideoInput, label: String, glyph: AetherGlyph) -> some View {
        let isLive = appState.programInput?.id == input.id
        return Button(action: {
            if input.type == .presentation { appState.showSlidesOnProgram() }
            else { appState.selectProgramInput(input.channelIndex) }
        }) {
            HStack(spacing: 6) {
                AetherIcon(glyph, size: 12)
                Text(label)
                    .font(AetherType.ui(12, isLive ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundColor(isLive ? .white : BroadcastColors.textSecondary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isLive ? BroadcastColors.programRed : BroadcastColors.surfaceBg)
            )
        }
        .buttonStyle(.broadcastPress)
        .help(isLive ? "\(input.name) is on the stream" : "Put \(input.name) on the stream")
    }
}


// MARK: - Shared pieces

private func paneHeader<Trailing: View>(glyph: AetherGlyph, tint: Color, title: String, subtitle: String?, @ViewBuilder trailing: () -> Trailing) -> some View {
    HStack(spacing: 8) {
        AetherIcon(glyph, size: 13).foregroundColor(tint)
        Text(title)
            .font(AetherType.ui(12, .semibold))
            .foregroundColor(BroadcastColors.textSecondary)
        if let subtitle, !subtitle.isEmpty {
            Text(subtitle)
                .font(AetherType.content(13, .medium))
                .foregroundColor(BroadcastColors.textPrimary)
                .lineLimit(1)
        }
        Spacer(minLength: 4)
        trailing()
    }
    .padding(.horizontal, 14)
    .frame(height: 36)
    .background(BroadcastColors.panelBg)
}

private struct StepButtons: View {
    let canBack: Bool
    let canForward: Bool
    let back: () -> Void
    let forward: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            step("chevron.left", canBack, back)
            step("chevron.right", canForward, forward)
        }
    }

    private func step(_ icon: String, _ enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 26, height: 26)
                .foregroundColor(enabled ? BroadcastColors.textPrimary : BroadcastColors.textMuted.opacity(0.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.broadcastPress)
        .disabled(!enabled)
    }
}

// MARK: - On the projector (live)

/// What the room sees, large, lit like a projector beam — with the stream
/// (camera + lower third) as a small inset so both are always visible.
private struct LiveColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine

    private var isLive: Bool { fusion.activeItem != nil && !fusion.isBlackout }

    private func streamDescription(_ pgm: VideoInput) -> String {
        if pgm.type == .presentation { return "Showing the slides full screen" }
        if appState.isLowerThirdOnAir, fusion.activeItem != nil { return "\(pgm.name) with lower third" }
        return pgm.name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            paneHeader(
                glyph: .projector,
                tint: isLive ? BroadcastColors.programRed : BroadcastColors.textMuted,
                title: "On the projector",
                subtitle: fusion.activeItem?.title
            ) {
                if let item = fusion.activeItem {
                    Text("\(item.activeSlideIndex + 1) of \(item.slides.count)")
                        .monospacedDigit()
                        .font(AetherType.ui(11))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                StepButtons(
                    canBack: (fusion.activeItem?.activeSlideIndex ?? 0) > 0,
                    canForward: (fusion.activeItem?.slides.count ?? 0) > (fusion.activeItem?.activeSlideIndex ?? 0) + 1,
                    back: { fusion.previousSlide() },
                    forward: { fusion.nextSlide() }
                )
            }

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            VStack(spacing: 12) {
                ZStack {
                    Color.black
                    SlideRendererView(fusion: fusion, destination: .projector)
                }
                .aspectRatio(16/9, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isLive ? BroadcastColors.projectorGlow.opacity(0.55) : BroadcastColors.borderSubtle, lineWidth: 1)
                )
                .shadow(color: isLive ? BroadcastColors.projectorGlow.opacity(0.28) : .clear, radius: 22)
                .layoutPriority(2)

                // The stream, as its own row — never on top of the lyrics.
                if let pgm = appState.programInput {
                    HStack(spacing: 10) {
                        ProgramOutputView(appState: appState)
                            .frame(width: 96, height: 54)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stream")
                                .font(AetherType.ui(11, .semibold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            Text(streamDescription(pgm))
                                .font(AetherType.ui(11))
                                .foregroundColor(BroadcastColors.textMuted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let item = fusion.activeItem {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                    LiveSlideRow(index: index, slide: slide, isCurrent: item.activeSlideIndex == index)
                                        .onTapGesture { fusion.selectSlide(item: item, slideIndex: index) }
                                        .id(slide.id)
                                }
                            }
                        }
                        .onChange(of: fusion.activeSlide?.id) { _, id in
                            if let id { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) } }
                        }
                    }
                } else {
                    Text("Pick a verse or a song, then press Go Live.")
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(14)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(BroadcastColors.canvasBg)
    }
}

private struct LiveSlideRow: View {
    let index: Int
    let slide: PresentationSlide
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(index + 1)")
                .monospacedDigit()
                .font(AetherType.ui(11, .medium))
                .foregroundColor(isCurrent ? BroadcastColors.programRed : BroadcastColors.textMuted)
                .frame(width: 18, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(slide.title)
                    .font(AetherType.ui(11, .semibold))
                    .foregroundColor(isCurrent ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                    .font(AetherType.content(13))
                    .foregroundColor(isCurrent ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(isCurrent ? BroadcastColors.cardBg : Color.clear))
        .contentShape(Rectangle())
    }
}

// MARK: - Next up (cued)

private struct PreviewColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @Binding var editorTarget: ScheduleEditorTarget?

    private var cuedItem: ScheduleItem? { fusion.cuedItem }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            paneHeader(glyph: .cue, tint: BroadcastColors.brass, title: "Next up", subtitle: cuedItem?.title) {
                if let item = cuedItem, fusion.schedule.contains(where: { $0.id == item.id }) {
                    Button("Edit") { editorTarget = .edit(item) }
                        .font(AetherType.ui(11, .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .buttonStyle(.plain)
                        .padding(.horizontal, 4)
                }
                StepButtons(
                    canBack: fusion.cuedSlideIndex > 0,
                    canForward: (cuedItem?.slides.count ?? 0) > fusion.cuedSlideIndex + 1,
                    back: { if let i = cuedItem { fusion.cueSlide(item: i, slideIndex: fusion.cuedSlideIndex - 1) } },
                    forward: { if let i = cuedItem { fusion.cueSlide(item: i, slideIndex: fusion.cuedSlideIndex + 1) } }
                )
            }

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            VStack(spacing: 10) {
                ZStack {
                    Color.black
                    if let slide = fusion.cuedSlide {
                        SlideCanvas(slide: slide, itemType: cuedItem?.type)
                    } else {
                        Text("Nothing cued")
                            .font(AetherType.ui(12))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(cuedItem != nil ? BroadcastColors.brass.opacity(0.55) : BroadcastColors.borderSubtle, lineWidth: 1)
                )
                .frame(maxHeight: 190)

                // One-row filmstrip — never clips, scrolls sideways.
                if let item = cuedItem, item.slides.count > 1 {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                    SlideTileCell(
                                        slide: slide,
                                        itemType: item.type,
                                        index: index,
                                        isCued: fusion.cuedSlideIndex == index,
                                        isLive: fusion.activeItem?.id == item.id && fusion.activeItem?.activeSlideIndex == index
                                    )
                                    .frame(width: 104)
                                    .onTapGesture(count: 2) {
                                        fusion.cueSlide(item: item, slideIndex: index)
                                        appState.takeCued()
                                    }
                                    .simultaneousGesture(TapGesture().onEnded {
                                        fusion.cueSlide(item: item, slideIndex: index)
                                    })
                                    .id(slide.id)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .frame(height: 64)
                        .onChange(of: fusion.cuedSlideIndex) { _, idx in
                            if item.slides.indices.contains(idx) { proxy.scrollTo(item.slides[idx].id, anchor: .center) }
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(BroadcastColors.canvasBg)
    }
}

// MARK: - Filmstrip thumbnail

private struct SlideTileCell: View {
    let slide: PresentationSlide
    let itemType: ScheduleItemType?
    let index: Int
    let isCued: Bool
    var isLive: Bool = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            SlideCanvas(slide: slide, itemType: itemType)
                .aspectRatio(16/9, contentMode: .fit)
            Text("\(index + 1)")
                .monospacedDigit()
                .font(AetherType.ui(10, .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(isLive ? BroadcastColors.programRed : Color.black.opacity(0.7))
                )
                .padding(4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(isCued ? BroadcastColors.brass : (isLive ? BroadcastColors.programRed.opacity(0.8) : BroadcastColors.borderSubtle),
                        lineWidth: isCued ? 1.5 : 1)
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Stage Alert Sheet

private struct StageAlertSheet: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var alertMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Stage Alert")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(BroadcastColors.textPrimary)

            Text("Shows a banner on the stage display until cleared.")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("Message")
                    .font(.system(size: 12, weight: .medium))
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
                    .buttonStyle(BroadcastActionButtonStyle(isActive: true))
                    .disabled(alertMessage.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(BroadcastColors.panelBg)
        .onAppear { alertMessage = appState.stageAlert.message }
    }

    private func send() {
        let message = alertMessage.trimmingCharacters(in: .whitespaces)
        guard !message.isEmpty else { return }
        appState.stageAlert = StageAlert(message: message, isActive: true, isUrgent: true)
        dismiss()
    }
}
