import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import AetherCast

@Suite("Reconnecting inputs", .serialized)
@MainActor
struct ReconnectTests {
    private func frame() -> CGImage {
        CGContext(data: nil, width: 32, height: 18, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    }

    @Test("A source is lost after 2 seconds of silence, and a new one gets 8 to start")
    func lost() {
        func isLost(_ start: Double, _ last: Double?, _ was: Bool, _ now: Double) -> Bool {
            LiveSourceHub.isLost(startedAt: start, lastFrameAt: last, wasLost: was, now: now)
        }
        #expect(!isLost(0, 9.5, false, 10))
        #expect(isLost(0, 7, false, 10))
        #expect(!isLost(5, nil, false, 10))
        #expect(isLost(0, nil, false, 10))
        #expect(isLost(9, nil, true, 10)) // still lost while it's being opened again
        #expect(!isLost(0, 9.9, true, 10)) // and fine at the first frame
    }

    @Test("Screens are listed without screen recording permission")
    func screensWithoutAsking() {
        let hub = LiveSourceHub()
        #expect(hub.displays.count == NSScreen.screens.count)
        #expect(hub.screenCaptureError == nil)
    }

    @Test("Reconnecting a camera keeps the input's picture until a new one comes")
    func keepsLastFrame() throws {
        let hub = LiveSourceHub()
        let input = VideoInput(channelIndex: 1, name: "Pulpit", type: .camera, deviceID: "not-a-real-camera")
        let before = try #require(hub.source(for: input))
        before.update(frame())
        hub.reconnect(input)
        let after = try #require(hub.source(for: input))
        #expect(after === before)
        #expect(after.currentImage() != nil)
        hub.syncCaptures(inputs: [])
    }

    @Test("An unplugged camera says so and offers Reconnect")
    func unplugged() async throws {
        let state = AppState.shared
        let input = VideoInput(channelIndex: 1, name: "Pulpit", type: .camera, deviceID: "not-a-real-camera")
        state.inputs = [input, VideoInput(channelIndex: 2, name: "Slides", type: .presentation)]
        state.programInputIndex = 2
        state.previewInputIndex = 1
        defer { state.inputs = [] }
        let hub = LiveSourceHub.shared
        try #require(hub.source(for: input)).update(frame())
        #expect(hub.problem(for: input) != "Camera unplugged")
        try await Task.sleep(for: .seconds(4))
        if hub.cameraAccess != .denied && hub.cameraAccess != .restricted {
            #expect(hub.problem(for: input) == "Camera unplugged")
        }
        state.activeStudioTab = StudioTab.switcher.rawValue
        try renderSnapshot("camera-unplugged") { MainStudioView(appState: state) }
    }

    @Test("A web page is opened once per input, and closed with it")
    func onePagePerInput() throws {
        let hub = LiveSourceHub()
        var input = VideoInput(channelIndex: 1, name: "Stream", type: .webUrl, webURLString: "about:blank")
        hub.syncCaptures(inputs: [input])
        let first = try #require(hub.source(for: input))
        #expect(hub.source(for: input) === first) // tile, Preview, Program and projector share it
        input.name = "Renamed"
        #expect(hub.source(for: input) === first)
        input.webURLString = "about:blank#2"
        #expect(hub.source(for: input) !== first)
        hub.syncCaptures(inputs: [])
        input.webURLString = nil
        #expect(hub.source(for: input) == nil)
    }

    @Test("A YouTube link opens the video's page, and a stuck one asks for help")
    func webStates() {
        #expect(WebPageSource.address(for: "https://youtube.com/live/dQw4w9WgXcQ?si=x")?.absoluteString == "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        #expect(WebPageSource.address(for: " https://church.org/live ")?.absoluteString == "https://church.org/live")
        func state(_ old: WebPageSource.State, _ video: Bool?, _ youTube: Bool, still: Double, open: Double) -> WebPageSource.State {
            WebPageSource.state(after: old, hasVideo: video, expectsVideo: youTube, stillFor: still, openFor: open)
        }
        #expect(state(.loading, nil, true, still: 3, open: 3) == .loading)
        #expect(state(.loading, true, true, still: 13, open: 13) == .waiting) // the cookie question
        #expect(state(.playing, true, true, still: 2, open: 60) == .playing)
        #expect(state(.playing, true, true, still: 7, open: 60) == .waiting)
        #expect(state(.waiting, true, true, still: 0, open: 60) == .loading) // moving again
        #expect(state(.loading, false, false, still: 20, open: 20) == .page) // an ordinary page
    }
}
