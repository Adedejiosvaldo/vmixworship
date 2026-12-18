import Foundation
import Testing
@testable import AetherCast

/// A connection the test controls: each start succeeds or fails as scripted, and the
/// test decides when a live connection drops.
final class FakeTransport: StreamTransport, @unchecked Sendable {
    struct Failure: LocalizedError { var errorDescription: String? { "no route to the server" } }

    let shouldFail: Bool
    private let lock = NSLock()
    private var dropContinuation: CheckedContinuation<String?, Never>?
    private var pendingDrop: String??
    private(set) var stopped = false
    private(set) var framesReceived = 0

    init(shouldFail: Bool) { self.shouldFail = shouldFail }

    func start(url: String, key: String, size: CGSize, fps: Int, bitrateKbps: Int) async throws {
        if shouldFail { throw Failure() }
    }
    func append(video sample: MediaSample) { lock.lock(); framesReceived += 1; lock.unlock() }
    func append(audio sample: AudioSample) {}

    func waitForDisconnect() async -> String? {
        await withCheckedContinuation { continuation in
            lock.lock()
            if let pending = pendingDrop { lock.unlock(); continuation.resume(returning: pending); return }
            dropContinuation = continuation
            lock.unlock()
        }
    }

    func drop(_ reason: String? = "The connection dropped.") {
        lock.lock()
        if let continuation = dropContinuation { dropContinuation = nil; lock.unlock(); continuation.resume(returning: reason); return }
        pendingDrop = .some(reason)
        lock.unlock()
    }

    func stop() async { markStopped() }
    private func markStopped() {
        lock.withLock { stopped = true }
        drop(nil)
    }
}

/// Hands out fake transports from a script and records them.
@MainActor
final class TransportScript {
    var results: [Bool]   // true = this start fails
    var made: [FakeTransport] = []
    var waits: [Double] = []
    var attached: [ObjectIdentifier] = []

    init(_ results: [Bool]) { self.results = results }

    func make(_ kind: StreamProtocol) -> any StreamTransport {
        let fails = results.isEmpty ? false : results.removeFirst()
        let transport = FakeTransport(shouldFail: fails)
        made.append(transport)
        return transport
    }
}

@MainActor
private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(60)
    while !condition() {
        guard Date() < deadline else { Issue.record("Timed out waiting"); return }
        try await Task.sleep(nanoseconds: 2_000_000)
    }
}

@MainActor
private func session(_ script: TransportScript, destination: StreamDestination = StreamDestination(platform: .youtube, streamKey: "k"),
                     realWait: Bool = false) -> StreamSession {
    StreamSession(destination: destination,
                  makeTransport: { script.make($0) },
                  attach: { script.attached.append(ObjectIdentifier($0)) },
                  detach: { id in script.attached.removeAll { $0 == ObjectIdentifier(id) } },
                  sleep: { [weak script] seconds in
                      await MainActor.run { script?.waits.append(seconds) }
                      if realWait { try? await Task.sleep(nanoseconds: 30_000_000_000) } // ends early when stopped
                  })
}

private let settings = StreamSettings(size: CGSize(width: 1280, height: 720), fps: 30, bitrateKbps: 4000)

@Suite("Streaming")
@MainActor
struct StreamingTests {
    @Test("A dropped stream reconnects, waiting longer each time it fails")
    func reconnectsWithGrowingWaits() async throws {
        // Connects, drops, then fails three times before connecting again.
        let script = TransportScript([false, true, true, true, false])
        let s = session(script)
        s.start(settings)
        try await waitUntil { s.state == .live }
        #expect(script.attached.count == 1)

        script.made[0].drop()
        try await waitUntil { s.state == .live && script.made.count == 5 }
        #expect(s.dropCount == 1)
        #expect(script.waits == [2, 4, 8, 15]) // after the drop, then after each failure
        #expect(script.made[0].stopped)          // the dead connection was closed
        #expect(script.attached == [ObjectIdentifier(script.made[4])]) // only the new one gets frames

        s.stop()
        #expect(s.state == .idle)
        #expect(script.attached.isEmpty)
        try await waitUntil { script.made[4].stopped }
    }

    @Test("Waits stop growing at 30 seconds and it never gives up by itself")
    func keepsTrying() async throws {
        let script = TransportScript([false] + Array(repeating: true, count: 8) + [false])
        let s = session(script)
        s.start(settings)
        try await waitUntil { s.state == .live }
        script.made[0].drop()
        try await waitUntil { script.made.count == 10 && s.state == .live }
        #expect(script.waits == [2, 4, 8, 15, 30, 30, 30, 30, 30])
    }

    @Test("A first connection that fails isn't retried: it's usually the address or key")
    func firstFailureStops() async throws {
        let script = TransportScript([true])
        let s = session(script)
        s.start(settings)
        try await waitUntil { if case .failed = s.state { true } else { false } }
        #expect(s.statusText.contains("no route to the server"))
        #expect(script.made.count == 1)
        #expect(script.waits.isEmpty)
        #expect(!s.isActive)
    }

    @Test("Stopping while it waits to reconnect stops everything")
    func stopWhileReconnecting() async throws {
        let script = TransportScript([false, true, true, true, true, true])
        let s = session(script, realWait: true)
        s.start(settings)
        try await waitUntil { s.state == .live }
        script.made[0].drop()
        try await waitUntil { if case .reconnecting = s.state { true } else { false } }
        s.stop()
        let made = script.made.count
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(s.state == .idle)
        #expect(script.made.count <= made + 1) // at most the attempt already under way
        #expect(script.attached.isEmpty)
    }

    @Test("One destination failing leaves the others live, and Stop reaches all of them")
    func severalDestinations() async throws {
        let engine = BroadcastEngine()
        let saved = engine.destinations
        defer { engine.destinations = saved }
        // First destination connects; the second's first connection fails.
        let script = TransportScript([false, true])
        engine.makeTransport = { script.make($0) }
        engine.destinations = [
            StreamDestination(name: "YouTube", platform: .youtube, streamKey: "a"),
            StreamDestination(name: "Facebook", platform: .facebook, streamKey: "b"),
            StreamDestination(name: "Spare", platform: .twitch, streamKey: "", isEnabled: true) // no key: skipped
        ]
        #expect(engine.readyDestinations.map(\.name) == ["YouTube", "Facebook"])
        engine.toggleStreaming()
        try await waitUntil { engine.isStreaming }
        try await waitUntil { engine.lastError?.contains("Facebook") == true }
        #expect(engine.sessions.count == 2)
        #expect(engine.sessions[0].state == .live)
        #expect(engine.isStreamOn)

        // The live one drops: the stream stays on, amber, until it's back.
        script.made[0].drop()
        try await waitUntil { engine.isReconnecting }
        #expect(engine.streamButtonTitle.contains("Reconnecting"))
        try await waitUntil { !engine.isReconnecting && engine.sessions[0].state == .live }
        #expect(engine.streamButtonTitle.hasPrefix("On Air"))

        engine.toggleStreaming()
        #expect(!engine.isStreamOn && !engine.isStreaming)
        #expect(engine.sessions.allSatisfy { $0.state == .idle || { if case .failed = $0.state { true } else { false } }($0) })
    }

    @Test("Nothing connecting means the stream stops and says why")
    func allFail() async throws {
        let engine = BroadcastEngine()
        let saved = engine.destinations
        defer { engine.destinations = saved }
        let script = TransportScript([true])
        engine.makeTransport = { script.make($0) }
        engine.destinations = [StreamDestination(name: "YouTube", platform: .youtube, streamKey: "a")]
        engine.toggleStreaming()
        try await waitUntil { !engine.isStreamOn }
        #expect(engine.lastError?.contains("Couldn't go live") == true)
        #expect(!engine.isStreaming)
    }

    @Test("Addresses pick RTMP or SRT, and say what's missing")
    func destinationChecks() {
        var d = StreamDestination(platform: .customRTMP)
        #expect(d.problem == "Add the server address.")
        d.serverURL = "http://example.com"
        #expect(d.problem?.contains("rtmp://") == true)
        d.serverURL = "rtmps://live.example.com/app"
        #expect(d.protocolKind == .rtmp && d.problem == "Add the stream key.")
        d.serverURL = " SRT://192.168.1.20:9000?streamid=church "
        #expect(d.protocolKind == .srt && d.problem == nil && d.isComplete)
    }

    @Test("Settings from before destinations become the first destination")
    func migratesOldSettings() throws {
        let suite = "aethercast.tests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        #expect(BroadcastEngine.loadDestinationsForTesting(d).isEmpty)
        d.set(StreamPlatform.facebook.rawValue, forKey: "broadcast.platform")
        d.set("rtmps://live-api-s.facebook.com:443/rtmp/", forKey: "broadcast.serverURL")
        d.set("FB-KEY", forKey: "broadcast.streamKey")
        let migrated = BroadcastEngine.loadDestinationsForTesting(d)
        #expect(migrated.count == 1)
        #expect(migrated.first?.platform == .facebook && migrated.first?.streamKey == "FB-KEY" && migrated.first?.name == "Facebook")
    }
}
