import SwiftUI
import AppKit

/// The library under the presentation decks: Songs, Scriptures and Media.
struct ResourceDock: View {
    @ObservedObject var appState: AppState
    @Binding var selectedTab: PresentationWorkspaceView.ResourceTab

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                ForEach(PresentationWorkspaceView.ResourceTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button(action: { selectedTab = tab }) {
                        HStack(spacing: 6) {
                            AetherIcon(tab.glyph, size: 13)
                            Text(tab.rawValue)
                                .font(AetherType.ui(13, isSelected ? .semibold : .regular))
                        }
                        .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                        .frame(height: 38)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(isSelected ? BroadcastColors.brass : Color.clear)
                                .frame(height: 2)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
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

    private enum Field: Hashable { case reference, keyword }

    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var bookInput = "Genesis"
    @State private var chapterInput = "1"
    @State private var verseInput = "1"
    /// The single reference box: "Genesis 1:1", "jn 3 16", "1 cor 13:4-7".
    @State private var referenceInput = "Genesis 1:1"
    @State private var keywordText = ""
    @State private var verses: [ScriptureVerse] = []
    @State private var isKeywordResult = false
    /// Indices into `verses`.
    @State private var selection: ClosedRange<Int>?
    @State private var scrollTarget: String?
    @State private var isBrowserOpen = false
    @State private var isStyleOpen = false
    /// How Go Live sends scripture: full-screen slides, or a lower third over Program.
    @AppStorage("scriptureSendMode") private var sendMode: ScriptureSendMode = .fullScreen
    @ObservedObject private var themes = ThemeStore.shared
    @FocusState private var focusedField: Field?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                inputBar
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
        .onAppear { loadReference() }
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

                TextField("Reference — e.g. John 3:16 or jn 3 16", text: $referenceInput)
                    .textFieldStyle(.plain)
                    .font(AetherType.content(16, .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .focused($focusedField, equals: .reference)
                    .onChange(of: referenceInput) { _, value in
                        if let completed = Self.completeReference(value), completed != value {
                            referenceInput = completed
                            return
                        }
                        applyReference(value)
                    }
                    .onSubmit {
                        canonicalizeReference()
                        takeLive()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.canvasBg))
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .stroke(focusedField == .reference ? BroadcastColors.brass.opacity(0.6) : BroadcastColors.borderSubtle, lineWidth: 1))
                    .help("Type a reference and it loads as you type. Return puts it live.")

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
                    .focused($focusedField, equals: .keyword)
                    .onChange(of: keywordText) { _, _ in refresh() }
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
                .stroke(focusedField == .keyword ? BroadcastColors.brass.opacity(0.6) : BroadcastColors.borderSubtle, lineWidth: 1))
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
                            let isSelected = selection?.contains(index) == true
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
                                selection = index...index
                                takeLive()
                            }
                            .simultaneousGesture(TapGesture().onEnded { select(index) })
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
                Text(selectionLabel)
                    .font(AetherType.content(14, .semibold))
                    .foregroundColor(selection != nil ? BroadcastColors.textPrimary : BroadcastColors.textMuted)

                Spacer(minLength: 8)

                sendModeControls

                Button(action: { addToSchedule() }) {
                    Text("Add to Service")
                        .fixedSize()
                        .font(AetherType.ui(12, .medium))
                        .foregroundColor(selection != nil ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.cardBg))
                }
                .buttonStyle(.broadcastPress)
                .disabled(selection == nil)
                .help("Add the selected verses to the order of service")
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(BroadcastColors.panelBg)
        }
    }

    private var selectedVerses: [ScriptureVerse] {
        guard let selection else { return [] }
        return Array(verses[selection.clamped(to: 0...(verses.count - 1))])
    }

    private var selectionLabel: String {
        guard let first = selectedVerses.first, let last = selectedVerses.last else { return "No verse selected" }
        if first.id == last.id { return "\(first.book) \(first.chapter):\(first.verse)" }
        return "\(first.book) \(first.chapter):\(first.verse)-\(last.verse)"
    }

    // MARK: Actions

    private func select(_ index: Int) {
        if NSEvent.modifierFlags.contains(.shift), let current = selection {
            selection = min(current.lowerBound, index)...max(current.upperBound, index)
        } else {
            selection = index...index
        }
        if !isKeywordResult, focusedField != .reference, let first = selectedVerses.first, let last = selectedVerses.last {
            referenceInput = first.verse == last.verse
                ? "\(first.book) \(first.chapter):\(first.verse)"
                : "\(first.book) \(first.chapter):\(first.verse)-\(last.verse)"
        }
        cuePreview()
    }

    /// Space completes as you type: "gen " → "Genesis ", "Genesis 1 " → "Genesis 1:".
    /// Returns the completed text, or nil when nothing should change.
    static func completeReference(_ value: String) -> String? {
        guard value.hasSuffix(" ") else { return nil }
        let core = value.trimmingCharacters(in: .whitespaces)
        // Book only, e.g. "gen", "1 cor", "song of"
        if core.range(of: #"^([1-3]\s*)?[A-Za-z]+(\s+[A-Za-z]+)*$"#, options: .regularExpression) != nil {
            let book = BibleEngine.shared.resolveCanonicalBook(core)
            guard !book.isEmpty else { return nil }
            return book + " "
        }
        // Book + chapter, e.g. "Genesis 1"
        if core.range(of: #"^([1-3]\s*)?[A-Za-z]+(\s+[A-Za-z]+)*\s+\d+$"#, options: .regularExpression) != nil {
            return core + ":"
        }
        return nil
    }

    /// Parses the reference box as you type and loads the chapter when it resolves.
    private func applyReference(_ value: String) {
        guard let q = BibleEngine.shared.parseReference(value, translation: selectedTranslation),
              !q.book.isEmpty else { return }
        bookInput = q.book
        chapterInput = String(q.chapter)
        let explicitVerse = value.range(of: #"\d+\s*[:\s]\s*\d+"#, options: .regularExpression) != nil
        if !explicitVerse {
            verseInput = "1"
        } else if q.endVerse > q.startVerse && q.endVerse < 999 {
            verseInput = "\(q.startVerse)-\(q.endVerse)"
        } else {
            verseInput = String(q.startVerse)
        }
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
            selection = verses.isEmpty ? nil : 0...0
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
            selection = nil
            return
        }
        verses = BibleEngine.shared.getVersesForChapter(book: book, chapter: chapter, translation: selectedTranslation)

        let typed = verseInput.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        let start = typed.first ?? 1
        let end = typed.count > 1 ? typed[1] : start
        if let lower = verses.firstIndex(where: { $0.verse >= start }) {
            let upper = verses.lastIndex(where: { $0.verse <= max(start, end) }) ?? lower
            selection = lower...max(lower, upper)
            scrollTarget = verses[lower].id
            cuePreview()
        } else {
            selection = nil
        }
    }

    private func cuePreview() {
        guard let selection else { return }
        if isKeywordResult {
            appState.projectScripturePreview(selectedVerses)
        } else {
            appState.projectScripturePreview(verses, startIndex: selection.lowerBound)
        }
    }

    /// A chapter goes live from the selected verse so → continues through the chapter;
    /// search results go live as just the selected verses.
    private func takeLive() {
        guard let selection, !verses.isEmpty else { return }
        // A chapter goes live from the selected verse so → continues through it;
        // search results go live as just the selected verses.
        let passage = isKeywordResult ? selectedVerses : verses
        let start = isKeywordResult ? 0 : selection.lowerBound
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
            HStack(spacing: 2) {
                ForEach(ScriptureSendMode.allCases, id: \.self) { mode in
                    let isSelected = sendMode == mode
                    Button(action: { appState.applyScriptureSendMode(mode) }) {
                        Text(mode.rawValue)
                            .fixedSize()
                            .font(.system(size: 11, weight: isSelected ? .medium : .regular))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(isSelected ? BroadcastColors.cardBg : Color.clear)
                            )
                            .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(isSelected ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(BroadcastColors.canvasBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            .help("Choose how Go Live sends scripture — switches live output immediately if a verse is on air")
            
            if sendMode == .lowerThird {
                Button(action: { isStyleOpen.toggle() }) {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(BroadcastActionButtonStyle())
                .help("Lower third position and size")
                .popover(isPresented: $isStyleOpen, arrowEdge: .top) { lowerThirdStylePopover }
                
                if appState.isLowerThirdOnAir {
                    Button("Remove") { appState.setLowerThird(false) }
                        .buttonStyle(BroadcastActionButtonStyle())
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
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.songs }
        return store.songs.filter {
            $0.title.lowercased().contains(q) || $0.author.lowercased().contains(q)
                || $0.sections.contains { $0.lyrics.lowercased().contains(q) }
        }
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
                        placeholder: mode == .library ? "Find a song — title, author or a line" : "Song title and artist, e.g. Way Maker Sinach",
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
        case all = "All", videos = "Videos", images = "Images", motion = "Motion"
    }
    
    private static let motionPatterns = SyntheticPatternType.backgrounds
    
    private var visibleItems: [MediaItem] {
        switch category {
        case .all: return media.items
        case .videos: return media.items.filter { $0.kind == .video }
        case .images: return media.items.filter { $0.kind == .image }
        case .motion: return []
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
                
                if visibleItems.isEmpty && category != .motion {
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
        case .motion: return "Motion"
        }
    }
    
    private func tile<Preview: View>(_ background: SlideBackground, label: String, id: String, removable: MediaItem?,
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
                    Text("Motion")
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
