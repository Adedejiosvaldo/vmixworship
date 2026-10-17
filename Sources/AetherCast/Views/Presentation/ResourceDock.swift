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

    private enum Field: Hashable { case book, chapter, verse, keyword }

    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var bookInput = "Genesis"
    @State private var chapterInput = "1"
    @State private var verseInput = "1"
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
                initialChapter: Int(chapterInput) ?? 1,
                initialVerse: Int(verseInput) ?? 1
            )
        }
        .onAppear { loadReference() }
    }

    private var translationSidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("TRANSLATION")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(BroadcastColors.textMuted)
                .padding(.horizontal, 8)
                .padding(.top, 8)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(BibleTranslation.allCases) { trans in
                        translationButton(trans: trans)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(width: 150)
        .background(BroadcastColors.panelBg)
    }
    
    private func translationButton(trans: BibleTranslation) -> some View {
        let isSelected = selectedTranslation == trans
        return Button(action: {
            selectedTranslation = trans
            refresh()
        }) {
            HStack(spacing: 6) {
                Text(trans.code)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isSelected ? .white : BroadcastColors.textSecondary)
                
                Text(trans.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isSelected ? Color.white.opacity(0.85) : BroadcastColors.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isSelected ? BroadcastColors.accent : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.accent.opacity(0.8) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.broadcastPress(scale: 0.97))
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

            Divider().frame(height: 18).background(BroadcastColors.borderMedium)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
                TextField("Search words e.g. faith hope love", text: $keywordText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundColor(.white)
                    .focused($focusedField, equals: .keyword)
                    .onChange(of: keywordText) { _, _ in refresh() }
                if !keywordText.isEmpty {
                    Button(action: { keywordText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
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
                HStack(spacing: 4) {
                    Image(systemName: "books.vertical.fill")
                        .font(.system(size: 12))
                    Text("Browse")
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .buttonStyle(BroadcastActionButtonStyle())
            .help("Browse all 66 books of the Bible")
        }
        .padding(6)
        .background(BroadcastColors.surfaceBg)
    }

    private func stepperField(_ placeholder: String, text: Binding<String>, field: Field, width: CGFloat?) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .bold))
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
                    LazyVStack(spacing: 2) {
                        ForEach(Array(verses.enumerated()), id: \.element.id) { index, verse in
                            let isSelected = selection?.contains(index) == true
                            HStack(alignment: .center, spacing: 10) {
                                // Verse Index Chip Badge
                                Text(isKeywordResult ? "\(verse.book) \(verse.chapter):\(verse.verse)" : "\(verse.verse)")
                                    .monospacedDigit()
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(isSelected ? .white : BroadcastColors.textSecondary)
                                    .padding(.horizontal, isKeywordResult ? 6 : 5)
                                    .padding(.vertical, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 3.5)
                                            .fill(isSelected ? BroadcastColors.accent : Color.white.opacity(0.06))
                                    )
                                    .frame(minWidth: isKeywordResult ? 120 : 32, alignment: .center)
                                
                                // Scripture Verse Body Text with Comfortable Line Height
                                Text(verse.text)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                    .lineSpacing(4)
                                    .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                
                                // Quick-Action Buttons (ProPresenter / EasyWorship 1-Click Workflow)
                                HStack(spacing: 4) {
                                    // Cue to Preview (Emerald)
                                    Button(action: {
                                        select(index)
                                    }) {
                                        Text("CUE")
                                            .font(.system(size: 12, weight: .semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3.5)
                                            .background(
                                                RoundedRectangle(cornerRadius: 3)
                                                    .fill(isSelected ? BroadcastColors.previewGreen : Color.white.opacity(0.06))
                                            )
                                            .foregroundColor(isSelected ? .white : BroadcastColors.previewGreen)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 3)
                                                    .stroke(BroadcastColors.previewGreen.opacity(0.6), lineWidth: 0.8)
                                            )
                                    }
                                    .buttonStyle(.broadcastPress(scale: 0.94))
                                    .help("Cue verse on Preview monitor")
                                    
                                    // Send to Program Live (Crimson)
                                    Button(action: {
                                        selection = index...index
                                        takeLive()
                                    }) {
                                        HStack(spacing: 2.5) {
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 12))
                                            Text("LIVE")
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 3)
                                                .fill(BroadcastColors.programRed)
                                        )
                                        .foregroundColor(.white)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3)
                                                .stroke(Color.white.opacity(0.3), lineWidth: 0.8)
                                        )
                                    }
                                    .buttonStyle(.broadcastPress(scale: 0.94))
                                    .help("Send verse directly to Sanctuary live screen")
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(isSelected ? BroadcastColors.accent.opacity(0.25) : (index % 2 == 1 ? BroadcastColors.surfaceBg.opacity(0.35) : Color.clear))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(isSelected ? BroadcastColors.accent : Color.clear, lineWidth: 1)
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
                    .padding(4)
                }
                .onChange(of: scrollTarget) { _, target in
                    if let target { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle()
                    .fill(selection != nil ? BroadcastColors.accent : BroadcastColors.textMuted)
                    .frame(width: 5, height: 5)
                Text(selectionLabel)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            
            Text("• Click verse to preview · Double-click or Return to take Live · → for next verse")
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textMuted)
                .lineLimit(1)
            
            Spacer()
            
            Button("Add to Schedule") { addToSchedule() }
                .buttonStyle(BroadcastActionButtonStyle())
                .disabled(selection == nil)
            
            sendModeControls
            
            Button(action: { takeLive() }) {
                HStack(spacing: 4) {
                    Image(systemName: sendMode == .lowerThird ? "rectangle.bottomthird.inset.filled" : "play.fill")
                        .font(.system(size: 12))
                    Text(sendMode == .lowerThird ? "Lower Third" : "Go Live")
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .buttonStyle(BroadcastActionButtonStyle(isDanger: true))
            .disabled(selection == nil)
            .help(sendMode == .lowerThird
                  ? "Show over the camera on Program (Return). → steps to the next verse."
                  : "Show full screen on the projector and slides input (Return)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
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
            Picker("", selection: $sendMode) {
                ForEach(ScriptureSendMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 200)
            .help("Choose how Go Live sends scripture")
            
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
                .font(.system(size: 12))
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
            Image(systemName: "music.note")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(isSelected ? .white : BroadcastColors.accent)
                .frame(width: 20, height: 20)
                .background(isSelected ? Color.white.opacity(0.2) : BroadcastColors.canvasBg)
                .clipShape(RoundedRectangle(cornerRadius: 3.5))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                    .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : BroadcastColors.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(trailing)
                .monospacedDigit()
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? .white.opacity(0.85) : BroadcastColors.textMuted)
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 2.5))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isSelected ? BroadcastColors.accent.opacity(0.3) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isSelected ? BroadcastColors.accent : Color.clear, lineWidth: 1)
        )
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
            VStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 26))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(mode == .library ? "Select a song to preview lyrics" : "Select a search result to preview")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func sectionBadge(for label: String) -> some View {
        let lower = label.lowercased()
        let (bg, border, text): (Color, Color, Color) = {
            if lower.contains("chorus") {
                return (Color(red: 0.35, green: 0.18, blue: 0.05), Color(red: 0.95, green: 0.55, blue: 0.15), Color(red: 1.0, green: 0.85, blue: 0.55))
            } else if lower.contains("verse") {
                return (Color(red: 0.08, green: 0.22, blue: 0.45), Color(red: 0.25, green: 0.60, blue: 0.98), Color(red: 0.60, green: 0.85, blue: 1.0))
            } else if lower.contains("bridge") {
                return (Color(red: 0.28, green: 0.12, blue: 0.40), Color(red: 0.70, green: 0.35, blue: 0.95), Color(red: 0.85, green: 0.70, blue: 1.0))
            } else if lower.contains("tag") || lower.contains("outro") || lower.contains("intro") {
                return (Color(red: 0.35, green: 0.10, blue: 0.20), Color(red: 0.85, green: 0.30, blue: 0.50), Color(red: 1.0, green: 0.70, blue: 0.80))
            } else {
                return (Color(white: 0.15), Color(white: 0.35), Color(white: 0.85))
            }
        }()

        return Text(label.uppercased())
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(text)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(border.opacity(0.8), lineWidth: 0.6)
            )
    }

    private func songDetail<Actions: View>(_ song: Song, @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header Info
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(.white)
                    Text("\(song.author) • \(song.sections.count) slides")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                Spacer()
            }
            .padding(.bottom, 2)

            // Section Cards with 1-Click CUE and LIVE
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(song.sections.enumerated()), id: \.element.id) { secIdx, section in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                sectionBadge(for: section.label)
                                Text(section.lyrics)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineSpacing(3)
                                    .foregroundColor(BroadcastColors.textPrimary)
                            }
                            Spacer()
                            HStack(spacing: 3.5) {
                                Button(action: {
                                    let item = ScheduleItem.song(song)
                                    appState.fusion.cueSlide(item: item, slideIndex: secIdx)
                                }) {
                                    Text("CUE")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 3)
                                        .background(BroadcastColors.canvasBg)
                                        .foregroundColor(BroadcastColors.previewGreen)
                                        .clipShape(RoundedRectangle(cornerRadius: 2.5))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 2.5)
                                                .stroke(BroadcastColors.previewGreen.opacity(0.7), lineWidth: 0.7)
                                        )
                                }
                                .buttonStyle(.broadcastPress(scale: 0.94))
                                .help("Cue this section to Preview monitor")

                                Button(action: {
                                    let item = ScheduleItem.song(song)
                                    appState.fusion.cueSlide(item: item, slideIndex: secIdx)
                                    appState.fusion.goLive()
                                }) {
                                    HStack(spacing: 2) {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 12))
                                        Text("LIVE")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 3)
                                    .background(BroadcastColors.programRed)
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 2.5))
                                }
                                .buttonStyle(.broadcastPress(scale: 0.94))
                                .help("Send this section directly to Sanctuary Live screen")
                            }
                        }
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(secIdx % 2 == 1 ? BroadcastColors.surfaceBg.opacity(0.4) : Color.white.opacity(0.02))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 0.8)
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack { actions() }

            if mode == .online {
                Text("Lyrics from LRCLIB. Check your church's CCLI licence covers projecting this song.")
                    .font(.system(size: 12))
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
                    .font(.system(size: 12))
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
                        .font(.system(size: 12))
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
                                .font(.system(size: 12, weight: .semibold))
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
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                Text(label)
                    .font(.system(size: 12, weight: .medium))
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
            .font(.system(size: 12, weight: .semibold))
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

/// How the Scriptures panel sends a passage live.
enum ScriptureSendMode: String, CaseIterable {
    case fullScreen = "Full Screen"
    case lowerThird = "Lower Third"
}
