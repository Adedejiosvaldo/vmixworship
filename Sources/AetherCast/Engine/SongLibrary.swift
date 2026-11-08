import Foundation

public final class SongLibrary: Sendable {
    public static let shared = SongLibrary()
    
    public let defaultSongs: [Song]
    
    public init() {
        var songs: [Song] = []
        
        // 1. Way Maker
        songs.append(Song(
            title: "Way Maker",
            author: "Osinachi Kalu Okoro Egbu (Sinach)",
            key: "E",
            tempo: 68,
            ccliNumber: "7115744",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "You are here, moving in our midst\nI worship You, I worship You\nYou are here, working in this place\nI worship You, I worship You"),
                SongSection(type: .chorus, number: 1, lyrics: "(You are) Way Maker, Miracle Worker\nPromise Keeper, Light in the darkness\nMy God, that is who You are"),
                SongSection(type: .verse, number: 2, lyrics: "You are here, touching every heart\nI worship You, I worship You\nYou are here, healing every heart\nI worship You, I worship You"),
                SongSection(type: .bridge, number: 1, lyrics: "Even when I don't see it, You're working\nEven when I don't feel it, You're working\nYou never stop, You never stop working\nYou never stop, You never stop working"),
                SongSection(type: .tag, number: 1, lyrics: "That is who You are\nThat is who You are\nThat is who You are\nMy God, that is who You are")
            ],
            defaultBackgroundMotionIndex: 0
        ))
        
        // 2. 10,000 Reasons (Bless The Lord)
        songs.append(Song(
            title: "10,000 Reasons (Bless The Lord)",
            author: "Matt Redman / Jonas Myrin",
            key: "G",
            tempo: 73,
            ccliNumber: "6016351",
            sections: [
                SongSection(type: .chorus, number: 1, lyrics: "Bless the Lord, O my soul, O my soul\nWorship His holy name\nSing like never before, O my soul\nI'll worship Your holy name"),
                SongSection(type: .verse, number: 1, lyrics: "The sun comes up, it's a new day dawning\nIt's time to sing Your song again\nWhatever may pass, and whatever lies before me\nLet me be singing when the evening comes"),
                SongSection(type: .verse, number: 2, lyrics: "You're rich in love, and You're slow to anger\nYour name is great, and Your heart is kind\nFor all Your goodness I will keep on singing\nTen thousand reasons for my heart to find"),
                SongSection(type: .verse, number: 3, lyrics: "And on that day when my strength is failing\nThe end draws near and my time has come\nStill my soul will sing Your praise unending\nTen thousand years and then forevermore")
            ],
            defaultBackgroundMotionIndex: 2
        ))
        
        // 3. Goodness of God
        songs.append(Song(
            title: "Goodness of God",
            author: "Jenn Johnson / Ed Cash / Jason Ingram",
            key: "Ab",
            tempo: 70,
            ccliNumber: "7117726",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "I love You Lord, for Your mercy never fails me\nAll my days I've been held in Your hands\nFrom the moment that I wake up until I lay my head\nOh, I will sing of the goodness of God"),
                SongSection(type: .chorus, number: 1, lyrics: "'Cause all my life You have been faithful\nAnd all my life You have been so, so good\nWith every breath that I am able\nOh, I will sing of the goodness of God"),
                SongSection(type: .verse, number: 2, lyrics: "I love Your voice, You have led me through the fire\nIn darkest night You are close like no other\nI've known You as a father, I've known You as a friend\nAnd I have lived in the goodness of God"),
                SongSection(type: .bridge, number: 1, lyrics: "Your goodness is running after, it's running after me\nYour goodness is running after, it's running after me\nWith my life laid down, I'm surrendered now\nI give You everything\nYour goodness is running after, it's running after me")
            ],
            defaultBackgroundMotionIndex: 1
        ))
        
        // 4. Amazing Grace (My Chains Are Gone)
        songs.append(Song(
            title: "Amazing Grace (My Chains Are Gone)",
            author: "John Newton / Chris Tomlin / Louie Giglio",
            key: "E",
            tempo: 64,
            ccliNumber: "4768151",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now I'm found\nWas blind, but now I see"),
                SongSection(type: .verse, number: 2, lyrics: "'Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed"),
                SongSection(type: .chorus, number: 1, lyrics: "My chains are gone, I've been set free\nMy God, my Savior has ransomed me\nAnd like a flood His mercy reigns\nUnending love, amazing grace"),
                SongSection(type: .verse, number: 3, lyrics: "The Lord has promised good to me\nHis word my hope secures\nHe will my shield and portion be\nAs long as life endures")
            ],
            defaultBackgroundMotionIndex: 3
        ))
        
        // 5. What A Beautiful Name
        songs.append(Song(
            title: "What A Beautiful Name",
            author: "Ben Fielding / Brooke Ligertwood",
            key: "D",
            tempo: 68,
            ccliNumber: "7068424",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "You were the Word at the beginning\nOne with God the Lord Most High\nYour hidden glory in creation\nNow revealed in You our Christ"),
                SongSection(type: .chorus, number: 1, lyrics: "What a beautiful Name it is, what a beautiful Name it is\nThe Name of Jesus Christ my King\nWhat a beautiful Name it is, nothing compares to this\nWhat a beautiful Name it is, the Name of Jesus"),
                SongSection(type: .bridge, number: 1, lyrics: "Death could not hold You, the veil tore before You\nYou silence the boast of sin and grave\nThe heavens are roaring the praise of Your glory\nFor You are raised to life again")
            ],
            defaultBackgroundMotionIndex: 0
        ))
        
        self.defaultSongs = songs
    }
}

/// The user's song library: saved to disk, seeded with the sample songs on first launch.
@MainActor
public final class SongStore: ObservableObject {
    public static let shared = SongStore()
    
    @Published public private(set) var songs: [Song] = []
    /// Songs deleted on this computer, so a shared library doesn't bring them back.
    public private(set) var deleted: [LibraryDeletion] = []
    
    private var folder: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AetherCast", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    private var fileURL: URL { folder.appendingPathComponent("songs.json") }
    private var deletedURL: URL { folder.appendingPathComponent("songs-deleted.json") }
    
    public init() {
        if let data = try? Data(contentsOf: fileURL), let saved = try? JSONDecoder().decode([Song].self, from: data) {
            songs = saved
        } else {
            songs = SongLibrary.shared.defaultSongs
        }
        if let data = try? Data(contentsOf: deletedURL), let saved = try? JSONDecoder().decode([LibraryDeletion].self, from: data) {
            deleted = saved
        }
    }
    
    public func contains(title: String, author: String) -> Bool {
        songs.contains { $0.title.caseInsensitiveCompare(title) == .orderedSame && $0.author.caseInsensitiveCompare(author) == .orderedSame }
    }
    
    /// Finds the library copy of a song: same id, else same title and author.
    public func match(_ song: Song) -> Song? {
        songs.first { $0.id == song.id }
            ?? songs.first { $0.title.caseInsensitiveCompare(song.title) == .orderedSame
                && $0.author.caseInsensitiveCompare(song.author) == .orderedSame }
    }
    
    @discardableResult
    public func save(_ song: Song) -> Song {
        var song = song
        song.updatedAt = Date()
        if let idx = songs.firstIndex(where: { $0.id == song.id }) {
            songs[idx] = song
        } else {
            songs.append(song)
        }
        songs.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        persist()
        return song
    }
    
    public func delete(_ song: Song) {
        songs.removeAll { $0.id == song.id }
        deleted.removeAll { $0.id == song.id.uuidString }
        deleted.append(LibraryDeletion(id: song.id.uuidString, at: Interchange.isoString(Date())))
        persist()
    }
    
    /// Adds a song from another computer, or replaces the local copy if the incoming one is newer.
    /// Returns the library copy to use.
    @discardableResult
    public func merge(_ incoming: Song) -> Song {
        if let existing = match(incoming) {
            let newer = (incoming.updatedAt ?? .distantPast) > (existing.updatedAt ?? .distantPast)
            guard newer, let idx = songs.firstIndex(where: { $0.id == existing.id }) else { return existing }
            let replacement = Song(id: existing.id, title: incoming.title, author: incoming.author, key: incoming.key,
                               tempo: incoming.tempo, ccliNumber: incoming.ccliNumber, sections: incoming.sections,
                               defaultBackgroundMotionIndex: existing.defaultBackgroundMotionIndex,
                               updatedAt: incoming.updatedAt)
            songs[idx] = replacement
            persist()
            return replacement
        }
        songs.append(incoming)
        songs.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        persist()
        return incoming
    }
    
    /// Replaces the whole library (used by the shared library folder after a merge).
    public func replaceAll(songs newSongs: [Song], deleted newDeleted: [LibraryDeletion]) {
        songs = newSongs.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        deleted = newDeleted
        persist()
    }
    
    private func persist() {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(songs) {
            try? data.write(to: fileURL, options: .atomic)
        }
        if let data = try? encoder.encode(deleted) {
            try? data.write(to: deletedURL, options: .atomic)
        }
    }
}

/// A song found online, before it is saved to the library.
public struct OnlineSongResult: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let artist: String
    public let album: String
    public let lyrics: String
    
    /// Splits lyrics into slides on blank lines. Stanzas that repeat are labelled Chorus.
    public func makeSong() -> Song {
        let stanzas = lyrics
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let repeated = Set(stanzas.filter { stanza in stanzas.filter { $0 == stanza }.count > 1 })
        var verseNumber = 0
        let sections = stanzas.map { stanza -> SongSection in
            if repeated.contains(stanza) {
                return SongSection(type: .chorus, number: 0, lyrics: stanza)
            }
            verseNumber += 1
            return SongSection(type: .verse, number: verseNumber, lyrics: stanza)
        }
        return Song(title: title, author: artist, key: "", tempo: 0, sections: sections)
    }
}

/// Looks up song lyrics on LRCLIB (lrclib.net), a free public lyrics database. No account needed.
public enum LyricsService {
    private struct Record: Decodable {
        let id: Int
        let trackName: String
        let artistName: String
        let albumName: String?
        let instrumental: Bool?
        let plainLyrics: String?
    }
    
    public enum LookupError: LocalizedError {
        case offline
        case server(Int)
        
        public var errorDescription: String? {
            switch self {
            case .offline: return "Couldn't reach the lyrics service. Check your internet connection."
            case .server(let code): return "The lyrics service returned an error (\(code)). Try again shortly."
            }
        }
    }
    
    public static func search(_ query: String) async throws -> [OnlineSongResult] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        request.setValue("AetherCast/1.0 (worship presentation app)", forHTTPHeaderField: "User-Agent")
        
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw LookupError.offline
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw LookupError.server(http.statusCode)
        }
        let records = try JSONDecoder().decode([Record].self, from: data)
        var seen = Set<String>()
        return records.compactMap { record in
            guard record.instrumental != true, let lyrics = record.plainLyrics, !lyrics.isEmpty else { return nil }
            // The same recording often appears on several albums; keep the first.
            let key = "\(record.trackName.lowercased())|\(record.artistName.lowercased())"
            guard seen.insert(key).inserted else { return nil }
            return OnlineSongResult(id: record.id, title: record.trackName, artist: record.artistName,
                                    album: record.albumName ?? "", lyrics: lyrics)
        }
    }
}
