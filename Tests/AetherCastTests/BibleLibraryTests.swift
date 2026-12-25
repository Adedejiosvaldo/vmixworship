import Foundation
import Testing
@testable import AetherCast

@Suite("More Bibles", .serialized)
@MainActor
struct BibleLibraryTests {
    func file(_ text: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bible-\(UUID()).xml")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test("A Zefania Bible imports and reads like the bundled ones; removing it takes it away")
    func zefania() throws {
        let xml = """
        <?xml version="1.0"?><XMLBIBLE biblename="Test"><BIBLEBOOK bnumber="43" bname="John"><CHAPTER cnumber="3">
        <VERS vnumber="16">For God so loved the world <NOTE>a note</NOTE>that he gave</VERS>
        <VERS vnumber="17">For God sent not his Son</VERS></CHAPTER></BIBLEBOOK></XMLBIBLE>
        """
        let count = try BibleLibrary.shared.importFile(file(xml), code: "tzf", name: "Test Zefania")
        defer { BibleLibrary.shared.remove(code: "TZF") }
        #expect(count == 2)
        let translation = try #require(BibleTranslation.withCode("TZF"))
        #expect(translation.displayName == "Test Zefania" && !translation.isBuiltIn && !translation.isOnline)
        let verses = BibleEngine.shared.getVersesForChapter(book: "John", chapter: 3, translation: translation)
        #expect(verses.map(\.verse) == [16, 17])
        #expect(verses[0].text == "For God so loved the world that he gave")
        // The bundled Bibles are unaffected.
        #expect(BibleEngine.shared.getVersesForChapter(book: "John", chapter: 3, translation: .kjv).count == 36)
        BibleLibrary.shared.remove(code: "TZF")
        #expect(BibleTranslation.withCode("TZF") == nil)
    }

    @Test("OSIS, both with verses as elements and as milestones")
    func osis() {
        let contained = #"<osis><osisText><div type="book" osisID="Ps"><chapter osisID="Ps.23"><title>A Psalm</title><verse osisID="Ps.23.1">The LORD is my shepherd</verse><verse osisID="Ps.23.2">He maketh me</verse></chapter></div></osisText></osis>"#
        let a = BibleFileReader.verses(from: Data(contained.utf8))
        #expect(a.map(\.book) == [19, 19] && a.map(\.verse) == [1, 2] && a[0].text == "The LORD is my shepherd")
        let milestones = #"<osis><chapter sID="Rom.8"/><verse sID="Rom.8.28"/>And we know <note>n</note>that all things<verse eID="Rom.8.28"/><verse sID="Rom.8.29"/>For whom<verse eID="Rom.8.29"/></osis>"#
        let b = BibleFileReader.verses(from: Data(milestones.utf8))
        #expect(b.count == 2 && b[0].book == 45 && b[0].chapter == 8 && b[0].text == "And we know that all things")
    }

    @Test("A bundled translation's short code can't be reused")
    func reservedCodes() throws {
        #expect(throws: BibleLibrary.ImportFailure.self) {
            _ = try BibleLibrary.shared.importFile(file("<XMLBIBLE/>"), code: "KJV", name: "Mine")
        }
    }

    @Test("Translations saved by older versions still open")
    func compatibility() throws {
        let old = try JSONDecoder().decode([BibleTranslation].self, from: Data(#"["KJV (King James Version)","WEB (World English Bible)"]"#.utf8))
        #expect(old == [.kjv, .web])
        #expect(String(data: try JSONEncoder().encode(BibleTranslation.gnv), encoding: .utf8) == #""GNV (Geneva Bible 1599)""#)
        #expect(BibleTranslation.kjv.code == "KJV" && BibleTranslation.kjv.displayName == "King James")
        #expect(BibleTranslation.builtIn.count == 11)
    }

    @Test("A service keeps a translation's name and copyright, even where it isn't installed")
    func interchange() throws {
        let nip = BibleTranslation(rawValue: "NIP")
        var item = try #require(ScheduleItem.scripture([ScriptureVerse(book: "John", chapter: 3, verse: 16, text: "Words", translation: nip)]))
        for i in item.slides.indices { item.slides[i].footerText = "NIP · © Some · Publisher" }
        let shared = try #require(Interchange.item(from: item, includeImages: false))
        #expect(shared.translation == "NIP" && shared.copyright == "© Some · Publisher")
        let back = try #require(Interchange.scheduleItem(from: shared))
        #expect(back.slides.first?.footerText == "NIP · © Some · Publisher")
        // A plain one is unchanged.
        let kjv = try #require(ScheduleItem.scripture([ScriptureVerse(book: "John", chapter: 3, verse: 16, text: "Words", translation: .kjv)]))
        let plain = try #require(Interchange.item(from: kjv, includeImages: false))
        #expect(plain.translation == "KJV" && plain.copyright == nil)
        #expect(Interchange.scheduleItem(from: plain)?.slides.first?.footerText == "KJV")
    }

    @Test("API.Bible: chapters come back as verses, with the copyright, using the church's key")
    func online() async throws {
        let content = "  [16] For God so loved the world, that he gave his only Son. [17] For God did not send his Son "
        #expect(OnlineBibles.parse(content).map(\.0) == [16, 17])
        #expect(OnlineBibles.parse(content)[1].1 == "For God did not send his Son")

        let saved = OnlineBibles.fetch
        defer { OnlineBibles.fetch = saved }
        final class Box: @unchecked Sendable { var request: URLRequest? }
        let box = Box()
        OnlineBibles.fetch = { request in
            box.request = request
            let body: [String: Any] = ["data": ["content": content, "copyright": "© Test Publisher"], "meta": ["fumsToken": "x"]]
            return (try JSONSerialization.data(withJSONObject: body), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let result = try await OnlineBibles.chapter(bibleID: "abc123", book: 43, chapter: 3, key: "KEY")
        #expect(result.verses.count == 2 && result.copyright == "© Test Publisher")
        #expect(box.request?.value(forHTTPHeaderField: "api-key") == "KEY")
        #expect(box.request?.url?.absoluteString.hasPrefix("https://rest.api.bible/v1/bibles/abc123/chapters/JHN.3?") == true)

        // Added as an online Bible, a chapter arrives in the background, then reads normally.
        OnlineBibles.shared.add(.init(id: "abc123", abbreviation: "TOL", name: "Test Online", language: "English"))
        defer { BibleLibrary.shared.remove(code: "TOL") }
        let translation = try #require(BibleTranslation.withCode("TOL"))
        #expect(translation.isOnline)
        #expect(BibleEngine.shared.getVersesForChapter(book: "John", chapter: 3, translation: translation).isEmpty) // fetching
        let deadline = Date().addingTimeInterval(10)
        var verses: [ScriptureVerse] = []
        while verses.isEmpty && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
            verses = BibleEngine.shared.getVersesForChapter(book: "John", chapter: 3, translation: translation)
        }
        #expect(verses.map(\.verse) == [16, 17])
        try await Task.sleep(nanoseconds: 100_000_000)
        // The slide footer carries the copyright.
        #expect(ScheduleItem.scripture(verses)?.slides.first?.footerText == "TOL · © Test Publisher")
    }
}
