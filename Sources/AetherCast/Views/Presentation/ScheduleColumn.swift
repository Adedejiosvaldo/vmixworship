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
    @State private var importError: String?
    /// Set when the operator tries to delete the item that is currently live;
    /// the confirmation dialog keeps the projector from clearing by accident.
    @State private var pendingLiveItemDeletion: ScheduleItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Pane Header Bar (matches Preview & Live 34pt headers)
            HStack(spacing: 7) {
                Text("Schedule")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textSecondary)

                Text("\(fusion.schedule.count)")
                    .monospacedDigit()
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textMuted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                Spacer()

                Menu {
                    Button("New Slides…") { editorTarget = .new }
                    Button("Import Sermon Slides (PDF, Keynote, PowerPoint)…") { importDeck() }
                    Button("Video…") { addVideo() }
                    Menu("Countdown") {
                        ForEach([1, 2, 3, 5, 10, 15], id: \.self) { minutes in
                            Button("\(minutes) minute\(minutes == 1 ? "" : "s")") { addCountdown(minutes: minutes) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Add")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Add slides, an imported sermon deck, a video or a countdown")
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            if fusion.schedule.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "plus.rectangle.on.rectangle")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(BroadcastColors.textMuted)
                    VStack(spacing: 3) {
                        Text("No items in schedule")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(BroadcastColors.textSecondary)
                        Text("Add a song, scripture or slide deck below")
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    HStack(spacing: 6) {
                        quickAddPill("New Slides", icon: "text.below.photo") { editorTarget = .new }
                        quickAddPill("PDF / Keynote", icon: "doc.richtext") { importDeck() }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { editorTarget = .new }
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
                                    fusion.goLive()
                                }
                            )
                            .onTapGesture(count: 2) {
                                fusion.cueSlide(item: item, slideIndex: 0)
                                fusion.goLive()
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

                    // Quick-add bottom dock
                    Color.clear
                        .frame(height: 36)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { editorTarget = .new }
                        .overlay(
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11))
                                Text("Add item")
                                    .font(.system(size: 11))
                            }
                            .foregroundColor(BroadcastColors.textMuted)
                        )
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
        HStack(spacing: 8) {
            // Subtle monochrome index keycap (with status dot if live/cued)
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(0.05))
                Text("\(index + 1)")
                    .monospacedDigit()
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor((isLive || isCued) ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
            }
            .frame(width: 22, height: 22)

            // Content Info
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 12, weight: (isLive || isCued) ? .semibold : .medium))
                    .foregroundColor((isLive || isCued) ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(item.type.shortName)
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)

                    Text("·")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted.opacity(0.5))

                    Text("\(item.slides.count) slide\(item.slides.count == 1 ? "" : "s")")
                        .monospacedDigit()
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }

            Spacer()

            // Status / Action indicator (only on active/cued row — no wall of buttons)
            if isLive {
                HStack(spacing: 4) {
                    Circle()
                        .fill(BroadcastColors.programRed)
                        .frame(width: 5.5, height: 5.5)
                    Text("Live")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.06))
                )
            } else if isCued {
                Button(action: onTakeLive) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(BroadcastColors.previewGreen)
                            .frame(width: 5.5, height: 5.5)
                        Text("Go Live")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(BroadcastColors.cardHover)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderBright, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress)
                .help("Send this cued item live")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill((isLive || isCued) ? BroadcastColors.cardBg : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(
                    isLive ? BroadcastColors.programRed.opacity(0.55) :
                    (isCued ? BroadcastColors.borderBright : Color.clear),
                    lineWidth: 1
                )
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
    }

    private var isNew: Bool { if case .new = target { return true } else { return false } }

    private var selectedIndex: Int? {
        item.slides.firstIndex { $0.id == selectedSlideId }
    }

    private var canSave: Bool {
        !item.title.trimmingCharacters(in: .whitespaces).isEmpty
            && item.slides.contains(where: \.hasContent)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Item details
            VStack(alignment: .leading, spacing: 4) {
                Text("Item details")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textMuted)
                HStack(spacing: 12) {
                    TextField("Title (e.g. Amazing Grace, Announcements)", text: $item.title)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 360)
                    Picker("Type", selection: $item.type) {
                        ForEach(ScheduleItemType.creatable) { Text($0.shortName).tag($0) }
                    }
                    .frame(width: 200)
                }
                // 1-click: pull whatever is on your clipboard (lyrics, notes) straight into slides.
                Button(action: pasteClipboardIntoSlides) {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 11))
                        Text("Paste from Clipboard")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress)
                .help("Splits a blank line between blocks into separate slides; fills the title if empty")
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)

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

            HStack {
                Text("Tip: a blank line in pasted text starts a new slide.")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(BroadcastActionButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add to Schedule" : "Save") { save() }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: true))
                    .disabled(!canSave)
                    .keyboardShortcut("s", modifiers: .command)
            }
            .padding(12)
        }
        .frame(width: 1000, height: 680)
        .background(BroadcastColors.panelBg)
        .sheet(isPresented: $isPastingText) { pasteSheet }
    }

    private var slideList: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                        let isSelected = slide.id == selectedSlideId
                        VStack(alignment: .leading, spacing: 3) {
                            SlideCanvas(slide: slide, itemType: item.type)
                                .aspectRatio(16/9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text("\(index + 1). \(slide.title)")
                                .font(.system(size: 12))
                                .foregroundColor(BroadcastColors.textPrimary)
                                .lineLimit(1)
                        }
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 4).fill(isSelected ? BroadcastColors.accent.opacity(0.35) : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(isSelected ? BroadcastColors.accent : Color.clear, lineWidth: 2))
                        .contentShape(Rectangle())
                        .onTapGesture { selectedSlideId = slide.id }
                    }
                }
                .padding(8)
            }

            Divider()

            HStack(spacing: 4) {
                iconButton("plus", help: "Add slide") { addSlide() }
                iconButton("plus.square.on.square", help: "Duplicate slide") { duplicateSlide() }
                    .disabled(selectedIndex == nil)
                iconButton("arrow.up", help: "Move slide up") { moveSlide(by: -1) }
                    .disabled((selectedIndex ?? 0) == 0)
                iconButton("arrow.down", help: "Move slide down") { moveSlide(by: 1) }
                    .disabled(selectedIndex.map { $0 >= item.slides.count - 1 } ?? true)
                iconButton("trash", help: "Delete slide") { deleteSlide() }
                    .disabled(selectedIndex == nil)
                Spacer()
                Button("Paste Text…") { isPastingText = true }
                    .buttonStyle(BroadcastActionButtonStyle())
                    .help("Create slides from lyrics or notes")
            }
            .padding(8)
        }
        .frame(width: 250)
        .background(BroadcastColors.canvasBg)
    }

    private var pasteSheet: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Create slides from text")
                .font(.system(size: 14, weight: .semibold))
            Text("Paste lyrics or notes. Each block separated by a blank line becomes a slide.")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)
            TextEditor(text: $pastedText)
                .font(.system(size: 13))
                .frame(height: 300)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderMedium))
            HStack {
                Spacer()
                Button("Cancel") { isPastingText = false }
                    .buttonStyle(BroadcastActionButtonStyle())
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
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: true))
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 520)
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
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 24, height: 24)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help(help)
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
                    .frame(maxWidth: 460)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                field("Slide label") {
                    TextField("e.g. Verse 1, Chorus", text: $slide.title)
                        .textFieldStyle(.roundedBorder)
                }
                field("Text") {
                    TextEditor(text: $slide.bodyText)
                        .font(.system(size: 13))
                        .frame(height: 110)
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

                field("Font") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Use theme font", isOn: Binding(
                            get: { slide.textStyle == nil },
                            set: { slide.textStyle = $0 ? nil : theme.textStyle }
                        ))
                        .toggleStyle(.checkbox)
                        .font(.system(size: 12))
                        if slide.textStyle != nil {
                            TextStyleControls(style: Binding(
                                get: { slide.textStyle ?? theme.textStyle },
                                set: { slide.textStyle = $0 }
                            ))
                        }
                    }
                }

                field("Background") {
                    BackgroundPicker(selection: $slide.background, allowsThemeDefault: true, themeBackground: theme.background)
                }

                Button("Use This Font & Background on All Slides", action: onApplyToAll)
                    .buttonStyle(BroadcastActionButtonStyle())
            }
            .padding(16)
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

// MARK: - Adding imported decks, videos and countdowns

private func quickAddPill(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11))
            Text(title).font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(BroadcastColors.surfaceBg)
        .foregroundColor(BroadcastColors.textSecondary)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
    }
    .buttonStyle(.broadcastPress)
}

extension ScheduleColumn {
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
    
    fileprivate func addCountdown(minutes: Int) {
        fusion.addItem(ScheduleItem(
            title: "Countdown \(minutes):00", subtitle: "Countdown", type: .countdown,
            slides: [PresentationSlide(title: "Countdown", bodyText: "Service starts soon", countdownSeconds: minutes * 60)]
        ))
    }
}
