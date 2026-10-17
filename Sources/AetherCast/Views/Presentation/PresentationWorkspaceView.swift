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
        HStack(spacing: 10) {
            // Project Title Plate
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(BroadcastColors.accent)
                Text(appState.currentProjectName.uppercased())
                    .font(.system(size: 11, weight: .black))
                    .tracking(0.6)
                    .foregroundColor(BroadcastColors.textPrimary)
                
                Circle()
                    .fill(Color(red: 0.20, green: 0.85, blue: 0.45))
                    .frame(width: 5, height: 5)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(BroadcastColors.canvasBg)
            .clipShape(RoundedRectangle(cornerRadius: 3.5))
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )

            Spacer()

            // Emergency / Safety Presentation Toggles
            HStack(spacing: 6) {
                if appState.isStageDisplayEnabled {
                    toggleButton(
                        "STAGE ALERT",
                        icon: "exclamationmark.bubble.fill",
                        isOn: appState.stageAlert.isActive,
                        accentColor: BroadcastColors.overlayAmber,
                        action: onOpenAlerts
                    )
                }

                toggleButton(
                    "LOGO",
                    icon: "sparkles",
                    isOn: fusion.isLogoActive,
                    accentColor: BroadcastColors.accent,
                    action: { fusion.isLogoActive.toggle() }
                )

                toggleButton(
                    "HIDE TEXT",
                    icon: "textformat",
                    isOn: fusion.isTextCleared,
                    accentColor: BroadcastColors.overlayAmber,
                    action: { fusion.isTextCleared.toggle() }
                )

                toggleButton(
                    "BLACK",
                    icon: "rectangle.fill",
                    isOn: fusion.isBlackout,
                    accentColor: BroadcastColors.programRed,
                    action: { fusion.isBlackout.toggle() }
                )
            }

            // Tactile Master GO LIVE Keycap
            Button(action: { fusion.goLive() }) {
                BroadcastHardwareKeycap(
                    isActive: fusion.cuedItem != nil,
                    activeColor: BroadcastColors.programRed,
                    cornerRadius: 4
                ) {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8))
                        VStack(alignment: .leading, spacing: 0) {
                            Text("GO LIVE")
                                .font(.system(size: 9.5, weight: .black))
                            Text("RETURN")
                                .font(.system(size: 6.5, weight: .bold))
                                .foregroundColor(Color.white.opacity(0.8))
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .foregroundColor(.white)
                }
            }
            .buttonStyle(.broadcastPress(scale: 0.94))
            .disabled(fusion.cuedItem == nil)
            .opacity(fusion.cuedItem == nil ? 0.45 : 1.0)
            .help("Take the cued slide live to Sanctuary (Return)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(BroadcastColors.chassisBezel)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(BroadcastColors.borderSubtle),
            alignment: .bottom
        )
    }

    private func toggleButton(_ title: String, icon: String, isOn: Bool, accentColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .bold))
                Text(title)
                    .font(.system(size: 9.5, weight: .black))
                    .tracking(0.3)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                isOn ? accentColor.opacity(0.25) : BroadcastColors.surfaceBg
            )
            .foregroundColor(isOn ? accentColor : BroadcastColors.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 3.5))
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .stroke(isOn ? accentColor : BroadcastColors.borderSubtle, lineWidth: 1)
            )
            .shadow(color: isOn ? accentColor.opacity(0.3) : Color.clear, radius: 2)
        }
        .buttonStyle(.broadcastPress(scale: 0.94))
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
            // Top Preview Header Bar
            HStack(spacing: 6) {
                // Tally Lamp
                Circle()
                    .fill(BroadcastColors.previewGreen)
                    .frame(width: 7, height: 7)
                    .shadow(color: BroadcastColors.tallyPreviewGlow, radius: 3)

                Text("PREVIEW")
                    .font(.system(size: 11, weight: .black))
                    .tracking(0.8)
                    .foregroundColor(BroadcastColors.previewGreen)

                // Signal format lock badge
                Text("1080p59.94")
                    .monospacedDigit()
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(BroadcastColors.textMuted)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 2.5))

                Text(cuedItem?.title ?? "NOTHING CUED")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                if let item = cuedItem, fusion.schedule.contains(where: { $0.id == item.id }) {
                    Button("EDIT") { editorTarget = .edit(item) }
                        .font(.system(size: 9.5, weight: .black))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(BroadcastColors.surfaceBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderSubtle, lineWidth: 0.8))
                        .buttonStyle(.broadcastPress(scale: 0.94))
                }

                stepButton("chevron.left", enabled: fusion.cuedSlideIndex > 0) {
                    if let item = cuedItem { fusion.cueSlide(item: item, slideIndex: fusion.cuedSlideIndex - 1) }
                }
                stepButton("chevron.right", enabled: (cuedItem?.slides.count ?? 0) > fusion.cuedSlideIndex + 1) {
                    if let item = cuedItem { fusion.cueSlide(item: item, slideIndex: fusion.cuedSlideIndex + 1) }
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(BroadcastColors.chassisBezel)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            // Slide Tile Matrix
            if let item = cuedItem {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 6)], spacing: 6) {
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
                    .padding(4)
                }
                .frame(minHeight: 80, idealHeight: 160, maxHeight: .infinity)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            // 16:9 Screen Monitor with Bezel & HUD Overlay
            ZStack(alignment: .bottom) {
                ZStack {
                    Color.black
                    if let slide = fusion.cuedSlide {
                        SlideCanvas(slide: slide, itemType: cuedItem?.type)
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "tv")
                                .font(.system(size: 24))
                                .foregroundColor(BroadcastColors.textMuted)
                            Text("Click a schedule item or verse to cue preview")
                                .font(.system(size: 11))
                                .foregroundColor(BroadcastColors.textSecondary)
                        }
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)

                // Inset Bottom HUD Strip
                HStack(spacing: 6) {
                    Text("16:9")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    Spacer()

                    if let item = cuedItem {
                        Text("SLIDE \(fusion.cuedSlideIndex + 1) OF \(item.slides.count)")
                            .monospacedDigit()
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundColor(.white)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.85)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .layoutPriority(1)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BroadcastColors.previewGreen, lineWidth: 1.5)
            )
            .shadow(color: BroadcastColors.tallyPreviewGlow.opacity(0.25), radius: 3)

            if cuedItem != nil {
                Text("Double-click slide or press Return to go live · Space for next")
                    .font(.system(size: 10))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(6)
        .studioCard()
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .black))
                .padding(5)
                .background(BroadcastColors.surfaceBg)
                .foregroundColor(enabled ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                .clipShape(RoundedRectangle(cornerRadius: 3.5))
                .overlay(
                    RoundedRectangle(cornerRadius: 3.5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 0.8)
                )
        }
        .buttonStyle(.broadcastPress(scale: 0.92))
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
            // Miniature 16:9 WYSIWYG Thumbnail Canvas
            ZStack(alignment: .topLeading) {
                SlideCanvas(slide: slide, itemType: itemType)
                    .aspectRatio(16/9, contentMode: .fill)
                    .clipped()
                
                // Top vignette for badge legibility
                LinearGradient(
                    colors: [Color.black.opacity(0.85), Color.black.opacity(0.2), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 26)
                
                // Header badge pill & slide number
                HStack(spacing: 3) {
                    Text(slide.title.uppercased())
                        .font(.system(size: 8.5, weight: .bold))
                        .lineLimit(1)
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(Color.black.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.5)
                                .stroke(Color.white.opacity(0.25), lineWidth: 0.5)
                        )
                    
                    Spacer()
                    
                    Text("\(index + 1)")
                        .monospacedDigit()
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(
                            isLive ? BroadcastColors.programRed :
                            (isCued ? BroadcastColors.previewGreen : Color.black.opacity(0.7))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.5)
                                .stroke(Color.white.opacity(0.3), lineWidth: 0.5)
                        )
                }
                .padding(3.5)
            }
            .frame(height: 68)
            
            // Bottom snippet caption
            HStack(spacing: 4) {
                Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 9.5, weight: (isCued || isLive) ? .semibold : .regular))
                    .foregroundColor((isCued || isLive) ? .white : BroadcastColors.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(isCued ? BroadcastColors.cardHover : BroadcastColors.cardBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(
                    isLive ? BroadcastColors.programRed :
                    (isCued ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle),
                    lineWidth: (isLive || isCued) ? 2 : 1
                )
        )
        .shadow(
            color: isLive ? BroadcastColors.programRed.opacity(0.4) :
                   (isCued ? BroadcastColors.previewGreen.opacity(0.4) : Color.clear),
            radius: 3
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
            // Top Live Program Header Bar
            HStack(spacing: 6) {
                // Pulsing On-Air Crimson Dot
                Circle()
                    .fill(BroadcastColors.programRed)
                    .frame(width: 7, height: 7)
                    .shadow(color: BroadcastColors.tallyProgramGlow, radius: 4)

                Text("PROGRAM LIVE")
                    .font(.system(size: 11, weight: .black))
                    .tracking(0.8)
                    .foregroundColor(BroadcastColors.programRed)

                // Format lock badge
                Text("1080p59.94")
                    .monospacedDigit()
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(BroadcastColors.textMuted)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 2.5))

                Text(fusion.activeItem?.title ?? "NOTHING ON AIR")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                stepButton("chevron.left", enabled: (fusion.activeItem?.activeSlideIndex ?? 0) > 0) {
                    fusion.previousSlide()
                }
                stepButton("chevron.right", enabled: (fusion.activeItem?.slides.count ?? 0) > (fusion.activeItem?.activeSlideIndex ?? 0) + 1) {
                    fusion.nextSlide()
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(BroadcastColors.chassisBezel)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            if let item = fusion.activeItem {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                let isCurrent = item.activeSlideIndex == index
                                HStack(alignment: .center, spacing: 7) {
                                    Text("\(index + 1)")
                                        .monospacedDigit()
                                        .font(.system(size: 10.5, weight: .bold))
                                        .frame(width: 18, alignment: .trailing)
                                        .foregroundColor(isCurrent ? .white : BroadcastColors.textMuted)
                                    
                                    // Live mini WYSIWYG thumbnail
                                    ZStack {
                                        SlideCanvas(slide: slide, itemType: item.type)
                                    }
                                    .frame(width: 44, height: 25)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3)
                                            .stroke(isCurrent ? BroadcastColors.programRed : BroadcastColors.borderSubtle, lineWidth: 1)
                                    )
                                    
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(slide.title)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(isCurrent ? .white : BroadcastColors.textPrimary)
                                        Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                                            .font(.system(size: 10))
                                            .lineLimit(1)
                                            .foregroundColor(isCurrent ? .white.opacity(0.85) : BroadcastColors.textSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(isCurrent ? BroadcastColors.cardHover : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(isCurrent ? BroadcastColors.programRed : Color.clear, lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture { fusion.selectSlide(item: item, slideIndex: index) }
                                .id(slide.id)
                            }
                        }
                        .padding(4)
                    }
                    .frame(minHeight: 80, idealHeight: 160, maxHeight: .infinity)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .onChange(of: fusion.activeSlide?.id) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }

            // 16:9 Screen Monitor with Bezel & HUD Overlay
            ZStack(alignment: .bottom) {
                ZStack {
                    Color.black
                    SlideRendererView(fusion: fusion, destination: .projector)
                }
                .aspectRatio(16/9, contentMode: .fit)

                // Inset Bottom HUD Strip
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(BroadcastColors.programRed)
                            .frame(width: 5, height: 5)
                        Text("ON-AIR SANCTUARY")
                            .font(.system(size: 8, weight: .black))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                    
                    Spacer()

                    if let item = fusion.activeItem {
                        Text("SLIDE \(item.activeSlideIndex + 1) OF \(item.slides.count)")
                            .monospacedDigit()
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundColor(.white)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.85)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .layoutPriority(1)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BroadcastColors.programRed, lineWidth: 2)
            )
            .shadow(color: BroadcastColors.tallyProgramGlow.opacity(0.35), radius: 4)

            if let item = fusion.activeItem {
                Text("Slide \(item.activeSlideIndex + 1) of \(item.slides.count) · Click slide to jump directly on air")
                    .font(.system(size: 10))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(6)
        .studioCard()
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .black))
                .padding(5)
                .background(BroadcastColors.surfaceBg)
                .foregroundColor(enabled ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                .clipShape(RoundedRectangle(cornerRadius: 3.5))
                .overlay(
                    RoundedRectangle(cornerRadius: 3.5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 0.8)
                )
        }
        .buttonStyle(.broadcastPress(scale: 0.92))
        .disabled(!enabled)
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
