import Foundation
import AVFoundation
import CoreMedia

/// Carries live sound (a microphone, sound desk or NDI camera) into the mixer.
///
/// The device and this Mac's output each run on their own clock, so they slowly drift apart.
/// Reading at a very slightly adjusted speed keeps a small, steady cushion, so a long service
/// never builds up delay or clicks when the cushion runs out.
final class LiveAudioBuffer: @unchecked Sendable {
    static let sampleRate = 48_000.0
    /// About 43 ms: enough to ride out uneven delivery.
    private static let target = 2048.0
    private static let capacity = 48_000
    /// Speed is never changed by more than 0.2%, far too little to hear.
    private static let maxCorrection = 0.002

    private let lock = NSLock()
    private var left = [Float](repeating: 0, count: capacity)
    private var right = [Float](repeating: 0, count: capacity)
    private var written = 0          // total frames written
    private var position = 0.0       // total frames read (fractional)
    private var isPrimed = false
    private var smoothedFill = target
    private var deliveries = 0

    /// Goes up with every delivery, so the mixer can tell when a device has gone quiet.
    var deliveryCount: Int { lock.lock(); defer { lock.unlock() }; return deliveries }
    /// Frames waiting to be played.
    var fill: Double { lock.lock(); defer { lock.unlock() }; return Double(written) - position }

    /// Adds 48 kHz frames. `sample(channel, frame)` reads the source; mono goes to both sides.
    func write(frames: Int, channels: Int, sample: (_ channel: Int, _ frame: Int) -> Float) {
        guard frames > 0, channels > 0 else { return }
        lock.lock(); defer { lock.unlock() }
        deliveries &+= 1
        let second = channels > 1 ? 1 : 0
        for frame in 0..<frames {
            let index = written % Self.capacity
            left[index] = sample(0, frame)
            right[index] = sample(second, frame)
            written += 1
        }
        // Far behind (the output was stopped): jump forward instead of playing old sound.
        if Double(written) - position > Self.target * 6 {
            position = Double(written) - Self.target
            smoothedFill = Self.target
        }
    }

    func read(_ buffers: UnsafeMutableAudioBufferListPointer, frames: Int) {
        lock.lock(); defer { lock.unlock() }
        let outLeft = buffers.first?.mData?.assumingMemoryBound(to: Float.self)
        let outRight = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
        func silence(from start: Int) {
            for i in start..<frames { outLeft?[i] = 0; outRight?[i] = 0 }
        }

        if !isPrimed {
            guard Double(written) - position >= Self.target else { return silence(from: 0) }
            position = max(1, Double(written) - Self.target)
            smoothedFill = Self.target
            isPrimed = true
        }
        smoothedFill += (Double(written) - position - smoothedFill) * 0.02
        let error = (smoothedFill - Self.target) / Self.target
        let speed = 1 + max(-Self.maxCorrection, min(Self.maxCorrection, error * 0.01))

        for i in 0..<frames {
            let base = Int(position)
            guard base + 2 < written else {
                isPrimed = false // ran out: refill the cushion before starting again
                return silence(from: i)
            }
            let t = Float(position - Double(base))
            outLeft?[i] = Self.interpolate(left, base, t)
            outRight?[i] = Self.interpolate(right, base, t)
            position += speed
        }
    }

    /// Smooth 4-point (Hermite) interpolation between samples.
    private static func interpolate(_ data: [Float], _ base: Int, _ t: Float) -> Float {
        let a = data[(base - 1 + capacity) % capacity], b = data[base % capacity]
        let c = data[(base + 1) % capacity], d = data[(base + 2) % capacity]
        let c1 = 0.5 * (c - a)
        let c2 = a - 2.5 * b + 2 * c - 0.5 * d
        let c3 = 0.5 * (d - a) + 1.5 * (b - c)
        return ((c3 * t + c2) * t + c1) * t + b
    }
}

/// Captures one audio device. It is separate from the engine that plays and mixes sound, so
/// choosing, unplugging or losing a microphone can never stop the mix.
final class AudioDeviceCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "aethercast.audio.capture", qos: .userInteractive)
    private let buffer: LiveAudioBuffer
    private let deviceUID: String
    private var session: AVCaptureSession?

    init(deviceUID: String, buffer: LiveAudioBuffer) {
        self.deviceUID = deviceUID
        self.buffer = buffer
    }

    /// Starts, or starts again from scratch.
    func start() {
        queue.async { [self] in
            session?.stopRunning()
            session = nil
            guard let device = AVCaptureDevice(uniqueID: deviceUID),
                  let input = try? AVCaptureDeviceInput(device: device) else { return }
            let new = AVCaptureSession()
            let output = AVCaptureAudioDataOutput()
            output.audioSettings = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: LiveAudioBuffer.sampleRate,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            output.setSampleBufferDelegate(self, queue: queue)
            guard new.canAddInput(input), new.canAddOutput(output) else { return }
            new.addInput(input)
            new.addOutput(output)
            session = new
            new.startRunning()
        }
    }

    func stop() {
        queue.async { [self] in
            session?.stopRunning()
            session = nil
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32 else { return }
        let frames = CMSampleBufferGetNumSamples(sampleBuffer)
        try? sampleBuffer.withAudioBufferList { list, _ in
            let channels = list.count > 1 ? list.count : Int(format.mChannelsPerFrame)
            let data = list.map { $0.mData?.assumingMemoryBound(to: Float.self) }
            guard let first = data.first, let first else { return }
            if list.count > 1 {
                guard let second = data[1] else { return }
                buffer.write(frames: frames, channels: 2) { channel, frame in channel == 0 ? first[frame] : second[frame] }
            } else {
                buffer.write(frames: frames, channels: channels) { channel, frame in first[frame * channels + channel] }
            }
        }
    }
}
