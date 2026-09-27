import SwiftUI

public struct ScriptureQuickBar: View {
    @ObservedObject public var appState: AppState
    
    @State private var queryText: String = "John 3:16"
    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var searchResults: [ScriptureVerse] = []
    @State private var isBibleBrowserOpen: Bool = false
    @State private var isSearching: Bool = false
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    private var isScriptureLive: Bool {
        appState.fusion.activeItem?.type == .scripture && !appState.fusion.isBlackout
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header Bar
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "book.pages.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("SCRIPTURE ENGINE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                
                // Live On-Air Scripture Indicator & Quick Controls
                if isScriptureLive, let item = appState.fusion.activeItem {
                    HStack(spacing: 4) {
                        Circle().fill(BroadcastColors.programRed).frame(width: 5, height: 5)
                        Text("ON AIR: \(item.title)")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                        
                        // Prev / Next Verse Step Buttons
                        Button(action: { appState.fusion.previousSlide() }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 8, weight: .bold))
                                .padding(2)
                                .background(BroadcastColors.cardBg)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Previous Verse")
                        
                        Button(action: { appState.fusion.nextSlide() }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                                .padding(2)
                                .background(BroadcastColors.cardBg)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Next Verse")
                        
                        // Clear Text / Take Off Air
                        Button(action: {
                            appState.fusion.isTextCleared.toggle()
                        }) {
                            Text(appState.fusion.isTextCleared ? "SHOW" : "HIDE")
                                .font(.system(size: 7, weight: .black, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(BroadcastColors.cardBg)
                                .foregroundColor(appState.fusion.isTextCleared ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                        .buttonStyle(.plain)
                        .help("Hide/Show scripture text on air")
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.programRed, lineWidth: 1)
                    )
                }
                
                Spacer()
                
                // Browse Books Dialog Trigger
                Button(action: {
                    isBibleBrowserOpen = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "books.vertical.fill")
                        Text("Browse Books")
                    }
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.cueCyan)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.cueCyan.opacity(0.8), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("Open interactive Bible Book, Chapter, and Verse Browser")
                
                // Translation Picker
                Picker("Translation", selection: $selectedTranslation) {
                    ForEach(BibleTranslation.allCases) { trans in
                        Text(trans.code).tag(trans)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
                .onChange(of: selectedTranslation) { _, _ in
                    performSearch()
                }
            }
            .padding(.horizontal, 4)
            
            // Search Input & Action
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    TextField("Enter reference or keywords (e.g. 'John 3:16', 'Rom 8:28-31', 'Psalm 23', 'faith hope love')", text: $queryText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .font(.system(size: 11))
                        .onSubmit {
                            performSearch()
                        }
                    
                    if !queryText.isEmpty {
                        Button(action: {
                            queryText = ""
                            searchResults = []
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                
                Button(action: {
                    performSearch()
                }) {
                    HStack(spacing: 3) {
                        if isSearching {
                            ProgressView()
                                .scaleEffect(0.6)
                                .frame(width: 12, height: 12)
                        }
                        Text("Search")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            
            // Quick Scripture Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach([
                        "John 3:16",
                        "Psalm 23",
                        "Romans 8:28-31",
                        "Proverbs 3:5-6",
                        "Isaiah 40:31",
                        "Phil 4:13",
                        "1 Cor 13:4-8",
                        "Matt 6:9-13",
                        "Psalm 91:1-2",
                        "Hebrews 11:1",
                        "Genesis 1:1-3"
                    ], id: \.self) { ref in
                        Button(action: {
                            queryText = ref
                            performSearch()
                        }) {
                            Text(ref)
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(queryText == ref ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                                .foregroundColor(queryText == ref ? .white : BroadcastColors.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(queryText == ref ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
            
            // Search Results Pane
            if !searchResults.isEmpty {
                VStack(spacing: 6) {
                    // Multi-verse master passage toolbar (if > 1 verse found)
                    if searchResults.count > 1 {
                        HStack {
                            let first = searchResults.first!
                            let last = searchResults.last!
                            let passageTitle = first.book == last.book && first.chapter == last.chapter ?
                                "\(first.book) \(first.chapter):\(first.verse)-\(last.verse)" :
                                "\(searchResults.count) Verses Matching"
                            
                            HStack(spacing: 5) {
                                Circle().fill(BroadcastColors.cueCyan).frame(width: 5, height: 5)
                                Text("\(passageTitle) (\(selectedTranslation.code))")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                            
                            Spacer()
                            
                            // Project All to Lower Third
                            Button(action: {
                                appState.projectScriptureLowerThird(searchResults)
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: "rectangle.bottomhalf.filled")
                                    Text("ALL ON DSK")
                                }
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(BroadcastColors.overlayAmber.opacity(0.85))
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                            .buttonStyle(.plain)
                            
                            // Project All to Full Screen
                            Button(action: {
                                appState.projectScriptureFullScreen(searchResults)
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: "play.tv.fill")
                                    Text("ALL LIVE (FULL)")
                                }
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(BroadcastColors.programRed)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                            .buttonStyle(.plain)
                            
                            // Add All to Schedule
                            Button(action: {
                                addPassageToSchedule(searchResults)
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: "plus.circle.fill")
                                    Text("+ SCHEDULE")
                                }
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(BroadcastColors.cardHover)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BroadcastColors.panelBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    
                    // Individual verse rows
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(searchResults) { verse in
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verse.referenceDisplay)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(BroadcastColors.cueCyan)
                                        
                                        Text(verse.text)
                                            .font(.system(size: 11, weight: .regular))
                                            .foregroundColor(BroadcastColors.textPrimary)
                                            .lineSpacing(2)
                                    }
                                    
                                    Spacer()
                                    
                                    HStack(spacing: 3) {
                                        // Lower Third
                                        Button(action: {
                                            appState.projectScriptureLowerThird(verse)
                                        }) {
                                            Text("LOWER THIRD")
                                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(BroadcastColors.overlayAmber.opacity(0.85))
                                                .foregroundColor(.black)
                                                .clipShape(RoundedRectangle(cornerRadius: 2))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Arm scripture lower third overlay")
                                        
                                        // Full Screen
                                        Button(action: {
                                            appState.projectScriptureFullScreen(verse)
                                        }) {
                                            Text("FULL SCREEN")
                                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(BroadcastColors.programRed)
                                                .foregroundColor(.white)
                                                .clipShape(RoundedRectangle(cornerRadius: 2))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Project verse full screen on Sanctuary displays")
                                        
                                        // Add to schedule
                                        Button(action: {
                                            addPassageToSchedule([verse])
                                        }) {
                                            Image(systemName: "plus")
                                                .font(.system(size: 8, weight: .bold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 3)
                                                .background(BroadcastColors.cardBg)
                                                .foregroundColor(BroadcastColors.textSecondary)
                                                .clipShape(RoundedRectangle(cornerRadius: 2))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Add verse to Service Schedule")
                                    }
                                }
                                .padding(8)
                                .background(BroadcastColors.surfaceBg)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                            }
                        }
                        .padding(.vertical, 1)
                    }
                    .frame(maxHeight: 220)
                }
            } else if !queryText.isEmpty && !isSearching {
                Text("No verses found for \"\(queryText)\" in \(selectedTranslation.code). Click 'Browse Books' to explore all 66 books.")
                    .font(.system(size: 10))
                    .foregroundColor(BroadcastColors.textMuted)
                    .padding(6)
            }
        }
        .padding(10)
        .studioCard()
        .sheet(isPresented: $isBibleBrowserOpen) {
            BibleBrowserSheet(appState: appState)
        }
        .onAppear {
            performSearch()
        }
    }
    
    private func performSearch() {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            searchResults = []
            return
        }
        
        isSearching = true
        if let query = BibleEngine.shared.parseReference(q, translation: selectedTranslation) {
            let res = BibleEngine.shared.fetchVerses(query: query)
            if !res.isEmpty {
                self.searchResults = res
                self.isSearching = false
                return
            }
        }
        
        self.searchResults = BibleEngine.shared.searchScriptures(text: q, translation: selectedTranslation)
        self.isSearching = false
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
