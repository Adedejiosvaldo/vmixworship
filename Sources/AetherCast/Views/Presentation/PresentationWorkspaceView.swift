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
                ScheduleColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget,
                               onShowLibrary: { resourceTab = $0 })
                    .frame(minWidth: 210, idealWidth: 240, maxWidth: 360)

                ResourceDock(appState: appState, selectedTab: $resourceTab)
                    .frame(minWidth: 460, maxWidth: .infinity)

                VSplitView {
                    LiveColumn(appState: appState, fusion: appState.fusion)
                        .frame(minHeight: 260, idealHeight: 380)
                    PreviewColumn(appState: appState, fusion: appState.fusion, editorTarget: $editorTarget)
                        .frame(minHeight: 320, idealHeight: 560)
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

    /// Something in the More menu that changes what people see, so it can't be forgotten.
    private var activeMoreOption: String? {
        if fusion.isTextCleared && fusion.isLogoActive { return "Logo On, Text Hidden" }
        if fusion.isLogoActive { return "Logo On" }
        return fusion.isTextCleared ? "Text Hidden" : nil
    }

    /// The item after the live one in the order of service (or the first item if nothing live is from it).
    private var nextServiceItem: ScheduleItem? {
        let schedule = fusion.schedule
        guard !schedule.isEmpty else { return nil }
        if let live = fusion.activeItem, let idx = schedule.firstIndex(where: { $0.id == live.id }) {
            return schedule.indices.contains(idx + 1) ? schedule[idx + 1] : nil
        }
        return schedule.first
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
            .layoutPriority(2)

            // What comes next in the order of service — one click puts it in Preview.
            if let next = nextServiceItem {
                Rectangle().fill(BroadcastColors.borderMedium).frame(width: 1, height: 18)
                let isReady = fusion.cuedItem?.id == next.id
                Button(action: { fusion.cueSlide(item: next, slideIndex: 0) }) {
                    HStack(spacing: 6) {
                        Text(isReady ? "In Preview" : "Next")
                            .font(AetherType.ui(11, .semibold))
                            .foregroundColor(BroadcastColors.brass)
                        AetherIcon(next.type.glyph, size: 12)
                            .foregroundColor(BroadcastColors.textMuted)
                        Text(next.title)
                            .font(AetherType.content(13, .medium))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isReady ? BroadcastColors.brassSoft : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.broadcastPress)
                .help(isReady ? "\(next.title) is ready — press Go Live" : "Put \(next.title) in Preview")
            }

            Spacer(minLength: 12)

            SermonTimerControl(appState: appState)
                .fixedSize() // the time is never cut off; the Next title shortens instead

            // In this bar, solid red with a dot always means "on now". Nothing else is red.
            Button { fusion.isBlackout.toggle() } label: {
                if fusion.isBlackout { OnNowLabel("Blackout On") } else { Text("Blackout") }
            }
            .buttonStyle(.themed(fusion.isBlackout ? .live : .normal))
            .fixedSize()
            .help(fusion.isBlackout ? "The slides are black. Click to show them again (⌘K)" : "Black the slides (⌘K)")
            .accessibilityLabel("Blackout")
            .accessibilityValue(fusion.isBlackout ? "On" : "Off")

            Menu {
                Button(fusion.isTextCleared ? "Show Text" : "Hide Text  (⇧⌘C)") { fusion.isTextCleared.toggle() }
                Button(fusion.isLogoActive ? "Hide Logo" : "Show Logo") { fusion.isLogoActive.toggle() }
                Picker("Send Slides To", selection: $fusion.projectionMode) {
                    ForEach(PresentationProjectionMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                if appState.isStageDisplayEnabled {
                    Button(appState.stageAlert.isActive ? "Stage Message…  (showing)" : "Stage Message…") { onOpenAlerts() }
                }
            } label: {
                HStack(spacing: 6) {
                    if let hidden = activeMoreOption { OnNowLabel(hidden) } else { Text("More") }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.themed(activeMoreOption == nil ? .normal : .live))
            .fixedSize()
            .help("Hide text, show the logo, and choose where slides go")

            Rectangle().fill(BroadcastColors.borderMedium).frame(width: 1, height: 18)

            // Always here, so the operator never has to hunt for it.
            let cam = appState.returnVideoInput
            if let cam, appState.isStreamShowingPresentation {
                Button { appState.backToCamera() } label: {
                    Label("Back to \(cam.name)", systemImage: "video").frame(maxWidth: 190)
                }
                .buttonStyle(.themed)
                .fixedSize()
                .help("Done with the words: put \(cam.name) back on the stream and take the lower third off. The projector stays as it is.")
            } else {
                // A sign, not a switched-off button: there's nothing to press.
                CameraSign(appState: appState)
            }

            Button { appState.takeCued() } label: {
                Text("Go Live").fontWeight(.semibold).frame(minWidth: 64)
            }
            .buttonStyle(.themed(.selected)) // an action, so never red
            .fixedSize()
            .disabled(fusion.cuedItem == nil)
            .help("Put the cued slide on the projector (Return)")
        }
        .controlSize(.large)
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(BroadcastColors.panelBg)
    }
}

/// The preacher's clock, where the operator is already looking.
/// Click: start/pause. Menu: length, +5 min, reset. Amber near the end, red when over.
private struct SermonTimerControl: View {
    @ObservedObject var appState: AppState

    private var timer: StageCountdownTimer { appState.stageTimer }

    private var tint: Color {
        if timer.isOvertime { return BroadcastColors.programRed }
        if timer.isRunning && timer.remainingSeconds <= timer.warningThresholdSeconds { return BroadcastColors.overlayAmber }
        return timer.isRunning ? BroadcastColors.textPrimary : BroadcastColors.textMuted
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: { appState.stageTimer.isRunning.toggle() }) {
                HStack(spacing: 6) {
                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 10))
                        .foregroundColor(timer.isRunning ? Console.greenLine : BroadcastColors.textSecondary)
                    Text(timer.isRunning ? "Running" : (timer.elapsedSeconds == 0 ? "Sermon" : "Paused"))
                        .font(AetherType.ui(11, .semibold))
                        .foregroundColor(timer.isRunning ? Console.greenLine : BroadcastColors.textSecondary)
                    Text(timer.formattedTime)
                        .monospacedDigit()
                        .font(AetherType.ui(13, .semibold))
                        .foregroundColor(tint)
                }
                .padding(.leading, 8)
                .padding(.trailing, 4)
                .frame(height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.broadcastPress)
            .help(timer.isRunning ? "Pause the sermon timer" : "Start the sermon timer")

            Menu {
                ForEach([15, 20, 25, 30, 40, 45, 60], id: \.self) { m in
                    Button("\(m) minutes") {
                        appState.stageTimer.targetSeconds = m * 60
                        appState.stageTimer.elapsedSeconds = 0
                    }
                }
                Divider()
                Button("Add 5 Minutes") { appState.stageTimer.targetSeconds += 300 }
                Button("Reset") {
                    appState.stageTimer.elapsedSeconds = 0
                    appState.stageTimer.isRunning = false
                }
            } label: { EmptyView() }
            .menuStyle(.borderlessButton)
            .tint(BroadcastColors.textPrimary)
            .fixedSize()
            .help("Timer length, add time, reset")
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(timer.isOvertime ? BroadcastColors.programRed.opacity(0.14) : Color.clear))
    }
}

/// A white dot and a label, for anything that is on right now.
private struct OnNowLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(Color.white).frame(width: 8, height: 8)
            Text(title).fontWeight(.semibold).lineLimit(1)
        }
    }
}

/// Which input is really on Program: red while it's showing, amber if it's faded to black.
private struct CameraSign: View {
    @ObservedObject var appState: AppState

    private var isOn: Bool { appState.programInput != nil && !appState.isFTB }

    private var title: String {
        if appState.isFTB { return "Faded to Black" }
        return appState.programInput.map { "On \($0.name)" } ?? "No Camera"
    }

    var body: some View {
        Group {
            if isOn { OnNowLabel(title) } else { Text(title).fontWeight(.semibold).lineLimit(1) }
        }
        .font(.system(size: 13))
        .foregroundStyle(isOn ? Color.white : (appState.isFTB ? Color.black : BroadcastColors.textSecondary))
        .frame(maxWidth: 190)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 28)
        // Square corners, so it doesn't look like one of the round buttons beside it.
        .background(RoundedRectangle(cornerRadius: 5)
            .fill(isOn ? Console.red : (appState.isFTB ? Console.amber : BroadcastColors.surfaceBg)))
        .help(isOn ? "\(title): this is what Program is showing" : title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isOn ? "\(title), on now" : title)
    }
}

// MARK: - Program Bus Strip

/// The cameras, always one click away without leaving Presentation.
private struct ProgramBusStrip: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine

    private var streamCaption: String {
        if appState.isFTB { return "Faded to black" }
        guard let pgm = appState.programInput else { return "No source" }
        if pgm.type == .presentation { return "Slides, full screen" }
        if appState.isLowerThirdOnAir, fusion.activeItem != nil { return "\(pgm.name) + lower third" }
        return pgm.name
    }

    var body: some View {
        HStack(spacing: 12) {
            // The stream monitor lives with the stream controls.
            ProgramOutputView(appState: appState)
                .frame(width: 112, height: 63)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(BroadcastColors.programRed.opacity(0.6), lineWidth: 1))

            VStack(alignment: .leading, spacing: 3) {
                Text("Stream")
                    .font(AetherType.ui(11, .semibold))
                    .foregroundColor(BroadcastColors.textSecondary)
                Text(streamCaption)
                    .font(AetherType.ui(11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
            .frame(width: 150, alignment: .leading)

            Rectangle().fill(BroadcastColors.borderSubtle).frame(width: 1, height: 40)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if let slides = appState.inputs.first(where: { $0.type == .presentation }) {
                        busKey(slides, label: "Slides", glyph: .slides)
                    }
                    ForEach(appState.videoInputs.prefix(8)) { input in
                        busKey(input, label: input.name, glyph: input.type == .screen ? .screen : (input.type == .camera || input.type == .ndi ? .camera : .media))
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 79)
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
                        .stroke(isLive ? BroadcastColors.programRed.opacity(0.7) : BroadcastColors.borderSubtle, lineWidth: 1)
                )
                .layoutPriority(2)

                if fusion.activeItem == nil {
                    Text("Pick a verse or a song, check it in Preview, then press Go Live.")
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(maxWidth: .infinity)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(BroadcastColors.canvasBg)
    }
}

// MARK: - Preview (cued, not on screen yet)

private struct PreviewColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @Binding var editorTarget: ScheduleEditorTarget?

    private var cuedItem: ScheduleItem? { fusion.cuedItem }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            paneHeader(glyph: .cue, tint: BroadcastColors.brass, title: "Preview", subtitle: cuedItem?.title) {
                Text("Not on screen yet")
                    .font(AetherType.ui(12))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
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

            ZStack {
                Color.black
                if let slide = fusion.cuedSlide {
                    SlideCanvas(slide: slide, itemType: cuedItem?.type)
                } else {
                    Text("Nothing in Preview")
                        .font(AetherType.ui(13))
                        .foregroundColor(Color.white.opacity(0.6))
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(cuedItem != nil ? BroadcastColors.brass.opacity(0.7) : BroadcastColors.borderSubtle, lineWidth: 1.5)
            )
            .frame(maxWidth: .infinity)
            .padding(14)

            // Every slide of the item as readable text: click = Preview, double-click = live.
            if let item = cuedItem, item.slides.count > 1 {
                Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                SlideRow(
                                    slide: slide,
                                    itemType: item.type,
                                    index: index,
                                    isCued: fusion.cuedSlideIndex == index,
                                    isLive: fusion.activeItem?.id == item.id && fusion.activeItem?.activeSlideIndex == index
                                )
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
                        .padding(6)
                    }
                    .onAppear { scroll(proxy, item) }
                    .onChange(of: fusion.cuedSlideIndex) { _, _ in scroll(proxy, item) }
                    .onChange(of: item.id) { _, _ in scroll(proxy, item) }
                }
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(BroadcastColors.canvasBg)
    }

    private func scroll(_ proxy: ScrollViewProxy, _ item: ScheduleItem) {
        let i = fusion.cuedSlideIndex
        guard item.slides.indices.contains(i) else { return }
        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(item.slides[i].id, anchor: .center) }
    }
}

// MARK: - Slide row (Preview list)

private struct SlideRow: View {
    let slide: PresentationSlide
    let itemType: ScheduleItemType?
    let index: Int
    let isCued: Bool
    let isLive: Bool

    private var text: String {
        slide.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(index + 1)")
                .monospacedDigit()
                .font(AetherType.ui(12, .semibold))
                .foregroundColor(isLive ? BroadcastColors.programRed : (isCued ? BroadcastColors.brass : BroadcastColors.textMuted))
                .frame(minWidth: 22, alignment: .trailing)
                .padding(.top, 2)

            if text.isEmpty {
                // Pictures and pages: show the picture, it is the content.
                SlideCanvas(slide: slide, itemType: itemType)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(width: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(slide.title)
                        .font(AetherType.ui(12, .semibold))
                        .foregroundColor(isCued || isLive ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isLive {
                        Text("Live").font(AetherType.ui(11, .semibold)).foregroundColor(BroadcastColors.programRed)
                    } else if isCued {
                        Text("Preview").font(AetherType.ui(11, .semibold)).foregroundColor(BroadcastColors.brass)
                    }
                }
                if !text.isEmpty {
                    Text(text)
                        .font(AetherType.content(15))
                        .foregroundColor(isCued || isLive ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isCued ? BroadcastColors.brassSoft : (isLive ? BroadcastColors.programRed.opacity(0.10) : Color.clear))
        )
        .contentShape(Rectangle())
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
