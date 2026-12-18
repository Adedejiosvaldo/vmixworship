import Foundation
import Network
import CoreImage
import Testing
@testable import AetherCast

@Suite("Cameras and graphics", .serialized)
@MainActor
struct CameraGraphicsTests {
    @Test("VISCA commands match the protocol")
    func visca() {
        #expect(VISCA.drive(.left, speed: 1) == [0x81, 0x01, 0x06, 0x01, 0x18, 0x14, 0x01, 0x03, 0xFF])
        #expect(VISCA.drive(.downRight, speed: 0.5) == [0x81, 0x01, 0x06, 0x01, 0x0C, 0x0A, 0x02, 0x02, 0xFF])
        #expect(VISCA.drive(.up, speed: 0)[4] == 1) // never speed 0
        #expect(VISCA.stop() == [0x81, 0x01, 0x06, 0x01, 0x01, 0x01, 0x03, 0x03, 0xFF])
        #expect(VISCA.zoom(in: true, speed: 1) == [0x81, 0x01, 0x04, 0x07, 0x27, 0xFF])
        #expect(VISCA.zoom(in: false, speed: 0.5)[4] == 0x34)
        #expect(VISCA.zoom(in: nil) == [0x81, 0x01, 0x04, 0x07, 0x00, 0xFF])
        #expect(VISCA.recall(1) == [0x81, 0x01, 0x04, 0x3F, 0x02, 0x00, 0xFF])
        #expect(VISCA.store(6) == [0x81, 0x01, 0x04, 0x3F, 0x01, 0x05, 0xFF])
        #expect(VISCA.home() == [0x81, 0x01, 0x06, 0x04, 0xFF])
        let sony = VISCA.sonyPacket(VISCA.home(), sequence: 0x0102_0304)
        #expect(sony == [0x01, 0x00, 0x00, 0x05, 0x01, 0x02, 0x03, 0x04, 0x81, 0x01, 0x06, 0x04, 0xFF])
        #expect(PTZAddress(host: "x", wire: .sony).port == 52381 && PTZAddress(host: "x").port == 1259)
    }

    /// Listens on a local UDP port and collects what arrives.
    final class Listener: @unchecked Sendable {
        let listener: NWListener
        private let lock = NSLock()
        private var _packets: [[UInt8]] = []
        var packets: [[UInt8]] { lock.withLock { _packets } }
        var port: UInt16 { listener.port?.rawValue ?? 0 }

        init() throws {
            listener = try NWListener(using: .udp, on: .any)
            listener.newConnectionHandler = { [weak self] connection in
                connection.start(queue: .global())
                self?.receive(connection)
            }
            listener.start(queue: .global())
        }

        private func receive(_ connection: NWConnection) {
            connection.receiveMessage { [weak self] data, _, _, error in
                if let data { self?.lock.withLock { self?._packets.append([UInt8](data)) } }
                if error == nil { self?.receive(connection) }
            }
        }

        func waitForPort() async throws {
            let deadline = Date().addingTimeInterval(5)
            while port == 0 && Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        }

        func wait(for count: Int) async throws {
            let deadline = Date().addingTimeInterval(5)
            while packets.count < count && Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        }
    }

    @Test("Commands reach a camera over UDP, plain and with Sony's header")
    func sending() async throws {
        let key = "test.ptz.\(UUID())"
        defer { UserDefaults.standard.removeObject(forKey: key) }
        let control = PTZControl(defaultsKey: key)
        let input = UUID()

        let plain = try Listener()
        try await plain.waitForPort()
        control.setAddress(PTZAddress(host: "127.0.0.1", port: plain.port, wire: .udp), for: input)
        control.send(VISCA.recall(3), to: input)
        control.send(VISCA.stop(), to: input)
        try await plain.wait(for: 2)
        #expect(plain.packets == [VISCA.recall(3), VISCA.stop()])

        let sony = try Listener()
        try await sony.waitForPort()
        control.setAddress(PTZAddress(host: "127.0.0.1", port: sony.port, wire: .sony), for: input)
        control.send(VISCA.home(), to: input)
        try await sony.wait(for: 2)
        #expect(sony.packets.first == VISCA.sonyReset)
        #expect(sony.packets.dropFirst().first == VISCA.sonyPacket(VISCA.home(), sequence: 1))
        plain.listener.cancel(); sony.listener.cancel()

        // Saved per input and read back next launch; clearing the address forgets it.
        #expect(PTZControl(defaultsKey: key).address(for: input)?.wire == .sony)
        control.setAddress(nil, for: input)
        #expect(PTZControl(defaultsKey: key).address(for: input) == nil)
    }

    @Test("A QR graphic scans back to its link")
    func qr() throws {
        let link = "https://example.church/give"
        let image = try #require(QRCode.image(link))
        // Scale up so the detector reads it as a phone would.
        let big = CIImage(cgImage: image)
        let framed = big.composited(over: CIImage(color: .white).cropped(to: big.extent.insetBy(dx: -60, dy: -60)))
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: nil)
        let found = detector?.features(in: framed).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        #expect(found == [link])
        #expect(QRCode.image("   ") == nil)
    }

    @Test("Graphics saved before QR codes still open, and QR graphics save")
    func graphicFiles() throws {
        let old = Graphic(name: "Strap", kind: .lowerThird(title: "A", subtitle: "B"), position: .bottomLeft, size: 1)
        let qr = Graphic.newQR()
        let data = try JSONEncoder().encode([old, qr])
        let back = try JSONDecoder().decode([Graphic].self, from: data)
        #expect(back.map(\.kind) == [old.kind, qr.kind])
        let saved = #"{"id":"6F1C8A9E-3B0B-4B7E-9A55-2E3B8F1E0C11","name":"Strap","kind":{"lowerThird":{"title":"A","subtitle":"B"}},"position":"bottomLeft","size":1,"opacity":1}"#
        #expect(try JSONDecoder().decode(Graphic.self, from: Data(saved.utf8)).kind == old.kind)
        #expect(qr.symbol == "qrcode")
    }
}
