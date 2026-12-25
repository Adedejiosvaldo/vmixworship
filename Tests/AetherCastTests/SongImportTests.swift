import Foundation
import SQLite3
import Testing
@testable import AetherCast

@Suite("Importing songs")
@MainActor
struct SongImportTests {
    func write(_ text: String, _ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("import-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test("OpenLyrics, with line breaks, chords and section names")
    func openLyrics() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <song xmlns="http://openlyrics.info/namespace/2009/song" version="0.9">
          <properties>
            <titles><title>It Is Well with My Soul</title></titles>
            <authors><author>Horatio Spafford</author><author>Philip Bliss</author></authors>
            <ccliNo>25376</ccliNo>
          </properties>
          <lyrics>
            <verse name="v1"><lines>When <chord name="C"/>peace like a river<br/>attendeth my way</lines></verse>
            <verse name="c"><lines>It is well<br/>with my soul</lines></verse>
            <verse name="v2"><lines>Though Satan should buffet<br/>though trials should come</lines></verse>
          </lyrics>
        </song>
        """
        let song = try #require(try SongImport.songs(from: write(xml, "it-is-well.xml")).first)
        #expect(song.title == "It Is Well with My Soul")
        #expect(song.author == "Horatio Spafford, Philip Bliss")
        #expect(song.ccliNumber == "25376")
        #expect(song.sections.map(\.label) == ["Verse 1", "Chorus 1", "Verse 2"])
        #expect(song.sections[0].lyrics == "When peace like a river\nattendeth my way")
    }

    @Test("SongSelect .usr")
    func usr() throws {
        let usr = """
        [File]
        Type=SongSelect Import File
        Version=3.0
        [S A1234]
        Title=Be Thou My Vision
        Author=Mary Elizabeth Byrne | Eleanor Hull
        Copyright=Public Domain
        Admin=Public Domain
        Fields=Verse 1/tVerse 2/tVerse 3
        Words=Be Thou my vision/nO Lord of my heart/tBe Thou my wisdom/nand Thou my true word/tRiches I heed not/nnor man's empty praise
        CCLI=30639
        """
        let song = try #require(try SongImport.songs(from: write(usr, "vision.usr")).first)
        #expect(song.title == "Be Thou My Vision")
        #expect(song.author == "Mary Elizabeth Byrne, Eleanor Hull")
        #expect(song.ccliNumber == "30639")
        #expect(song.sections.map(\.label) == ["Verse 1", "Verse 2", "Verse 3"])
        #expect(song.sections[1].lyrics == "Be Thou my wisdom\nand Thou my true word")
    }

    @Test("SongSelect's text download, with its credit lines")
    func songSelectText() throws {
        let text = """
        Holy, Holy, Holy

        Verse 1
        Holy holy holy
        Lord God Almighty

        Chorus
        Early in the morning
        our song shall rise to Thee

        Verse 2
        Holy holy holy
        all the saints adore Thee

        CCLI Song # 1156
        Reginald Heber | John Bacchus Dykes
        Public Domain
        For use solely with the SongSelect® Terms of Use. All rights reserved.
        CCLI License # 1234567
        """
        let song = try #require(try SongImport.songs(from: write(text, "holy.txt")).first)
        #expect(song.title == "Holy, Holy, Holy")
        #expect(song.ccliNumber == "1156")
        #expect(song.sections.map(\.label) == ["Verse 1", "Chorus 1", "Verse 2"])
        #expect(!song.sections.contains { $0.lyrics.contains("CCLI") || $0.lyrics.contains("SongSelect") })
    }

    @Test("Plain text: blank lines start verses")
    func plainText() throws {
        let text = "Amazing Grace\n\nAmazing grace how sweet the sound\nThat saved a wretch like me\n\nTwas grace that taught\nmy heart to fear\n"
        let song = try #require(try SongImport.songs(from: write(text, "grace.txt")).first)
        #expect(song.title == "Amazing Grace")
        #expect(song.sections.map(\.label) == ["Verse 1", "Verse 2"])
    }

    @Test("EasyWorship 6/7 library: Songs.db with words in SongWords.db")
    func easyWorship() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ew-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func make(_ name: String, _ sql: [String]) {
            var db: OpaquePointer?
            sqlite3_open(folder.appendingPathComponent(name).path, &db)
            for statement in sql { sqlite3_exec(db, statement, nil, nil, nil) }
            sqlite3_close(db)
        }
        make("Songs.db", [
            "CREATE TABLE song (rowid INTEGER PRIMARY KEY, title TEXT, author TEXT, copyright TEXT, vendor_id TEXT)",
            "INSERT INTO song VALUES (1, 'Come, Thou Fount', 'Robert Robinson', 'Public Domain', '108389')",
            "INSERT INTO song VALUES (2, 'No Words', '', '', '')",
        ])
        let rtf = #"{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}\f0 Verse 1\par Come thou fount of every blessing\par tune my heart to sing Thy grace\par\par Verse 2\par Here I raise my Ebenezer\par}"#
        make("SongWords.db", [
            "CREATE TABLE word (rowid INTEGER PRIMARY KEY, song_id INTEGER, words TEXT)",
            "INSERT INTO word (song_id, words) VALUES (1, '\(rtf.replacingOccurrences(of: "'", with: "''"))')",
        ])
        let songs = try SongImport.songs(from: folder.appendingPathComponent("Songs.db"))
        #expect(songs.count == 1) // the song without words is skipped
        #expect(songs[0].title == "Come, Thou Fount" && songs[0].ccliNumber == "108389")
        #expect(songs[0].sections.map(\.label) == ["Verse 1", "Verse 2"])
        #expect(songs[0].sections[0].lyrics == "Come thou fount of every blessing\ntune my heart to sing Thy grace")
    }

    @Test("Songs already in the library aren't added twice")
    func noDuplicates() {
        let store = SongStore()
        let song = Song(title: "Duplicate Test \(UUID())", author: "Someone", sections: [SongSection(type: .verse, lyrics: "x")])
        #expect(SongImport.add([song], to: store) == (1, 0))
        let again = Song(title: song.title, author: song.author, sections: song.sections)
        #expect(SongImport.add([again], to: store) == (0, 1))
    }

    @Test("Headings people use")
    func headings() {
        #expect(SongImport.heading("Verse 2")! == (.verse, 2))
        #expect(SongImport.heading("[Chorus]")! == (.chorus, 1))
        #expect(SongImport.heading("Pre-Chorus 1")! == (.preChorus, 1))
        #expect(SongImport.heading("Refrain")! == (.chorus, 1))
        #expect(SongImport.heading("V3")! == (.verse, 3))
        #expect(SongImport.heading("Ending")! == (.outro, 1))
        #expect(SongImport.heading("Very good morning") == nil)
        #expect(SongImport.heading("Chorus of angels sing") == nil)
    }
}

extension SongImportTests {
    @Test("SongSelect text: the writers come from the credits")
    func songSelectWriters() throws {
        let text = "Holy, Holy, Holy\n\nVerse 1\nHoly holy holy\n\nCCLI Song # 1156\nReginald Heber | John Bacchus Dykes\nPublic Domain\n"
        let song = try #require(try SongImport.songs(from: write(text, "holy2.txt")).first)
        #expect(song.author == "Reginald Heber, John Bacchus Dykes")
    }
}
