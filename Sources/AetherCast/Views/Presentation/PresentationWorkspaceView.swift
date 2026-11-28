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
        case flyers = "Flyers"

        public var id: String { rawValue }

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

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            VSplitView {
                HSplitView {
                    ScheduleColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                        .frame(minWidth: 220, idealWidth: 270, maxWidth: 440)

                    PreviewColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                        .frame(minWidth: 320, maxWidth: .infinity)

                    LiveColumn(appState: appState, fusion: appState.fusion)
                        .frame(minWidth: 320, maxWidth: .infinity)
                }
                .frame(minHeight: 280, idealHeight: 460, maxHeight: .infinity)

                ResourceDock(appState: appState, selectedTab: $resourceTab)
                    .frame(minHeight: 180, idealHeight: 320, maxHeight: .infinity)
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

// MARK: - Presentation Sub-Toolbar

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
        HStack(spacing: 10) {
            // Left: Inline Program Video / Camera Bus Switcher (so the operator can cut back
            // from full-screen Bible/song slides to any camera without leaving Presentation)
            HStack(spacing: 6) {
                Text("Program")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textMuted)

                if appState.videoInputs.isEmpty {
                    Text(appState.programInput?.name ?? "Slides")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(appState.videoInputs.prefix(5)) { input in
                                let isLiveCam = appState.programInput?.id == input.id
                                Button(action: {
                                    appState.selectProgramInput(input.channelIndex)
                                }) {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(isLiveCam ? BroadcastColors.programRed : Color.white.opacity(0.18))
                                            .frame(width: 5, height: 5)
                                        Text("\(input.channelIndex): \(input.name)")
                                            .font(.system(size: 11, weight: isLiveCam ? .semibold : .regular))
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4.5)
                                            .fill(isLiveCam ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
                                    )
                                    .foregroundColor(isLiveCam ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4.5)
                                            .stroke(isLiveCam ? BroadcastColors.programRed.opacity(0.75) : BroadcastColors.borderSubtle, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.broadcastPress)
                                .help("Cut Program directly to \(input.name)")
                            }
                        }
                    }
                }

                // When Program is on Full-Screen Slides, offer a 1-click "Return to Video" & "To Lower Third"
                if appState.programInput?.type == .presentation, let targetCam = appState.returnVideoInput {
                    Button(action: {
                        appState.returnToVideo(keepLowerThird: fusion.activeItem != nil)
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 10, weight: .semibold))
                            Text(fusion.activeItem != nil ? "Video + Lower Third" : "Return to \(targetCam.name)")
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5)
                                .fill(BroadcastColors.cardHover)
                        )
                        .foregroundColor(BroadcastColors.textPrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5)
                                .stroke(BroadcastColors.borderBright, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.broadcastPress)
                    .help("Cut back to \(targetCam.name) and keep active text as a Lower Third overlay")
                } else if appState.programInput?.type != .presentation && fusion.activeItem != nil {
                    Button(action: {
                        appState.setLowerThird(false)
                        appState.showSlidesOnProgram()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Full Screen Slides")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5)
                                .fill(BroadcastColors.surfaceBg)
                        )
                        .foregroundColor(BroadcastColors.textSecondary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.broadcastPress)
                    .help("Switch Program from Camera to Full-Screen Slides")
                }
            }

            Spacer()

            // Right: Restrained output state toggles + high-contrast primary Go Live CTA
            HStack(spacing: 6) {
                if appState.isStageDisplayEnabled {
                    toggleButton(
                        "Stage Alert",
                        icon: "exclamationmark.bubble",
                        isOn: appState.stageAlert.isActive,
                        dotColor: BroadcastColors.overlayAmber,
                        action: onOpenAlerts
                    )
                }

                toggleButton(
                    "Lower Third",
                    icon: "rectangle.bottomthird.inset.filled",
                    isOn: appState.isLowerThirdOnAir && appState.programInput?.type != .presentation,
                    dotColor: BroadcastColors.overlayAmber,
                    action: {
                        if appState.programInput?.type == .presentation {
                            appState.returnToVideo(keepLowerThird: true)
                        } else {
                            appState.setLowerThird(!appState.isLowerThirdOnAir)
                        }
                    }
                )

                toggleButton(
                    "Logo",
                    icon: "sparkles",
                    isOn: fusion.isLogoActive,
                    dotColor: BroadcastColors.neutralAccent,
                    action: { fusion.isLogoActive.toggle() }
                )

                toggleButton(
                    "Hide Text",
                    icon: "textformat",
                    isOn: fusion.isTextCleared,
                    dotColor: BroadcastColors.overlayAmber,
                    action: { fusion.isTextCleared.toggle() }
                )

                toggleButton(
                    "Blackout",
                    icon: "rectangle.fill",
                    isOn: fusion.isBlackout,
                    dotColor: BroadcastColors.programRed,
                    action: { fusion.isBlackout.toggle() }
                )
            }

            // High-contrast monochrome primary CTA (OpenCode prompt action style)
            Button(action: { appState.takeCued() }) {
                HStack(spacing: 6) {
                    Text("Go Live")
                        .font(.system(size: 12, weight: .semibold))
                    Text("↵")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.black.opacity(0.14))
                        )
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(fusion.cuedItem != nil ? BroadcastColors.primaryActionBg : BroadcastColors.surfaceBg)
                )
                .foregroundColor(fusion.cuedItem != nil ? BroadcastColors.primaryActionFg : BroadcastColors.textMuted)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(fusion.cuedItem != nil ? Color.clear : BroadcastColors.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(.broadcastPress)
            .disabled(fusion.cuedItem == nil)
            .help("Take the cued slide live (Return)")
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(BroadcastColors.panelBg)
    }

    private func toggleButton(_ title: String, icon: String, isOn: Bool, dotColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isOn {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 5.5, height: 5.5)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .regular))
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isOn ? BroadcastColors.cardBg : Color.clear)
            )
            .foregroundColor(isOn ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(isOn ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.broadcastPress)
    }
}

// MARK: - Preview Column (Cued Item)

private struct PreviewColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @Binding var editorTarget: ScheduleEditorTarget?

    private var cuedItem: ScheduleItem? { fusion.cuedItem }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Pane Header Bar
            HStack(spacing: 7) {
                Circle()
                    .fill(BroadcastColors.previewGreen)
                    .frame(width: 6, height: 6)

                Text("Preview")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textSecondary)

                Text("·")
                    .foregroundColor(BroadcastColors.textMuted)

                Text(cuedItem?.title ?? "Nothing cued")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(cuedItem != nil ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                    .lineLimit(1)

                Spacer()

                if let item = cuedItem {
                    Text("\(fusion.cuedSlideIndex + 1)/\(item.slides.count)")
                        .monospacedDigit()
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                }

                if let item = cuedItem, fusion.schedule.contains(where: { $0.id == item.id }) {
                    Button("Edit") { editorTarget = .edit(item) }
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(BroadcastColors.surfaceBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                        .buttonStyle(.broadcastPress)
                }

                HStack(spacing: 3) {
                    stepButton("chevron.left", enabled: fusion.cuedSlideIndex > 0) {
                        if let item = cuedItem { fusion.cueSlide(item: item, slideIndex: fusion.cuedSlideIndex - 1) }
                    }
                    stepButton("chevron.right", enabled: (cuedItem?.slides.count ?? 0) > fusion.cuedSlideIndex + 1) {
                        if let item = cuedItem { fusion.cueSlide(item: item, slideIndex: fusion.cuedSlideIndex + 1) }
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // Main Column Content: 16:9 Monitor ALWAYS at top (aligned with LiveColumn), slide strip below
            VStack(spacing: 10) {
                ZStack {
                    Color.black
                    if let slide = fusion.cuedSlide {
                        SlideCanvas(slide: slide, itemType: cuedItem?.type)
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "rectangle.on.rectangle")
                                .font(.system(size: 20, weight: .light))
                                .foregroundColor(BroadcastColors.textMuted)
                            Text("Select a schedule item or verse to preview")
                                .font(.system(size: 12))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .layoutPriority(1)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(cuedItem != nil ? BroadcastColors.previewGreen.opacity(0.65) : BroadcastColors.borderSubtle, lineWidth: 1)
                )

                // Slide strip below the monitor (always occupies the lower region so monitors stay aligned)
                if let item = cuedItem {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], spacing: 6) {
                            ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                SlideTileCell(
                                    slide: slide,
                                    itemType: item.type,
                                    index: index,
                                    isCued: fusion.cuedSlideIndex == index,
                                    isLive: fusion.activeItem?.id == item.id && fusion.activeItem?.activeSlideIndex == index
                                )
                                .onTapGesture(count: 2) {
                                    fusion.cueSlide(item: item, slideIndex: index)
                                    fusion.goLive()
                                }
                                .simultaneousGesture(TapGesture().onEnded {
                                    fusion.cueSlide(item: item, slideIndex: index)
                                })
                            }
                        }
                        .padding(2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(BroadcastColors.canvasBg)
        .overlay(
            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(width: 1),
            alignment: .trailing
        )
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 22, height: 22)
                .background(BroadcastColors.surfaceBg)
                .foregroundColor(enabled ? BroadcastColors.textPrimary : BroadcastColors.textMuted.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.broadcastPress)
        .disabled(!enabled)
    }
}

// MARK: - WYSIWYG Slide Thumbnail Tile
private struct SlideTileCell: View {
    let slide: PresentationSlide
    let itemType: ScheduleItemType?
    let index: Int
    let isCued: Bool
    var isLive: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                SlideCanvas(slide: slide, itemType: itemType)
                    .aspectRatio(16/9, contentMode: .fill)
                    .clipped()

                HStack(spacing: 4) {
                    Text("\(index + 1)")
                        .monospacedDigit()
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(
                                    isLive ? BroadcastColors.programRed :
                                    (isCued ? BroadcastColors.previewGreen : Color.black.opacity(0.75))
                                )
                        )

                    Spacer()
                }
                .padding(4)
            }
            .frame(height: 60)

            HStack(spacing: 4) {
                Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 11, weight: (isCued || isLive) ? .medium : .regular))
                    .foregroundColor((isCued || isLive) ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(isCued ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(
                    isLive ? BroadcastColors.programRed.opacity(0.85) :
                    (isCued ? BroadcastColors.previewGreen.opacity(0.85) : BroadcastColors.borderSubtle),
                    lineWidth: (isLive || isCued) ? 1.5 : 1
                )
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Live Column (On-Air Output)
private struct LiveColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @State private var monitorMode: MonitorMode = .program

    private enum MonitorMode: String, CaseIterable {
        case program = "Program"
        case slides = "Slides"
    }

    private var liveHeadline: String {
        if monitorMode == .program, let pgm = appState.programInput, pgm.type != .presentation {
            if appState.isLowerThirdOnAir, let active = fusion.activeItem {
                return "\(pgm.name) + \(active.title)"
            }
            return pgm.name
        }
        return fusion.activeItem?.title ?? "Nothing on air"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Pane Header Bar
            HStack(spacing: 7) {
                Circle()
                    .fill((fusion.activeItem != nil || appState.programInput != nil) ? BroadcastColors.programRed : BroadcastColors.textMuted.opacity(0.4))
                    .frame(width: 6, height: 6)

                Text("Live")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textSecondary)

                Text("·")
                    .foregroundColor(BroadcastColors.textMuted)

                Text(liveHeadline)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                // Toggle between seeing the Program (Camera + Lower Third / Full Screen) or Projector Slides only
                HStack(spacing: 2) {
                    ForEach(MonitorMode.allCases, id: \.self) { mode in
                        let isSelected = monitorMode == mode
                        Button(action: { monitorMode = mode }) {
                            Text(mode.rawValue)
                                .font(.system(size: 10, weight: isSelected ? .medium : .regular))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 3.5)
                                        .fill(isSelected ? BroadcastColors.cardBg : Color.clear)
                                )
                                .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(1.5)
                .background(
                    RoundedRectangle(cornerRadius: 4.5)
                        .fill(BroadcastColors.canvasBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )

                if let item = fusion.activeItem {
                    Text("\(item.activeSlideIndex + 1)/\(item.slides.count)")
                        .monospacedDigit()
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                }

                HStack(spacing: 3) {
                    stepButton("chevron.left", enabled: (fusion.activeItem?.activeSlideIndex ?? 0) > 0) {
                        fusion.previousSlide()
                    }
                    stepButton("chevron.right", enabled: (fusion.activeItem?.slides.count ?? 0) > (fusion.activeItem?.activeSlideIndex ?? 0) + 1) {
                        fusion.nextSlide()
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // Main Column Content: 16:9 Monitor ALWAYS at top (matches PreviewColumn 1:1)
            VStack(spacing: 10) {
                ZStack {
                    Color.black
                    if monitorMode == .program && appState.programInput != nil {
                        ProgramOutputView(appState: appState)
                    } else {
                        SlideRendererView(fusion: fusion, destination: .projector)
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .layoutPriority(1)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke((fusion.activeItem != nil || appState.programInput != nil) ? BroadcastColors.programRed.opacity(0.75) : BroadcastColors.borderSubtle, lineWidth: 1)
                )

                if let item = fusion.activeItem {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                    let isCurrent = item.activeSlideIndex == index
                                    HStack(alignment: .center, spacing: 8) {
                                        Text("\(index + 1)")
                                            .monospacedDigit()
                                            .font(.system(size: 11, weight: .medium))
                                            .frame(width: 20, alignment: .trailing)
                                            .foregroundColor(isCurrent ? BroadcastColors.textPrimary : BroadcastColors.textMuted)

                                        ZStack {
                                            SlideCanvas(slide: slide, itemType: item.type)
                                        }
                                        .frame(width: 40, height: 23)
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3)
                                                .stroke(isCurrent ? BroadcastColors.programRed.opacity(0.8) : BroadcastColors.borderSubtle, lineWidth: 1)
                                        )

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(slide.title)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundColor(isCurrent ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                                            Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                                                .font(.system(size: 11))
                                                .lineLimit(1)
                                                .foregroundColor(isCurrent ? BroadcastColors.textSecondary : BroadcastColors.textMuted)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5)
                                            .fill(isCurrent ? BroadcastColors.cardBg : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5)
                                            .stroke(isCurrent ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
                                    )
                                    .contentShape(Rectangle())
                                    .onTapGesture { fusion.selectSlide(item: item, slideIndex: index) }
                                    .id(slide.id)
                                }
                            }
                            .padding(2)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onChange(of: fusion.activeSlide?.id) { _, id in
                            if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                        }
                    }
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(BroadcastColors.canvasBg)
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 22, height: 22)
                .background(BroadcastColors.surfaceBg)
                .foregroundColor(enabled ? BroadcastColors.textPrimary : BroadcastColors.textMuted.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.broadcastPress)
        .disabled(!enabled)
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
