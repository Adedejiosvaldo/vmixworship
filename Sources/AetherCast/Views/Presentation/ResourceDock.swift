import SwiftUI
import AppKit

/// The library under the presentation decks: Songs, Scriptures and Media.
struct ResourceDock: View {
    @ObservedObject var appState: AppState
    @Binding var selectedTab: PresentationWorkspaceView.ResourceTab

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Library", selection: $selectedTab) {
                    ForEach(PresentationWorkspaceView.ResourceTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            switch selectedTab {
            case .scriptures: ScripturePane(appState: appState)
            case .songs: SongsPane(appState: appState, store: SongStore.shared)
            case .media: MediaPane(fusion: appState.fusion, media: MediaLibrary.shared, themes: ThemeStore.shared)
            case .flyers: FlyersPane(appState: appState, fusion: appState.fusion, store: FlyerStore.shared)
            }
        }
        .background(BroadcastColors.canvasBg)
    }
}

// MARK: - Scriptures

/// Fast entry: type a book, Space jumps to chapter, Space again to verse, Return goes live.
/// The whole chapter is listed with the typed verse(s) selected, so the next verse is one click away.
struct ScripturePane: View {
    @ObservedObject var appState: AppState

    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var bookInput = "Genesis"
    @State private var chapterInput = "1"
    @State private var verseInput = "1"
    /// The single reference box: "Genesis 1:1", "jn 3 16", "1 cor 13:4-7".
    @State private var referenceInput = "Genesis 1:1"
    /// Set when a click writes the box, so the box doesn't reload and re-scroll the chapter.
    @State private var echoedReference: String?
    @State private var keywordText = ""
    @State private var verses: [ScriptureVerse] = []
    @State private var isKeywordResult = false
    /// Indices into `verses`.
    @State private var selection = VerseSelection()
    @State private var scrollTarget: String?
    @State private var isBrowserOpen = false
    @State private var isStyleOpen = false
    @State private var paneID = UUID()
    private let follower = VerseFollower.shared
    /// How Go Live sends scripture: full-screen slides, or a lower third over Program.
    @AppStorage("scriptureSendMode") private var sendMode: ScriptureSendMode = .fullScreen
    @ObservedObject private var themes = ThemeStore.shared
    @State private var isReferenceFocused = false
    @FocusState private var isKeywordFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                inputBar
                HeardVersesBar(finder: VerseFinder.shared, open: open)
                Divider().background(BroadcastColors.borderSubtle)
                verseList
                footer
            }
        }
        .sheet(isPresented: $isBrowserOpen) {
            BibleBrowserSheet(
                appState: appState,
                initialBook: BibleEngine.shared.resolveCanonicalBook(bookInput),
                initialChapter: Int(chapterInput) ?? 1,
                initialVerse: Int(verseInput) ?? 1
            )
        }
        .onAppear {
            follower.pane = .init(id: paneID, open: open) { translation in
                selectedTranslation = translation
                refresh()
            }
            // The one used last, unless it's been removed.
            if BibleTranslation.allCases.contains(follower.translation) { selectedTranslation = follower.translation }
            // Verses heard while another tab was open.
            if follower.isActive, let latest = VerseFinder.shared.latest { open(latest) } else { loadReference() }
        }
        .onDisappear { if follower.pane?.id == paneID { follower.pane = nil } }
        .onChange(of: selectedTranslation) { _, translation in follower.translation = translation }
        // An online chapter arrived.
        .onReceive(NotificationCenter.default.publisher(for: BibleEngine.chapterLoaded)) { _ in refresh() }
    }

    private var inputBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                // Translation as a menu, not a 150pt sidebar — the verses get the width.
                Menu {
                    ForEach(BibleTranslation.allCases) { trans in
                        Button("\(trans.code)  \(trans.displayName)") {
                            selectedTranslation = trans
                            refresh()
                        }
                    }
                } label: {
                    Text(selectedTranslation.code)
                        .font(AetherType.ui(12, .semibold))
                        .foregroundColor(BroadcastColors.brass)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 8)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.brassSoft))
                .help("Translation: \(selectedTranslation.displayName)")

                ReferenceField(text: $referenceInput, isFocused: $isReferenceFocused,
                               placeholder: "Type a book, then Space. For example: pro",
                               font: AetherType.contentNSFont(16, .semibold),
                               color: NSColor(BroadcastColors.textPrimary),
                               onSubmit: submitReference)
                    .onChange(of: referenceInput) { _, value in
                        if value == echoedReference {
                            echoedReference = nil
                            return
                        }
                        follower.lastTyped = Date()
                        applyReference(value)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.canvasBg))
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .stroke(isReferenceFocused ? BroadcastColors.brass.opacity(0.6) : BroadcastColors.borderSubtle, lineWidth: 1))
                    .help("Type a book, Space for the chapter, Space for the verse. Return puts it live.")

                Button(action: { isBrowserOpen = true }) {
                    Text("Browse")
                        .font(AetherType.ui(12, .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.broadcastPress)
                .fixedSize()
                .help("Browse all 66 books")
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textMuted)
                TextField("Find words, e.g. faith hope love", text: $keywordText)
                    .textFieldStyle(.plain)
                    .font(AetherType.ui(13))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .focused($isKeywordFocused)
                    .onChange(of: keywordText) { _, value in
                        if !value.isEmpty { follower.lastTyped = Date() }
                        refresh()
                    }
                    .onSubmit { takeLive() }
                if !keywordText.isEmpty {
                    Button(action: { keywordText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.canvasBg))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .stroke(isKeywordFocused ? BroadcastColors.brass.opacity(0.6) : BroadcastColors.borderSubtle, lineWidth: 1))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(BroadcastColors.panelBg)
    }

    @ViewBuilder
    private var verseList: some View {
        if verses.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "book.closed")
                    .font(.system(size: 26))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(isKeywordResult ? "No verses contain \"\(keywordText)\"" : "No passage found")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
                Text("Check the reference, or use Browse to pick a book and chapter.")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(Array(verses.enumerated()), id: \.element.id) { index, verse in
                            let isSelected = selection.indices.contains(index)
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text(isKeywordResult ? "\(verse.book) \(verse.chapter):\(verse.verse)" : "\(verse.verse)")
                                    .monospacedDigit()
                                    .font(AetherType.ui(11, .semibold))
                                    .foregroundColor(isSelected ? BroadcastColors.brass : BroadcastColors.textMuted)
                                    .frame(minWidth: isKeywordResult ? 110 : 24, alignment: .trailing)

                                Text(verse.text)
                                    .font(AetherType.content(16))
                                    .lineSpacing(4)
                                    .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(isSelected ? BroadcastColors.brassSoft : Color.clear)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                // Quick Shift- or ⌘-clicks are choosing verses, never going live.
                                guard NSEvent.modifierFlags.isDisjoint(with: [.shift, .command]) else { return }
                                selection.click(index)
                                takeLive()
                            }
                            .simultaneousGesture(TapGesture().onEnded { select(index) })
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                            .id(verse.id)
                        }
                    }
                    .padding(6)
                }
                .onChange(of: scrollTarget) { _, target in
                    if let target { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(selectionLabel)
                        .font(AetherType.content(14, .semibold))
                        .foregroundColor(selection.isEmpty ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                        .truncationMode(.middle)
                    Text(selection.isMultiple ? "\(selection.indices.count) verses chosen" : "Shift-click to choose more")
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .lineLimit(1)
                .help("\(selectionLabel)\nShift-click for a range, ⌘-click for separate verses, or type 1-10 or 1-3,7.")

                Spacer(minLength: 8)

                sendModeControls

                Button("Add to Service") { addToSchedule() }
                    .buttonStyle(.themed)
                    .fixedSize()
                .disabled(selection.isEmpty)
                .help("Add the selected verses to the order of service")
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
            .background(BroadcastColors.panelBg)
        }
    }

    private var selectedVerses: [ScriptureVerse] {
        selection.indices.sorted().filter(verses.indices.contains).map { verses[$0] }
    }

    private var selectionLabel: String {
        selectedVerses.isEmpty ? "No verse selected" : ScriptureVerse.citation(selectedVerses)
    }

    /// What goes to Preview and live. Several chosen verses (or search results) are exactly
    /// those verses. One verse brings its whole chapter, so → carries on through it.
    private var passage: (verses: [ScriptureVerse], start: Int) {
        if isKeywordResult || selection.isMultiple { return (selectedVerses, 0) }
        return (verses, selection.first ?? 0)
    }

    // MARK: Actions

    /// Goes to a passage the preacher mentioned and cues it. Never live.
    private func open(_ passage: HeardPassage) {
        bookInput = passage.book
        chapterInput = String(passage.chapter)
        let start = passage.startVerse ?? 1
        verseInput = VerseSelection.text(Array(start...max(start, passage.endVerse ?? start)))
        loadReference()
        let reference = "\(bookInput) \(chapterInput):\(verseInput)"
        if reference != referenceInput {
            echoedReference = reference
            referenceInput = reference
        }
    }

    private func select(_ index: Int) {
        follower.lastChose = Date()
        let keys = NSEvent.modifierFlags
        selection.click(index, shift: keys.contains(.shift), command: keys.contains(.command))
        if !isKeywordResult, !selectedVerses.isEmpty {
            // Keep the box in step even while it's being typed in, so Return sends what's chosen.
            verseInput = VerseSelection.text(selectedVerses.map(\.verse))
            if selectionLabel != referenceInput {
                echoedReference = selectionLabel
                referenceInput = selectionLabel
            }
        }
        cuePreview()
    }

    /// Return: finish a half-typed book first, and never send the last passage live
    /// because the new one couldn't be read.
    private func submitReference() {
        let typed = referenceInput.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
        if Self.parse(typed) == nil {
            guard case .replace(let completed, _)? = ReferenceEntry.complete(typed) else {
                NSSound.beep()
                return
            }
            applyReference(completed)
        }
        canonicalizeReference()
        takeLive()
    }

    /// Reads "jn 3 16", "1 cor 13:4-7" or "Genesis 1:1-3,7".
    static func parse(_ value: String) -> (book: String, chapter: Int, verses: String)? {
        let typed = value.trimmingCharacters(in: .whitespaces)
        let match = typed.wholeMatch(of: /(.+?)\s+(\d+)\s*[:\s]\s*(\d[\d\-,]*)/)
        let bookAndChapter = match.map { "\($0.1) \($0.2)" } ?? typed
        guard let query = BibleEngine.shared.parseReference(bookAndChapter), !query.book.isEmpty else { return nil }
        let numbers = match.map { VerseSelection.verseNumbers(String($0.3)) } ?? [1]
        return (query.book, query.chapter, VerseSelection.text(numbers.isEmpty ? [1] : numbers))
    }

    /// Parses the reference box as you type and loads the chapter when it resolves.
    private func applyReference(_ value: String) {
        guard let typed = Self.parse(value) else { return }
        bookInput = typed.book
        chapterInput = String(typed.chapter)
        verseInput = typed.verses
        loadReference()
    }

    /// "jn 3 16" becomes "John 3:16" once the operator commits it.
    private func canonicalizeReference() {
        referenceInput = "\(bookInput) \(chapterInput):\(verseInput)"
    }

    private func refresh() {
        if keywordText.trimmingCharacters(in: .whitespaces).isEmpty {
            loadReference()
        } else {
            isKeywordResult = true
            verses = BibleEngine.shared.searchScriptures(text: keywordText, translation: selectedTranslation, limit: 100)
            selection = VerseSelection(verses.isEmpty ? [] : [0])
            scrollTarget = verses.first?.id
        }
    }

    /// Loads the whole chapter and selects the typed verse or range.
    private func loadReference() {
        keywordText = ""
        isKeywordResult = false
        let book = BibleEngine.shared.resolveCanonicalBook(bookInput.trimmingCharacters(in: .whitespaces))
        guard !book.isEmpty, let chapter = Int(chapterInput.trimmingCharacters(in: .whitespaces)) else {
            verses = []
            selection = VerseSelection()
            return
        }
        verses = BibleEngine.shared.getVersesForChapter(book: book, chapter: chapter, translation: selectedTranslation)

        let wanted = VerseSelection.verseNumbers(verseInput)
        var found = Set(verses.indices.filter { wanted.contains(verses[$0].verse) })
        // Some translations leave out or number a verse differently: use the next one.
        if found.isEmpty, let next = verses.firstIndex(where: { $0.verse >= wanted.min() ?? 1 }) { found = [next] }
        selection = VerseSelection(found)
        if let first = selection.first {
            scrollTarget = verses[first].id
            cuePreview()
        }
    }

    private func cuePreview() {
        guard !selectedVerses.isEmpty else { return }
        let (verses, start) = passage
        appState.projectScripturePreview(verses, startIndex: start)
    }

    private func takeLive() {
        guard !selectedVerses.isEmpty else { return }
        let (passage, start) = self.passage
        switch sendMode {
        case .fullScreen:
            appState.setLowerThird(false)
            appState.projectScriptureFullScreen(passage, startIndex: start)
        case .lowerThird:
            appState.projectScriptureLowerThird(passage, startIndex: start)
        }
    }
    
    // MARK: Send mode
    
    private var sendModeControls: some View {
        HStack(spacing: 6) {
            Picker("Send as", selection: Binding(get: { sendMode }, set: { appState.applyScriptureSendMode($0) })) {
                ForEach(ScriptureSendMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Choose how Go Live sends scripture — switches live output immediately if a verse is on air")
            
            if sendMode == .lowerThird {
                Button(action: { isStyleOpen.toggle() }) {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(.themed)
                .help("Lower third position and size")
                .popover(isPresented: $isStyleOpen, arrowEdge: .top) { lowerThirdStylePopover }
                
                if appState.isLowerThirdOnAir {
                    Button("Remove") { appState.setLowerThird(false) }
                        .buttonStyle(.themed)
                        .help("Take the lower third off air (Esc)")
                }
            }
        }
    }
    
    private var lowerThirdStylePopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lower third")
                .font(.system(size: 13, weight: .semibold))
            
            styleRow("Position") {
                Picker("", selection: $themes.lowerThird.position) {
                    ForEach(LowerThirdStyle.Position.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 160)
            }
            styleRow("Size") {
                Picker("", selection: $themes.lowerThird.size) {
                    ForEach(LowerThirdStyle.Size.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
            }
            styleRow("Background") {
                Slider(value: $themes.lowerThird.opacity, in: 0.3...1).frame(width: 160)
            }
            Toggle("Show reference and translation", isOn: $themes.lowerThird.showsReference)
                .toggleStyle(.checkbox)
            
            // Live preview of the current style.
            ZStack {
                LinearGradient(colors: [Color(white: 0.35), Color(white: 0.15)], startPoint: .top, endPoint: .bottom)
                BroadcastLowerThirdView(fusion: previewFusion)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .frame(width: 300)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            
            if appState.isLowerThirdHiddenBySlides {
                Text("Program is showing the slides, so the lower third is hidden. Cut to a camera to see it.")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.overlayAmber)
                    .frame(width: 300, alignment: .leading)
            }
        }
        .font(.system(size: 12))
        .padding(14)
    }
    
    private func styleRow<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label).frame(width: 80, alignment: .leading)
            control()
        }
    }
    
    /// A throwaway engine showing a sample verse, so the style preview never touches what's live.
    private var previewFusion: FusionEngine {
        let engine = FusionEngine()
        let sample = selectedVerses.first.map { [$0] } ?? []
        engine.presentQuickScripture(verses: sample.isEmpty
            ? BibleEngine.shared.fetchVerses(query: ScriptureQuery(book: "John", chapter: 3, startVerse: 16, endVerse: 16))
            : sample)
        return engine
    }

    private func addToSchedule() {
        guard let item = ScheduleItem.scripture(selectedVerses) else { return }
        appState.fusion.addItem(item)
    }
}

// MARK: - Songs

private struct SongsPane: View {
    @ObservedObject var appState: AppState
    @ObservedObject var store: SongStore

    private enum Mode: String, CaseIterable { case library = "Library", online = "Online" }

    @State private var mode: Mode = .library
    @State private var query = ""
    @State private var highlightedId: UUID?

    /// The song whose sections are open — built once so cue/next stay on one item.
    @State private var openSong: Song?
    @State private var openItem: ScheduleItem?
    @State private var openOnlineResult: OnlineSongResult?
    @State private var cuedSection: Int?

    @State private var onlineResults: [OnlineSongResult] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var hasSearched = false

    private var filteredSongs: [Song] {
        SongSearch.find(query, in: store.songs)
    }

    var body: some View {
        VStack(spacing: 0) {
            LibraryHeader {
                HStack(spacing: 6) {
                    ScopeChip(title: mode.rawValue) {
                        ForEach(Mode.allCases, id: \.self) { m in
                            Button(m == .library ? "My Library" : "Search Online (LRCLIB)") { switchMode(m) }
                        }
                    }
                    .help(mode == .library ? "Searching your song library" : "Searching lyrics online")

                    LibraryField(
                        placeholder: mode == .library ? "Find a song — title, author or a line" : "Song title and artist, e.g. It Is Well Spafford",
                        text: $query,
                        onSubmit: submitSearch
                    )

                    if mode == .online {
                        FooterButton(title: isSearching ? "Searching…" : "Search", primary: false, action: submitSearch)
                            .disabled(isSearching || query.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                if let song = openSong {
                    HStack(spacing: 10) {
                        Button(action: closeSong) {
                            Text("← All songs")
                                .font(AetherType.ui(12, .medium))
                                .foregroundColor(BroadcastColors.textSecondary)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Text(song.title)
                            .font(AetherType.content(15, .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                            .lineLimit(1)
                        if !song.author.isEmpty {
                            Text(song.author)
                                .font(AetherType.ui(11))
                                .foregroundColor(BroadcastColors.textMuted)
                                .lineLimit(1)
                        }
                    }
                }
            }

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            Group {
                if let song = openSong {
                    sectionList(song)
                } else if mode == .library {
                    libraryList
                } else {
                    onlineList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            footer
        }
        .onChange(of: query) { _, _ in
            if mode == .library { highlightedId = filteredSongs.first?.id }
        }
    }

    // MARK: Lists

    private var libraryList: some View {
        Group {
            if store.songs.isEmpty {
                LibraryEmptyState(
                    title: "Your library is empty",
                    detail: "Search online to find lyrics. Songs you save stay here for offline use.",
                    actionTitle: "Search Online"
                ) { switchMode(.online) }
            } else if filteredSongs.isEmpty {
                LibraryEmptyState(title: "No songs match “\(query)”", detail: "Try part of the title, the author, or a line from the lyrics.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(filteredSongs) { song in
                            songRow(title: song.title, detail: song.author, count: song.sections.count,
                                    isHighlighted: highlightedId == song.id)
                                .onTapGesture { open(song) }
                                .contextMenu {
                                    Button("Open") { open(song) }
                                    Button("Add to Service") { addToService(song) }
                                    Divider()
                                    Button("Delete from Library", role: .destructive) { store.delete(song) }
                                }
                        }
                    }
                    .padding(8)
                }
            }
        }
    }

    private var onlineList: some View {
        Group {
            if isSearching {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let searchError {
                LibraryEmptyState(title: "Couldn’t search right now", detail: searchError, actionTitle: "Try Again", action: submitSearch)
            } else if onlineResults.isEmpty {
                LibraryEmptyState(
                    title: hasSearched ? "No lyrics found" : "Find a song online",
                    detail: hasSearched ? "Try the song title plus the artist’s name." : "Type a title and press Return. Check your church’s CCLI licence covers projecting it."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(onlineResults) { result in
                            let saved = store.contains(title: result.title, author: result.artist)
                            songRow(title: result.title,
                                    detail: [result.artist, result.album].filter { !$0.isEmpty }.joined(separator: " · "),
                                    count: nil, isHighlighted: false, trailing: saved ? "In library" : nil)
                                .onTapGesture { open(result) }
                        }
                    }
                    .padding(8)
                }
            }
        }
    }

    /// Sections read like verses: label in the margin, lyrics in serif.
    private func sectionList(_ song: Song) -> some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                ForEach(Array(song.sections.enumerated()), id: \.element.id) { index, section in
                    let isCued = cuedSection == index
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(section.label)
                            .font(AetherType.ui(11, .semibold))
                            .foregroundColor(isCued ? BroadcastColors.brass : BroadcastColors.textMuted)
                            .frame(width: 70, alignment: .trailing)
                        Text(section.lyrics)
                            .font(AetherType.content(16))
                            .lineSpacing(4)
                            .foregroundColor(isCued ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 7).fill(isCued ? BroadcastColors.brassSoft : .clear))
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { cue(index); appState.takeCued() }
                    .simultaneousGesture(TapGesture().onEnded { cue(index) })
                }
            }
            .padding(8)
        }
    }

    private func songRow(title: String, detail: String, count: Int?, isHighlighted: Bool, trailing: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AetherType.content(16, isHighlighted ? .semibold : .regular))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail)
                        .font(AetherType.ui(11))
                        .foregroundColor(BroadcastColors.textMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(AetherType.ui(11)).foregroundColor(BroadcastColors.brass)
            }
            if let count {
                Text("\(count) slide\(count == 1 ? "" : "s")")
                    .monospacedDigit()
                    .font(AetherType.ui(11))
                    .foregroundColor(BroadcastColors.textMuted)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 7).fill(isHighlighted ? BroadcastColors.brassSoft : .clear))
        .contentShape(Rectangle())
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        if let song = openSong {
            let sectionName = cuedSection.flatMap { song.sections.indices.contains($0) ? song.sections[$0].label : nil }
            LibraryFooter(label: sectionName.map { "\(song.title) — \($0)" } ?? song.title) {
                if let result = openOnlineResult {
                    FooterButton(title: "Save to Library", primary: false) { save(result, addToService: false) }
                    FooterButton(title: "Save & Add to Service") { save(result, addToService: true) }
                } else {
                    FooterButton(title: "Add to Service") { addToService(song) }
                }
            }
        } else {
            LibraryFooter(
                label: mode == .library ? "\(filteredSongs.count) song\(filteredSongs.count == 1 ? "" : "s")" : "Online lyrics",
                isEmpty: true
            ) {
                Text(mode == .library ? "Click a song to open it · Return opens the first match" : "Lyrics from LRCLIB")
                    .font(AetherType.ui(11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
    }

    // MARK: Actions

    private func switchMode(_ m: Mode) {
        mode = m
        closeSong()
        if m == .online, !query.isEmpty { submitSearch() }
    }

    private func submitSearch() {
        if mode == .library {
            if let first = filteredSongs.first { open(first) }
            return
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, !isSearching else { return }
        isSearching = true
        searchError = nil
        Task {
            do {
                onlineResults = try await LyricsService.search(q)
            } catch {
                onlineResults = []
                searchError = error.localizedDescription
            }
            hasSearched = true
            isSearching = false
        }
    }

    private func open(_ song: Song) {
        highlightedId = song.id
        openSong = song
        openOnlineResult = nil
        openItem = ScheduleItem.song(song)
        cuedSection = nil
        cue(0)
    }

    private func open(_ result: OnlineSongResult) {
        let song = result.makeSong()
        openSong = song
        openOnlineResult = result
        openItem = ScheduleItem.song(song)
        cuedSection = nil
        cue(0)
    }

    private func closeSong() {
        openSong = nil
        openItem = nil
        openOnlineResult = nil
        cuedSection = nil
    }

    /// Puts a section in Preview. Nothing reaches the projector until Go Live.
    private func cue(_ index: Int) {
        guard let item = openItem, item.slides.indices.contains(index) else { return }
        cuedSection = index
        appState.fusion.cueSlide(item: item, slideIndex: index)
    }

    private func save(_ result: OnlineSongResult, addToService add: Bool) {
        let song = store.save(result.makeSong())
        if add { addToService(song) }
        openOnlineResult = nil
        openSong = song
    }

    private func addToService(_ song: Song) {
        appState.fusion.addItem(ScheduleItem.song(song))
        appState.showNotice(OperatorNotice(message: "Added “\(song.title)” to the order of service."))
    }
}

// MARK: - Media

/// Imported images/videos and built-in motion loops, filterable by kind. Click to use as the
/// live item's background; right-click to set a theme default; hover to remove. Drop files to import.
private struct MediaPane: View {
    @ObservedObject var fusion: FusionEngine
    @ObservedObject var media: MediaLibrary
    @ObservedObject var themes: ThemeStore
    @State private var isDropTargeted = false
    @State private var category: Category = .all
    @State private var hoveredId: String?
    @State private var pendingRemoval: MediaItem?
    
    private enum Category: String, CaseIterable {
        case all = "All", videos = "Videos", images = "Images", art = "Art", motion = "Motion"
    }
    
    private static let motionPatterns = SyntheticPatternType.backgrounds
    
    private var visibleItems: [MediaItem] {
        switch category {
        case .all: return media.items
        case .videos: return media.items.filter { $0.kind == .video }
        case .images: return media.items.filter { $0.kind == .image }
        case .art, .motion: return []
        }
    }
    
    private var showsMotion: Bool { category == .all || category == .motion }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibraryHeader {
                HStack(spacing: 12) {
                    TextTabs(tabs: Category.allCases, selection: $category, label: label(for:))
                    Spacer()
                    FooterButton(title: "Import…", primary: false) { media.importWithPanel() }
                        .help("Add your own images or videos as backgrounds")
                }
            }

            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 16) {
                    if category == .all || category == .art {
                        ForEach(Artwork.Design.allCases) { design in
                            let art = currentArt(design)
                            tile(.artwork(art), label: design.title, id: "art-\(design.rawValue)", removable: nil, kind: "Art") {
                                ArtworkView(artwork: art, animated: false)
                            }
                        }
                    }
                    if showsMotion {
                        ForEach(Self.motionPatterns) { pattern in
                            tile(.motion(pattern.rawValue), label: pattern.shortTitle, id: "motion-\(pattern.rawValue)", removable: nil) {
                                MotionBackgroundView(pattern: pattern, animated: false)
                            }
                        }
                    }
                    ForEach(visibleItems) { item in
                        tile(item.background, label: item.name, id: item.id.uuidString, removable: item) {
                            MediaThumbnail(item: item)
                        }
                    }
                }
                .padding(14)
                
                if visibleItems.isEmpty && category != .motion && category != .art {
                    Text(category == .all ? "Drag images or videos here, or click Import, to add your own backgrounds."
                                          : "No \(category.rawValue.lowercased()) yet. Drag files here or click Import.")
                        .font(AetherType.ui(12))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(.bottom, 14)
                }
            }
            .frame(maxHeight: .infinity)

            LibraryFooter(
                label: fusion.activeItem.map { "Background for \($0.title)" } ?? "Nothing live",
                isEmpty: fusion.activeItem == nil
            ) {
                Text(fusion.activeItem == nil ? "Go live with something, then click a background" : "Click to apply · right-click to set a theme default")
                    .font(AetherType.ui(11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.brass, lineWidth: 2)
                .opacity(isDropTargeted ? 1 : 0)
        )
        .dropDestination(for: URL.self) { urls, _ in
            !media.add(urls).isEmpty
        } isTargeted: { isDropTargeted = $0 }
        .confirmationDialog(
            "Remove \"\(pendingRemoval?.name ?? "")\" from the media library?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { item in
            Button("Remove", role: .destructive) { remove(item) }
        } message: { _ in
            Text("The file stays on your Mac. Slides using it will show black until you pick another background.")
        }
    }
    
    private func label(for category: Category) -> String {
        switch category {
        case .all: return "All"
        case .videos: return "Videos (\(media.items.filter { $0.kind == .video }.count))"
        case .images: return "Images (\(media.items.filter { $0.kind == .image }.count))"
        case .art: return "Art"
        case .motion: return "Motion"
        }
    }

    /// The version of a design already in use, so its tile shows that one.
    private func currentArt(_ design: Artwork.Design) -> Artwork {
        for background in [fusion.activeSlide?.background, themes.scripture.background, themes.slides.background] {
            if case .artwork(let art)? = background, art.design == design { return art }
        }
        return Artwork(design)
    }
    
    private func tile<Preview: View>(_ background: SlideBackground, label: String, id: String, removable: MediaItem?, kind: String = "Motion",
                                     @ViewBuilder preview: () -> Preview) -> some View {
        let isCurrent = fusion.activeSlide?.background == background
        return VStack(alignment: .leading, spacing: 7) {
            preview()
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isCurrent ? BroadcastColors.brass : BroadcastColors.borderSubtle, lineWidth: isCurrent ? 2 : 1)
                )
                .overlay(alignment: .topTrailing) {
                    if let item = removable, hoveredId == id {
                        Button(action: { pendingRemoval = item }) {
                            Text("Remove")
                                .font(AetherType.ui(10, .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.7)))
                        }
                        .buttonStyle(.plain)
                        .padding(5)
                        .help("Remove from library")
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(AetherType.content(14, isCurrent ? .semibold : .regular))
                    .foregroundColor(isCurrent ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                let defaults = [
                    themes.scripture.background == background ? "Scripture default" : nil,
                    themes.slides.background == background ? "Songs & slides default" : nil
                ].compactMap { $0 }
                if !defaults.isEmpty {
                    Text(defaults.joined(separator: " · "))
                        .font(AetherType.ui(10, .medium))
                        .foregroundColor(BroadcastColors.brass)
                        .lineLimit(1)
                } else if let item = removable {
                    Text(item.kind == .video ? "Video" : "Image")
                        .font(AetherType.ui(10))
                        .foregroundColor(BroadcastColors.textMuted)
                } else {
                    Text(kind)
                        .font(AetherType.ui(10))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
        }
        .contentShape(Rectangle())
        .onHover { hoveredId = $0 ? id : (hoveredId == id ? nil : hoveredId) }
        .onTapGesture { applyToLiveItem(background) }
        .help(label)
        .contextMenu {
            Button("Use for Live Item") { applyToLiveItem(background) }
                .disabled(fusion.activeItem == nil)
            Divider()
            Button("Set as Scripture Theme Background") { themes.scripture.background = background }
            Button("Set as Songs & Slides Theme Background") { themes.slides.background = background }
            if let item = removable {
                Divider()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                Button("Remove from Library…", role: .destructive) { pendingRemoval = item }
            }
        }
    }
    
    private func remove(_ item: MediaItem) {
        media.remove(item)
        themes.mediaRemoved(item.background)
        pendingRemoval = nil
    }
    
    /// Sets the background on every slide of the live item (and its schedule entry).
    private func applyToLiveItem(_ background: SlideBackground) {
        guard var item = fusion.activeItem else { return }
        for i in item.slides.indices { item.slides[i].background = background }
        if fusion.schedule.contains(where: { $0.id == item.id }) {
            fusion.updateItem(item)
        } else {
            fusion.activeItem = item
            fusion.activeSlide = item.currentSlide
        }
    }
}

/// How the Scriptures panel sends a passage live.
public enum ScriptureSendMode: String, CaseIterable {
    case fullScreen = "Full Screen"
    case lowerThird = "Lower Third"
}

// MARK: - Heard verses

/// Listen, choose what happens to the verses the preacher mentions, and see what's being heard.
/// The last few stay as buttons to go back to; those only ever go to Preview.
struct HeardVersesBar: View {
    @ObservedObject var finder: VerseFinder
    /// Goes to a passage and cues it.
    var open: (HeardPassage) -> Void
    @ObservedObject private var audio = AudioMixerEngine.shared

    /// Listening for captions alone doesn't count.
    private var isOn: Bool { finder.isListening && finder.isFollowing }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    finder.toggleListening()
                } label: {
                    Label(isOn ? "Listening" : "Listen for Verses", systemImage: isOn ? "waveform" : "ear")
                }
                .buttonStyle(.themed(isOn ? .selected : .normal))
                .fixedSize()
                .help(isOn ? "Stop listening" : "Find the verses the preacher mentions. Speech stays on this Mac.")
                Picker("When a verse is mentioned", selection: $finder.mode) {
                    ForEach(VerseFinder.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("When a verse is mentioned:\nSuggest lists it here.\nPreview goes to it, ready in Preview.\nLive also puts it on the screen, if it was named. Quoted verses stop at Preview.")
                Menu {
                    Picker("Microphone", selection: Binding(get: { finder.microphoneUID ?? "" },
                                                            set: { finder.microphoneUID = $0.isEmpty ? nil : $0
                                                                   if finder.isListening { finder.startListening() } })) {
                        Text("Mac's default microphone").tag("")
                        ForEach(audio.inputDevices) { Text($0.name).tag($0.id) }
                    }
                    Toggle("Recognise quoted verses", isOn: $finder.recognisesQuotes)
                    if !finder.suggestions.isEmpty {
                        Divider()
                        Button("Clear Suggestions") { finder.clearSuggestions() }
                    }
                } label: {
                    Text(micName).font(AetherType.ui(12))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Choose the preacher's microphone")
                Spacer(minLength: 0)
            }
            if let problem = finder.problem {
                Text(problem).font(AetherType.ui(12)).foregroundColor(Console.redLine).fixedSize(horizontal: false, vertical: true)
            }
            if isOn {
                Text(finder.caption.isEmpty ? hint : "“…\(finder.caption.replacingOccurrences(of: "\n", with: " "))”")
                    .font(AetherType.ui(12)).foregroundColor(BroadcastColors.textSecondary)
                    .lineLimit(1).truncationMode(.head)
                    .accessibilityLabel(hint)
            }
            if !finder.suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(finder.suggestions) { suggestion in
                            Button {
                                open(suggestion.passage)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(suggestion.passage.source == .quote ? "Quoted" : "Heard")
                                        .font(AetherType.ui(11)).foregroundColor(BroadcastColors.textSecondary)
                                    Text(suggestion.passage.citation).font(AetherType.ui(13, .semibold))
                                }
                            }
                            .buttonStyle(.themed)
                            .help("“…\(suggestion.heard.suffix(80))”\nClick to cue it in Preview.")
                            .contextMenu { Button("Dismiss") { finder.dismiss(suggestion) } }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var hint: String {
        switch finder.mode {
        case .suggest: "Verses the preacher mentions appear here. Click one to put it in Preview."
        case .preview: "Goes to verses the preacher mentions, ready in Preview."
        case .live: "Verses the preacher names go straight on the screen."
        }
    }

    private var micName: String {
        audio.inputDevices.first { $0.id == finder.microphoneUID }?.name ?? "Default microphone"
    }
}
