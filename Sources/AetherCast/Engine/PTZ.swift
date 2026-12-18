import Foundation
import Network

/// How to reach a PTZ camera over the network.
public struct PTZAddress: Codable, Hashable, Sendable {
    public enum Wire: String, Codable, CaseIterable, Sendable {
        /// Sony's VISCA over IP: UDP 52381, each command wrapped in an 8-byte header.
        case sony
        /// Plain VISCA over UDP, as PTZOptics, BirdDog, Marshall and most others accept (port 1259).
        case udp
        /// Plain VISCA over TCP (port 5678 on PTZOptics).
        case tcp

        public var title: String {
            switch self {
            case .sony: return "Sony VISCA over IP"
            case .udp: return "VISCA over UDP"
            case .tcp: return "VISCA over TCP"
            }
        }

        public var defaultPort: UInt16 {
            switch self {
            case .sony: return 52381
            case .udp: return 1259
            case .tcp: return 5678
            }
        }
    }

    public var host: String
    public var port: UInt16
    public var wire: Wire

    public init(host: String, port: UInt16? = nil, wire: Wire = .udp) {
        self.host = host
        self.wire = wire
        self.port = port ?? wire.defaultPort
    }
}

/// VISCA commands for camera address 1. Speeds are 0...1 and mapped to each camera's range.
public enum VISCA {
    public enum Direction: Sendable { case up, down, left, right, upLeft, upRight, downLeft, downRight }

    static let panMax: Double = 0x18
    static let tiltMax: Double = 0x14

    static func speed(_ value: Double, max: Double) -> UInt8 {
        UInt8(Swift.max(1, Swift.min(max, (value * max).rounded())))
    }

    /// 8x 01 06 01 VV WW 0p 0t FF
    public static func drive(_ direction: Direction, speed value: Double) -> [UInt8] {
        let (p, t): (UInt8, UInt8) = {
            switch direction {
            case .up: return (3, 1)
            case .down: return (3, 2)
            case .left: return (1, 3)
            case .right: return (2, 3)
            case .upLeft: return (1, 1)
            case .upRight: return (2, 1)
            case .downLeft: return (1, 2)
            case .downRight: return (2, 2)
            }
        }()
        return [0x81, 0x01, 0x06, 0x01, speed(value, max: panMax), speed(value, max: tiltMax), p, t, 0xFF]
    }

    public static func stop() -> [UInt8] {
        [0x81, 0x01, 0x06, 0x01, 0x01, 0x01, 0x03, 0x03, 0xFF]
    }

    /// In (tele) or out (wide) at 0...1 speed, or nil to stop.
    public static func zoom(in zoomIn: Bool?, speed value: Double = 0.5) -> [UInt8] {
        guard let zoomIn else { return [0x81, 0x01, 0x04, 0x07, 0x00, 0xFF] }
        let s = speed(value, max: 7)
        return [0x81, 0x01, 0x04, 0x07, (zoomIn ? 0x20 : 0x30) | s, 0xFF]
    }

    public static func home() -> [UInt8] { [0x81, 0x01, 0x06, 0x04, 0xFF] }

    /// Presets are numbered from 1 here; VISCA counts from 0.
    public static func recall(_ preset: Int) -> [UInt8] {
        [0x81, 0x01, 0x04, 0x3F, 0x02, UInt8(clamping: preset - 1), 0xFF]
    }

    public static func store(_ preset: Int) -> [UInt8] {
        [0x81, 0x01, 0x04, 0x3F, 0x01, UInt8(clamping: preset - 1), 0xFF]
    }

    /// Sony's header: type 01 00 (command), payload length, sequence number.
    public static func sonyPacket(_ payload: [UInt8], sequence: UInt32) -> [UInt8] {
        let length = UInt16(payload.count)
        return [0x01, 0x00, UInt8(length >> 8), UInt8(length & 0xFF),
                UInt8(sequence >> 24), UInt8((sequence >> 16) & 0xFF), UInt8((sequence >> 8) & 0xFF), UInt8(sequence & 0xFF)]
            + payload
    }

    /// Sony's "reset sequence number" control message, sent once on connecting.
    static let sonyReset: [UInt8] = [0x02, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01]
}

/// Sends VISCA to one camera. Commands are fire-and-forget: a camera that isn't there
/// simply doesn't move, and `problem` says why when the network can tell.
public final class PTZLink: @unchecked Sendable {
    public let address: PTZAddress
    private let queue = DispatchQueue(label: "AetherCast.ptz")
    private var connection: NWConnection?
    private var sequence: UInt32 = 0
    /// Called on the main thread when the connection fails or recovers.
    var onProblem: (@Sendable (String?) -> Void)?

    public init(_ address: PTZAddress) { self.address = address }

    deinit { connection?.cancel() }

    private func ensureConnection() -> NWConnection? {
        if let connection { return connection }
        guard !address.host.isEmpty, let port = NWEndpoint.Port(rawValue: address.port) else { return nil }
        let connection = NWConnection(host: NWEndpoint.Host(address.host), port: port,
                                      using: address.wire == .tcp ? .tcp : .udp)
        connection.stateUpdateHandler = { [weak self] state in
            let message: String?
            switch state {
            case .failed(let error), .waiting(let error): message = "The camera can't be reached: \(error.localizedDescription)"
            case .ready: message = nil
            default: return
            }
            if case .failed = state { self?.queue.async { self?.connection = nil } }
            let report = self?.onProblem
            DispatchQueue.main.async { report?(message) }
        }
        connection.start(queue: queue)
        if address.wire == .sony {
            connection.send(content: Data(VISCA.sonyReset), completion: .idempotent)
        }
        self.connection = connection
        return connection
    }

    public func send(_ command: [UInt8]) {
        queue.async { [self] in
            guard let connection = ensureConnection() else { return }
            let bytes: [UInt8]
            if address.wire == .sony {
                sequence &+= 1
                bytes = VISCA.sonyPacket(command, sequence: sequence)
            } else {
                bytes = command
            }
            connection.send(content: Data(bytes), completion: .contentProcessed { _ in })
        }
    }

    public func close() {
        queue.async { [self] in
            connection?.cancel()
            connection = nil
        }
    }
}

/// Camera addresses for inputs, saved by input, and one link per camera.
@MainActor
public final class PTZControl: ObservableObject {
    public static let shared = PTZControl()

    private let defaultsKey: String
    @Published public private(set) var addresses: [UUID: PTZAddress]
    @Published public private(set) var problems: [UUID: String] = [:]
    private var links: [UUID: PTZLink] = [:]

    init(defaultsKey: String = "ptz.addresses") {
        self.defaultsKey = defaultsKey
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let saved = try? JSONDecoder().decode([String: PTZAddress].self, from: data) {
            addresses = Dictionary(uniqueKeysWithValues: saved.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
        } else {
            addresses = [:]
        }
    }

    public func address(for input: UUID) -> PTZAddress? { addresses[input] }

    public func setAddress(_ address: PTZAddress?, for input: UUID) {
        links.removeValue(forKey: input)?.close()
        problems[input] = nil
        if let address, !address.host.trimmingCharacters(in: .whitespaces).isEmpty {
            addresses[input] = address
        } else {
            addresses[input] = nil
        }
        let saved = Dictionary(uniqueKeysWithValues: addresses.map { ($0.key.uuidString, $0.value) })
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: defaultsKey) }
    }

    public func send(_ command: [UInt8], to input: UUID) {
        guard let address = addresses[input] else { return }
        let link: PTZLink
        if let existing = links[input], existing.address == address {
            link = existing
        } else {
            link = PTZLink(address)
            link.onProblem = { [weak self] message in
                MainActor.assumeIsolated { self?.problems[input] = message }
            }
            links[input] = link
        }
        link.send(command)
    }
}
