import SwiftUI

public struct BibleBrowserSheet: View {
    @ObservedObject public var appState: AppState
    @Environment(\.dismiss) private var dismiss
    
    // Translation selection
    @State private var selectedTranslation: BibleTranslation = .kjv
    
    // Testament selection: "ALL", "OT", "NT"
    @State private var selectedTestament: String = "ALL"
    @State private var bookSearchText: String = ""
    
    // Navigation selection
    @State private var selectedBook: BibleBook
    @State private var selectedChapter: Int = 1
    @State private var startVerse: Int = 1
    @State private var endVerse: Int = 1
    
    // Loaded verses for selected chapter
    @State private var chapterVerses: [ScriptureVerse] = []
    
    // Optional callback when adding to schedule
    public var onAddToSchedule: (([ScriptureVerse]) -> Void)?
    
    public init(appState: AppState, initialBook: String = "John", initialChapter: Int = 3, initialVerse: Int = 16, onAddToSchedule: (([ScriptureVerse]) -> Void)? = nil) {
        self.appState = appState
        self.onAddToSchedule = onAddToSchedule
        
        let allBooks = BibleEngine.shared.books
        let match = allBooks.first(where: { $0.name.lowercased() == initialBook.lowercased() }) ?? allBooks.first(where: { $0.name == "John" }) ?? allBooks[0]
        self._selectedBook = State(initialValue: match)
        self._selectedChapter = State(initialValue: initialChapter)
        self._startVerse = State(initialValue: initialVerse)
        self._endVerse = State(initialValue: initialVerse)
    }
    
    private var filteredBooks: [BibleBook] {
        let books = BibleEngine.shared.books
        return books.filter { book in
            let matchesTestament = selectedTestament == "ALL" || book.testament == selectedTestament
            let matchesSearch = bookSearchText.isEmpty || book.name.localizedCaseInsensitiveContains(bookSearchText)
            return matchesTestament && matchesSearch
        }
    }
    
    private var selectedVerses: [ScriptureVerse] {
        chapterVerses.filter { $0.verse >= min(startVerse, endVerse) && $0.verse <= max(startVerse, endVerse) }
    }
    
    private var passageCitation: String {
        let s = min(startVerse, endVerse)
        let e = max(startVerse, endVerse)
        if s == e {
            return "\(selectedBook.name) \(selectedChapter):\(s) (\(selectedTranslation.code))"
        } else {
            return "\(selectedBook.name) \(selectedChapter):\(s)-\(e) (\(selectedTranslation.code))"
        }
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "book.pages.fill")
                        .font(.system(size: 14))
                        .foregroundColor(BroadcastColors.cueCyan)
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text("HOLY BIBLE BROWSER & PASSAGE PLANNER")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        Text("Instant offline scripture navigation & multi-verse presentation across 66 books")
                            .font(.system(size: 9))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                }
                
                Spacer()
                
                // Translation Selector
                Picker("Translation", selection: $selectedTranslation) {
                    ForEach(BibleTranslation.allCases) { trans in
                        Text(trans.code).tag(trans)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
                .onChange(of: selectedTranslation) { _, _ in
                    loadChapterVerses()
                }
                
                Button("Done") {
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(BroadcastColors.cardBg)
                .foregroundColor(BroadcastColors.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(BroadcastColors.surfaceBg)
            
            Divider().background(BroadcastColors.borderMedium)
            
            // 3-Column Studio Explorer Layout
            HStack(spacing: 0) {
                // COLUMN 1: BOOKS SELECTOR
                VStack(alignment: .leading, spacing: 6) {
                    // Filter: Search + Testament tabs
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10))
                            .foregroundColor(BroadcastColors.textMuted)
                        TextField("Search Book...", text: $bookSearchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 10))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    
                    HStack(spacing: 2) {
                        TestamentTabPill(title: "All (66)", isSelected: selectedTestament == "ALL") { selectedTestament = "ALL" }
                        TestamentTabPill(title: "OT (39)", isSelected: selectedTestament == "OT") { selectedTestament = "OT" }
                        TestamentTabPill(title: "NT (27)", isSelected: selectedTestament == "NT") { selectedTestament = "NT" }
                    }
                    
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(filteredBooks) { book in
                                Button(action: {
                                    selectedBook = book
                                    selectedChapter = 1
                                    startVerse = 1
                                    endVerse = 1
                                    loadChapterVerses()
                                }) {
                                    HStack {
                                        Text(book.name)
                                            .font(.system(size: 11, weight: selectedBook.id == book.id ? .bold : .medium))
                                            .foregroundColor(selectedBook.id == book.id ? .white : BroadcastColors.textSecondary)
                                        Spacer()
                                        Text(book.testament)
                                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(book.testament == "NT" ? BroadcastColors.cueCyan.opacity(0.2) : Color.white.opacity(0.1))
                                            .foregroundColor(book.testament == "NT" ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                                            .clipShape(RoundedRectangle(cornerRadius: 2))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(selectedBook.id == book.id ? BroadcastColors.cardHover : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3)
                                            .stroke(selectedBook.id == book.id ? BroadcastColors.borderBright : Color.clear, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .frame(width: 190)
                .padding(8)
                .background(BroadcastColors.panelBg)
                
                Divider().background(BroadcastColors.borderSubtle)
                
                // COLUMN 2: CHAPTER SELECTOR
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("CHAPTER")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                        Spacer()
                        Text("\(selectedBook.totalChapters) Ch")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                    
                    let chapterColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
                    
                    ScrollView {
                        LazyVGrid(columns: chapterColumns, spacing: 4) {
                            ForEach(1...max(1, selectedBook.totalChapters), id: \.self) { ch in
                                Button(action: {
                                    selectedChapter = ch
                                    startVerse = 1
                                    endVerse = 1
                                    loadChapterVerses()
                                }) {
                                    Text("\(ch)")
                                        .font(.system(size: 11, weight: selectedChapter == ch ? .bold : .medium, design: .monospaced))
                                        .frame(maxWidth: .infinity, minHeight: 28)
                                        .background(selectedChapter == ch ? BroadcastColors.surfaceBg : BroadcastColors.cardBg)
                                        .foregroundColor(selectedChapter == ch ? BroadcastColors.cueCyan : BroadcastColors.textSecondary)
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3)
                                                .stroke(selectedChapter == ch ? BroadcastColors.cueCyan : BroadcastColors.borderSubtle, lineWidth: selectedChapter == ch ? 1.5 : 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .frame(width: 130)
                .padding(8)
                .background(BroadcastColors.canvasBg)
                
                Divider().background(BroadcastColors.borderSubtle)
                
                // COLUMN 3: VERSES & PASSAGE COMPOSER
                VStack(alignment: .leading, spacing: 8) {
                    // Passage Header & Range Controls
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(selectedBook.name.uppercased()) \(selectedChapter)")
                                .font(.system(size: 13, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                            Text("\(chapterVerses.count) Verses Total")
                                .font(.system(size: 9))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        
                        Spacer()
                        
                        // Range selection controls
                        HStack(spacing: 5) {
                            Text("Verses:")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(BroadcastColors.textSecondary)
                            
                            Picker("From", selection: $startVerse) {
                                ForEach(1...max(1, chapterVerses.count), id: \.self) { v in
                                    Text("v.\(v)").tag(v)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(width: 65)
                            
                            Text("to")
                                .font(.system(size: 10))
                                .foregroundColor(BroadcastColors.textMuted)
                            
                            Picker("To", selection: $endVerse) {
                                ForEach(1...max(1, chapterVerses.count), id: \.self) { v in
                                    Text("v.\(v)").tag(v)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(width: 65)
                            
                            Button("All") {
                                startVerse = 1
                                endVerse = max(1, chapterVerses.count)
                            }
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(BroadcastColors.cardBg)
                            .foregroundColor(BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 4)
                    
                    Divider().background(BroadcastColors.borderSubtle)
                    
                    // Verses List with click-to-select
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(chapterVerses) { v in
                                let isSelected = v.verse >= min(startVerse, endVerse) && v.verse <= max(startVerse, endVerse)
                                
                                Button(action: {
                                    startVerse = v.verse
                                    endVerse = v.verse
                                }) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("\(v.verse)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .frame(width: 24, height: 20)
                                            .background(isSelected ? BroadcastColors.cueCyan : Color.black.opacity(0.4))
                                            .foregroundColor(isSelected ? .black : BroadcastColors.textMuted)
                                            .clipShape(RoundedRectangle(cornerRadius: 2))
                                        
                                        Text(v.text)
                                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                            .foregroundColor(isSelected ? .white : BroadcastColors.textSecondary)
                                            .multilineTextAlignment(.leading)
                                            .lineSpacing(2)
                                        
                                        Spacer()
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3)
                                            .stroke(isSelected ? BroadcastColors.cueCyan.opacity(0.8) : Color.clear, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: .infinity)
                    
                    Divider().background(BroadcastColors.borderMedium)
                    
                    // BOTTOM ACTION BAR: Citation & Live Broadcast Triggers
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Circle().fill(BroadcastColors.cueCyan).frame(width: 5, height: 5)
                                Text(passageCitation)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                            
                            Text("\(selectedVerses.count) Verse\(selectedVerses.count > 1 ? "s" : "") Armed")
                                .font(.system(size: 9))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        
                        Spacer()
                        
                        // 1. Lower Third Overlay (DSK 1)
                        Button(action: {
                            guard !selectedVerses.isEmpty else { return }
                            appState.projectScriptureLowerThird(selectedVerses)
                            dismiss()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "rectangle.bottomhalf.filled")
                                Text("LOWER THIRD")
                            }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.overlayAmber.opacity(0.9))
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                        .help("Project Scripture citation and text as a broadcast lower-third over live video")
                        
                        // 2. Full Screen Sanctuary Live
                        Button(action: {
                            guard !selectedVerses.isEmpty else { return }
                            appState.projectScriptureFullScreen(selectedVerses)
                            dismiss()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "play.tv.fill")
                                Text("GO LIVE (FULL)")
                            }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.programRed)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                        .help("Project full-screen scripture reading to Sanctuary screens & Program stream")
                        
                        // 3. Add to Service Schedule
                        Button(action: {
                            guard !selectedVerses.isEmpty else { return }
                            if let customCallback = onAddToSchedule {
                                customCallback(selectedVerses)
                            } else {
                                addPassageToSchedule(selectedVerses)
                            }
                            dismiss()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                Text("+ SCHEDULE")
                            }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.cardHover)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(BroadcastColors.borderBright, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Add scripture passage into the active Order of Service")
                    }
                    .padding(.top, 4)
                }
                .padding(10)
                .background(BroadcastColors.canvasBg)
            }
        }
        .frame(width: 820, height: 560)
        .background(BroadcastColors.canvasBg)
        .onAppear {
            loadChapterVerses()
        }
    }
    
    private func loadChapterVerses() {
        let verses = BibleEngine.shared.getVersesForChapter(
            book: selectedBook.name,
            chapter: selectedChapter,
            translation: selectedTranslation
        )
        self.chapterVerses = verses
        if startVerse > verses.count {
            startVerse = 1
        }
        if endVerse > verses.count {
            endVerse = max(1, verses.count)
        }
    }
    
    private func addPassageToSchedule(_ verses: [ScriptureVerse]) {
        guard !verses.isEmpty else { return }
        let first = verses[0]
        let citation = verses.count == 1 ?
            "\(first.book) \(first.chapter):\(first.verse)" :
            "\(first.book) \(first.chapter):\(first.verse)-\(verses.last!.verse)"
        
        let slides = verses.map { v in
            PresentationSlide(
                title: "\(v.book) \(v.chapter):\(v.verse)",
                bodyText: v.text,
                headerText: "\(v.book.uppercased()) \(v.chapter):\(v.verse)",
                footerText: "\(v.translation.code) • Holy Bible",
                backgroundMotionIndex: 2
            )
        }
        
        let item = ScheduleItem(
            title: citation,
            subtitle: "\(verses.count) Verse\(verses.count > 1 ? "s" : "") (\(first.translation.code))",
            type: .scripture,
            slides: slides
        )
        appState.fusion.schedule.append(item)
        appState.fusion.selectedScheduleItemId = item.id
    }
}

public struct TestamentTabPill: View {
    public var title: String
    public var isSelected: Bool
    public var action: () -> Void
    
    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: isSelected ? .bold : .medium))
                .frame(maxWidth: .infinity, minHeight: 20)
                .background(isSelected ? BroadcastColors.surfaceBg : Color.clear)
                .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
                .clipShape(RoundedRectangle(cornerRadius: 2))
        }
        .buttonStyle(.plain)
    }
}
