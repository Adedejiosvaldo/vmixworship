import Testing
import Foundation
@testable import AetherCast

/// The shared file format must read files written by the Windows app and agree on ids.
@Suite("Shared file format")
struct InterchangeTests {
    @Test("Stable ids match the Windows app (songs.js stableUuid)")
    func stableIds() {
        #expect(Interchange.uuid("pco-song-12345").uuidString == "3F3CB0AB-DC86-5D73-A93E-C8D19E4F4485")
        #expect(Interchange.uuid("hello").uuidString == "A430D846-80AA-5D0B-BB28-7355D8BEFDFD")
        #expect(Interchange.uuid("Ünïcødé").uuidString == "3F3E0B2C-3497-5500-B7C6-830F99CA32F2")
        let real = "6F1C2A4E-9C1B-4B7A-8E2E-2F7D3C1B0A11"
        #expect(Interchange.uuid(real).uuidString == real)
    }
    
    @Test("Reads a song and a service written by the Windows app")
    func readsWindowsFiles() throws {
        let json = """
        {"format":"aethercast.service","version":1,"title":"Sunday","createdBy":"AetherCast Studio 1.0.0 (Windows)",
         "items":[
          {"type":"song","title":"Way Maker","song":{"id":"c56f8f74-c995-4825-805c-b9d023d47589","title":"Way Maker","author":"Sinach","key":"E","tempo":68,"ccli":"7115744",
            "sections":[{"type":"Verse","number":1,"lyrics":"You are here"},{"type":"Chorus","number":0,"lyrics":"Way maker"},{"type":"Ending","number":0,"lyrics":"That is who You are"}],
            "updatedAt":"2026-11-08T07:00:00.123Z","extraField":true}},
          {"type":"scripture","title":"John 3:16","translation":"KJV","verses":[{"book":"John","chapter":3,"verse":16,"text":"For God so loved"}]},
          {"type":"slides","title":"Welcome","slides":[{"label":"Slide 1","text":"Hello"}]},
          {"type":"something-new","title":"Skipped"}
         ]}
        """
        let doc = try Interchange.decodeService(Data(json.utf8))
        #expect(doc.items?.count == 4)
        let song = Interchange.song(from: doc.items![0].song!)
        #expect(song.id.uuidString == "C56F8F74-C995-4825-805C-B9D023D47589")
        #expect(song.sections.map(\.type) == [.verse, .chorus, .verse])
        #expect(song.ccliNumber == "7115744")
        #expect(song.updatedAt != nil)
        #expect(doc.items![1].verses?.first?.verse == 16)
    }
    
    @Test("Library merge keeps newer edits and honours deletions")
    func merge() {
        let old = Date(timeIntervalSince1970: 1_000)
        let new = Date(timeIntervalSince1970: 2_000)
        let id = UUID()
        let a = Song(id: id, title: "A", author: "", sections: [], updatedAt: old)
        let b = Song(id: id, title: "A (edited)", author: "", sections: [], updatedAt: new)
        let gone = Song(title: "Gone", author: "", sections: [], updatedAt: old)
        let deletion = LibraryDeletion(id: gone.id.uuidString, at: Interchange.isoString(Date()))
        let merged = Interchange.merge(([a, gone], []), ([b], [deletion]))
        #expect(merged.songs.map(\.title) == ["A (edited)"])
        #expect(merged.deleted.contains { $0.id == gone.id.uuidString.uppercased() })
    }
    
    @Test("Song round-trips through the shared format")
    func roundTrip() throws {
        let song = Song(title: "Amazing Grace", author: "John Newton", key: "G", ccliNumber: "22025",
                        sections: [SongSection(type: .verse, number: 1, lyrics: "Amazing grace"),
                                   SongSection(type: .chorus, number: 0, lyrics: "My chains are gone")])
        let data = try Interchange.encode(Interchange.song(song))
        let back = Interchange.song(from: try JSONDecoder().decode(InterchangeSong.self, from: data))
        #expect(back.id == song.id)
        #expect(back.sections.map(\.lyrics) == song.sections.map(\.lyrics))
        #expect(back.ccliNumber == "22025")
    }
}
