import SwiftUI
import AppKit

/// What the schedule item editor sheet is open for.
enum ScheduleEditorTarget: Identifiable {
    case new
    case edit(ScheduleItem)

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let item): return item.id.uuidString
        }
    }
}

/// Order of service. Click empty space (or +) to add an item; right-click an item to edit it.
/// Order of service. Click empty space (or +) to add an item; right-click an item to edit it.
struct ScheduleColumn: View {
    @ObservedObject var appState: AppState
    @ObservedObject var fusion: FusionEngine
    @Binding var editorTarget: ScheduleEditorTarget?
    /// Jumps the library to Songs or Bible, where items are added from.
    var onShowLibrary: (PresentationWorkspaceView.ResourceTab) -> Void = { _ in }
    @State private var importError: String?
    /// Set when the operator tries to delete the item that is currently live;
    /// the confirmation dialog keeps the projector from clearing by accident.
    @State private var pendingLiveItemDeletion: ScheduleItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Pane Header Bar (matches Preview & Live 34pt headers)
            HStack(spacing: 8) {
                Text("Order of Service")
                    .font(AetherType.ui(13, .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)

                if !fusion.schedule.isEmpty {
                    Text("\(fusion.schedule.count)")
                        .monospacedDigit()
                        .font(AetherType.ui(12, .medium))
                        .foregroundColor(BroadcastColors.textMuted)
                }

                Spacer()

                Menu { addMenuItems } label: { Label("Add", systemImage: "plus") }
                    .menuStyle(.button)
                    .fixedSize()
                    .help("Add a song, scripture, slides, a sermon deck, a video or a countdown")
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            if fusion.schedule.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Build this service")
                            .font(AetherType.content(18, .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                        Text("Add items in the order they happen. Right-click an item to move it.")
                            .font(AetherType.ui(12))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 10)

                        AddChoiceRow(symbol: "music.note", title: "Song", detail: "From your song library or online") { onShowLibrary(.songs) }
                        AddChoiceRow(symbol: "book", title: "Scripture", detail: "Find a passage, then Add to Service") { onShowLibrary(.scriptures) }
                        AddChoiceRow(symbol: "text.below.photo", title: "Slides", detail: "Announcements, notes, sermon points") { editorTarget = .new }
                        AddChoiceRow(symbol: "doc.richtext", title: "Sermon deck", detail: "Import PDF, Keynote or PowerPoint") { importDeck() }
                        AddChoiceRow(symbol: "film", title: "Video", detail: "Plays once, with sound") { addVideo() }
                        AddChoiceRow(symbol: "timer", title: "Countdown", detail: "5 minutes to service start") { addCountdown(minutes: 5) }
                    }
                    .padding(14)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(Array(fusion.schedule.enumerated()), id: \.element.id) { index, item in
                            ScheduleItemRow(
                                item: item,
                                index: index,
                                isCued: fusion.cuedItem?.id == item.id,
                                isLive: fusion.activeItem?.id == item.id,
                                onCue: {
                                    fusion.cueSlide(item: item, slideIndex: 0)
                                },
                                onTakeLive: {
                                    fusion.cueSlide(item: item, slideIndex: 0)
                                    appState.takeCued()
                                }
                            )
                            .onTapGesture(count: 2) {
                                fusion.cueSlide(item: item, slideIndex: 0)
                                appState.takeCued()
                            }
                            .simultaneousGesture(TapGesture().onEnded {
                                fusion.cueSlide(item: item, slideIndex: 0)
                            })
                            .contextMenu {
                                Button("Edit…") { editorTarget = .edit(item) }
                                Button("Duplicate") { fusion.duplicateItem(item.id) }
                                Divider()
                                Button("Move Up") { fusion.moveItem(item.id, by: -1) }
                                    .disabled(index == 0)
                                Button("Move Down") { fusion.moveItem(item.id, by: 1) }
                                    .disabled(index == fusion.schedule.count - 1)
                                Divider()
                                Button("Delete", role: .destructive) {
                                    if fusion.activeItem?.id == item.id {
                                        pendingLiveItemDeletion = item
                                    } else {
                                        fusion.removeItem(item.id)
                                        appState.showNotice(OperatorNotice(
                                            message: "Removed “\(item.title)” from the service order.",
                                            undoAvailable: true
                                        ))
                                    }
                                }
                            }
                            .confirmationDialog(
                                "Delete “\(pendingLiveItemDeletion?.title ?? "")”?",
                                isPresented: Binding(
                                    get: { pendingLiveItemDeletion != nil },
                                    set: { if !$0 { pendingLiveItemDeletion = nil } }
                                ),
                                titleVisibility: .visible
                            ) {
                                if let liveItem = pendingLiveItemDeletion {
                                    Button("Delete Live Item", role: .destructive) {
                                        fusion.removeItem(liveItem.id)
                                        appState.showNotice(OperatorNotice(
                                            message: "Removed live item “\(liveItem.title)” — the projector cleared. ⌘Z puts it back.",
                                            undoAvailable: true
                                        ))
                                        pendingLiveItemDeletion = nil
                                    }
                                }
                                Button("Cancel", role: .cancel) { pendingLiveItemDeletion = nil }
                            } message: {
                                Text("“\(pendingLiveItemDeletion?.title ?? "")” is on air right now. Deleting it clears the projector and the stream overlay until you go live with another item or undo with ⌘Z.")
                            }
                        }
                    }
                    .padding(8)

                    Menu { addMenuItems } label: { Label("Add Item", systemImage: "plus") }
                        .menuStyle(.button)
                        .fixedSize()
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .background(BroadcastColors.canvasBg)
        .overlay(
            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(width: 1),
            alignment: .trailing
        )
        .alert("Import failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }
}

private struct ScheduleItemRow: View {
    let item: ScheduleItem
    let index: Int
    let isCued: Bool
    let isLive: Bool
    var onCue: () -> Void = {}
    var onTakeLive: () -> Void = {}

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(index + 1)")
                .monospacedDigit()
                .font(AetherType.content(13, .medium))
                .foregroundColor(isLive ? BroadcastColors.programRed : (isCued ? BroadcastColors.brass : BroadcastColors.textMuted))
                .frame(width: 18, alignment: .trailing)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(AetherType.content(15, (isLive || isCued) ? .semibold : .regular))
                    .foregroundColor((isLive || isCued) ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .lineLimit(2)

                HStack(spacing: 5) {
                    AetherIcon(item.type.glyph, size: 11)
                    Text(item.type.shortName)
                    Text("·")
                    Text("\(item.slides.count) slide\(item.slides.count == 1 ? "" : "s")").monospacedDigit()
                }
                .font(AetherType.ui(11))
                .foregroundColor(BroadcastColors.textMuted)
            }

            Spacer(minLength: 0)

            if isLive {
                Text("Live")
                    .font(AetherType.ui(11, .semibold))
                    .foregroundColor(BroadcastColors.programRed)
                    .padding(.top, 2)
            } else if isCued {
                Text("Next")
                    .font(AetherType.ui(11, .semibold))
                    .foregroundColor(BroadcastColors.brass)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(isLive ? BroadcastColors.programRed.opacity(0.10) : (isCued ? BroadcastColors.brassSoft : Color.clear))
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Item editor

/// Create or edit a schedule item: its slides, text, fonts and backgrounds.
struct ScheduleItemEditor: View {
    @ObservedObject var fusion: FusionEngine
    let target: ScheduleEditorTarget
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themes = ThemeStore.shared

    @State private var item: ScheduleItem
    @State private var selectedSlideId: UUID?
    @State private var isPastingText = false
    @State private var pastedText = ""

    /// Text-first by default; one-by-one for picture/deck items or on request.
    private enum Mode { case words, slides }
    @State private var mode: Mode
    @State private var words: String
    @State private var lookBackground: SlideBackground?
    @State private var lookStyle: SlideTextStyle?
    @State private var footer: String
    @State private var isBackgroundOpen = false

    init(fusion: FusionEngine, target: ScheduleEditorTarget) {
        self.fusion = fusion
        self.target = target
        let initial: ScheduleItem
        switch target {
        case .new:
            initial = ScheduleItem(title: "", subtitle: "", type: .song,
                                   slides: [PresentationSlide(title: "Slide 1", bodyText: "")])
        case .edit(let existing):
            initial = existing
        }
        _item = State(initialValue: initial)
        _selectedSlideId = State(initialValue: initial.slides.first?.id)
        let allText = initial.slides.allSatisfy { !$0.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.countdownSeconds == nil }
        let isBlank = initial.slides.count == 1 && initial.slides[0].bodyText.isEmpty
        _mode = State(initialValue: (allText || isBlank) && Self.haveOneLook(initial.slides) ? .words : .slides)
        _words = State(initialValue: isBlank ? "" : ScheduleItem.composedText(from: initial.slides, prefix: Self.prefix(for: initial.type)))
        _lookBackground = State(initialValue: initial.slides.first?.background)
        _lookStyle = State(initialValue: initial.slides.first?.textStyle)
        _footer = State(initialValue: initial.slides.first?.footerText ?? "")
    }

    /// Writing as words gives every slide the same look, so slides that look different
    /// are edited one by one. Otherwise saving would wipe their formatting.
    static func haveOneLook(_ slides: [PresentationSlide]) -> Bool {
        slides.allSatisfy {
            $0.background == slides.first?.background && $0.textStyle == slides.first?.textStyle
                && ($0.footerText ?? "") == (slides.first?.footerText ?? "")
        }
    }

    private static func prefix(for type: ScheduleItemType) -> String { type == .song ? "Verse" : "Slide" }

    /// Slides built from the words, keeping each position's id and heading so edits stay stable.
    private var composedSlides: [PresentationSlide] {
        ScheduleItem.composedSections(from: words, prefix: Self.prefix(for: item.type)).enumerated().map { i, part in
            var slide = item.slides.indices.contains(i) ? item.slides[i] : PresentationSlide(title: part.label, bodyText: part.body)
            slide.title = part.label
            slide.bodyText = part.body
            slide.background = lookBackground
            slide.textStyle = lookStyle
            slide.footerText = footer.trimmingCharacters(in: .whitespaces).isEmpty ? nil : footer
            return slide
        }
    }

    private var canWriteAsWords: Bool {
        Self.haveOneLook(item.slides)
            && item.slides.allSatisfy { !$0.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.countdownSeconds == nil }
    }

    private func switchToSlides() {
        let built = composedSlides
        item.slides = built.isEmpty ? [PresentationSlide(title: "Slide 1", bodyText: "")] : built
        selectedSlideId = item.slides.first?.id
        mode = .slides
    }

    private func switchToWords() {
        words = ScheduleItem.composedText(from: item.slides, prefix: Self.prefix(for: item.type))
        lookBackground = item.slides.first?.background
        lookStyle = item.slides.first?.textStyle
        footer = item.slides.first?.footerText ?? ""
        mode = .words
    }

    private var isNew: Bool { if case .new = target { return true } else { return false } }

    private var selectedIndex: Int? {
        item.slides.firstIndex { $0.id == selectedSlideId }
    }

    private var canSave: Bool {
        guard !item.title.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        return mode == .words ? !composedSlides.isEmpty : item.slides.contains(where: \.hasContent)
    }

    var body: some View {
        Group {
            if mode == .words { wordsBody } else { slidesBody }
        }
        .frame(width: 1080, height: 740)
        .background(BroadcastColors.panelBg)
        .sheet(isPresented: $isPastingText) { pasteSheet }
    }

    // MARK: Words (default)

    private var titleBar: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            TextField("Title", text: $item.title, prompt: Text("Title, e.g. Amazing Grace"))
                .textFieldStyle(.plain)
                .font(AetherType.content(24, .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
            Picker("Kind", selection: $item.type) {
                // Kinds made another way (countdowns, cues) still show their own name.
                ForEach(ScheduleItemType.creatable.contains(item.type) ? ScheduleItemType.creatable : ScheduleItemType.creatable + [item.type]) { Text($0.shortName).tag($0) }
            }
            .fixedSize()
            .help("What kind of item this is (sets its icon and default look)")
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    private var wordsBody: some View {
        let slides = composedSlides
        return VStack(spacing: 0) {
            titleBar
            Divider()
            formatBar
            Divider()
            HStack(spacing: 0) {
                // Words
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Words")
                            .font(AetherType.ui(13, .semibold))
                            .foregroundColor(BroadcastColors.textSecondary)
                        Spacer()
                        Button("Paste from Clipboard", action: pasteClipboardIntoWords)
                            .buttonStyle(.themed)
                            .help("Adds the copied text at the end")
                    }
                    .padding(.horizontal, 22)
                    .frame(height: 48)

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $words)
                            .font(AetherType.content(17))
                            .lineSpacing(4)
                            .scrollContentBackground(.hidden)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        if words.isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                Text("Type or paste the words here.")
                                Text("Leave a blank line to start a new slide.")
                                Text("[Chorus]  on its own line names the slide.")
                                Text("//  on its own line starts a second language.")
                            }
                            .font(AetherType.content(17))
                            .foregroundColor(BroadcastColors.textMuted)
                            .padding(.horizontal, 21)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                        }
                    }
                    .background(BroadcastColors.canvasBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .frame(maxWidth: .infinity)

                Divider()

                // Slides, live
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text("Slides")
                            .font(AetherType.ui(13, .semibold))
                            .foregroundColor(BroadcastColors.textSecondary)
                        Text("\(slides.count)")
                            .monospacedDigit()
                            .font(AetherType.ui(13))
                            .foregroundColor(BroadcastColors.textMuted)
                        Spacer()
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 48)

                    ScrollView {
                        if slides.isEmpty {
                            Text("Slides appear here as you type.")
                                .font(AetherType.ui(13))
                                .foregroundColor(BroadcastColors.textMuted)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 60)
                        } else {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                                ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                                    VStack(alignment: .leading, spacing: 5) {
                                        SlideCanvas(slide: slide, itemType: item.type)
                                            .aspectRatio(16/9, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                                        HStack(spacing: 6) {
                                            Text("\(index + 1)")
                                                .monospacedDigit()
                                                .foregroundColor(BroadcastColors.textMuted)
                                            Text(slide.title)
                                                .foregroundColor(BroadcastColors.textSecondary)
                                                .lineLimit(1)
                                        }
                                        .font(AetherType.ui(12, .medium))
                                    }
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.bottom, 14)
                        }
                    }

                    Divider()
                    lookSection
                }
                .frame(width: 440)
                .background(BroadcastColors.panelBg)
            }

            Divider()
            HStack(spacing: 10) {
                Button("Edit Slides One by One") { switchToSlides() }
                    .buttonStyle(.themed)
                    .help("Change one slide's font or background, or add a heading")
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.themed)
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add to Service" : "Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
                    .keyboardShortcut("s", modifiers: .command)
                    .help(canSave ? "⌘S" : "Add a title and some words first")
            }
            .padding(.horizontal, 22)
            .frame(height: 58)
        }
    }

    /// Changes every slide. Nothing is stored until something is changed, so untouched
    /// slides keep following the theme.
    private var formatBar: some View {
        HStack(spacing: 14) {
            TextFormatBar(
                style: Binding(
                    get: { lookStyle ?? themes.theme(for: item.type).textStyle },
                    set: { lookStyle = $0 }
                ),
                onReset: lookStyle == nil ? nil : { lookStyle = nil }
            )
            Spacer(minLength: 0)
            Text(lookStyle == nil ? "Using the theme" : "On every slide")
                .font(AetherType.ui(12))
                .foregroundColor(BroadcastColors.textSecondary)
                .fixedSize()
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 10)
    }

    /// Background and footer, once, for every slide.
    private var lookSection: some View {
        let theme = themes.theme(for: item.type)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Look")
                    .font(AetherType.ui(13, .semibold))
                    .foregroundColor(BroadcastColors.textSecondary)
                Spacer()
                Button(lookBackground == nil ? "Background: Theme" : "Background: Custom") { isBackgroundOpen = true }
                    .buttonStyle(.themed)
                    .popover(isPresented: $isBackgroundOpen, arrowEdge: .top) {
                        BackgroundPicker(selection: $lookBackground, allowsThemeDefault: true, themeBackground: theme.background)
                            .padding(16)
                            .frame(width: 520)
                    }
            }
            TextField("Footer on every slide, e.g. author · CCLI 1234567", text: $footer)
                .textFieldStyle(.roundedBorder)
            if item.slides.count > 1 || item.type == .media {
                // Announcements before the service: move on by themselves and start again after the last.
                HStack(spacing: 10) {
                    Toggle("Play slides by themselves, then start again", isOn: Binding(
                        get: { item.autoAdvanceSeconds != nil },
                        set: { item.autoAdvanceSeconds = $0 ? (item.autoAdvanceSeconds ?? 8) : nil }))
                        .toggleStyle(.checkbox)
                    if let seconds = item.autoAdvanceSeconds {
                        Stepper("Every \(seconds) seconds", value: Binding(
                            get: { seconds }, set: { item.autoAdvanceSeconds = $0 }), in: 3...120)
                            .fixedSize()
                    }
                }
                .font(AetherType.ui(13))
            }
            if item.type == .countdown, var first = item.slides.first {
                HStack(spacing: 10) {
                    Picker("", selection: Binding(
                        get: { first.countdownToMinute != nil },
                        set: { toTime in
                            first.countdownToMinute = toTime ? Self.nextHalfHour() : nil
                            first.countdownSeconds = toTime ? nil : (first.countdownSeconds ?? 300)
                            item.slides[0] = first
                        })) {
                        Text("Count down a length of time").tag(false)
                        Text("Count down to a time").tag(true)
                    }
                    .labelsHidden()
                    .fixedSize()
                    if let minute = first.countdownToMinute {
                        DatePicker("", selection: Binding(
                            get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(minute * 60)) },
                            set: { date in
                                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                                first.countdownToMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                                item.slides[0] = first
                            }), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    } else if let seconds = first.countdownSeconds {
                        Stepper("\(seconds / 60) minutes", value: Binding(
                            get: { seconds / 60 },
                            set: { first.countdownSeconds = $0 * 60; item.slides[0] = first }), in: 1...120)
                            .fixedSize()
                    }
                }
                .font(AetherType.ui(13))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    /// The next :00 or :30, as minutes after midnight.
    static func nextHalfHour(after now: Date = Date()) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return ((minutes / 30) + 1) * 30 % (24 * 60)
    }

    private func pasteClipboardIntoWords() {
        guard let paste = NSPasteboard.general.string(forType: .string),
              !paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if item.title.trimmingCharacters(in: .whitespaces).isEmpty,
           let first = paste.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").first {
            let line = String(first).trimmingCharacters(in: .whitespaces)
            if ScheduleItem.sectionLabel(line) == nil { item.title = String(line.prefix(60)) }
        }
        words = words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? paste : words.trimmingCharacters(in: .newlines) + "\n\n" + paste
    }

    // MARK: One by one

    private var slidesBody: some View {
        VStack(spacing: 0) {
            titleBar
            HStack(spacing: 10) {
                Button(action: pasteClipboardIntoSlides) {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.themed)
                Button("Paste Text…") { isPastingText = true }
                    .buttonStyle(.themed)
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 12)

            Divider()

            HStack(spacing: 0) {
                slideList
                Divider()
                if let index = selectedIndex {
                    SlideEditorPane(slide: $item.slides[index], itemType: item.type, theme: themes.theme(for: item.type)) {
                        applyStyleToAll(from: index)
                    }
                } else {
                    Text("Add a slide to start")
                        .foregroundColor(BroadcastColors.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider()

            HStack(spacing: 10) {
                if canWriteAsWords {
                    Button("Back to Words") { switchToWords() }
                        .buttonStyle(.themed)
                        .help("Edit every slide as one piece of text")
                }
                Text("\(item.slides.filter(\.hasContent).count) slide\(item.slides.filter(\.hasContent).count == 1 ? "" : "s")")
                    .font(AetherType.ui(12))
                    .foregroundColor(BroadcastColors.textMuted)
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.themed)
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add to Service" : "Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
                    .keyboardShortcut("s", modifiers: .command)
                    .help(canSave ? "⌘S" : "Give it a title and at least one slide with text")
            }
            .padding(.horizontal, 20)
            .frame(height: 56)
        }
    }

    private var slideList: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                        let isSelected = slide.id == selectedSlideId
                        VStack(alignment: .leading, spacing: 5) {
                            SlideCanvas(slide: slide, itemType: item.type)
                                .aspectRatio(16/9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                .overlay(RoundedRectangle(cornerRadius: 5)
                                    .stroke(isSelected ? BroadcastColors.brass : BroadcastColors.borderSubtle, lineWidth: isSelected ? 2 : 1))
                            Text("\(index + 1)  \(slide.title)")
                                .font(AetherType.ui(12, isSelected ? .semibold : .regular))
                                .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 7).fill(isSelected ? BroadcastColors.brassSoft : Color.clear))
                        .contentShape(Rectangle())
                        .onTapGesture { selectedSlideId = slide.id }
                    }
                }
                .padding(8)
            }

            Divider()

            HStack(spacing: 6) {
                iconButton("plus", help: "Add slide") { addSlide() }
                iconButton("plus.square.on.square", help: "Duplicate slide") { duplicateSlide() }
                    .disabled(selectedIndex == nil)
                iconButton("arrow.up", help: "Move slide up") { moveSlide(by: -1) }
                    .disabled((selectedIndex ?? 0) == 0)
                iconButton("arrow.down", help: "Move slide down") { moveSlide(by: 1) }
                    .disabled(selectedIndex.map { $0 >= item.slides.count - 1 } ?? true)
                Spacer()
                iconButton("trash", help: "Delete slide") { deleteSlide() }
                    .disabled(selectedIndex == nil)
            }
            .padding(8)
        }
        .frame(width: 270)
        .background(BroadcastColors.canvasBg)
    }

    private var pasteSheet: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Make slides from text")
                .font(AetherType.ui(15, .semibold))
            Text("Paste lyrics or notes. Leave a blank line where each new slide should start.")
                .font(AetherType.ui(13))
                .foregroundColor(BroadcastColors.textSecondary)
            TextEditor(text: $pastedText)
                .font(AetherType.content(15))
                .frame(height: 300)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderMedium))
            HStack {
                Spacer()
                Button("Cancel") { isPastingText = false }
                    .buttonStyle(.themed)
                    .keyboardShortcut(.cancelAction)
                Button("Add Slides") {
                    let prefix = item.type == .song ? "Verse" : "Slide"
                    let newSlides = ScheduleItem.slides(fromText: pastedText, titlePrefix: prefix)
                    // Replace the blank starter slide instead of keeping it.
                    if item.slides.count == 1, item.slides[0].bodyText.isEmpty { item.slides = [] }
                    item.slides.append(contentsOf: newSlides)
                    selectedSlideId = newSlides.first?.id ?? selectedSlideId
                    pastedText = ""
                    isPastingText = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    /// Pulls clipboard text straight into slides (blank line = new slide); fills title + replaces blank starter slide.
    private func pasteClipboardIntoSlides() {
        guard let paste = NSPasteboard.general.string(forType: .string) ?? NSPasteboard.general.string(forType: .html),
              !paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let prefix = item.type == .song ? "Verse" : "Slide"
        let newSlides = ScheduleItem.slides(fromText: paste, titlePrefix: prefix)
        guard !newSlides.isEmpty else { return }
        if item.slides.count == 1, item.slides[0].bodyText.isEmpty { item.slides = [] }
        if item.title.trimmingCharacters(in: .whitespaces).isEmpty {
            let firstLine = paste.trimmingCharacters(in: .whitespacesAndNewlines)
                .split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            if !firstLine.isEmpty { item.title = String(firstLine.prefix(60)) }
        }
        item.slides.append(contentsOf: newSlides)
        selectedSlideId = newSlides.first?.id ?? selectedSlideId
    }

    private func iconButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }
            .buttonStyle(.themed)
            .help(help)
            .accessibilityLabel(help)
    }

    private func addSlide() {
        let slide = PresentationSlide(title: "Slide \(item.slides.count + 1)", bodyText: "")
        let insertAt = (selectedIndex ?? item.slides.count - 1) + 1
        item.slides.insert(slide, at: insertAt)
        selectedSlideId = slide.id
    }

    private func duplicateSlide() {
        guard let index = selectedIndex else { return }
        let copy = item.slides[index].duplicated()
        item.slides.insert(copy, at: index + 1)
        selectedSlideId = copy.id
    }

    private func moveSlide(by offset: Int) {
        guard let index = selectedIndex, item.slides.indices.contains(index + offset) else { return }
        item.slides.swapAt(index, index + offset)
    }

    private func deleteSlide() {
        guard let index = selectedIndex else { return }
        item.slides.remove(at: index)
        selectedSlideId = item.slides.indices.contains(index) ? item.slides[index].id : item.slides.last?.id
    }

    private func applyStyleToAll(from index: Int) {
        let source = item.slides[index]
        for i in item.slides.indices {
            item.slides[i].background = source.background
            item.slides[i].textStyle = source.textStyle
        }
    }

    private func save() {
        if mode == .words { item.slides = composedSlides }
        item.title = item.title.trimmingCharacters(in: .whitespaces)
        item.slides.removeAll { !$0.hasContent }
        if item.subtitle.isEmpty { item.subtitle = item.type.shortName }
        if isNew {
            fusion.addItem(item, after: fusion.cuedItem.flatMap { cued in fusion.schedule.contains { $0.id == cued.id } ? cued.id : nil })
        } else {
            fusion.updateItem(item)
        }
        dismiss()
    }
}

/// Edits one slide: text, font and background, with a live preview.
private struct SlideEditorPane: View {
    @Binding var slide: PresentationSlide
    let itemType: ScheduleItemType
    let theme: PresentationTheme
    let onApplyToAll: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SlideCanvas(slide: slide, itemType: itemType)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(maxWidth: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                field(slide.textStyle == nil ? "Text (using the theme)" : "Text on this slide") {
                    TextFormatBar(
                        style: Binding(
                            get: { slide.textStyle ?? theme.textStyle },
                            set: { slide.textStyle = $0 }
                        ),
                        onReset: slide.textStyle == nil ? nil : { slide.textStyle = nil }
                    )
                }

                field("Slide label") {
                    TextField("e.g. Verse 1, Chorus", text: $slide.title)
                        .textFieldStyle(.roundedBorder)
                }
                field("Words") {
                    TextEditor(text: $slide.bodyText)
                        .font(AetherType.content(15))
                        .frame(height: 120)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderMedium))
                }
                HStack(spacing: 10) {
                    field("Heading (optional)") {
                        TextField("Shown above the text", text: Binding(
                            get: { slide.headerText ?? "" },
                            set: { slide.headerText = $0.isEmpty ? nil : $0 }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                    field("Footer (optional)") {
                        TextField("e.g. author or CCLI number", text: Binding(
                            get: { slide.footerText ?? "" },
                            set: { slide.footerText = $0.isEmpty ? nil : $0 }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                }

                field("Background") {
                    BackgroundPicker(selection: $slide.background, allowsThemeDefault: true, themeBackground: theme.background)
                }

                Button("Use This Text Style and Background on All Slides", action: onApplyToAll)
                    .buttonStyle(.themed)
            }
            .padding(16)
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(AetherType.ui(12, .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
            content()
        }
    }
}

// MARK: - Adding imported decks, videos and countdowns

/// One large, readable choice in the empty order of service.
private struct AddChoiceRow: View {
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AetherType.content(15, .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text(detail)
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 7).fill(isHovered ? BroadcastColors.cardBg : BroadcastColors.surfaceBg))
            .contentShape(Rectangle())
        }
        .buttonStyle(.broadcastPress)
        .onHover { isHovered = $0 }
    }
}

extension ScheduleColumn {
    @ViewBuilder fileprivate var addMenuItems: some View {
        Button("Song…") { onShowLibrary(.songs) }
        Button("Scripture…") { onShowLibrary(.scriptures) }
        Divider()
        Button("New Slides…") { editorTarget = .new }
        Button("Sermon Deck (PDF, Keynote, PowerPoint)…") { importDeck() }
        Button("Video…") { addVideo() }
        Menu("Countdown") {
            ForEach([1, 2, 3, 5, 10, 15], id: \.self) { minutes in
                Button("\(minutes) minute\(minutes == 1 ? "" : "s")") { addCountdown(minutes: minutes) }
            }
            Divider()
            Button("To the Next Half Hour") { addCountdownToTime(ScheduleItemEditor.nextHalfHour()) }
        }
    }

    fileprivate func importDeck() {
        Task {
            do {
                if let item = try await SlideImporter.chooseAndImport() { fusion.addItem(item) }
            } catch {
                importError = error.localizedDescription
            }
        }
    }
    
    fileprivate func addVideo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.message = "Choose a video to play from the schedule (it plays once, with sound)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let name = url.deletingPathExtension().lastPathComponent
        fusion.addItem(ScheduleItem(
            title: name, subtitle: "Video", type: .media,
            slides: [PresentationSlide(title: name, bodyText: "", background: .feature(url))]
        ))
    }
    
    fileprivate func addCountdownToTime(_ minute: Int) {
        let time = String(format: "%d:%02d", minute / 60, minute % 60)
        fusion.addItem(ScheduleItem(
            title: "Countdown to \(time)", subtitle: "Countdown", type: .countdown,
            slides: [PresentationSlide(title: "Countdown", bodyText: "Service starts soon", countdownToMinute: minute)]
        ))
    }

    fileprivate func addCountdown(minutes: Int) {
        fusion.addItem(ScheduleItem(
            title: "Countdown \(minutes):00", subtitle: "Countdown", type: .countdown,
            slides: [PresentationSlide(title: "Countdown", bodyText: "Service starts soon", countdownSeconds: minutes * 60)]
        ))
    }
}
