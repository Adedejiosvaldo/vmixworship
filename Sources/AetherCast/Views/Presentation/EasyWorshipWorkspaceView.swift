import SwiftUI

/// Authentic EasyWorship Presentation Workspace
/// Faithful to the 3-column upper deck (Schedule -> Preview Slide Matrix -> Live Slide List)
/// and the integrated lower resource dock (Songs, Scriptures, Media).
public struct EasyWorshipWorkspaceView: View {
    @ObservedObject public var appState: AppState
    
    // Resource Dock Selected Tab
    @State private var resourceTab: ResourceTab = .scriptures
    @State private var isAlertSheetOpen: Bool = false
    
    public enum ResourceTab: String, CaseIterable, Identifiable {
        case songs = "Songs"
        case scriptures = "Scriptures"
        case media = "Media"
        case presentations = "Presentations"
        case themes = "Themes"
        
        public var id: String { rawValue }
        
        public var icon: String {
            switch self {
            case .songs: return "music.note"
            case .scriptures: return "book.pages.fill"
            case .media: return "film"
            case .presentations: return "doc.richtext"
            case .themes: return "paintpalette"
            }
        }
    }
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // 1. TOP GLOBAL TOOLBAR (Go Live, Alerts, Logo, Black, Clear)
            EasyWorshipTopToolbar(appState: appState, onOpenAlerts: { isAlertSheetOpen = true })
            
            Divider().background(BroadcastColors.borderMedium)
            
            // 2. UPPER DECK (60% height): Schedule | Preview Deck | Live Deck
            GeometryReader { geo in
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        // COLUMN 1: Schedule (Order of Service)
                        EasyWorshipScheduleColumn(appState: appState)
                            .frame(width: max(230, min(280, geo.size.width * 0.22)))
                        
                        // COLUMN 2: Cued Preview Deck (Slide Matrix Tiles + Preview Output)
                        EasyWorshipPreviewColumn(appState: appState)
                            .frame(maxWidth: .infinity)
                        
                        // COLUMN 3: Live On-Air Deck (Live Slide List + Live Output)
                        EasyWorshipLiveColumn(appState: appState)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(8)
                    .frame(height: max(280, geo.size.height * 0.58))
                    
                    Divider().background(BroadcastColors.borderMedium)
                    
                    // 3. LOWER DECK (42% height): The Integrated Resource Shelf
                    EasyWorshipResourceDock(appState: appState, selectedTab: $resourceTab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(BroadcastColors.canvasBg)
        .sheet(isPresented: $isAlertSheetOpen) {
            EasyWorshipAlertModal(appState: appState)
        }
    }
}

// MARK: - 1. Top Master Action Toolbar
private struct EasyWorshipTopToolbar: View {
    @ObservedObject var appState: AppState
    var onOpenAlerts: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Schedule Name & Preset Controls
            HStack(spacing: 8) {
                Image(systemName: "book.closed.fill")
                    .foregroundColor(BroadcastColors.textSecondary)
                
                Text("Schedule - \(appState.currentProjectName.uppercased())")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            
            Spacer()
            
            // Authentic EasyWorship Master Action Keys
            HStack(spacing: 6) {
                // GO LIVE (Primary Emerald Take)
                Button(action: {
                    appState.fusion.goLive()
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9))
                        Text("Go Live")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.12, green: 0.65, blue: 0.30))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: [])
                .help("Take Cued Item Live (Return)")
                
                // ALERTS
                Button(action: onOpenAlerts) {
                    HStack(spacing: 4) {
                        Image(systemName: "bubble.left.and.exclamationmark.bubble.right.fill")
                            .font(.system(size: 9))
                        Text("Alerts")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                }
                .buttonStyle(.plain)
                
                // LOGO
                Button(action: {
                    appState.fusion.isLogoActive.toggle()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9))
                        Text("Logo")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(appState.fusion.isLogoActive ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                    .foregroundColor(appState.fusion.isLogoActive ? .white : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(appState.fusion.isLogoActive ? BroadcastColors.borderBright : BroadcastColors.borderMedium, lineWidth: 1))
                }
                .buttonStyle(.plain)
                
                // BLACK (Blackout)
                Button(action: {
                    appState.fusion.isBlackout.toggle()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "rectangle.fill")
                            .font(.system(size: 9))
                        Text("Black")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.cardBg)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1))
                }
                .buttonStyle(.plain)
                
                // CLEAR (Drop text, keep background motion)
                Button(action: {
                    appState.fusion.isTextCleared.toggle()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 9))
                        Text("Clear")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(appState.fusion.isTextCleared ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                    .foregroundColor(appState.fusion.isTextCleared ? .white : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(appState.fusion.isTextCleared ? BroadcastColors.borderBright : BroadcastColors.borderMedium, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(BroadcastColors.panelBg)
    }
}

// MARK: - 2. Column 1: Schedule (Order of Service)
private struct EasyWorshipScheduleColumn: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("SCHEDULE")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                Spacer()
                Text("\(appState.fusion.schedule.count)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
            
            // Schedule Items List
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(Array(appState.fusion.schedule.enumerated()), id: \.element.id) { index, item in
                        ScheduleItemCard(
                            item: item,
                            index: index,
                            isCued: appState.fusion.cuedItem?.id == item.id,
                            isLive: appState.fusion.activeItem?.id == item.id,
                            onSelect: {
                                appState.fusion.cueSlide(item: item, slideIndex: 0)
                            },
                            onDoubleTap: {
                                appState.fusion.cueSlide(item: item, slideIndex: 0)
                                appState.fusion.goLive()
                            }
                        )
                    }
                }
            }
        }
        .padding(8)
        .studioCard()
    }
}

private struct ScheduleItemCard: View {
    let item: ScheduleItem
    let index: Int
    let isCued: Bool
    let isLive: Bool
    let onSelect: () -> Void
    let onDoubleTap: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                // Number Badge
                Text("\(index + 1)")
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .frame(width: 16, height: 16)
                    .background(isLive ? BroadcastColors.programRed : (isCued ? BroadcastColors.previewGreen : BroadcastColors.surfaceBg))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                
                // Icon & Title
                Image(systemName: item.type.iconName)
                    .font(.system(size: 9))
                    .foregroundColor(BroadcastColors.textMuted)
                
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 10, weight: isLive || isCued ? .bold : .semibold))
                        .foregroundColor(isLive ? .white : BroadcastColors.textPrimary)
                        .lineLimit(1)
                    
                    Text("\(item.slides.count) slides")
                        .font(.system(size: 8))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                
                Spacer()
                
                if isLive {
                    Text("LIVE")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(BroadcastColors.programRed)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(isLive ? BroadcastColors.cardHover : (isCued ? BroadcastColors.surfaceBg : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(isLive ? BroadcastColors.programRed : (isCued ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: onDoubleTap)
            .simultaneousGesture(TapGesture(count: 1).onEnded(onSelect))
        }
    }
}

// MARK: - 3. Column 2: Cued Preview Deck (Slide Matrix Tiles + Output Display)
private struct EasyWorshipPreviewColumn: View {
    @ObservedObject var appState: AppState
    
    private var cuedItem: ScheduleItem? {
        appState.fusion.cuedItem ?? appState.fusion.schedule.first
    }
    
    var body: some View {
        VStack(spacing: 6) {
            // Header
            HStack {
                HStack(spacing: 4) {
                    Circle().fill(BroadcastColors.previewGreen).frame(width: 5, height: 5)
                    Text("PREVIEW - \(cuedItem?.title.uppercased() ?? "NO ITEM CUED")")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.previewGreen)
                        .lineLimit(1)
                }
                Spacer()
                
                // Jump to previous / next slide in cued item
                HStack(spacing: 3) {
                    Button(action: {
                        if let item = cuedItem, appState.fusion.cuedSlideIndex > 0 {
                            appState.fusion.cueSlide(item: item, slideIndex: appState.fusion.cuedSlideIndex - 1)
                        }
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 8, weight: .bold))
                            .padding(4)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: {
                        if let item = cuedItem, appState.fusion.cuedSlideIndex + 1 < item.slides.count {
                            appState.fusion.cueSlide(item: item, slideIndex: appState.fusion.cuedSlideIndex + 1)
                        }
                    }) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .padding(4)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            
            // 1. SLIDE MATRIX TILES (Top Half of Preview Deck)
            if let item = cuedItem {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)], spacing: 6) {
                        ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                            let isSlideCued = appState.fusion.cuedSlideIndex == index
                            SlideTileCell(
                                slide: slide,
                                index: index,
                                isCued: isSlideCued,
                                onSelect: {
                                    appState.fusion.cueSlide(item: item, slideIndex: index)
                                },
                                onDoubleTap: {
                                    appState.fusion.cueSlide(item: item, slideIndex: index)
                                    appState.fusion.goLive()
                                }
                            )
                        }
                    }
                    .padding(4)
                }
                .frame(maxHeight: 140)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            
            // 2. PREVIEW OUTPUT MONITOR (Bottom Half of Preview Deck)
            VStack(spacing: 2) {
                ZStack {
                    Color.black
                    if let slide = appState.fusion.cuedSlide ?? cuedItem?.slides.first {
                        SingleSlideRenderer(slide: slide, isBlackout: false, isTextCleared: false)
                    } else {
                        Text("No Slide Selected")
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.previewGreen, lineWidth: 1.5)
                )
                
                // Monitor Footer: Slide index readout
                HStack {
                    Text("Slide \(appState.fusion.cuedSlideIndex + 1) of \(cuedItem?.slides.count ?? 1)")
                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    Spacer()
                    Text("Preview Output")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(8)
        .studioCard()
    }
}

// Clickable Slide Matrix Tile (Chorus 1, Verse 1, etc.)
private struct SlideTileCell: View {
    let slide: PresentationSlide
    let index: Int
    let isCued: Bool
    let onSelect: () -> Void
    let onDoubleTap: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Tile Header
            HStack {
                Text(slide.title.uppercased())
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .foregroundColor(isCued ? .white : BroadcastColors.textSecondary)
                    .lineLimit(1)
                Spacer()
                Text("\(index + 1)")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            
            // Lyrics Preview
            Text(slide.bodyText)
                .font(.system(size: 8))
                .foregroundColor(isCued ? .white : BroadcastColors.textMuted)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(6)
        .frame(height: 52)
        .background(isCued ? BroadcastColors.cardHover : BroadcastColors.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(isCued ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle, lineWidth: isCued ? 1.5 : 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onDoubleTap)
        .simultaneousGesture(TapGesture(count: 1).onEnded(onSelect))
    }
}

// MARK: - 4. Column 3: Live On-Air Deck (Live Slide List + Live Output Display)
private struct EasyWorshipLiveColumn: View {
    @ObservedObject var appState: AppState
    
    private var liveItem: ScheduleItem? {
        appState.fusion.activeItem ?? appState.fusion.schedule.first
    }
    
    var body: some View {
        VStack(spacing: 6) {
            // Header
            HStack {
                HStack(spacing: 4) {
                    Circle().fill(BroadcastColors.programRed).frame(width: 5, height: 5)
                    Text("LIVE - \(liveItem?.title.uppercased() ?? "BLACKOUT")")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.programRed)
                        .lineLimit(1)
                }
                Spacer()
                
                HStack(spacing: 3) {
                    Button(action: {
                        appState.fusion.previousSlide()
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 8, weight: .bold))
                            .padding(4)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: {
                        appState.fusion.nextSlide()
                    }) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .padding(4)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            
            // 1. LIVE SLIDE LIST (Top Half of Live Deck)
            if let item = liveItem {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(spacing: 3) {
                            ForEach(Array(item.slides.enumerated()), id: \.element.id) { index, slide in
                                let isCurrentLive = appState.fusion.activeSlide?.id == slide.id
                                HStack(alignment: .top, spacing: 6) {
                                    Text("\(index + 1)")
                                        .font(.system(size: 8, weight: .black, design: .monospaced))
                                        .frame(width: 14)
                                        .foregroundColor(isCurrentLive ? .white : BroadcastColors.textMuted)
                                    
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(slide.title.uppercased())
                                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                                            .foregroundColor(isCurrentLive ? .white : BroadcastColors.textSecondary)
                                        
                                        Text(slide.bodyText.replacingOccurrences(of: "\n", with: " "))
                                            .font(.system(size: 9))
                                            .foregroundColor(isCurrentLive ? .white : BroadcastColors.textMuted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(isCurrentLive ? Color(red: 0.12, green: 0.35, blue: 0.65) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 2)
                                        .stroke(isCurrentLive ? Color.white.opacity(0.8) : Color.clear, lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    appState.fusion.selectSlide(item: item, slideIndex: index)
                                }
                                .id(slide.id)
                            }
                        }
                        .padding(4)
                    }
                    .frame(maxHeight: 140)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                }
            }
            
            // 2. LIVE OUTPUT MONITOR (Bottom Half of Live Deck)
            VStack(spacing: 2) {
                ZStack {
                    Color.black
                    SlideRendererView(fusion: appState.fusion)
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.programRed, lineWidth: 2)
                )
                
                // Monitor Footer: Live status readout
                HStack {
                    Text("Slide \((liveItem?.activeSlideIndex ?? 0) + 1) of \(liveItem?.slides.count ?? 1)")
                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    Spacer()
                    Text("Live Output (On-Air)")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(BroadcastColors.programRed)
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(8)
        .studioCard()
    }
}

// MARK: - 5. Lower Deck: The Integrated Resource Dock
private struct EasyWorshipResourceDock: View {
    @ObservedObject var appState: AppState
    @Binding var selectedTab: EasyWorshipWorkspaceView.ResourceTab
    
    var body: some View {
        VStack(spacing: 0) {
            // Tab Selector Bar across the top of the resource shelf
            HStack(spacing: 2) {
                ForEach(EasyWorshipWorkspaceView.ResourceTab.allCases) { tab in
                    Button(action: { selectedTab = tab }) {
                        HStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 9))
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: selectedTab == tab ? .bold : .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(selectedTab == tab ? BroadcastColors.surfaceBg : Color.clear)
                        .foregroundColor(selectedTab == tab ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(BroadcastColors.panelBg)
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // Tab Content Panes
            switch selectedTab {
            case .scriptures:
                EasyWorshipScriptureTablePane(appState: appState)
            case .songs:
                EasyWorshipSongsTablePane(appState: appState)
            case .media:
                EasyWorshipMediaPane(appState: appState)
            case .presentations, .themes:
                EasyWorshipUnderConstructionPane(title: selectedTab.rawValue)
            }
        }
        .background(BroadcastColors.canvasBg)
    }
}

// MARK: - Scriptures Resource Table (Exact EasyWorship Data Grid)
private struct EasyWorshipScriptureTablePane: View {
    @ObservedObject var appState: AppState
    
    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var searchText: String = "Romans 8:31-39"
    @State private var queriedVerses: [ScriptureVerse] = []
    @State private var selectedVerseId: String?
    
    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar: Translations Picker
            VStack(alignment: .leading, spacing: 4) {
                Text("TRANSLATIONS")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                
                ForEach(BibleTranslation.allCases) { trans in
                    Button(action: {
                        selectedTranslation = trans
                        performSearch()
                    }) {
                        HStack {
                            Text(trans.code)
                                .font(.system(size: 10, weight: selectedTranslation == trans ? .bold : .medium, design: .monospaced))
                                .foregroundColor(selectedTranslation == trans ? .white : BroadcastColors.textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(selectedTranslation == trans ? BroadcastColors.cardHover : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .frame(width: 110)
            .background(BroadcastColors.panelBg)
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // Right: Instant Search Bar & Verses Data Table
            VStack(spacing: 0) {
                // Search Input Header
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BroadcastColors.textMuted)
                        .font(.system(size: 10))
                    
                    TextField("Search reference or keyword (e.g. Romans 8:35, Gen 1, love)...", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundColor(.white)
                        .onSubmit {
                            performSearch()
                        }
                    
                    if !searchText.isEmpty {
                        Button(action: {
                            searchText = ""
                            performSearch()
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundColor(BroadcastColors.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Button("Search") {
                        performSearch()
                    }
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(BroadcastColors.cardHover)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .buttonStyle(.plain)
                }
                .padding(6)
                .background(BroadcastColors.surfaceBg)
                
                // Table Header
                HStack(spacing: 8) {
                    Text("Trans")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(width: 44, alignment: .leading)
                    
                    Text("Reference")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(width: 120, alignment: .leading)
                    
                    Text("Scripture Text")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(BroadcastColors.cardBg)
                
                Divider().background(BroadcastColors.borderSubtle)
                
                // Verses Data Rows
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(queriedVerses) { verse in
                            let isSelected = selectedVerseId == verse.id
                            HStack(alignment: .top, spacing: 8) {
                                Text(verse.translation.code)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundColor(BroadcastColors.textSecondary)
                                    .frame(width: 44, alignment: .leading)
                                
                                Text("\(verse.book) \(verse.chapter):\(verse.verse)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                                    .frame(width: 120, alignment: .leading)
                                
                                Text(verse.text)
                                    .font(.system(size: 11))
                                    .foregroundColor(isSelected ? .white : BroadcastColors.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(isSelected ? Color(red: 0.14, green: 0.38, blue: 0.68) : (verse.verse % 2 == 0 ? BroadcastColors.surfaceBg.opacity(0.4) : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                // Double click takes Live immediately!
                                appState.projectScriptureFullScreen(verse)
                            }
                            .simultaneousGesture(
                                TapGesture(count: 1).onEnded {
                                    selectedVerseId = verse.id
                                    appState.projectScripturePreview(verse)
                                }
                            )
                        }
                    }
                }
                
                // Table Footer
                HStack {
                    Text("\(queriedVerses.count) verses loaded • 31,102 references total")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                    Spacer()
                    if let selectedId = selectedVerseId, let v = queriedVerses.first(where: { $0.id == selectedId }) {
                        Button(action: {
                            addVerseToSchedule(v)
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "plus.circle.fill")
                                Text("Add to Schedule")
                            }
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(BroadcastColors.textPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(BroadcastColors.panelBg)
            }
        }
        .onAppear {
            performSearch()
        }
    }
    
    private func performSearch() {
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            // Default load Romans 8
            self.queriedVerses = BibleEngine.shared.getVersesForChapter(book: "Romans", chapter: 8, translation: selectedTranslation)
            return
        }
        
        if let query = BibleEngine.shared.parseReference(searchText, translation: selectedTranslation) {
            let verses = BibleEngine.shared.fetchVerses(query: query)
            self.queriedVerses = verses
            if selectedVerseId == nil, let first = verses.first {
                selectedVerseId = first.id
            }
        } else {
            // Fallback keyword search across database
            let keywords = BibleEngine.shared.searchScriptures(text: searchText, translation: selectedTranslation, limit: 100)
            self.queriedVerses = keywords
        }
    }
    
    private func addVerseToSchedule(_ verse: ScriptureVerse) {
        let slide = PresentationSlide(
            title: "\(verse.book) \(verse.chapter):\(verse.verse)",
            bodyText: verse.text,
            headerText: "\(verse.book.uppercased()) \(verse.chapter):\(verse.verse)",
            footerText: "Holy Bible (\(verse.translation.code))",
            backgroundMotionIndex: 3
        )
        let item = ScheduleItem(
            title: "Scripture: \(verse.book) \(verse.chapter):\(verse.verse)",
            subtitle: "\(verse.translation.code) - Holy Bible",
            type: .scripture,
            slides: [slide]
        )
        appState.fusion.schedule.append(item)
    }
}

// MARK: - Songs Resource Table
private struct EasyWorshipSongsTablePane: View {
    @ObservedObject var appState: AppState
    @State private var searchText: String = ""
    @State private var selectedSongId: UUID?
    
    private var songs: [Song] {
        let all = SongLibrary.shared.defaultSongs
        if searchText.isEmpty { return all }
        let q = searchText.lowercased()
        return all.filter {
            $0.title.lowercased().contains(q) || $0.author.lowercased().contains(q)
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Search Bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(BroadcastColors.textMuted)
                    .font(.system(size: 10))
                TextField("Search song library by title or author...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundColor(.white)
            }
            .padding(6)
            .background(BroadcastColors.surfaceBg)
            
            // Table Header
            HStack(spacing: 8) {
                Text("Song Title")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Author")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(width: 140, alignment: .leading)
                Text("Key")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(width: 40, alignment: .leading)
                Text("Sections")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(width: 60, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(BroadcastColors.cardBg)
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // Songs List
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(songs) { song in
                        let isSelected = selectedSongId == song.id
                        HStack(spacing: 8) {
                            Text(song.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(song.author)
                                .font(.system(size: 10))
                                .foregroundColor(isSelected ? .white : BroadcastColors.textMuted)
                                .frame(width: 140, alignment: .leading)
                            Text(song.key)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(BroadcastColors.textSecondary)
                                .frame(width: 40, alignment: .leading)
                            Text("\(song.sections.count)")
                                .font(.system(size: 9))
                                .foregroundColor(BroadcastColors.textMuted)
                                .frame(width: 60, alignment: .leading)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(isSelected ? Color(red: 0.14, green: 0.38, blue: 0.68) : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            loadSongIntoSchedule(song, sendLive: true)
                        }
                        .simultaneousGesture(TapGesture(count: 1).onEnded {
                            selectedSongId = song.id
                            loadSongIntoSchedule(song, sendLive: false)
                        })
                    }
                }
            }
        }
    }
    
    private func loadSongIntoSchedule(_ song: Song, sendLive: Bool) {
        let slides = song.sections.map { sec in
            PresentationSlide(
                title: sec.label,
                bodyText: sec.lyrics,
                headerText: "\(song.title) • \(song.key)",
                footerText: "CCLI Song # \(song.ccliNumber)",
                backgroundMotionIndex: 1
            )
        }
        let item = ScheduleItem(
            title: "Song: \(song.title)",
            subtitle: "\(song.author) (Key of \(song.key))",
            type: .song,
            slides: slides
        )
        if !appState.fusion.schedule.contains(where: { $0.title == item.title }) {
            appState.fusion.schedule.append(item)
        }
        appState.fusion.cueSlide(item: item, slideIndex: 0)
        if sendLive {
            appState.fusion.goLive()
        }
    }
}

// MARK: - Media Resource Pane
private struct EasyWorshipMediaPane: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                ForEach(SyntheticPatternType.allCases) { pattern in
                    VStack(alignment: .leading, spacing: 3) {
                        MotionBackgroundView(pattern: pattern, animated: false)
                            .aspectRatio(16/9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderSubtle, lineWidth: 1))
                        
                        Text(pattern.title)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(BroadcastColors.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(4)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if var slide = appState.fusion.activeSlide {
                            slide.backgroundMotionIndex = pattern.rawValue
                            appState.fusion.activeSlide = slide
                        }
                    }
                }
            }
            .padding(10)
        }
    }
}

private struct EasyWorshipUnderConstructionPane: View {
    let title: String
    
    var body: some View {
        VStack(spacing: 6) {
            Spacer()
            Image(systemName: "folder")
                .font(.system(size: 24))
                .foregroundColor(BroadcastColors.textMuted)
            Text("\(title) Library")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BroadcastColors.textPrimary)
            Text("Ready for imported PowerPoint, Keynote, and Church Themes.")
                .font(.system(size: 10))
                .foregroundColor(BroadcastColors.textMuted)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Dedicated Static Slide Renderer for Preview Monitor
private struct SingleSlideRenderer: View {
    let slide: PresentationSlide
    let isBlackout: Bool
    let isTextCleared: Bool
    
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if isBlackout {
                    Color.black
                } else {
                    let pattern = SyntheticPatternType(rawValue: slide.backgroundMotionIndex) ?? .celestialNebula
                    MotionBackgroundView(pattern: pattern, animated: true)
                    
                    RadialGradient(
                        colors: [Color.clear, Color.black.opacity(0.65)],
                        center: .center,
                        startRadius: 40,
                        endRadius: max(geo.size.width, geo.size.height) * 0.75
                    )
                    
                    if !isTextCleared {
                        let bodyFontSize: CGFloat = max(9, min(24, geo.size.height * 0.12))
                        VStack(spacing: 4) {
                            if let header = slide.headerText, !header.isEmpty {
                                Text(header.uppercased())
                                    .font(.system(size: max(7, geo.size.height * 0.05), weight: .bold))
                                    .foregroundColor(BroadcastColors.textSecondary)
                            }
                            Spacer()
                            Text(slide.bodyText)
                                .font(.system(size: bodyFontSize, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.9), radius: 4, x: 0, y: 2)
                                .padding(.horizontal, 12)
                            Spacer()
                            if let footer = slide.footerText, !footer.isEmpty {
                                Text(footer)
                                    .font(.system(size: max(6, geo.size.height * 0.04)))
                                    .foregroundColor(Color.white.opacity(0.6))
                            }
                        }
                        .padding(6)
                    }
                }
            }
        }
    }
}

// MARK: - EasyWorship Alert Modal
private struct EasyWorshipAlertModal: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var alertMessage: String = "Parent of Baby #104 needed in nursery"
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("BROADCAST ALERT / NURSERY PAGER")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(BroadcastColors.textMuted)
                }
                .buttonStyle(.plain)
            }
            
            Text("Send an emergency notification banner to the sanctuary projector or stage confidence monitor.")
                .font(.system(size: 10))
                .foregroundColor(BroadcastColors.textMuted)
            
            TextField("Alert text...", text: $alertMessage)
                .textFieldStyle(.roundedBorder)
            
            HStack {
                Button("Clear Alert") {
                    dismiss()
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                Button("Send Alert") {
                    dismiss()
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.overlayAmber))
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(BroadcastColors.surfaceBg)
    }
}
