import Foundation

public final class SongLibrary: Sendable {
    public static let shared = SongLibrary()
    
    public let defaultSongs: [Song]
    
    public init() {
        // Hymns in the public domain, so the app can be shared freely.
        var songs: [Song] = []

        // 1. Amazing Grace
        songs.append(Song(
            title: "Amazing Grace",
            author: "John Newton",
            key: "G",
            tempo: 72,
            ccliNumber: "",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now am found\nWas blind, but now I see"),
                SongSection(type: .verse, number: 2, lyrics: "'Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed"),
                SongSection(type: .verse, number: 3, lyrics: "Through many dangers, toils and snares\nI have already come\n'Tis grace hath brought me safe thus far\nAnd grace will lead me home"),
                SongSection(type: .verse, number: 4, lyrics: "The Lord has promised good to me\nHis word my hope secures\nHe will my shield and portion be\nAs long as life endures"),
                SongSection(type: .verse, number: 5, lyrics: "When we've been there ten thousand years\nBright shining as the sun\nWe've no less days to sing God's praise\nThan when we'd first begun")
            ],
            defaultBackgroundMotionIndex: 3
        ))

        // 2. It Is Well with My Soul
        songs.append(Song(
            title: "It Is Well with My Soul",
            author: "Horatio G. Spafford / Philip P. Bliss",
            key: "C",
            tempo: 66,
            ccliNumber: "",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "When peace like a river attendeth my way\nWhen sorrows like sea billows roll\nWhatever my lot, Thou hast taught me to say\nIt is well, it is well with my soul"),
                SongSection(type: .chorus, number: 1, lyrics: "It is well (it is well)\nWith my soul (with my soul)\nIt is well, it is well with my soul"),
                SongSection(type: .verse, number: 2, lyrics: "Though Satan should buffet, though trials should come\nLet this blest assurance control\nThat Christ has regarded my helpless estate\nAnd hath shed His own blood for my soul"),
                SongSection(type: .verse, number: 3, lyrics: "My sin, oh, the bliss of this glorious thought\nMy sin, not in part but the whole\nIs nailed to the cross, and I bear it no more\nPraise the Lord, praise the Lord, O my soul"),
                SongSection(type: .verse, number: 4, lyrics: "And Lord, haste the day when my faith shall be sight\nThe clouds be rolled back as a scroll\nThe trump shall resound, and the Lord shall descend\nEven so, it is well with my soul")
            ],
            defaultBackgroundMotionIndex: 2
        ))

        // 3. Holy, Holy, Holy
        songs.append(Song(
            title: "Holy, Holy, Holy",
            author: "Reginald Heber / John B. Dykes",
            key: "D",
            tempo: 84,
            ccliNumber: "",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "Holy, holy, holy! Lord God Almighty!\nEarly in the morning our song shall rise to Thee\nHoly, holy, holy! Merciful and mighty!\nGod in three Persons, blessed Trinity!"),
                SongSection(type: .verse, number: 2, lyrics: "Holy, holy, holy! All the saints adore Thee\nCasting down their golden crowns around the glassy sea\nCherubim and seraphim falling down before Thee\nWhich wert, and art, and evermore shalt be"),
                SongSection(type: .verse, number: 3, lyrics: "Holy, holy, holy! Though the darkness hide Thee\nThough the eye of sinful man Thy glory may not see\nOnly Thou art holy; there is none beside Thee\nPerfect in power, in love, and purity"),
                SongSection(type: .verse, number: 4, lyrics: "Holy, holy, holy! Lord God Almighty!\nAll Thy works shall praise Thy name, in earth, and sky, and sea\nHoly, holy, holy! Merciful and mighty!\nGod in three Persons, blessed Trinity!")
            ],
            defaultBackgroundMotionIndex: 1
        ))

        // 4. Come, Thou Fount of Every Blessing
        songs.append(Song(
            title: "Come, Thou Fount of Every Blessing",
            author: "Robert Robinson",
            key: "D",
            tempo: 88,
            ccliNumber: "",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "Come, Thou Fount of every blessing\nTune my heart to sing Thy grace\nStreams of mercy, never ceasing\nCall for songs of loudest praise\nTeach me some melodious sonnet\nSung by flaming tongues above\nPraise the mount, I'm fixed upon it\nMount of Thy redeeming love"),
                SongSection(type: .verse, number: 2, lyrics: "Here I raise my Ebenezer\nHither by Thy help I'm come\nAnd I hope, by Thy good pleasure\nSafely to arrive at home\nJesus sought me when a stranger\nWandering from the fold of God\nHe, to rescue me from danger\nInterposed His precious blood"),
                SongSection(type: .verse, number: 3, lyrics: "O to grace how great a debtor\nDaily I'm constrained to be\nLet Thy goodness, like a fetter\nBind my wandering heart to Thee\nProne to wander, Lord, I feel it\nProne to leave the God I love\nHere's my heart, O take and seal it\nSeal it for Thy courts above")
            ],
            defaultBackgroundMotionIndex: 0
        ))

        // 5. Be Thou My Vision
        songs.append(Song(
            title: "Be Thou My Vision",
            author: "Irish hymn, tr. Mary E. Byrne / Eleanor H. Hull",
            key: "Eb",
            tempo: 76,
            ccliNumber: "",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "Be Thou my Vision, O Lord of my heart\nNaught be all else to me, save that Thou art\nThou my best Thought, by day or by night\nWaking or sleeping, Thy presence my light"),
                SongSection(type: .verse, number: 2, lyrics: "Be Thou my Wisdom, and Thou my true Word\nI ever with Thee and Thou with me, Lord\nThou my great Father, I Thy true son\nThou in me dwelling, and I with Thee one"),
                SongSection(type: .verse, number: 3, lyrics: "Riches I heed not, nor man's empty praise\nThou mine inheritance, now and always\nThou and Thou only, first in my heart\nHigh King of Heaven, my Treasure Thou art"),
                SongSection(type: .verse, number: 4, lyrics: "High King of Heaven, my victory won\nMay I reach Heaven's joys, O bright Heaven's Sun!\nHeart of my own heart, whatever befall\nStill be my Vision, O Ruler of all")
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
        let dir = AppStorageLocation.directory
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

// MARK: - Finding a song in the library

/// Every word, in any order; punctuation, capitals and accents don't matter.
/// The Windows app does the same (`searchSongs` in songs.js).
public enum SongSearch {
    public static func find(_ query: String, in songs: [Song]) -> [Song] {
        let q = plain(query)
        guard !q.isEmpty else { return songs }
        let words = q.split(separator: " ")
        // The closest first: the title, then the exact line, then the rest.
        var ranked: [[Song]] = [[], [], []]
        for song in songs {
            let all = plain(([song.title, song.author, song.ccliNumber] + song.sections.map(\.lyrics)).joined(separator: " "))
            guard words.allSatisfy({ all.contains($0) }) else { continue }
            ranked[plain(song.title).contains(q) ? 0 : all.contains(q) ? 1 : 2].append(song)
        }
        return ranked.flatMap { $0 }
    }

    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "['’‘]", with: "", options: .regularExpression)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
