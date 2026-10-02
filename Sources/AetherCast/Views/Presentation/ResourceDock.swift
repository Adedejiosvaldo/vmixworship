import SwiftUI
import AppKit

/// The library under the presentation decks: Songs, Scriptures and Media.
struct ResourceDock: View {
    @ObservedObject var appState: AppState
    @Binding var selectedTab: PresentationWorkspaceView.ResourceTab

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(PresentationWorkspaceView.ResourceTab.allCases) { tab in
                    Button(action: { selectedTab = tab }) {
                        Label(tab.rawValue, systemImage: tab.icon)
                            .font(.system(size: 12, weight: selectedTab == tab ? .semibold : .regular))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(selectedTab == tab ? BroadcastColors.surfaceBg : Color.clear)
                            .foregroundColor(selectedTab == tab ? .white : BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(BroadcastColors.panelBg)

            Divider().background(BroadcastColors.borderSubtle)

            switch selectedTab {
            case .scriptures: ScripturePane(appState: appState)
            case .songs: SongsPane(appState: appState, store: SongStore.shared)
            case .media: MediaPane(fusion: appState.fusion, media: MediaLibrary.shared, themes: ThemeStore.shared)
            }
        }
        .background(BroadcastColors.canvasBg)
    }
}

// MARK: - Scriptures

/// Fast entry: type a book, Space jumps to chapter, Space again to verse, Return goes live.
/// The whole chapter is listed with the typed verse(s) selected, so the next verse is one click away.
private struct ScripturePane: View {
    @ObservedObject var appState: AppState

    private enum Field: Hashable { case book, chapter, verse, keyword }

    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var bookInput = "Romans"
    @State private var chapterInput = "8"
    @State private var verseInput = "28"
    @State private var keywordText = ""
    @State private var verses: [ScriptureVerse] = []
    @State private var isKeywordResult = false
    /// Indices into `verses`.
    @State private var selection: ClosedRange<Int>?
    @State private var scrollTarget: String?
    @State private var isBrowserOpen = false
    @FocusState private var focusedField: Field?

    var body: some View {
        HStack(spacing: 0) {
            translationSidebar
            Divider().background(BroadcastColors.borderSubtle)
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
                initialChapter: Int(chapterInput) ?? 1
            )
        }
        .onAppear { loadReference() }
    }

    private var translationSidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("TRANSLATION")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
                .padding(.horizontal, 8)
                .padding(.top, 8)
            ForEach(BibleTranslation.allCases) { trans in
                Button(action: {
                    selectedTranslation = trans
                    refresh()
                }) {
                    Text(trans.code)
                        .font(.system(size: 12, weight: selectedTranslation == trans ? .semibold : .regular))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundColor(selectedTranslation == trans ? .white : BroadcastColors.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(selectedTranslation == trans ? BroadcastColors.accent : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 4)
        .frame(width: 110)
        .background(BroadcastColors.panelBg)
    }

    private var inputBar: some View {
        HStack(spacing: 6) {
            stepperField("Book", text: $bookInput, field: .book, width: nil)
                .onSubmit { advance(from: .book) }
            stepperField("Ch", text: $chapterInput, field: .chapter, width: 56)
                .onKeyPress(.delete) {
                    guard chapterInput.isEmpty else { return .ignored }
                    focusedField = .book
                    return .handled
                }
                .onSubmit { advance(from: .chapter) }
            stepperField("Verse", text: $verseInput, field: .verse, width: 76)
                .onKeyPress(.delete) {
                    guard verseInput.isEmpty else { return .ignored }
                    focusedField = .chapter
                    return .handled
                }
                .onSubmit { takeLive() }

            Divider().frame(height: 18)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textSecondary)
                TextField("Search words, e.g. faith hope love", text: $keywordText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundColor(.white)
                    .focused($focusedField, equals: .keyword)
                    .onChange(of: keywordText) { _, _ in refresh() }
                if !keywordText.isEmpty {
                    Button(action: { keywordText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(BroadcastColors.canvasBg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4)
                .stroke(focusedField == .keyword ? BroadcastColors.accent : BroadcastColors.borderMedium, lineWidth: 1))

            Button(action: { isBrowserOpen = true }) {
                Label("Browse", systemImage: "books.vertical")
            }
            .buttonStyle(BroadcastActionButtonStyle())
            .help("Browse all 66 books")
        }
        .padding(6)
        .background(BroadcastColors.surfaceBg)
    }

    private func stepperField(_ placeholder: String, text: Binding<String>, field: Field, width: CGFloat?) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white)
            .focused($focusedField, equals: field)
            .onChange(of: text.wrappedValue) { _, newValue in handleEdit(field, newValue) }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(width: width)
            .frame(minWidth: width == nil ? 120 : nil)
            .background(BroadcastColors.canvasBg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4)
                .stroke(focusedField == field ? BroadcastColors.accent : BroadcastColors.borderMedium, lineWidth: 1))
    }

    @ViewBuilder
    private var verseList: some View {
        if verses.isEmpty {
            VStack(spacing: 4) {
                Text(isKeywordResult ? "No verses contain \"\(keywordText)\"" : "No passage found")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                Text("Check the reference, or use Browse to pick a book and chapter.")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(Array(verses.enumerated()), id: \.element.id) { index, verse in
                            let isSelected = selection?.contains(index) == true
                            HStack(alignment: .top, spacing: 8) {
                                Text(isKeywordResult ? "\(verse.book) \(verse.chapter):\(verse.verse)" : "\(verse.verse)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundColor(isSelected ? .white : BroadcastColors.textSecondary)
                                    .frame(width: isKeywordResult ? 130 : 32, alignment: isKeywordResult ? .leading : .trailing)
                                Text(verse.text)
                                    .font(.system(size: 12))
                                    .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(isSelected ? BroadcastColors.accent : (index % 2 == 1 ? BroadcastColors.surfaceBg.opacity(0.4) : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                selection = index...index
                                takeLive()
                            }
                            .simultaneousGesture(TapGesture().onEnded { select(index) })
                            .id(verse.id)
                        }
                    }
                }
                .onChange(of: scrollTarget) { _, target in
                    if let target { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(selectionLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
            Text("Click to preview · Shift-click for a range · double-click or Return to go live, then → for the next verse")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textMuted)
                .lineLimit(1)
            Spacer()
            Button("Add to Schedule") { addToSchedule() }
                .buttonStyle(BroadcastActionButtonStyle())
                .disabled(selection == nil)
            Button("Go Live") { takeLive() }
                .buttonStyle(BroadcastActionButtonStyle(isDanger: true))
                .disabled(selection == nil)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(BroadcastColors.panelBg)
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
        cuePreview()
    }

    /// Space or ":" typed at the end of Book/Chapter jumps to the next field.
    private func handleEdit(_ field: Field, _ value: String) {
        let typedSeparator = value.last.map { " :".contains($0) } ?? false
        switch field {
        case .book:
            let core = value.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
            // A leading number keeps its space ("1 Corinthians").
            if typedSeparator, !core.isEmpty, !core.allSatisfy(\.isNumber) {
                advance(from: .book)
            }
        case .chapter:
            if typedSeparator { advance(from: .chapter) } else { loadReference() }
        case .verse:
            loadReference()
        case .keyword:
            return
        }
    }

    private func advance(from field: Field) {
        switch field {
        case .book:
            let canonical = BibleEngine.shared.resolveCanonicalBook(bookInput.trimmingCharacters(in: CharacterSet(charactersIn: " :")))
            guard !canonical.isEmpty else { return }
            bookInput = canonical
            focusedField = .chapter
        case .chapter:
            chapterInput = chapterInput.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
            focusedField = .verse
        case .verse, .keyword:
            return
        }
        loadReference()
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
        if isKeywordResult {
            appState.projectScriptureFullScreen(selectedVerses)
        } else {
            appState.projectScriptureFullScreen(verses, startIndex: selection.lowerBound)
        }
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

    private enum Mode: String, CaseIterable { case library = "My Library", online = "Search Online" }

    @State private var mode: Mode = .library
    @State private var filterText = ""
    @State private var selectedSongId: UUID?

    @State private var onlineQuery = ""
    @State private var onlineResults: [OnlineSongResult] = []
    @State private var selectedResultId: Int?
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var hasSearched = false

    private var filteredSongs: [Song] {
        let q = filterText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.songs }
        return store.songs.filter { $0.title.lowercased().contains(q) || $0.author.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Picker("", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)

                if mode == .library {
                    searchField("Filter by title or author", text: $filterText, onSubmit: {})
                } else {
                    searchField("Song title and artist, e.g. Way Maker Sinach", text: $onlineQuery, onSubmit: searchOnline)
                    Button(isSearching ? "Searching…" : "Search") { searchOnline() }
                        .buttonStyle(BroadcastActionButtonStyle())
                        .disabled(isSearching || onlineQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(6)
            .background(BroadcastColors.surfaceBg)

            HStack(spacing: 0) {
                if mode == .library { libraryList } else { onlineList }
                Divider()
                detailPane
                    .frame(width: 340)
            }
        }
    }

    private func searchField(_ placeholder: String, text: Binding<String>, onSubmit: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textSecondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .onSubmit(onSubmit)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(BroadcastColors.canvasBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BroadcastColors.borderMedium, lineWidth: 1))
    }

    private var libraryList: some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                if filteredSongs.isEmpty {
                    Text(store.songs.isEmpty ? "Your library is empty. Use Search Online to find songs." : "No songs match \"\(filterText)\".")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .padding(20)
                }
                ForEach(filteredSongs) { song in
                    row(title: song.title, subtitle: song.author, trailing: "\(song.sections.count) slides",
                        isSelected: selectedSongId == song.id)
                        .onTapGesture(count: 2) { goLive(song) }
                        .simultaneousGesture(TapGesture().onEnded { selectedSongId = song.id })
                        .contextMenu {
                            Button("Add to Schedule") { addToSchedule(song) }
                            Button("Go Live") { goLive(song) }
                            Divider()
                            Button("Delete from Library", role: .destructive) { store.delete(song) }
                        }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var onlineList: some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                if isSearching {
                    ProgressView().padding(20)
                } else if let searchError {
                    Text(searchError)
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .padding(20)
                } else if onlineResults.isEmpty {
                    Text(hasSearched ? "No lyrics found. Try the song title plus the artist's name." : "Search for a song by title. Lyrics you save stay in your library for offline use.")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .padding(20)
                }
                ForEach(onlineResults) { result in
                    let saved = store.contains(title: result.title, author: result.artist)
                    row(title: result.title, subtitle: [result.artist, result.album].filter { !$0.isEmpty }.joined(separator: " · "),
                        trailing: saved ? "In library" : "", isSelected: selectedResultId == result.id)
                        .onTapGesture { selectedResultId = result.id }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func row(title: String, subtitle: String, trailing: String, isSelected: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : BroadcastColors.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(trailing)
                .font(.system(size: 11))
                .foregroundColor(isSelected ? .white.opacity(0.85) : BroadcastColors.textMuted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isSelected ? BroadcastColors.accent : Color.clear)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var detailPane: some View {
        if mode == .library, let song = store.songs.first(where: { $0.id == selectedSongId }) {
            songDetail(song) {
                Button("Add to Schedule") { addToSchedule(song) }
                    .buttonStyle(BroadcastActionButtonStyle())
                Button("Go Live") { goLive(song) }
                    .buttonStyle(BroadcastActionButtonStyle(isDanger: true))
            }
        } else if mode == .online, let result = onlineResults.first(where: { $0.id == selectedResultId }) {
            let song = result.makeSong()
            songDetail(song) {
                Button("Save to Library") { saveOnline(result, addToSchedule: false) }
                    .buttonStyle(BroadcastActionButtonStyle())
                Button("Save & Add to Schedule") { saveOnline(result, addToSchedule: true) }
                    .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.accent, isActive: true))
            }
        } else {
            Text(mode == .library ? "Select a song to see its slides." : "Select a result to preview its lyrics.")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func songDetail<Actions: View>(_ song: Song, @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(song.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
            Text("\(song.author) · \(song.sections.count) slides")
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textSecondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(song.sections) { section in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(section.label)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            Text(section.lyrics)
                                .font(.system(size: 12))
                                .foregroundColor(BroadcastColors.textPrimary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { actions() }
            if mode == .online {
                Text("Lyrics from LRCLIB. Check your church's CCLI licence covers projecting this song.")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textMuted)
            }
        }
        .padding(10)
    }

    private func searchOnline() {
        let query = onlineQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, !isSearching else { return }
        isSearching = true
        searchError = nil
        selectedResultId = nil
        Task {
            do {
                onlineResults = try await LyricsService.search(query)
                selectedResultId = onlineResults.first?.id
            } catch {
                onlineResults = []
                searchError = error.localizedDescription
            }
            hasSearched = true
            isSearching = false
        }
    }

    private func saveOnline(_ result: OnlineSongResult, addToSchedule add: Bool) {
        let song = store.save(result.makeSong())
        if add { addToSchedule(song) }
    }

    private func addToSchedule(_ song: Song) {
        appState.fusion.addItem(ScheduleItem.song(song))
    }

    private func goLive(_ song: Song) {
        let item = ScheduleItem.song(song)
        appState.fusion.addItem(item)
        appState.fusion.goLive()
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
    
    private static let motionPatterns: [SyntheticPatternType] = [.celestialNebula, .deepOceanWaves, .goldenGlory, .royalPurpleAura]
    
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
            HStack(spacing: 10) {
                Picker("", selection: $category) {
                    ForEach(Category.allCases, id: \.self) { cat in
                        Text(label(for: cat)).tag(cat)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 340)
                
                Text(fusion.activeItem == nil
                     ? "Go live with an item to change its background. Right-click to set a theme default."
                     : "Click to use for \"\(fusion.activeItem?.title ?? "")\". Right-click to set a theme default.")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .lineLimit(1)
                Spacer()
                Button(action: { media.importWithPanel() }) {
                    Label("Import…", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(BroadcastActionButtonStyle())
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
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
                .padding(10)
                
                if visibleItems.isEmpty && category != .motion {
                    Text(category == .all ? "Drag images or videos here, or click Import, to add your own backgrounds."
                                          : "No \(category.rawValue.lowercased()) yet. Drag files here or click Import.")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(.bottom, 10)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.accent, lineWidth: 2)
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
        return VStack(alignment: .leading, spacing: 4) {
            preview()
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(alignment: .topLeading) {
                    // Theme badges sit on the thumbnail so they never squeeze the name.
                    VStack(alignment: .leading, spacing: 2) {
                        if themes.scripture.background == background { badge("Scripture theme") }
                        if themes.slides.background == background { badge("Slides theme") }
                    }
                    .padding(4)
                }
                .overlay(alignment: .topTrailing) {
                    if let item = removable, hoveredId == id {
                        Button(action: { pendingRemoval = item }) {
                            Image(systemName: "trash")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(5)
                                .background(Color.black.opacity(0.7))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                        .padding(4)
                        .help("Remove from library")
                    }
                }
            HStack(spacing: 4) {
                if let item = removable {
                    Image(systemName: item.kind == .video ? "film" : "photo")
                        .font(.system(size: 10))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(4)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4)
            .stroke(isCurrent ? BroadcastColors.accent : BroadcastColors.borderSubtle, lineWidth: isCurrent ? 2 : 1))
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
    
    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(BroadcastColors.accent)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .foregroundColor(.white)
            .fixedSize()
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
