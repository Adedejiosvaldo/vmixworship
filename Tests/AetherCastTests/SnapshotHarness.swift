import SwiftUI
import AppKit
import Testing

@testable import AetherCast

/// Renders the app's key surfaces off-screen to PNG files, so the UI can be
/// reviewed without a display or screen-recording permission (CI, agents,
/// visual comparison during redesigns). Files land in
/// $TMPDIR/aethercast-snapshots/.
@MainActor
private func renderSnapshot(_ name: String, width: CGFloat = 1512, height: CGFloat = 982, scale: CGFloat = 2, @ViewBuilder content: () -> some View) throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-snapshots", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    
    let renderer = ImageRenderer(content: content().frame(width: width, height: height).preferredColorScheme(.dark))
    renderer.scale = scale
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        Issue.record("Rendering \(name) produced no image")
        return
    }
    try png.write(to: dir.appendingPathComponent("snap-\(name).png"))
}

@Test("Snapshot harness renders the key studio surfaces for visual review")
@MainActor
func testSnapshotHarness() throws {
    let state = AppState.shared
    
    // A representative Sunday deck, assigned directly so nothing auto-saves.
    state.inputs = [
        VideoInput(channelIndex: 1, name: "Cam 1 (Pulpit)", type: .camera),
        VideoInput(channelIndex: 2, name: "Cam 2 (Worship)", type: .camera),
        VideoInput(channelIndex: 3, name: "Screen / Keynote", type: .screen),
        VideoInput(channelIndex: 4, name: "Slides", type: .presentation),
        VideoInput(channelIndex: 5, name: "Celestial Nebula", type: .motionLoop, motionSeed: 0),
        VideoInput(channelIndex: 6, name: "Countdown", type: .countdown, motionSeed: 5),
        VideoInput(channelIndex: 7, name: "SMPTE Bars", type: .colorBars)
    ]
    state.programInputIndex = 1
    state.previewInputIndex = 2
    state.isStageDisplayEnabled = true
    state.fusion.loadSchedule([])
    
    state.activeStudioTab = StudioTab.switcher.rawValue
    try renderSnapshot("switcher") { MainStudioView(appState: state) }
    
    state.activeStudioTab = StudioTab.presentation.rawValue
    try renderSnapshot("presentation") { MainStudioView(appState: state) }
    
    state.activeStudioTab = StudioTab.settings.rawValue
    try renderSnapshot("settings") { MainStudioView(appState: state) }
    
    try renderSnapshot("stage", width: 1512, height: 430) {
        StageDisplayView(appState: state)
    }
    
    try renderSnapshot("foh", width: 1280, height: 720) {
        FOHProjectorView(appState: state)
    }
}
