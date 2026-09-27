import SwiftUI

public struct SongManagerView: View {
    @ObservedObject public var fusion: FusionEngine
    @State private var searchText: String = ""
    @State private var selectedSongId: UUID?
    
    private var filteredSongs: [Song] {
        let all = SongLibrary.shared.defaultSongs
        if searchText.isEmpty { return all }
        let q = searchText.lowercased()
        return all.filter {
            $0.title.lowercased().contains(q) ||
            $0.author.lowercased().contains(q) ||
            $0.sections.contains { $0.lyrics.lowercased().contains(q) }
        }
    }
    
    private var selectedSong: Song? {
        if let id = selectedSongId {
            return SongLibrary.shared.defaultSongs.first { $0.id == id }
        }
        return SongLibrary.shared.defaultSongs.first
    }
    
    public init(fusion: FusionEngine) {
        self.fusion = fusion
    }
    
    public var body: some View {
        HStack(spacing: 16) {
            // Left Column: Song Catalog
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "music.note.list")
                        .foregroundColor(BroadcastColors.worshipPurple)
                    Text("SONG LIBRARY")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Spacer()
                    Text("\(filteredSongs.count) SONGS")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                
                // Search field
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BroadcastColors.textMuted)
                    TextField("Search songs, lyrics, or authors...", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .font(.system(size: 12))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                
                // Song List
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(filteredSongs) { song in
                            Button(action: {
                                selectedSongId = song.id
                            }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(song.title)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(selectedSong?.id == song.id ? .white : BroadcastColors.textPrimary)
                                        Text(song.author)
                                            .font(.system(size: 10))
                                            .foregroundColor(BroadcastColors.textMuted)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("Key \(song.key)")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(BroadcastColors.scriptureGold)
                                        Text("\(song.sections.count) verses")
                                            .font(.system(size: 8))
                                            .foregroundColor(BroadcastColors.textMuted)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(selectedSong?.id == song.id ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(selectedSong?.id == song.id ? BroadcastColors.worshipPurple : BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(width: 300)
            .padding(12)
            .studioCard()
            
            // Right Column: Song Details & Lyrics Preview
            if let song = selectedSong {
                VStack(alignment: .leading, spacing: 14) {
                    // Song Header
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(song.title)
                                .font(.system(size: 20, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                            Text("Written by \(song.author) • CCLI Song #\(song.ccliNumber)")
                                .font(.system(size: 11))
                                .foregroundColor(BroadcastColors.textMuted)
                            HStack(spacing: 8) {
                                Text("KEY: \(song.key)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(BroadcastColors.surfaceBg)
                                    .foregroundColor(BroadcastColors.scriptureGold)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                
                                Text("\(song.tempo) BPM")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(BroadcastColors.surfaceBg)
                                    .foregroundColor(BroadcastColors.cueCyan)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                            }
                        }
                        
                        Spacer()
                        
                        // Add to Service Order button
                        Button(action: {
                            addSongToSchedule(song: song)
                        }) {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                Text("Add to Service")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(BroadcastColors.worshipPurple)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Divider().background(BroadcastColors.borderSubtle)
                    
                    // Lyrics Sections
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(song.sections) { sec in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(sec.label.uppercased())
                                            .font(.system(size: 9, weight: .black, design: .rounded))
                                            .foregroundColor(BroadcastColors.scriptureGold)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(BroadcastColors.surfaceBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                        
                                        Spacer()
                                    }
                                    
                                    Text(sec.lyrics)
                                        .font(.system(size: 13, weight: .medium, design: .rounded))
                                        .foregroundColor(.white)
                                        .lineSpacing(4)
                                        .padding(.leading, 8)
                                }
                                .padding(10)
                                .background(BroadcastColors.surfaceBg)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
                .padding(16)
                .studioCard()
            }
        }
    }
    
    private func addSongToSchedule(song: Song) {
        let slides = song.sections.map { sec in
            PresentationSlide(
                title: sec.label,
                bodyText: sec.lyrics,
                headerText: "\(song.title) • \(song.key)",
                footerText: "CCLI # \(song.ccliNumber)",
                backgroundMotionIndex: song.defaultBackgroundMotionIndex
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
