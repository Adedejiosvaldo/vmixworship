import Foundation
import Testing
@testable import AetherCast

@Suite("Phone remote security")
struct LinkSecurityTests {
    let host = "192.168.1.20:7420"

    @Test("The right PIN or a paired token works; a wrong one doesn't")
    func credentials() {
        var g = LinkGuard()
        g.pin = "482913"
        g.tokens = ["abc123"]
        #expect(g.check(pin: "482913", token: nil, address: "a", origin: nil, host: host) == .allowed)
        #expect(g.check(pin: nil, token: "abc123", address: "a", origin: nil, host: host) == .allowed)
        #expect(g.check(pin: "000000", token: nil, address: "a", origin: nil, host: host) == .wrongCredentials)
        #expect(g.check(pin: nil, token: "nope", address: "a", origin: nil, host: host) == .wrongCredentials)
        #expect(g.check(pin: nil, token: nil, address: "a", origin: nil, host: host) == .wrongCredentials)
        #expect(g.check(pin: "", token: nil, address: "a", origin: nil, host: host) == .wrongCredentials)
    }

    @Test("Five wrong PINs lock that device out for ten minutes, even with the right PIN")
    func perAddressLockout() {
        var g = LinkGuard()
        g.pin = "482913"
        let start = Date()
        for i in 0..<5 {
            #expect(g.check(pin: "11111\(i)", token: nil, address: "phone", origin: nil, host: host, now: start) == .wrongCredentials)
        }
        #expect(g.check(pin: "482913", token: nil, address: "phone", origin: nil, host: host, now: start.addingTimeInterval(1)) == .lockedOut(seconds: 599))
        // Other devices aren't affected, and the lock ends.
        #expect(g.check(pin: "482913", token: nil, address: "laptop", origin: nil, host: host, now: start) == .allowed)
        #expect(g.check(pin: "482913", token: nil, address: "phone", origin: nil, host: host, now: start.addingTimeInterval(601)) == .allowed)
    }

    @Test("Guessing from many addresses pauses PINs for everyone, but paired phones keep working")
    func overallLockout() {
        var g = LinkGuard()
        g.pin = "482913"
        g.tokens = ["paired"]
        let now = Date()
        for i in 0..<20 {
            _ = g.check(pin: "000000", token: nil, address: "attacker-\(i)", origin: nil, host: host, now: now)
        }
        #expect(g.check(pin: "482913", token: nil, address: "new", origin: nil, host: host, now: now) == .lockedOut(seconds: 300))
        #expect(g.check(pin: nil, token: "paired", address: "new", origin: nil, host: host, now: now) == .allowed)
    }

    @Test("Other websites can't use the remote, even with the PIN")
    func foreignSites() {
        var g = LinkGuard()
        g.pin = "482913"
        #expect(g.check(pin: "482913", token: nil, address: "a", origin: "https://evil.example", host: host) == .foreignSite)
        #expect(g.check(pin: "482913", token: nil, address: "a", origin: "null", host: host) == .foreignSite)
        #expect(g.check(pin: "482913", token: nil, address: "a", origin: "http://192.168.1.20:7420", host: host) == .allowed)
        #expect(g.check(pin: "482913", token: nil, address: "a", origin: nil, host: host) == .allowed) // Companion, curl
    }

    @Test("Tokens are long and random; new PINs have six digits")
    func newCredentials() {
        let a = LinkGuard.newToken(), b = LinkGuard.newToken()
        #expect(a.count == 64 && a != b)
        #expect(LinkGuard.newPin().count == 6)
        #expect(LinkGuard.equal("482913", "482913") && !LinkGuard.equal("482913", "482914") && !LinkGuard.equal("48291", "482913"))
    }
}

@Suite("Phone remote server", .serialized)
struct LinkServerTests {
    @Test("Pairing over the network gives a token that works; other websites and bad PINs are refused")
    func overTheNetwork() async throws {
        let server = LinkHTTPServer()
        server.handler = { _ in .json(["ok": true]) }
        let port = UInt16.random(in: 40_000...50_000)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            server.start(port: port, pin: "482913", tokens: [], serviceName: "AetherCast test \(port)", txt: [:]) { _, _ in done.resume() }
        }
        defer { server.stop() }
        let base = "http://127.0.0.1:\(port)"
        func call(_ path: String, method: String = "GET", origin: String? = nil) async throws -> (Int, [String: Any]) {
            var request = URLRequest(url: URL(string: base + path)!)
            request.httpMethod = method
            if let origin { request.setValue(origin, forHTTPHeaderField: "Origin") }
            if method == "POST" { request.httpBody = Data(#"{"name":"iPhone"}"#.utf8) }
            let (data, response) = try await URLSession.shared.data(for: request)
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            return ((response as! HTTPURLResponse).statusCode, json)
        }
        #expect(try await call("/api/state").0 == 401)
        #expect(try await call("/api/state?pin=482913", origin: "https://evil.example").0 == 403)
        let (status, body) = try await call("/api/pair?pin=482913", method: "POST")
        #expect(status == 200)
        let token = try #require(body["token"] as? String)
        #expect(try await call("/api/state?token=\(token)").0 == 200)
        #expect(try await call("/api/command?token=\(token)", method: "POST").0 == 200)
        for _ in 0..<5 { _ = try await call("/api/state?pin=000000") }
        #expect(try await call("/api/state?pin=482913").0 == 429)      // this address is locked out
        #expect(try await call("/api/state?token=\(token)").0 == 200)  // the paired phone still works

        // Forgetting phones closes a connection that's already open.
        let (events, _) = try await URLSession.shared.bytes(from: URL(string: "\(base)/api/events?token=\(token)")!)
        let closed = Task { do { for try await _ in events.lines {} } catch {}; return true }
        server.setTokens([])
        let timeout = Task { try await Task.sleep(nanoseconds: 10_000_000_000); closed.cancel(); Issue.record("The phone stayed connected") }
        _ = await closed.value
        timeout.cancel()
        #expect(try await call("/api/state?token=\(token)").0 != 200)
    }

    @Test("A linked desk with a wrong PIN stops instead of locking itself out")
    func followRetries() {
        #expect(AetherLink.followRetry(status: 401) == nil)
        #expect(AetherLink.followRetry(status: 429) == 60)
        #expect(AetherLink.followRetry(status: 503) == 3)
    }
}
