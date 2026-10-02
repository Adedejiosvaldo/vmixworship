import SwiftUI

public struct ScripturesWorkspaceView: View {
    @ObservedObject public var appState: AppState
    
    @State private var selectedTestament: String = "ALL" // "ALL", "OT", "NT"
    @State private var bookSearchFilter: String = ""
    @State private var selectedBook: BibleBook = BibleBook(id: 1, name: "Genesis", testament: "OT", totalChapters: 50)
    @State private var selectedChapter: Int = 1
    @State private var selectedVerseIndex: Int = 1
    @State private var chapterVerses: [ScriptureVerse] = []
    @State private var selectedTranslation: BibleTranslation = .kjv
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    private var filteredBooks: [BibleBook] {
        let all = BibleEngine.shared.books
        let byTestament = selectedTestament == "ALL" ? all : all.filter { $0.testament == selectedTestament }
        if bookSearchFilter.isEmpty {
            return byTestament
        }
        return byTestament.filter { $0.name.localizedCaseInsensitiveContains(bookSearchFilter) }
    }
    
    public var body: some View {
        VStack(spacing: 8) {
            // 1. TOP QUICK STEPPER & INPUT HUD
            HighSpeedScriptureBar(appState: appState)
            
            // 2. MAIN SPLIT WORKSPACE
            HStack(alignment: .top, spacing: 10) {
                // LEFT: 3-Column Bible Navigator (Book -> Chapter -> Verse List)
                HStack(spacing: 6) {
                    // Column A: Books List
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("BOOKS (\(filteredBooks.count))")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textMuted)
                            Spacer()
                            Picker("Testament", selection: $selectedTestament) {
                                Text("All").tag("ALL")
                                Text("OT").tag("OT")
                                Text("NT").tag("NT")
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 100)
                        }
                        
                        // Book filter field
                        HStack(spacing: 4) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 9))
                                .foregroundColor(BroadcastColors.textMuted)
                            TextField("Filter books...", text: $bookSearchFilter)
                                .textFieldStyle(.plain)
                                .font(.system(size: 10))
                                .foregroundColor(.white)
                        }
                        .padding(4)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                        
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(filteredBooks) { book in
                                    Button(action: {
                                        selectedBook = book
                                        selectedChapter = 1
                                        selectedVerseIndex = 1
                                        loadVerses()
                                    }) {
                                        HStack {
                                            Text(book.name)
                                                .font(.system(size: 11, weight: selectedBook.id == book.id ? .bold : .regular))
                                                .foregroundColor(selectedBook.id == book.id ? .white : BroadcastColors.textPrimary)
                                            Spacer()
                                            Text("\(book.totalChapters) ch")
                                                .font(.system(size: 9, design: .monospaced))
                                                .foregroundColor(BroadcastColors.textMuted)
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(selectedBook.id == book.id ? BroadcastColors.cardHover : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3)
                                                .stroke(selectedBook.id == book.id ? BroadcastColors.cueCyan : Color.clear, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(width: 170)
                    .padding(8)
                    .studioCard()
                    
                    // Column B: Chapters Grid
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(selectedBook.name.uppercased()) CHAPTERS")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.cueCyan)
                                .lineLimit(1)
                            Spacer()
                        }
                        
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 28), spacing: 4)], spacing: 4) {
                                ForEach(1...max(1, selectedBook.totalChapters), id: \.self) { ch in
                                    Button(action: {
                                        selectedChapter = ch
                                        selectedVerseIndex = 1
                                        loadVerses()
                                    }) {
                                        Text("\(ch)")
                                            .font(.system(size: 10, weight: selectedChapter == ch ? .bold : .medium, design: .monospaced))
                                            .frame(width: 28, height: 28)
                                            .background(selectedChapter == ch ? BroadcastColors.cueCyan : BroadcastColors.surfaceBg)
                                            .foregroundColor(selectedChapter == ch ? .black : BroadcastColors.textPrimary)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 3)
                                                    .stroke(selectedChapter == ch ? BroadcastColors.cueCyan : BroadcastColors.borderSubtle, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(width: 140)
                    .padding(8)
                    .studioCard()
                    
                    // Column C: Chapter Verses Text Reader
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(selectedBook.name) \(selectedChapter)")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                            
                            Spacer()
                            
                            // Take Whole Chapter Live
                            Button(action: {
                                if !chapterVerses.isEmpty {
                                    appState.projectScriptureFullScreen(chapterVerses)
                                }
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: "play.tv.fill")
                                    Text("LIVE ALL")
                                }
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(BroadcastColors.programRed)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                            .buttonStyle(.plain)
                            
                            // Lower Third All
                            Button(action: {
                                if !chapterVerses.isEmpty {
                                    appState.projectScriptureLowerThird(chapterVerses)
                                }
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: "rectangle.bottomhalf.filled")
                                    Text("DSK ALL")
                                }
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(BroadcastColors.overlayAmber)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 2) {
                                    ForEach(chapterVerses) { verse in
                                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                                            Text("\(verse.verse)")
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .foregroundColor(selectedVerseIndex == verse.verse ? .white : BroadcastColors.textMuted)
                                                .frame(width: 24, alignment: .trailing)
                                            
                                            Text(verse.text)
                                                .font(.system(size: 12))
                                                .foregroundColor(selectedVerseIndex == verse.verse ? .white : BroadcastColors.textPrimary)
                                                .lineSpacing(2)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        .id(verse.verse)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 6)
                                        .background(selectedVerseIndex == verse.verse ? BroadcastColors.cardHover : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3)
                                                .stroke(selectedVerseIndex == verse.verse ? BroadcastColors.borderBright : Color.clear, lineWidth: 1)
                                        )
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            selectedVerseIndex = verse.verse
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        
                        // Single Clean Master Broadcast Action Bar for Selected Verse
                        if let activeVerse = chapterVerses.first(where: { $0.verse == selectedVerseIndex }) {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(selectedBook.name) \(selectedChapter):\(activeVerse.verse)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(.white)
                                }
                                
                                Spacer()
                                
                                Button(action: {
                                    appState.projectScripturePreview(activeVerse)
                                }) {
                                    HStack(spacing: 4) {
                                        Circle().fill(BroadcastColors.previewGreen).frame(width: 5, height: 5)
                                        Text("PREVIEW")
                                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(BroadcastColors.cardBg)
                                    .foregroundColor(BroadcastColors.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 2))
                                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .help("Send verse to Standby Preview")
                                
                                Button(action: {
                                    appState.projectScriptureLowerThird(activeVerse)
                                }) {
                                    HStack(spacing: 4) {
                                        Circle().fill(BroadcastColors.overlayAmber).frame(width: 5, height: 5)
                                        Text("DSK")
                                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(BroadcastColors.cardBg)
                                    .foregroundColor(BroadcastColors.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 2))
                                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .help("Arm Lower Third overlay on Program")
                                
                                Button(action: {
                                    appState.projectScriptureFullScreen(activeVerse)
                                }) {
                                    HStack(spacing: 4) {
                                        Circle().fill(BroadcastColors.programRed).frame(width: 5, height: 5)
                                        Text("LIVE")
                                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(BroadcastColors.cardHover)
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 2))
                                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(BroadcastColors.borderBright, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .help("Take verse live full screen")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(8)
                    .studioCard()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                
                // RIGHT: Program / Preview Live Video Swapping Monitors & Studio Controls
                VStack(spacing: 8) {
                    // UPPER: Standby Preview Monitor
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle().fill(BroadcastColors.previewGreen).frame(width: 6, height: 6)
                            Text("STANDBY PREVIEW")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(BroadcastColors.previewGreen)
                            Spacer()
                            Text("INPUT \(appState.previewInputIndex)")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        
                        ZStack {
                            Rectangle().fill(Color.black)
                            if let input = appState.inputs.first(where: { $0.channelIndex == appState.previewInputIndex }) {
                                if input.type == .presentation {
                                    SlideRendererView(fusion: appState.fusion)
                                } else {
                                    Text(input.name)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(BroadcastColors.textSecondary)
                                }
                            }
                        }
                        .aspectRatio(16/9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.previewGreen, lineWidth: 1.5)
                        )
                    }
                    .padding(8)
                    .studioCard()
                    
                    // LOWER: On-Air Program Live Monitor
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle().fill(BroadcastColors.programRed).frame(width: 6, height: 6)
                            Text("LIVE ON AIR (PROGRAM)")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(BroadcastColors.programRed)
                            Spacer()
                            Text("INPUT \(appState.programInputIndex)")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        
                        ZStack {
                            Rectangle().fill(Color.black)
                            if let input = appState.inputs.first(where: { $0.channelIndex == appState.programInputIndex }) {
                                if input.type == .presentation {
                                    SlideRendererView(fusion: appState.fusion)
                                } else {
                                    Text(input.name)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(BroadcastColors.textSecondary)
                                }
                            }
                            
                            // DSK Overlays Preview
                            if appState.overlays.first?.isActive == true, let activeItem = appState.fusion.activeItem {
                                VStack {
                                    Spacer()
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(activeItem.title)
                                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                                .foregroundColor(BroadcastColors.cueCyan)
                                            if let text = activeItem.slides.first?.bodyText {
                                                Text(text)
                                                    .font(.system(size: 9, weight: .medium))
                                                    .foregroundColor(.white)
                                                    .lineLimit(2)
                                            }
                                        }
                                        .padding(6)
                                        .background(Color.black.opacity(0.85))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.overlayAmber, lineWidth: 1))
                                        Spacer()
                                    }
                                    .padding(6)
                                }
                            }
                        }
                        .aspectRatio(16/9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.programRed, lineWidth: 2)
                        )
                    }
                    .padding(8)
                    .studioCard()
                    
                    // Quick Switcher CUT & AUTO buttons
                    HStack(spacing: 8) {
                        Button(action: {
                            appState.performCut()
                        }) {
                            Text("CUT")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(BroadcastColors.cardHover)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                        .help("Cut between Preview and Program (Spacebar)")
                        
                        Button(action: {
                            appState.performAutoTransition()
                        }) {
                            Text("AUTO")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(BroadcastColors.programRed)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                        .help("Auto Fade transition")
                    }
                }
                .frame(width: 290)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(10)
        .onAppear {
            if let first = BibleEngine.shared.books.first {
                selectedBook = first
            }
            loadVerses()
        }
    }
    
    private func loadVerses() {
        let verses = BibleEngine.shared.getVersesForChapter(
            book: selectedBook.name,
            chapter: selectedChapter,
            translation: selectedTranslation
        )
        self.chapterVerses = verses
    }
}
