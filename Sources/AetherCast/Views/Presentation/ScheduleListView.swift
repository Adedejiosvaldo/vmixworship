import SwiftUI

public struct ScheduleListView: View {
    @ObservedObject public var fusion: FusionEngine
    
    public init(fusion: FusionEngine) {
        self.fusion = fusion
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("ORDER OF SERVICE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                Spacer()
                Text("\(fusion.schedule.count) ITEMS")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .padding(.horizontal, 4)
            
            // List of items
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(fusion.schedule) { item in
                        ScheduleItemRow(item: item, fusion: fusion)
                    }
                }
            }
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // Quick Add Bar
            HStack(spacing: 5) {
                Button(action: {
                    addCountdownItem()
                }) {
                    Label("Timer", systemImage: "timer")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardHover))
                
                Button(action: {
                    addScriptureItem()
                }) {
                    Label("Scripture", systemImage: "book.closed")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardHover))
                
                Button(action: {
                    addSongItem()
                }) {
                    Label("Song", systemImage: "music.note")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(BroadcastActionButtonStyle(accentColor: BroadcastColors.cardHover))
            }
        }
        .padding(10)
        .studioCard()
    }
    
    private func addCountdownItem() {
        let item = ScheduleItem(
            title: "Offering & Fellowship",
            subtitle: "3:00 Background Loop",
            type: .countdown,
            slides: [
                PresentationSlide(
                    title: "Fellowship Timer",
                    bodyText: "Take 3 Minutes to Greet One Another",
                    headerText: "GRACE SANCTUARY",
                    backgroundMotionIndex: 1
                )
            ]
        )
        fusion.schedule.append(item)
    }
    
    private func addScriptureItem() {
        let verses = BibleEngine.shared.fetchVerses(query: ScriptureQuery(book: "Psalms", chapter: 23, startVerse: 1, endVerse: 6))
        let slides = verses.map { v in
            PresentationSlide(
                title: "\(v.book) \(v.chapter):\(v.verse)",
                bodyText: v.text,
                headerText: "PSALM OF DAVID",
                footerText: "King James Version",
                backgroundMotionIndex: 2
            )
        }
        let item = ScheduleItem(
            title: "Psalm 23:1-6",
            subtitle: "The Lord is My Shepherd (KJV)",
            type: .scripture,
            slides: slides
        )
        fusion.schedule.append(item)
    }
    
    private func addSongItem() {
        let song = SongLibrary.shared.defaultSongs[1]
        let slides = song.sections.map { sec in
            PresentationSlide(
                title: sec.label,
                bodyText: sec.lyrics,
                headerText: "\(song.title) • \(song.key)",
                footerText: "CCLI # \(song.ccliNumber)",
                backgroundMotionIndex: 2
            )
        }
        let item = ScheduleItem(
            title: "Song: \(song.title)",
            subtitle: song.author,
            type: .song,
            slides: slides
        )
        fusion.schedule.append(item)
    }
}

public struct ScheduleItemRow: View {
    public var item: ScheduleItem
    @ObservedObject public var fusion: FusionEngine
    
    private var isSelected: Bool {
        fusion.selectedScheduleItemId == item.id
    }
    
    private var isLive: Bool {
        fusion.activeItem?.id == item.id
    }
    
    public var body: some View {
        Button(action: {
            fusion.selectedScheduleItemId = item.id
            if !item.slides.isEmpty {
                fusion.selectSlide(item: item, slideIndex: 0)
            }
        }) {
            HStack(spacing: 8) {
                Image(systemName: item.type.iconName)
                    .font(.system(size: 11))
                    .foregroundColor(isLive ? BroadcastColors.programRed : BroadcastColors.textMuted)
                    .frame(width: 18)
                
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                        .foregroundColor(isSelected ? .white : BroadcastColors.textPrimary)
                        .lineLimit(1)
                    
                    Text(item.subtitle)
                        .font(.system(size: 9))
                        .foregroundColor(BroadcastColors.textMuted)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Text("\(item.slides.count)")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.5))
                    .foregroundColor(BroadcastColors.textMuted)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                
                if isLive {
                    Circle()
                        .fill(BroadcastColors.programRed)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(isSelected ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(
                        isLive ? BroadcastColors.programRed :
                        isSelected ? BroadcastColors.borderBright :
                        BroadcastColors.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
