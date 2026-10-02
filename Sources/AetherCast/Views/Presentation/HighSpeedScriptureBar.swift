import SwiftUI

public struct HighSpeedScriptureBar: View {
    @ObservedObject public var appState: AppState
    
    // Quick Stepper linked states
    @State private var bookInput: String = "Genesis"
    @State private var chapterInput: String = "9"
    @State private var verseInput: String = "1"
    
    // Omni search fallback
    @State private var omniQueryText: String = "Genesis 9:1"
    @State private var useOmniSearch: Bool = false
    
    // Bible translation & active query results
    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var previewVerses: [ScriptureVerse] = []
    @State private var searchResults: [ScriptureVerse] = []
    @State private var isSearching: Bool = false
    @State private var isBibleBrowserOpen: Bool = false
    
    // Focus management for high-speed EasyWorship keyboard entry
    @FocusState private var focusedField: StepperField?
    
    public enum StepperField: Hashable {
        case book
        case chapter
        case verse
        case omni
    }
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    private var isScriptureLive: Bool {
        appState.fusion.activeItem?.type == .scripture && !appState.fusion.isBlackout
    }
    
    private var resolvedBookBadge: String? {
        let trimmed = bookInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let canonical = BibleEngine.shared.resolveCanonicalBook(trimmed)
        if !canonical.isEmpty {
            return canonical
        }
        return nil
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. HEADER TOOLBAR
            headerSection
            
            // 2. INPUT WORKSPACE: High-Speed Linked Stepper OR Omni-Bar
            if !useOmniSearch {
                quickStepperSection
            } else {
                omniSearchSection
            }
            
            // 3. INSTANT TEST CHIPS
            quickReferenceChips
            
            // 4. LIVE SCRIPTURE PREVIEW & BROADCAST ACTIONS CARD
            if !previewVerses.isEmpty {
                liveScripturePreviewCard
            } else if !searchResults.isEmpty {
                multiSearchResultsList
            } else if !omniQueryText.isEmpty && !isSearching {
                noResultsCard
            }
        }
        .padding(12)
        .studioCard()
        .sheet(isPresented: $isBibleBrowserOpen) {
            BibleBrowserSheet(appState: appState)
        }
        .onAppear {
            updateFromStepper()
        }
    }
    
    // MARK: - 1. Header Section
    private var headerSection: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "book.pages.fill")
                    .foregroundColor(BroadcastColors.cueCyan)
                    .font(.system(size: 13))
                
                Text("SCRIPTURE ENGINE")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
            }
            
            // Mode Switcher: Stepper vs Omni
            HStack(spacing: 2) {
                Button(action: {
                    useOmniSearch = false
                    focusedField = .book
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8))
                        Text("STEPPER (gen 9 1)")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(!useOmniSearch ? BroadcastColors.surfaceBg : Color.clear)
                    .foregroundColor(!useOmniSearch ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    useOmniSearch = true
                    focusedField = .omni
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 8))
                        Text("SEARCH / TEXT")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(useOmniSearch ? BroadcastColors.surfaceBg : Color.clear)
                    .foregroundColor(useOmniSearch ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
            }
            .padding(2)
            .background(BroadcastColors.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            
            Spacer()
            
            // Full 66-Book Visual Navigator Trigger
            Button(action: {
                isBibleBrowserOpen = true
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "books.vertical.fill")
                    Text("Browse 66 Books")
                }
                .font(.system(size: 9, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(BroadcastColors.cardBg)
                .foregroundColor(BroadcastColors.cueCyan)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.cueCyan.opacity(0.7), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help("Open interactive 3-column Bible Navigator (Old & New Testament)")
            
            // Translation Segmented Picker
            Picker("Translation", selection: $selectedTranslation) {
                ForEach(BibleTranslation.allCases) { trans in
                    Text(trans.code).tag(trans)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 175)
            .onChange(of: selectedTranslation) { _, _ in
                if useOmniSearch {
                    performOmniSearch()
                } else {
                    updateFromStepper()
                }
            }
        }
    }
    
    // MARK: - 2. Quick Stepper Section (EasyWorship Spacebar-Advancing Mode)
    private var quickStepperSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                // FIELD 1: BOOK
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("1. BOOK")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .foregroundColor(focusedField == .book ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                        Spacer()
                        if let resolved = resolvedBookBadge, resolved.lowercased() != bookInput.lowercased() {
                            Text("→ \(resolved)")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.previewGreen)
                        }
                    }
                    
                    HStack(spacing: 4) {
                        Image(systemName: "character.cursor.ibeam")
                            .font(.system(size: 9))
                            .foregroundColor(BroadcastColors.textMuted)
                        
                        TextField("gen, exo, rom...", text: $bookInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .focused($focusedField, equals: .book)
                            .onKeyPress(.space) {
                                advanceFromBook()
                                return .handled
                            }
                            .onKeyPress(.tab) {
                                advanceFromBook()
                                return .handled
                            }
                            .onKeyPress(.return) {
                                advanceFromBook()
                                return .handled
                            }
                            .onChange(of: bookInput) { _, newValue in
                                if newValue.contains(" ") || newValue.contains(":") {
                                    advanceFromBook()
                                }
                            }
                            .onSubmit {
                                advanceFromBook()
                            }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(focusedField == .book ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(focusedField == .book ? BroadcastColors.cueCyan : BroadcastColors.borderMedium, lineWidth: 1.5)
                    )
                }
                .frame(maxWidth: .infinity)
                
                // FIELD 2: CHAPTER
                VStack(alignment: .leading, spacing: 2) {
                    Text("2. CHAPTER")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundColor(focusedField == .chapter ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                    
                    HStack(spacing: 4) {
                        Image(systemName: "number")
                            .font(.system(size: 9))
                            .foregroundColor(BroadcastColors.textMuted)
                        
                        TextField("9", text: $chapterInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .focused($focusedField, equals: .chapter)
                            .onKeyPress(.space) {
                                advanceFromChapter()
                                return .handled
                            }
                            .onKeyPress(.tab) {
                                advanceFromChapter()
                                return .handled
                            }
                            .onKeyPress(.return) {
                                advanceFromChapter()
                                return .handled
                            }
                            .onKeyPress(.delete) {
                                if chapterInput.isEmpty {
                                    focusedField = .book
                                    return .handled
                                }
                                return .ignored
                            }
                            .onChange(of: chapterInput) { _, newValue in
                                if newValue.contains(" ") || newValue.contains(":") {
                                    advanceFromChapter()
                                } else {
                                    updateFromStepper()
                                }
                            }
                            .onSubmit {
                                advanceFromChapter()
                            }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(focusedField == .chapter ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(focusedField == .chapter ? BroadcastColors.cueCyan : BroadcastColors.borderMedium, lineWidth: 1.5)
                    )
                }
                .frame(width: 90)
                
                // FIELD 3: VERSE / RANGE
                VStack(alignment: .leading, spacing: 2) {
                    Text("3. VERSE")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundColor(focusedField == .verse ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                    
                    HStack(spacing: 4) {
                        Image(systemName: "text.quote")
                            .font(.system(size: 9))
                            .foregroundColor(BroadcastColors.textMuted)
                        
                        TextField("1 or 1-5", text: $verseInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .focused($focusedField, equals: .verse)
                            .onKeyPress(.delete) {
                                if verseInput.isEmpty {
                                    focusedField = .chapter
                                    return .handled
                                }
                                return .ignored
                            }
                            .onKeyPress(.return) {
                                if !previewVerses.isEmpty {
                                    appState.projectScriptureFullScreen(previewVerses)
                                    return .handled
                                }
                                return .ignored
                            }
                            .onChange(of: verseInput) { _, _ in
                                updateFromStepper()
                            }
                            .onSubmit {
                                if !previewVerses.isEmpty {
                                    appState.projectScriptureFullScreen(previewVerses)
                                }
                            }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(focusedField == .verse ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(focusedField == .verse ? BroadcastColors.cueCyan : BroadcastColors.borderMedium, lineWidth: 1.5)
                    )
                }
                .frame(width: 100)
                
                // Clear / Reset Button
                Button(action: {
                    bookInput = ""
                    chapterInput = "1"
                    verseInput = "1"
                    previewVerses = []
                    focusedField = .book
                }) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .padding(9)
                        .background(BroadcastColors.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help("Reset scripture fields (ESC)")
            }
            
            // Shortcut Help Footnote
            HStack(spacing: 12) {
                HStack(spacing: 3) {
                    Text("SPACE")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(BroadcastColors.surfaceBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                    Text("auto-resolves 'gen' → Genesis & jumps to Chapter/Verse")
                        .font(.system(size: 9))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                
                HStack(spacing: 3) {
                    Text("RETURN")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(BroadcastColors.programRed.opacity(0.8))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                    Text("Go Live Full")
                        .font(.system(size: 9))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
        }
    }
    
    // MARK: - 3. Omni Search Section (Single text field)
    private var omniSearchSection: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(BroadcastColors.textMuted)
                
                TextField("Reference or keyword (e.g. 'gen 9:1', 'rom 8:28', 'faith hope love')", text: $omniQueryText)
                    .textFieldStyle(.plain)
                    .foregroundColor(.white)
                    .font(.system(size: 11, weight: .medium))
                    .focused($focusedField, equals: .omni)
                    .onChange(of: omniQueryText) { _, newVal in
                        handleOmniAutoExpand(newVal)
                    }
                    .onSubmit {
                        performOmniSearch()
                    }
                
                if !omniQueryText.isEmpty {
                    Button(action: {
                        omniQueryText = ""
                        searchResults = []
                        previewVerses = []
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
                performOmniSearch()
            }) {
                HStack(spacing: 4) {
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
    }
    
    // MARK: - 4. Quick Reference Test Chips
    private var quickReferenceChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach([
                    "Gen 1:1",
                    "Gen 9:1",
                    "John 3:16",
                    "Psalm 23",
                    "Rom 8:28-31",
                    "Prov 3:5-6",
                    "Isaiah 40:31",
                    "Phil 4:13",
                    "1 Cor 13:4-8",
                    "Matt 6:9-13",
                    "Psalm 91:1-2",
                    "Heb 11:1"
                ], id: \.self) { chip in
                    Button(action: {
                        applyReferenceChip(chip)
                    }) {
                        Text(chip)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(isChipActive(chip) ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                            .foregroundColor(isChipActive(chip) ? .white : BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(isChipActive(chip) ? BroadcastColors.cueCyan : BroadcastColors.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }
    
    // MARK: - 5. Live Scripture Preview & Broadcast Actions Card
    private var liveScripturePreviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            let first = previewVerses.first!
            let last = previewVerses.last!
            let passageTitle = first.book == last.book && first.chapter == last.chapter ?
                "\(first.book) \(first.chapter):\(first.verse)\(first.verse != last.verse ? "-\(last.verse)" : "")" :
                "\(previewVerses.count) Verses"
            
            // Header Bar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isScriptureLive ? BroadcastColors.programRed : BroadcastColors.previewGreen)
                        .frame(width: 7, height: 7)
                    
                    Text("\(passageTitle) (\(selectedTranslation.code))")
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                    
                    if isScriptureLive {
                        Text("ON AIR")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(BroadcastColors.programRed)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                }
                
                Spacer()
                
                // Next / Prev slide stepping when live on air
                if isScriptureLive {
                    HStack(spacing: 3) {
                        Button(action: { appState.fusion.previousSlide() }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 9, weight: .bold))
                                .padding(3)
                                .background(BroadcastColors.cardBg)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Previous Verse")
                        
                        Button(action: { appState.fusion.nextSlide() }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .padding(3)
                                .background(BroadcastColors.cardBg)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Next Verse")
                        
                        Button(action: {
                            appState.fusion.isTextCleared.toggle()
                        }) {
                            Text(appState.fusion.isTextCleared ? "SHOW" : "HIDE")
                                .font(.system(size: 7, weight: .black, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(BroadcastColors.cardBg)
                                .foregroundColor(appState.fusion.isTextCleared ? BroadcastColors.cueCyan : BroadcastColors.textMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(BroadcastColors.panelBg)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Verse Text Viewer
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(previewVerses) { verse in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(verse.verse)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.cueCyan)
                                .frame(width: 22, alignment: .trailing)
                            
                            Text(verse.text)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundColor(BroadcastColors.textPrimary)
                                .lineSpacing(3)
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 140)
            .background(BroadcastColors.surfaceBg)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
            )
            
            // Action Triggers Bar (Preview, Full Live, Lower Third, Schedule)
            HStack(spacing: 8) {
                // 1. Send to Preview
                Button(action: {
                    appState.projectScripturePreview(previewVerses)
                }) {
                    HStack(spacing: 4) {
                        Circle().fill(BroadcastColors.previewGreen).frame(width: 5, height: 5)
                        Text("PREVIEW")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.previewGreen.opacity(0.2))
                    .foregroundColor(BroadcastColors.previewGreen)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.previewGreen.opacity(0.8), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("Send scripture to Standby Preview monitor (Space)")
                
                // 2. Take Live Full Screen
                Button(action: {
                    appState.projectScriptureFullScreen(previewVerses)
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "play.tv.fill")
                            .font(.system(size: 8))
                        Text("TAKE LIVE (FULL)")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.programRed)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                .help("Project verse full screen on Sanctuary displays (Return)")
                
                // 3. Arm Lower Third DSK
                Button(action: {
                    appState.projectScriptureLowerThird(previewVerses)
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "rectangle.bottomthird.inset.filled")
                            .font(.system(size: 8))
                        Text("LOWER THIRD (DSK)")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.overlayAmber)
                    .foregroundColor(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                .help("Arm Lower Third overlay on Program (Shift+Return)")
                
                Spacer()
                
                // 4. Add to Schedule
                Button(action: {
                    addVersesToSchedule(previewVerses)
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 8))
                        Text("+ SCHEDULE")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("Add passage to service schedule (Cmd+Return)")
            }
        }
        .padding(8)
        .background(BroadcastColors.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
        )
    }
    
    // MARK: - 6. Search Results List (Concordance search)
    private var multiSearchResultsList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(searchResults.count) Concordance Results for \"\(omniQueryText)\"")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.cueCyan)
                Spacer()
            }
            
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(searchResults) { verse in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verse.referenceDisplay)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(BroadcastColors.cueCyan)
                                
                                Text(verse.text)
                                    .font(.system(size: 11))
                                    .foregroundColor(BroadcastColors.textPrimary)
                            }
                            
                            Spacer()
                            
                            HStack(spacing: 3) {
                                Button(action: {
                                    appState.projectScriptureLowerThird(verse)
                                }) {
                                    Text("LOWER THIRD")
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(BroadcastColors.overlayAmber)
                                        .foregroundColor(.black)
                                        .clipShape(RoundedRectangle(cornerRadius: 2))
                                }
                                .buttonStyle(.plain)
                                
                                Button(action: {
                                    appState.projectScriptureFullScreen(verse)
                                }) {
                                    Text("LIVE")
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(BroadcastColors.programRed)
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 2))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(6)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
            }
            .frame(maxHeight: 180)
        }
    }
    
    private var noResultsCard: some View {
        Text("No scriptures found for \"\(omniQueryText)\" in \(selectedTranslation.code). Click 'Browse 66 Books' to navigate.")
            .font(.system(size: 10))
            .foregroundColor(BroadcastColors.textMuted)
            .padding(8)
    }
    
    // MARK: - Actions & Auto-Advancing Mechanics
    
    private func advanceFromBook() {
        let cleaned = bookInput.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
        if cleaned.isEmpty { return }
        
        let canonical = BibleEngine.shared.resolveCanonicalBook(cleaned)
        bookInput = canonical
        focusedField = .chapter
        updateFromStepper()
    }
    
    private func advanceFromChapter() {
        let cleaned = chapterInput.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
        if cleaned.isEmpty { return }
        
        chapterInput = cleaned
        focusedField = .verse
        updateFromStepper()
    }
    
    private func updateFromStepper() {
        let bookClean = bookInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if bookClean.isEmpty { return }
        
        let canonicalBook = BibleEngine.shared.resolveCanonicalBook(bookClean)
        let chapter = Int(chapterInput.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 1
        
        var startVerse = 1
        var endVerse = 1
        
        let verseClean = verseInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if verseClean.contains("-") {
            let parts = verseClean.components(separatedBy: "-")
            startVerse = Int(parts.first?.trimmingCharacters(in: .whitespaces) ?? "") ?? 1
            endVerse = Int(parts.last?.trimmingCharacters(in: .whitespaces) ?? "") ?? startVerse
        } else if let single = Int(verseClean) {
            startVerse = single
            endVerse = single
        } else if verseClean.isEmpty {
            startVerse = 1
            endVerse = 999
        }
        
        let query = ScriptureQuery(
            book: canonicalBook,
            chapter: chapter,
            startVerse: startVerse,
            endVerse: endVerse,
            translation: selectedTranslation
        )
        
        let results = BibleEngine.shared.fetchVerses(query: query)
        if !results.isEmpty {
            self.previewVerses = results
            self.searchResults = []
        }
    }
    
    private func handleOmniAutoExpand(_ input: String) {
        // Spacebar auto-expansion for single line input:
        // E.g. "gen " -> "Genesis ", "1cor " -> "1 Corinthians "
        if input.hasSuffix(" ") {
            let words = input.components(separatedBy: " ").filter { !$0.isEmpty }
            if words.count == 1 {
                let firstWord = words[0].lowercased()
                let canonical = BibleEngine.shared.resolveCanonicalBook(firstWord)
                if canonical.lowercased() != firstWord && BibleEngine.shared.isCanonicalBook(canonical) {
                    omniQueryText = "\(canonical) "
                    return
                }
            }
        }
    }
    
    private func performOmniSearch() {
        let q = omniQueryText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            previewVerses = []
            searchResults = []
            return
        }
        
        isSearching = true
        if let query = BibleEngine.shared.parseReference(q, translation: selectedTranslation) {
            let res = BibleEngine.shared.fetchVerses(query: query)
            if !res.isEmpty {
                self.previewVerses = res
                self.searchResults = []
                self.isSearching = false
                return
            }
        }
        
        self.searchResults = BibleEngine.shared.searchScriptures(text: q, translation: selectedTranslation)
        self.previewVerses = []
        self.isSearching = false
    }
    
    private func applyReferenceChip(_ chip: String) {
        if let query = BibleEngine.shared.parseReference(chip, translation: selectedTranslation) {
            bookInput = query.book
            chapterInput = "\(query.chapter)"
            verseInput = query.startVerse == query.endVerse ? "\(query.startVerse)" : "\(query.startVerse)-\(query.endVerse)"
            omniQueryText = chip
            let verses = BibleEngine.shared.fetchVerses(query: query)
            self.previewVerses = verses
            self.searchResults = []
        }
    }
    
    private func isChipActive(_ chip: String) -> Bool {
        guard let first = previewVerses.first else { return false }
        return chip.lowercased().contains(first.book.lowercased()) && chip.contains("\(first.chapter)")
    }
    
    private func addVersesToSchedule(_ verses: [ScriptureVerse]) {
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
