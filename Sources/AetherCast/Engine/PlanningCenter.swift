import Foundation
import SwiftUI

/// Loads a Planning Center Services plan into the order of service. Uses a personal access
/// token (Planning Center → API → Personal Access Tokens) and the documented Services v2 API.
@MainActor
public final class PlanningCenter: ObservableObject {
    public static let shared = PlanningCenter()

    public struct ServiceType: Identifiable, Hashable, Sendable { public let id: String; public let name: String }
    public struct Plan: Identifiable, Hashable, Sendable { public let id: String; public let title: String; public let dates: String }

    @Published public var applicationID: String { didSet { save(applicationID, "appID") } }
    /// Stored like the stream key: in the app's preferences.
    @Published public var secret: String { didSet { save(secret, "secret") } }
    @Published public private(set) var serviceTypes: [ServiceType] = []
    @Published public private(set) var plans: [Plan] = []
    @Published public private(set) var isBusy = false
    @Published public private(set) var problem: String?

    public var hasCredentials: Bool {
        !applicationID.trimmingCharacters(in: .whitespaces).isEmpty && !secret.trimmingCharacters(in: .whitespaces).isEmpty
    }

    static let base = URL(string: "https://api.planningcenteronline.com/services/v2/")!
    /// Tests answer requests themselves.
    var fetch: (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    init() {
        applicationID = UserDefaults.standard.string(forKey: "planningCenter.appID") ?? ""
        secret = UserDefaults.standard.string(forKey: "planningCenter.secret") ?? ""
    }

    private func save(_ value: String, _ key: String) { UserDefaults.standard.set(value, forKey: "planningCenter.\(key)") }

    // MARK: Requests

    private func get(_ path: String) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: path, relativeTo: Self.base)!)
        let login = Data("\(applicationID.trimmingCharacters(in: .whitespaces)):\(secret.trimmingCharacters(in: .whitespaces))".utf8)
        request.setValue("Basic \(login.base64EncodedString())", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 20
        let (data, response) = try await fetch(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: break
        case 401, 403: throw Failure.message("Planning Center didn't accept the Application ID and Secret.")
        case 404: throw Failure.message("That plan isn't in Planning Center any more.")
        case 429: throw Failure.message("Planning Center asked us to slow down. Try again in a minute.")
        default: throw Failure.message("Planning Center answered with an error (\(status)).")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.message("Planning Center sent something unexpected.")
        }
        return json
    }

    enum Failure: LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let text) = self { return text } else { return nil } }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        isBusy = true
        problem = nil
        Task {
            do { try await work() } catch {
                problem = (error as? Failure)?.errorDescription ?? "Couldn't reach Planning Center: \(error.localizedDescription)"
            }
            isBusy = false
        }
    }

    // MARK: Service types and plans

    public func loadServiceTypes() {
        run { [self] in
            let json = try await get("service_types?per_page=100")
            serviceTypes = Self.records(json).map { ServiceType(id: $0.id, name: $0.attributes["name"] as? String ?? "Service") }
        }
    }

    public func loadPlans(for type: ServiceType) {
        run { [self] in
            let json = try await get("service_types/\(type.id)/plans?filter=future&order=sort_date&per_page=12")
            plans = Self.records(json).map {
                Plan(id: $0.id, title: ($0.attributes["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Untitled plan",
                     dates: $0.attributes["dates"] as? String ?? "")
            }
        }
    }

    /// The plan as order-of-service items. Replaces or adds to the current order.
    public func load(plan: Plan, of type: ServiceType, into fusion: FusionEngine, replacing: Bool) {
        run { [self] in
            let json = try await get("service_types/\(type.id)/plans/\(plan.id)/items?include=song,arrangement&per_page=100")
            let items = Self.scheduleItems(from: json)
            guard !items.isEmpty else { throw Failure.message("That plan has nothing AetherCast can show yet.") }
            if replacing { fusion.schedule = items } else { fusion.schedule += items }
            AppState.shared.showNotice(OperatorNotice(message: "Loaded \(items.count) items from \(plan.title)."))
        }
    }

    // MARK: Converting

    struct Record { let type: String; let id: String; let attributes: [String: Any]; let relationships: [String: Any] }

    static func records(_ json: [String: Any], key: String = "data") -> [Record] {
        ((json[key] as? [[String: Any]]) ?? []).map {
            Record(type: $0["type"] as? String ?? "", id: $0["id"] as? String ?? "",
                   attributes: $0["attributes"] as? [String: Any] ?? [:], relationships: $0["relationships"] as? [String: Any] ?? [:])
        }
    }

    static func relatedID(_ record: Record, _ name: String) -> String? {
        ((record.relationships[name] as? [String: Any])?["data"] as? [String: Any])?["id"] as? String
    }

    static func scheduleItems(from json: [String: Any]) -> [ScheduleItem] {
        let included = records(json, key: "included")
        let songs = Dictionary(included.filter { $0.type == "Song" }.map { ($0.id, $0.attributes) }, uniquingKeysWith: { a, _ in a })
        let arrangements = Dictionary(included.filter { $0.type == "Arrangement" }.map { ($0.id, $0.attributes) }, uniquingKeysWith: { a, _ in a })
        var result: [ScheduleItem] = []
        for item in records(json) {
            let title = (item.attributes["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            switch item.attributes["item_type"] as? String ?? "item" {
            case "header":
                continue
            case "song":
                let info = relatedID(item, "song").flatMap { songs[$0] } ?? [:]
                let lyrics = relatedID(item, "arrangement").flatMap { arrangements[$0]?["lyrics"] as? String } ?? ""
                result.append(MainActor.assumeIsolated { song(title: info["title"] as? String ?? title,
                                                              author: info["author"] as? String ?? "",
                                                              ccli: (info["ccli_number"] as? Int).map(String.init) ?? (info["ccli_number"] as? String ?? ""),
                                                              lyrics: lyrics) })
            default:
                if let reading = scripture(title, description: item.attributes["description"] as? String) {
                    result.append(reading)
                } else if !title.isEmpty {
                    let notes = (item.attributes["description"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    result.append(ScheduleItem(title: title, subtitle: "From Planning Center", type: .media,
                                               slides: [PresentationSlide(title: title, bodyText: notes.isEmpty ? title : notes)]))
                }
            }
        }
        return result
    }

    /// The library's copy if there is one; otherwise the plan's lyrics; otherwise a placeholder.
    @MainActor
    static func song(title: String, author: String, ccli: String, lyrics: String) -> ScheduleItem {
        let probe = Song(title: title, author: author, ccliNumber: ccli, sections: [])
        if let known = SongStore.shared.match(probe) ?? SongStore.shared.songs.first(where: {
            !ccli.isEmpty && $0.ccliNumber == ccli
        }) {
            return ScheduleItem.song(known)
        }
        let cleaned = lyrics.replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
        let sections = SongImport.sections(fromLyrics: cleaned)
        if !sections.isEmpty {
            return ScheduleItem.song(Song(title: title, author: author, ccliNumber: ccli, sections: sections))
        }
        return ScheduleItem(title: title, subtitle: author.isEmpty ? "Lyrics not in your library" : author, type: .song,
                            slides: [PresentationSlide(title: title, bodyText: "\(title)\n(Add the lyrics in Songs)")])
    }

    /// "Scripture: John 3:16-21", "Reading - Psalm 23", or a reference in the description.
    static func scripture(_ title: String, description: String?) -> ScheduleItem? {
        let candidates = [title, title.components(separatedBy: CharacterSet(charactersIn: ":-–—")).dropFirst().joined(separator: ":"),
                          description ?? ""]
        for text in candidates {
            let parsed = SpokenReferenceParser.bible.references(in: text)
            guard let passage = parsed.first, passage.startVerse != nil || text.lowercased().contains(passage.book.lowercased()) else { continue }
            let (verses, _) = VerseFinder.verses(for: passage, translation: .kjv)
            let chosen = passage.startVerse == nil ? verses
                : verses.filter { $0.verse >= passage.startVerse! && $0.verse <= (passage.endVerse ?? passage.startVerse!) }
            if let item = ScheduleItem.scripture(chosen) { return item }
        }
        return nil
    }
}

/// Settings → Songs & Files → Planning Center.
struct PlanningCenterSettings: View {
    @ObservedObject var center: PlanningCenter
    @State private var serviceType: PlanningCenter.ServiceType?
    @State private var plan: PlanningCenter.Plan?
    @State private var replacing = true

    var body: some View {
        SettingsGroup(title: "Planning Center",
                      footnote: "Create a personal access token in Planning Center (api.planningcenteronline.com → Personal Access Tokens) and paste both parts here. Songs use your library's copy when it has one, otherwise the plan's lyrics.") {
            SettingsRow(label: "Application ID") {
                TextField("Application ID", text: $center.applicationID).textFieldStyle(.roundedBorder).frame(width: 300)
            }
            SettingsRow(label: "Secret") {
                SecureField("Secret", text: $center.secret).textFieldStyle(.roundedBorder).frame(width: 300)
            }
            SettingsRow(label: "Service type") {
                HStack {
                    Picker("Service type", selection: $serviceType) {
                        Text("Choose…").tag(PlanningCenter.ServiceType?.none)
                        ForEach(center.serviceTypes) { Text($0.name).tag(PlanningCenter.ServiceType?.some($0)) }
                    }
                    .labelsHidden().frame(width: 220)
                    .onChange(of: serviceType) { _, type in plan = nil; if let type { center.loadPlans(for: type) } }
                    Button("Connect") { center.loadServiceTypes() }.disabled(!center.hasCredentials || center.isBusy)
                }
            }
            if serviceType != nil {
                SettingsRow(label: "Plan") {
                    HStack {
                        Picker("Plan", selection: $plan) {
                            Text("Choose…").tag(PlanningCenter.Plan?.none)
                            ForEach(center.plans) { Text("\($0.dates)  \($0.title)").tag(PlanningCenter.Plan?.some($0)) }
                        }
                        .labelsHidden().frame(width: 260)
                        Picker("", selection: $replacing) {
                            Text("Replace order").tag(true)
                            Text("Add to order").tag(false)
                        }
                        .labelsHidden().fixedSize()
                        Button("Load") {
                            if let plan, let serviceType { center.load(plan: plan, of: serviceType, into: AppState.shared.fusion, replacing: replacing) }
                        }
                        .disabled(plan == nil || center.isBusy)
                    }
                }
            }
            if let problem = center.problem {
                Text(problem).settingsNote().padding(.horizontal, 12).padding(.bottom, 10)
            } else if center.isBusy {
                Text("Talking to Planning Center…").settingsNote().padding(.horizontal, 12).padding(.bottom, 10)
            }
        }
    }
}
