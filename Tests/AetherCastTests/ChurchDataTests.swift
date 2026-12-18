import Foundation
import Testing
@testable import AetherCast

@Suite("Planning Center")
@MainActor
struct PlanningCenterTests {
    /// A plan as Planning Center's Services API returns it, with its songs and arrangements included.
    static let plan: [String: Any] = [
        "data": [
            ["type": "Item", "id": "1", "attributes": ["title": "Welcome", "item_type": "header"]],
            ["type": "Item", "id": "2", "attributes": ["title": "Be Thou My Vision", "item_type": "song"],
             "relationships": ["song": ["data": ["type": "Song", "id": "s1"]], "arrangement": ["data": ["type": "Arrangement", "id": "a1"]]]],
            ["type": "Item", "id": "3", "attributes": ["title": "Scripture: John 3:16-17", "item_type": "item"]],
            ["type": "Item", "id": "4", "attributes": ["title": "Announcements", "item_type": "item", "description": "Picnic next Sunday"]],
            ["type": "Item", "id": "5", "attributes": ["title": "New Song Nobody Has", "item_type": "song"],
             "relationships": ["song": ["data": ["type": "Song", "id": "s2"]]]],
        ],
        "included": [
            ["type": "Song", "id": "s1", "attributes": ["title": "Be Thou My Vision Test", "author": "Mary Byrne", "ccli_number": 30639]],
            ["type": "Arrangement", "id": "a1", "attributes": ["lyrics": "Verse 1\n[D]Be Thou my vision\nO Lord of my heart\n\nVerse 2\nBe Thou my wisdom"]],
            ["type": "Song", "id": "s2", "attributes": ["title": "New Song Nobody Has", "author": "", "ccli_number": NSNull()]],
        ],
    ]

    @Test("A plan becomes the order of service: songs, readings and other items; headers are skipped")
    func convertsPlan() {
        let items = PlanningCenter.scheduleItems(from: Self.plan)
        #expect(items.map(\.title) == ["Be Thou My Vision Test", "John 3:16-17", "Announcements", "New Song Nobody Has"])
        // Lyrics from the plan, with the chord in brackets removed.
        #expect(items[0].type == .song)
        #expect(items[0].slides.count == 2 && items[0].slides[0].bodyText == "Be Thou my vision\nO Lord of my heart")
        #expect(items[0].slides[0].footerText?.contains("CCLI 30639") == true)
        #expect(items[1].type == .scripture && items[1].slides.count == 2)
        #expect(items[2].slides.first?.bodyText == "Picnic next Sunday")
        // No lyrics anywhere: a placeholder that says so.
        #expect(items[3].subtitle == "Lyrics not in your library")
    }

    @Test("A song already in the library uses the library's copy")
    func prefersLibrary() {
        let known = SongStore.shared.save(Song(title: "Library Hymn \(UUID())", author: "Someone", ccliNumber: "998877",
                                               sections: [SongSection(type: .verse, lyrics: "From the library")]))
        let item = PlanningCenter.song(title: "a different title", author: "", ccli: "998877", lyrics: "Verse 1\nFrom the plan")
        #expect(item.title == known.title && item.slides.first?.bodyText == "From the library")
    }

    @Test("Connecting: service types and plans, and a wrong token says so")
    func requests() async throws {
        let center = PlanningCenter()
        let saved = (center.applicationID, center.secret)
        defer { center.applicationID = saved.0; center.secret = saved.1 }
        center.applicationID = "app"
        center.secret = "secret"
        var seen: [URLRequest] = []
        center.fetch = { request in
            seen.append(request)
            let body: [String: Any] = request.url!.path.hasSuffix("service_types")
                ? ["data": [["type": "ServiceType", "id": "77", "attributes": ["name": "Sunday Morning"]]]]
                : ["data": [["type": "Plan", "id": "9", "attributes": ["title": "Advent 3", "dates": "December 20, 2026"]]]]
            return (try JSONSerialization.data(withJSONObject: body), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        center.loadServiceTypes()
        try await waitFor { !center.isBusy && !center.serviceTypes.isEmpty }
        #expect(center.serviceTypes == [.init(id: "77", name: "Sunday Morning")])
        #expect(seen.first?.value(forHTTPHeaderField: "Authorization") == "Basic \(Data("app:secret".utf8).base64EncodedString())")
        center.loadPlans(for: center.serviceTypes[0])
        try await waitFor { !center.isBusy && !center.plans.isEmpty }
        #expect(center.plans.first?.title == "Advent 3")
        #expect(seen.last?.url?.absoluteString.contains("service_types/77/plans?filter=future") == true)

        center.fetch = { request in (Data("{}".utf8), HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!) }
        center.loadServiceTypes()
        try await waitFor { center.problem != nil }
        #expect(center.problem?.contains("didn't accept") == true)
    }

    func waitFor(_ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { Issue.record("Timed out"); return }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}

@Suite("Song use for CCLI")
@MainActor
struct SongUsageTests {
    func freshLog() -> SongUsageLog {
        let log = SongUsageLog(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("song-use-\(UUID()).json"))
        log.isRecording = true
        return log
    }

    @Test("A song counts once per day, and its CCLI number comes from the slides")
    func countsOncePerDay() {
        let log = freshLog()
        let song = ScheduleItem.song(Song(title: "It Is Well", author: "Spafford", ccliNumber: "25376",
                                          sections: [SongSection(type: .verse, lyrics: "When peace")]))
        let sunday = DateComponents(calendar: .current, year: 2026, month: 12, day: 6, hour: 10).date!
        log.record(song, at: sunday)
        log.record(song, at: sunday.addingTimeInterval(1800))     // same service
        log.record(song, at: sunday.addingTimeInterval(7 * 86400)) // next week
        log.record(ScheduleItem(title: "Notices", subtitle: "", type: .media, slides: []), at: sunday) // not a song
        #expect(log.entries.count == 2)
        #expect(log.entries.allSatisfy { $0.ccliNumber == "25376" })

        let report = log.report(from: sunday.addingTimeInterval(-86400), to: sunday.addingTimeInterval(8 * 86400))
        #expect(report.count == 1 && report[0].count == 2)
        let csv = log.csv(from: sunday, to: sunday.addingTimeInterval(8 * 86400))
        #expect(csv.hasPrefix("Title,Author,CCLI Song Number,Times Used,Dates\n"))
        #expect(csv.contains("It Is Well,Spafford,25376,2,2026-12-06 2026-12-13"))
        // Outside the dates: nothing.
        #expect(log.report(from: sunday.addingTimeInterval(30 * 86400), to: sunday.addingTimeInterval(40 * 86400)).isEmpty)
    }

    @Test("Turned off, nothing is recorded; commas in titles are quoted in the report")
    func offAndQuoting() {
        let log = freshLog()
        log.isRecording = false
        let item = ScheduleItem.song(Song(title: "Holy, Holy, Holy", author: "Heber", sections: [SongSection(type: .verse, lyrics: "x")]))
        log.record(item)
        #expect(log.entries.isEmpty)
        log.isRecording = true
        log.record(item)
        #expect(log.csv(from: Date(), to: Date()).contains("\"Holy, Holy, Holy\""))
    }
}
