import Foundation
import Security
import Network
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

// AetherLink: the local-network API shared with AetherCast for Windows
// (docs/AETHERLINK.md). Phones (remote page), Bitfocus Companion and other
// AetherCast desks use it. Off until turned on in Settings › Remote & Link.

public struct LinkRequest: Sendable {
    public var method: String
    public var path: String
    public var query: [String: String]
    public var headers: [String: String]
    public var body: Data
}

public struct LinkResponse: Sendable {
    public var status: Int
    public var contentType: String
    public var body: Data

    static func json(_ object: Any, status: Int = 200) -> LinkResponse {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
        return LinkResponse(status: status, contentType: "application/json", body: data)
    }
    static func error(_ message: String, status: Int) -> LinkResponse {
        json(["ok": false, "error": message], status: status)
    }
}

public struct PairedDevice: Codable, Hashable, Identifiable, Sendable {
    public var id: String { token }
    public var name: String
    var token: String
    public var pairedAt: Date
}

// MARK: - Access

/// Who may use the remote: paired devices by token, others by PIN, with lockouts so a
/// short PIN can't be guessed, and no requests from other websites. Used only on the server queue.
struct LinkGuard {
    enum Decision: Equatable { case allowed, wrongCredentials, lockedOut(seconds: Int), foreignSite }

    /// Wrong PINs one address may send before it's locked out, and for how long.
    static let perAddressLimit = 5
    /// Wrong PINs from everyone together before PINs are refused for a while.
    static let overallLimit = 20
    static let lockout: TimeInterval = 600
    static let overallLockout: TimeInterval = 300
    static let window: TimeInterval = 600

    var pin = ""
    var tokens: Set<String> = []
    private var failures: [String: [Date]] = [:]
    private var allFailures: [Date] = []
    private var lockedUntil: [String: Date] = [:]
    private var pinsLockedUntil: Date?

    /// Requests from a page on another site carry its Origin; this server's own page and
    /// apps like Companion either send none or this host's.
    static func isForeign(origin: String?, host: String?) -> Bool {
        guard let origin, !origin.isEmpty, origin != "null" else { return origin == "null" }
        guard let host, let url = URL(string: origin), let originHost = url.host else { return true }
        let port = url.port.map { ":\($0)" } ?? ""
        return (originHost + port).lowercased() != host.lowercased()
    }

    mutating func check(pin given: String?, token: String?, address: String, origin: String?, host: String?,
                        now: Date = Date()) -> Decision {
        if Self.isForeign(origin: origin, host: host) { return .foreignSite }
        if let token, !token.isEmpty, tokens.contains(token) { return .allowed }
        if let until = lockedUntil[address], until > now { return .lockedOut(seconds: Int(until.timeIntervalSince(now).rounded(.up))) }
        if let until = pinsLockedUntil, until > now { return .lockedOut(seconds: Int(until.timeIntervalSince(now).rounded(.up))) }
        if !pin.isEmpty, let given, Self.equal(given, pin) {
            failures[address] = nil
            return .allowed
        }
        guard (given ?? "").isEmpty == false || (token ?? "").isEmpty == false else { return .wrongCredentials }
        // Count the wrong guess.
        let recent = (failures[address] ?? []).filter { now.timeIntervalSince($0) < Self.window } + [now]
        failures[address] = recent
        allFailures = allFailures.filter { now.timeIntervalSince($0) < Self.window } + [now]
        if recent.count >= Self.perAddressLimit {
            lockedUntil[address] = now.addingTimeInterval(Self.lockout)
            failures[address] = nil
        }
        if allFailures.count >= Self.overallLimit {
            pinsLockedUntil = now.addingTimeInterval(Self.overallLockout)
            allFailures.removeAll()
        }
        return .wrongCredentials
    }

    /// Compares without stopping at the first difference, so timing doesn't reveal the PIN.
    static func equal(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        return zip(x, y).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    static func newToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func newPin() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }
}

// MARK: - HTTP server

/// A small HTTP/1.1 server with Server-Sent Events. All networking runs on `queue`;
/// requests that need the app go to `handler`, which runs on the main actor.
final class LinkHTTPServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "aethercast.link.server")
    private var listener: NWListener?
    private var sseClients: [ObjectIdentifier: NWConnection] = [:]
    private var latestState = "{}"
    private var guardrail = LinkGuard()
    private var pingTimer: DispatchSourceTimer?
    /// Called on the main actor when a device pairs, with its name and token.
    var onPair: (@Sendable (String, String) -> Void)?
    var handler: (@Sendable (LinkRequest) async -> LinkResponse)?
    var remotePage = Data()
    var info: [String: String] = [:]

    func start(port: UInt16, pin: String, tokens: Set<String>, serviceName: String, txt: [String: String],
               onState: @escaping @Sendable (Bool, String?) -> Void) {
        queue.async { [self] in
            stopLocked()
            guardrail.pin = pin
            guardrail.tokens = tokens
            guard let nwPort = NWEndpoint.Port(rawValue: port) else { onState(false, "That port number isn't valid."); return }
            do {
                let params = NWParameters.tcp
                params.allowLocalEndpointReuse = true
                let listener = try NWListener(using: params, on: nwPort)
                listener.service = NWListener.Service(name: serviceName, type: "_aethercast._tcp",
                                                      domain: nil, txtRecord: NWTXTRecord(txt))
                listener.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
                listener.stateUpdateHandler = { state in
                    switch state {
                    case .ready: onState(true, nil)
                    case .failed(let error): onState(false, "Port \(port) is busy or blocked (\(error.localizedDescription)). Pick another port.")
                    default: break
                    }
                }
                listener.start(queue: queue)
                self.listener = listener
                startPings()
            } catch {
                onState(false, "Couldn't start the remote server: \(error.localizedDescription)")
            }
        }
    }

    func stop() { queue.async { [self] in stopLocked() } }

    private func stopLocked() {
        listener?.cancel()
        listener = nil
        for conn in sseClients.values { conn.cancel() }
        sseClients.removeAll()
        pingTimer?.cancel()
        pingTimer = nil
    }

    func setPin(_ pin: String) { queue.async { [self] in guardrail.pin = pin } }
    /// The phones that may connect without the PIN. Removing any closes the open connections;
    /// whoever is still allowed reconnects by itself.
    func setTokens(_ tokens: Set<String>) {
        queue.async { [self] in
            let lostSome = !guardrail.tokens.isSubset(of: tokens)
            guardrail.tokens = tokens
            guard lostSome else { return }
            for client in sseClients.values { client.cancel() }
            sseClients.removeAll()
        }
    }

    /// Sends the state to every connected remote if it changed.
    func publish(state: String) {
        queue.async { [self] in
            guard state != latestState else { return }
            latestState = state
            let frame = Data("event: state\ndata: \(state)\n\n".utf8)
            for conn in sseClients.values { conn.send(content: frame, completion: .contentProcessed { _ in }) }
        }
    }

    private func startPings() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 15, repeating: 15)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            for conn in self.sseClients.values { conn.send(content: Data(": ping\n\n".utf8), completion: .contentProcessed { _ in }) }
        }
        timer.resume()
        pingTimer = timer
    }

    // MARK: Connections

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private static func address(of conn: NWConnection) -> String {
        if case .hostPort(let host, _) = conn.endpoint { return "\(host)" }
        return "\(conn.endpoint)"
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let request = Self.parse(buffer) {
                self.route(request, conn)
            } else if isComplete || error != nil || buffer.count > 5_000_000 {
                conn.cancel()
            } else {
                self.receive(conn, buffer: buffer)
            }
        }
    }

    static func parse(_ data: Data) -> LinkRequest? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let head = String(data: data[..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEnd.upperBound
        guard data.count - bodyStart >= length else { return nil }
        let target = String(requestLine[1])
        let components = URLComponents(string: "http://localhost\(target)")
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return LinkRequest(method: String(requestLine[0]).uppercased(), path: components?.path ?? target,
                           query: query, headers: headers, body: data[bodyStart..<(bodyStart + length)])
    }

    private func route(_ req: LinkRequest, _ conn: NWConnection) {
        // No cross-site access: other websites can't call this, even with a guessed PIN.
        if req.method == "OPTIONS" { return send(.error("Not allowed", status: 403), conn) }
        switch req.path {
        case "/", "/remote":
            return send(LinkResponse(status: 200, contentType: "text/html; charset=utf-8", body: remotePage), conn)
        case "/api/info":
            var body: [String: Any] = info
            body["api"] = 1
            return send(.json(body), conn)
        default: break
        }
        guard req.path.hasPrefix("/api/") else { return send(.error("Not found", status: 404), conn) }
        let decision = guardrail.check(pin: req.query["pin"] ?? req.headers["x-aethercast-pin"],
                                       token: req.query["token"] ?? req.headers["x-aethercast-token"],
                                       address: Self.address(of: conn), origin: req.headers["origin"], host: req.headers["host"])
        switch decision {
        case .allowed: break
        case .foreignSite: return send(.error("Requests from other websites aren't allowed", status: 403), conn)
        case .lockedOut(let seconds):
            return send(.error("Too many wrong PINs. Try again in \(max(1, seconds / 60 + (seconds % 60 > 0 ? 1 : 0))) minutes.", status: 429), conn)
        case .wrongCredentials: return send(.error("Wrong or missing PIN", status: 401), conn)
        }
        switch req.path {
        case "/api/pair":
            // Swap the PIN for a long token this device keeps.
            guard req.method == "POST" else { return send(.error("Use POST", status: 400), conn) }
            let token = LinkGuard.newToken()
            guardrail.tokens.insert(token)
            let body = (try? JSONSerialization.jsonObject(with: req.body)) as? [String: Any]
            let name = (body?["name"] as? String).map { String($0.prefix(60)) } ?? "Phone"
            let onPair = self.onPair
            Task { @MainActor in onPair?(name, token) }
            return send(.json(["ok": true, "token": token]), conn)
        case "/api/state":
            send(LinkResponse(status: 200, contentType: "application/json", body: Data(latestState.utf8)), conn)
        case "/api/events":
            let head = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nConnection: keep-alive\r\n\r\n"
            conn.send(content: Data((head + "event: state\ndata: \(latestState)\n\n").utf8), completion: .contentProcessed { _ in })
            let id = ObjectIdentifier(conn)
            sseClients[id] = conn
            conn.stateUpdateHandler = { [weak self] state in
                guard let server = self else { return }
                switch state {
                case .failed, .cancelled: server.queue.async { server.sseClients[id] = nil }
                default: break
                }
            }
        default:
            guard let handler else { return send(.error("Not ready", status: 503), conn) }
            Task {
                let response = await handler(req)
                self.queue.async { self.send(response, conn) }
            }
        }
    }

    private func send(_ response: LinkResponse, _ conn: NWConnection) {
        let reason = [200: "OK", 204: "No Content", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found",
                      422: "Unprocessable Entity", 429: "Too Many Requests", 503: "Service Unavailable"][response.status] ?? "OK"
        var head = "HTTP/1.1 \(response.status) \(reason)\r\n"
        head += "Content-Type: \(response.contentType)\r\nContent-Length: \(response.body.count)\r\n"
        head += "X-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nX-Frame-Options: DENY\r\n"
        head += "Cache-Control: no-cache\r\nConnection: close\r\n\r\n"
        var data = Data(head.utf8)
        data.append(response.body)
        conn.send(content: data, completion: .contentProcessed { _ in conn.cancel() })
    }
}

// MARK: - Link manager

public struct LinkPeer: Identifiable, Hashable, Sendable {
    public var id: String { url }
    public var name: String
    public var platform: String
    public var url: String
}

@MainActor
public final class AetherLink: ObservableObject {
    public static let shared = AetherLink()

    private let defaults = UserDefaults.standard
    @Published public var enabled: Bool { didSet { defaults.set(enabled, forKey: "linkEnabled") } }
    @Published public var port: Int { didSet { defaults.set(port, forKey: "linkPort") } }
    @Published public var pin: String { didSet { defaults.set(pin, forKey: "linkPin") } }
    @Published public var deskName: String { didSet { defaults.set(deskName, forKey: "linkName") } }
    @Published public var leadURL: String { didSet { defaults.set(leadURL, forKey: "linkLeadURL") } }
    @Published public var leadPin: String { didSet { defaults.set(leadPin, forKey: "linkLeadPin") } }

    @Published public private(set) var running = false
    @Published public private(set) var addresses: [String] = []
    @Published public private(set) var errorText: String?
    @Published public private(set) var peers: [LinkPeer] = []
    @Published public private(set) var isSearching = false
    @Published public private(set) var isFollowing = false
    @Published public private(set) var followConnected = false
    @Published public private(set) var followStatus = ""
    @Published public private(set) var leadName = ""
    /// Phones and tablets that have paired, by name. Each holds its own token.
    @Published public private(set) var pairedDevices: [PairedDevice] = []

    private let server = LinkHTTPServer()
    private var publishTask: Task<Void, Never>?
    private var followTask: Task<Void, Never>?
    private var browser: NWBrowser?
    private var started = false
    private var lastLeadImageID = ""
    private var lastLeadImageURL: URL?
    private var lastLinkedKey = ""
    private var linkedSlideID = UUID()
    private let linkedItemID = UUID()

    private init() {
        enabled = defaults.bool(forKey: "linkEnabled")
        port = defaults.object(forKey: "linkPort") as? Int ?? 7420
        pin = defaults.string(forKey: "linkPin") ?? LinkGuard.newPin()
        if let data = defaults.data(forKey: "linkPairedDevices"),
           let saved = try? JSONDecoder().decode([PairedDevice].self, from: data) {
            pairedDevices = saved
        }
        deskName = defaults.string(forKey: "linkName") ?? ""
        leadURL = defaults.string(forKey: "linkLeadURL") ?? ""
        leadPin = defaults.string(forKey: "linkLeadPin") ?? ""
        defaults.set(pin, forKey: "linkPin")
    }

    public var displayName: String {
        let trimmed = deskName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? (Host.current().localizedName ?? "AetherCast Mac") : trimmed
    }

    /// Called once at launch.
    public func start() {
        guard !started else { return }
        started = true
        server.remotePage = Self.loadRemotePage()
        server.onPair = { name, token in
            Task { @MainActor in AetherLink.shared.addPairedDevice(name: name, token: token) }
        }
        server.handler = { [weak self] request in
            guard let self else { return .error("Not ready", status: 503) }
            return await self.handle(request)
        }
        publishTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.publish()
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        applyServer()
        if defaults.bool(forKey: "linkFollowing"), !leadURL.isEmpty { follow(url: leadURL, pin: leadPin) }
    }

    /// Starts, restarts or stops the server after a settings change.
    public func applyServer() {
        server.stop()
        running = false
        errorText = nil
        guard enabled else { addresses = []; return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        addresses = Self.lanAddresses()
        server.info = ["app": "AetherCast Studio", "platform": "macos", "version": version, "name": displayName]
        let txt = ["name": displayName, "platform": "macos", "version": version, "api": "1",
                   "ip": addresses.first ?? "", "port": String(port)]
        server.start(port: UInt16(clamping: port), pin: pin, tokens: Set(pairedDevices.map(\.token)),
                     serviceName: displayName, txt: txt) { ok, error in
            Task { @MainActor in
                AetherLink.shared.running = ok
                AetherLink.shared.errorText = error
            }
        }
    }

    public func newPin() {
        pin = LinkGuard.newPin()
        server.setPin(pin)
    }

    func addPairedDevice(name: String, token: String) {
        pairedDevices.append(PairedDevice(name: name, token: token, pairedAt: Date()))
        savePairedDevices()
    }

    /// Phones have to enter the PIN again.
    public func forgetPairedDevices() {
        pairedDevices.removeAll()
        savePairedDevices()
    }

    private func savePairedDevices() {
        if let data = try? JSONEncoder().encode(pairedDevices) { defaults.set(data, forKey: "linkPairedDevices") }
        server.setTokens(Set(pairedDevices.map(\.token)))
    }

    public var remoteURLs: [String] {
        addresses.map { "http://\($0):\(port)/?pin=\(pin)" }
    }

    static func loadRemotePage() -> Data {
        let candidates = [
            Bundle.main.url(forResource: "remote", withExtension: "html"),
            URL(fileURLWithPath: "Sources/AetherCast/Resources/remote.html"),
        ]
        for url in candidates.compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url) { return data }
        }
        return Data("<!doctype html><title>AetherCast</title><p>The remote page is missing from this build.</p>".utf8)
    }

    /// IPv4 addresses on the local network (no loopback / link-local).
    static func lanAddresses() -> [String] {
        var result: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let flags = Int32(cur.pointee.ifa_flags)
            if let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
               flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    if !ip.hasPrefix("169.254.") && !result.contains(ip) { result.append(ip) }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        // Wi-Fi and Ethernet (en*) first.
        return result.sorted { a, b in a.hasPrefix("192.168.") && !b.hasPrefix("192.168.") }
    }

    public func qrImage(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }

    // MARK: State

    private func publish() {
        guard enabled || isFollowing else { return }
        guard let data = try? JSONSerialization.data(withJSONObject: buildState(), options: [.sortedKeys, .withoutEscapingSlashes]),
              let json = String(data: data, encoding: .utf8) else { return }
        server.publish(state: json)
    }

    func buildState() -> [String: Any] {
        let app = AppState.shared
        let fusion = app.fusion
        var presentation: [String: Any] = [
            "clear": fusion.isTextCleared,
            "black": fusion.isBlackout,
            "mode": fusion.projectionMode == .fohOnly ? "foh" : fusion.projectionMode == .streamOnly ? "stream" : "both",
            "item": NSNull(), "slide": NSNull(), "next": NSNull(),
        ]
        if let item = fusion.activeItem, let slide = fusion.activeSlide {
            let index = fusion.schedule.firstIndex { $0.id == item.id } ?? -1
            presentation["item"] = ["index": index, "title": item.title, "kind": Self.kind(item.type)] as [String: Any]
            let image = Self.imageURL(slide)
            var ref = ""
            if item.type == .scripture {
                ref = [slide.headerText, slide.footerText].compactMap { $0 }.joined(separator: " ")
            }
            presentation["slide"] = [
                "index": item.activeSlideIndex, "count": item.slides.count, "label": slide.title,
                "text": slide.bodyText, "ref": ref, "image": image != nil,
                "imageId": image.map { "\($0.lastPathComponent)-\(abs($0.path.hashValue))" } ?? "",
            ] as [String: Any]
            if let next = item.nextSlide {
                presentation["next"] = ["label": next.title, "text": next.bodyText]
            } else if index >= 0, index + 1 < fusion.schedule.count, let first = fusion.schedule[index + 1].slides.first {
                presentation["next"] = ["label": "\(fusion.schedule[index + 1].title) · \(first.title)", "text": first.bodyText]
            }
        }
        let timer = app.stageTimer
        let overlays = app.overlays.map { ["name": $0.name, "on": $0.isActive] as [String: Any] }
            + app.graphics.map { ["name": $0.name, "on": $0.isOnAir] as [String: Any] }
        return [
            "api": 1,
            "platform": "macos",
            "name": displayName,
            "presentation": presentation,
            "service": fusion.schedule.map { ["title": $0.title, "type": Self.kind($0.type)] },
            "switcher": [
                "inputs": app.inputs.enumerated().map { ["number": $0.offset + 1, "name": $0.element.name, "type": "\($0.element.type)"] as [String: Any] },
                "preview": app.previewInputIndex,
                "program": app.programInputIndex,
                "ftb": app.isFTB,
                "overlays": overlays.enumerated().map { pair -> [String: Any] in
                    var o = pair.element
                    o["number"] = pair.offset + 1
                    return o
                },
            ] as [String: Any],
            "stage": [
                "message": app.stageAlert.isActive ? app.stageAlert.message : "",
                "timer": ["title": timer.title, "running": timer.isRunning, "countDown": timer.isCountDown,
                          "seconds": timer.remainingSeconds, "durationSeconds": timer.targetSeconds] as [String: Any],
            ] as [String: Any],
            "output": ["recording": app.broadcast.isRecording, "streaming": app.broadcast.isStreaming, "reconnecting": app.broadcast.isReconnecting],
        ]
    }

    static func kind(_ type: ScheduleItemType) -> String {
        switch type {
        case .song: return "song"
        case .scripture: return "scripture"
        default: return "slides"
        }
    }

    static func imageURL(_ slide: PresentationSlide) -> URL? {
        switch slide.background {
        case .some(.document(let url)), .some(.image(let url)): return url
        default: return nil
        }
    }

    // MARK: Requests

    func handle(_ req: LinkRequest) async -> LinkResponse {
        switch req.path {
        case "/api/command":
            guard req.method == "POST",
                  let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any],
                  let cmd = obj["cmd"] as? String else {
                return .error("Send JSON like {\"cmd\": \"slide.next\"}", status: 400)
            }
            return runCommandResponse(cmd, obj["args"] as? [String: Any] ?? [:])
        case let path where path.hasPrefix("/api/command/"):
            let cmd = String(path.dropFirst("/api/command/".count))
            var args: [String: Any] = [:]
            for (k, v) in req.query where k != "pin" && k != "token" {
                if let n = Int(v) { args[k] = n } else if let d = Double(v) { args[k] = d }
                else if v == "true" || v == "false" { args[k] = v == "true" } else { args[k] = v }
            }
            return runCommandResponse(cmd, args)
        case "/api/service":
            let includeImages = req.query["images"] != "0"
            let app = AppState.shared
            let doc = Interchange.service(title: app.currentProjectName, items: app.fusion.schedule, includeImages: includeImages)
            guard let data = try? Interchange.encode(doc) else { return .error("Couldn't build the service", status: 503) }
            return LinkResponse(status: 200, contentType: "application/json", body: data)
        case "/api/library":
            guard let data = try? Interchange.encode(Interchange.library(from: SongStore.shared)) else {
                return .error("Couldn't build the library", status: 503)
            }
            return LinkResponse(status: 200, contentType: "application/json", body: data)
        case "/api/slide-image":
            guard let slide = AppState.shared.fusion.activeSlide, let url = Self.imageURL(slide),
                  let data = try? Data(contentsOf: url) else {
                return LinkResponse(status: 404, contentType: "text/plain", body: Data("No image slide is live".utf8))
            }
            let type = url.pathExtension.lowercased() == "png" ? "image/png" : "image/jpeg"
            return LinkResponse(status: 200, contentType: type, body: data)
        default:
            return .error("Not found", status: 404)
        }
    }

    private func runCommandResponse(_ cmd: String, _ args: [String: Any]) -> LinkResponse {
        do {
            try run(cmd, args)
            return .json(["ok": true])
        } catch let error as CommandError {
            return .error(error.message, status: error.unknown ? 400 : 422)
        } catch {
            return .error(error.localizedDescription, status: 422)
        }
    }

    struct CommandError: Error {
        var message: String
        var unknown = false
    }

    private func int(_ args: [String: Any], _ key: String) throws -> Int {
        if let n = args[key] as? Int { return n }
        if let d = args[key] as? Double { return Int(d) }
        if let s = args[key] as? String, let n = Int(s) { return n }
        throw CommandError(message: "\(key) must be a number")
    }

    private func optBool(_ args: [String: Any], _ key: String) -> Bool? {
        if let b = args[key] as? Bool { return b }
        if let s = args[key] as? String { return s == "true" || s == "1" }
        if let n = args[key] as? Int { return n != 0 }
        return nil
    }

    /// Runs one AetherLink command (same names and arguments as the Windows app).
    public func run(_ cmd: String, _ args: [String: Any] = [:]) throws {
        let app = AppState.shared
        let fusion = app.fusion
        switch cmd {
        case "slide.next":
            if fusion.activeItem == nil && fusion.slideForwarder == nil { fusion.goLive() } else { fusion.nextSlide() }
        case "slide.prev":
            fusion.previousSlide()
        case "slide.goto":
            let index = try int(args, "index")
            guard let item = fusion.activeItem ?? fusion.cuedItem, item.slides.indices.contains(index) else {
                throw CommandError(message: "There is no slide \(index + 1)")
            }
            fusion.selectSlide(item: item, slideIndex: index)
        case "item.goto":
            let index = try int(args, "index")
            guard fusion.schedule.indices.contains(index), !fusion.schedule[index].slides.isEmpty else {
                throw CommandError(message: "There is no service item \(index + 1)")
            }
            let item = fusion.schedule[index]
            let slide = (try? int(args, "slide")) ?? 0
            fusion.selectSlide(item: item, slideIndex: max(0, min(slide, item.slides.count - 1)))
        case "text.clear":
            fusion.isTextCleared = optBool(args, "on") ?? !fusion.isTextCleared
        case "screen.black":
            fusion.isBlackout = optBool(args, "on") ?? !fusion.isBlackout
        case "switcher.cut":
            if args["input"] != nil {
                let n = try int(args, "input")
                guard app.inputs.indices.contains(n - 1) else { throw CommandError(message: "There is no input \(n)") }
                app.selectProgramInput(n)
            } else {
                app.performCut()
            }
        case "switcher.auto":
            app.performAutoTransition()
        case "switcher.preview":
            let n = try int(args, "input")
            guard app.inputs.indices.contains(n - 1) else { throw CommandError(message: "There is no input \(n)") }
            app.selectPreviewInput(n)
        case "switcher.ftb":
            app.isFTB = optBool(args, "on") ?? !app.isFTB
        case "overlay.toggle":
            let n = try int(args, "number")
            let on = optBool(args, "on")
            if app.overlays.indices.contains(n - 1) {
                let overlay = app.overlays[n - 1]
                if on == nil || on != overlay.isActive { app.toggleOverlay(overlay.id) }
            } else if app.graphics.indices.contains(n - 1 - app.overlays.count) {
                let graphic = app.graphics[n - 1 - app.overlays.count]
                if on == nil || on != graphic.isOnAir { app.toggleGraphic(graphic.id) }
            } else {
                throw CommandError(message: "There is no overlay \(n)")
            }
        case "overlay.clear":
            app.clearAllOverlays()
        case "stage.message":
            let text = String((args["text"] as? String ?? "").prefix(200))
            app.stageAlert = StageAlert(message: text, isActive: !text.isEmpty, isUrgent: false)
        case "timer.start":
            app.stageTimer.isRunning = true
        case "timer.pause":
            app.stageTimer.isRunning = false
        case "timer.reset":
            app.stageTimer.elapsedSeconds = 0
            app.stageTimer.isRunning = false
        case "timer.set":
            if args["minutes"] != nil {
                let minutes = try int(args, "minutes")
                guard (0...600).contains(minutes) else { throw CommandError(message: "minutes must be between 0 and 600") }
                app.stageTimer.targetSeconds = minutes * 60
            }
            if let down = optBool(args, "countDown") { app.stageTimer.isCountDown = down }
            if let title = args["title"] as? String { app.stageTimer.title = String(title.prefix(60)) }
            app.stageTimer.elapsedSeconds = 0
            app.stageTimer.isRunning = false
        case "record.start":
            if !app.broadcast.isRecording { app.broadcast.toggleRecording() }
        case "record.stop":
            if app.broadcast.isRecording { app.broadcast.toggleRecording() }
        case "stream.start":
            if !app.broadcast.isStreamOn { app.broadcast.toggleStreaming() }
        case "stream.stop":
            if app.broadcast.isStreamOn { app.broadcast.toggleStreaming() }
        default:
            throw CommandError(message: "Unknown command “\(cmd)”", unknown: true)
        }
    }

    // MARK: Discovery

    public func discover() {
        browser?.cancel()
        peers = []
        isSearching = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_aethercast._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { results, _ in
            let found: [LinkPeer] = results.compactMap { result in
                guard case .bonjour(let txt) = result.metadata, let ip = txt["ip"], !ip.isEmpty else { return nil }
                let port = txt["port"] ?? "7420"
                return LinkPeer(name: txt["name"] ?? "AetherCast", platform: txt["platform"] ?? "", url: "http://\(ip):\(port)")
            }
            Task { @MainActor in
                let me = AetherLink.shared
                let own = Set(me.remoteURLs.map { $0.components(separatedBy: "/?").first ?? $0 })
                me.peers = found.filter { !own.contains($0.url) }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.isSearching = false
        }
    }

    // MARK: Following a lead desk

    static func normalize(_ raw: String) -> String {
        var url = raw.trimmingCharacters(in: .whitespaces)
        if url.isEmpty { return "" }
        if !url.lowercased().hasPrefix("http") { url = "http://" + url }
        while url.hasSuffix("/") { url.removeLast() }
        let hostPart = url.components(separatedBy: "://").last ?? url
        if !hostPart.contains(":") { url += ":7420" }
        return url
    }

    private func leadEndpoint(_ path: String) -> URL? {
        let sep = path.contains("?") ? "&" : "?"
        let pinQuery = leadPin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? leadPin
        return URL(string: "\(leadURL)\(path)\(sep)pin=\(pinQuery)")
    }

    public func follow(url: String, pin: String, name: String = "") {
        leadURL = Self.normalize(url)
        leadPin = pin.trimmingCharacters(in: .whitespaces)
        leadName = name
        defaults.set(true, forKey: "linkFollowing")
        isFollowing = true
        followConnected = false
        followStatus = "Connecting…"
        AppState.shared.fusion.slideForwarder = { [weak self] cmd in
            Task { @MainActor in await self?.sendToLead(cmd) }
        }
        followTask?.cancel()
        followTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let wait = await self?.followOnce() else { return }
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            }
        }
    }

    public func stopFollowing() {
        followTask?.cancel()
        followTask = nil
        defaults.set(false, forKey: "linkFollowing")
        isFollowing = false
        followConnected = false
        followStatus = ""
        AppState.shared.fusion.slideForwarder = nil
        AppState.shared.fusion.showLinked(item: nil, clear: false, black: false)
    }

    /// Seconds to wait before trying the lead desk again after this answer, or nil to stop:
    /// repeating a wrong PIN would only lock this desk out.
    nonisolated static func followRetry(status: Int) -> Double? {
        switch status {
        case 401: return nil
        case 429: return 60
        default: return 3
        }
    }

    /// Follows until the connection ends, then says how long to wait, or nil to stop.
    private func followOnce() async -> Double? {
        guard let url = leadEndpoint("/api/events") else { followStatus = "That address isn't valid."; return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 60 * 60 * 24
        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                followConnected = false
                switch status {
                case 401: followStatus = "The lead desk refused the PIN. Check it and press Follow again."
                case 429: followStatus = "Too many wrong PINs. The lead desk will accept this one again within 10 minutes."
                default: followStatus = "The lead desk answered \(status)."
                }
                return Self.followRetry(status: status)
            }
            followConnected = true
            followStatus = ""
            var event = ""
            for try await line in bytes.lines {
                if Task.isCancelled { return nil }
                if line.hasPrefix("event:") {
                    event = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:"), event == "state" {
                    await applyLead(String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces))
                }
            }
            followConnected = false
            followStatus = "Lost the connection to the lead desk. Retrying…"
        } catch {
            if Task.isCancelled { return nil }
            followConnected = false
            followStatus = "Can't reach the lead desk. Retrying…"
        }
        return 3
    }

    private func applyLead(_ json: String) async {
        guard isFollowing, let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let name = obj["name"] as? String, !name.isEmpty { leadName = name }
        let p = obj["presentation"] as? [String: Any] ?? [:]
        let clear = p["clear"] as? Bool ?? false
        let black = p["black"] as? Bool ?? false
        guard let slideInfo = p["slide"] as? [String: Any] else {
            AppState.shared.fusion.showLinked(item: nil, clear: clear, black: black)
            return
        }
        let item = p["item"] as? [String: Any]
        let label = slideInfo["label"] as? String ?? ""
        let text = slideInfo["text"] as? String ?? ""
        let ref = slideInfo["ref"] as? String ?? ""
        var background: SlideBackground?
        if slideInfo["image"] as? Bool == true, let imageId = slideInfo["imageId"] as? String, !imageId.isEmpty {
            if imageId != lastLeadImageID, let url = leadEndpoint("/api/slide-image"),
               let result = try? await URLSession.shared.data(from: url),
               (result.1 as? HTTPURLResponse)?.statusCode == 200 {
                let imageData = result.0
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-linked-\(abs(imageId.hashValue)).img")
                try? imageData.write(to: file)
                lastLeadImageID = imageId
                lastLeadImageURL = file
            }
            if imageId == lastLeadImageID, let file = lastLeadImageURL { background = .document(file) }
        }
        let key = "\(label)|\(text)|\(ref)|\(lastLeadImageID)"
        if key != lastLinkedKey {
            lastLinkedKey = key
            linkedSlideID = UUID()
        }
        let kind = item?["kind"] as? String
        let type: ScheduleItemType = kind == "song" ? .song : kind == "scripture" ? .scripture : .sermon
        let parts = ref.split(separator: " ")
        var slides = [PresentationSlide(
            id: linkedSlideID, title: label, bodyText: text,
            headerText: ref.isEmpty ? nil : parts.dropLast().joined(separator: " "),
            footerText: ref.isEmpty ? nil : parts.last.map(String.init),
            background: background)]
        if let next = p["next"] as? [String: Any] {
            slides.append(PresentationSlide(title: next["label"] as? String ?? "", bodyText: next["text"] as? String ?? ""))
        }
        let linked = ScheduleItem(id: linkedItemID, title: item?["title"] as? String ?? "", subtitle: "From \(leadName)",
                                  type: type, slides: slides, activeSlideIndex: 0)
        AppState.shared.fusion.showLinked(item: linked, clear: clear, black: black)
    }

    private func sendToLead(_ cmd: String) async {
        guard let url = leadEndpoint("/api/command") else { return }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["cmd": cmd, "args": [String: Any]()])
        _ = try? await URLSession.shared.data(for: request)
    }

    /// Opens the lead desk's service on this desk.
    public func copyServiceFromLead() async {
        guard let url = leadEndpoint("/api/service") else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Interchange.FileError.wrongFormat("service") }
            let doc = try Interchange.decodeService(data)
            let items = (doc.items ?? []).compactMap { Interchange.scheduleItem(from: $0) }
            Interchange.applyImported(items, title: doc.title ?? "Service", to: AppState.shared)
        } catch {
            Interchange.showError("Couldn't copy the service from the lead desk", error)
        }
    }
}
