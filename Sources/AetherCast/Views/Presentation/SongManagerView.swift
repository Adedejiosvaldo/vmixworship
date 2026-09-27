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
        HStack(spacing: 12) {
            // Left Column: Song Catalog
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "music.note.list")
                            .foregroundColor(BroadcastColors.textSecondary)
                        Text("SONG LIBRARY")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BroadcastColors.textPrimary)
                    }
                    Spacer()
                    Text("\(filteredSongs.count) SONGS")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                
                // Search field
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BroadcastColors.textMuted)
                    TextField("Search songs, lyrics, or authors...", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .font(.system(size: 11))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                
                // Song List
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(filteredSongs) { song in
                            Button(action: {
                                selectedSongId = song.id
                            }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(song.title)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(selectedSong?.id == song.id ? .white : BroadcastColors.textPrimary)
                                        Text(song.author)
                                            .font(.system(size: 9))
                                            .foregroundColor(BroadcastColors.textMuted)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text("Key \(song.key)")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(BroadcastColors.textSecondary)
                                        Text("\(song.sections.count) verses")
                                            .font(.system(size: 8))
                                            .foregroundColor(BroadcastColors.textMuted)
                                    }
                                }
                                .padding(8)
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(selectedSong?.id == song.id ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(selectedSong?.id == song.id ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(width: 280)
            .padding(10)
            .studioCard()
            
            // Right Column: Song Details & Lyrics Preview
            if let song = selectedSong {
                VStack(alignment: .leading, spacing: 10) {
                    // Song Header
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                            Text("Written by \(song.author) • CCLI Song #\(song.ccliNumber)")
                                .font(.system(size: 10))
                                .foregroundColor(BroadcastColors.textMuted)
                            HStack(spacing: 6) {
                                Text("KEY: \(song.key)")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(BroadcastColors.surfaceBg)
                                    .foregroundColor(BroadcastColors.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 2))
                                
                                Text("\(song.tempo) BPM")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(BroadcastColors.surfaceBg)
                                    .foregroundColor(BroadcastColors.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                        }
                        
                        Spacer()
                        
                        // Add to Service Order button
                        Button(action: {
                            addSongToSchedule(song: song)
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                Text("Add to Service")
                            }
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(BroadcastColors.cardHover)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Divider().background(BroadcastColors.borderSubtle)
                    
                    // Lyrics Sections
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(song.sections) { sec in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(sec.label.uppercased())
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(BroadcastColors.textMuted)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(BroadcastColors.surfaceBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 2))
                                        
                                        Spacer()
                                    }
                                    
                                    Text(sec.lyrics)
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundColor(BroadcastColors.textPrimary)
                                        .lineSpacing(4)
                                        .padding(.leading, 4)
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
                    }
                }
                .padding(12)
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
