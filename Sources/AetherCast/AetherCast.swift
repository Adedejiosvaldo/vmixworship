import SwiftUI
import AppKit

/// Owns app activation and the bare-key operator hotkeys (Space, Return, Esc, arrows).
/// Bare keys are handled here instead of via `.keyboardShortcut` so they never
/// steal keystrokes from a focused text field (e.g. the scripture search bar).
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Launched as a bare executable (`swift run`) the process is not a foreground
        // app by default, so text fields never receive keyboard input.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            Self.handleHotkey(event) ? nil : event
        }
        // Phone remote, Companion and linked desks (off until turned on in Settings).
        Task { @MainActor in
            AetherLink.shared.start()
            LibrarySync.shared.start()
        }
    }

    @MainActor
    private static func handleHotkey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        guard let window = event.window else { return false }
        // Typing in any text field, or interacting with a sheet, always wins.
        if window.firstResponder is NSText || window.isSheet || window.attachedSheet != nil {
            return false
        }

        let appState = AppState.shared
        
        // ⌘Z puts back the most recent removal. Handled here instead of as a menu key
        // equivalent so it never steals undo from a focused text field.
        if modifiers == [.command] && event.keyCode == 6 { // Z
            appState.undoLastRemoval()
            return true
        }
        
        guard modifiers.isEmpty else { return false }
        switch event.keyCode {
        case 49: // Space
            appState.performCut()
        case 36, 76: // Return / Enter: take what's cued
            switch appState.activeStudioTab {
            // Follows the Full Screen / Lower Third choice for verses.
            case StudioTab.presentation.rawValue: appState.takeCued()
            default: return false
            }
        case 53: // Escape — on Presentation it also means "back to the camera"
            if appState.activeStudioTab == StudioTab.presentation.rawValue && appState.isStreamShowingPresentation {
                appState.backToCamera()
            }
            appState.clearAllOverlays()
        case 124: // Right arrow
            appState.fusion.nextSlide()
        case 123: // Left arrow
            appState.fusion.previousSlide()
        default:
            // 1–9 on the Switcher: put that input in Preview.
            guard appState.activeStudioTab == StudioTab.switcher.rawValue,
                  let number = event.charactersIgnoringModifiers.flatMap({ Int($0) }),
                  (1...9).contains(number), number <= appState.inputs.count else { return false }
            appState.selectPreviewInput(number)
        }
        return true
    }
}

/// View › Theme.
struct ThemeCommands: Commands {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.sanctuary.rawValue

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Picker("Theme", selection: $themeRaw) {
                ForEach(AppTheme.allCases) { Text($0.displayName).tag($0.rawValue) }
            }
            .pickerStyle(.inline)
            Divider()
        }
    }
}

@main
struct AetherCastApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState.shared

    var body: some Scene {
        WindowGroup {
            ThemedRoot { MainStudioView(appState: appState) }
                .frame(minWidth: 1024, minHeight: 680)
        }
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            SidebarCommands()
            ThemeCommands()

            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    appState.activeStudioTab = StudioTab.settings.rawValue
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
            
            CommandMenu("Setup") {
                Button("New Setup (Blank)") {
                    appState.newSetup()
                }
                .keyboardShortcut("n", modifiers: [.command])
                
                Button("Open Setup...") {
                    appState.openSetup()
                }
                .keyboardShortcut("o", modifiers: [.command])
                
                Divider()
                
                Button("Save Setup") {
                    appState.saveCurrentSetup()
                }
                .keyboardShortcut("s", modifiers: [.command])
                
                Button("Save Setup As...") {
                    appState.saveSetupAs()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                
                Divider()
                
                // Bare-key hotkeys are handled by AppDelegate, so this item carries the
                // hint in its title instead of a real key equivalent (⌘Z must keep working
                // inside text fields).
                Button("Undo Remove (⌘Z)") {
                    appState.undoLastRemoval()
                }
                .disabled(appState.lastRemovedInput == nil && appState.fusion.lastRemovedItem == nil)
                
                Divider()
                
                Button("Open Service File…") {
                    Interchange.importServiceWithPanel(appState)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                
                Button("Export Service File…") {
                    Interchange.exportServiceWithPanel(appState)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                
                Button("Import Song Library…") {
                    Interchange.importLibraryWithPanel()
                }
                
                Button("Export Song Library…") {
                    Interchange.exportLibraryWithPanel()
                }
                
                Divider()
                
                Button("Restore Church Sunday Template") {
                    appState.loadDemoSetup()
                }
            }
            
            // Bare-key hotkeys (Space, Return, Esc, arrows) are handled by AppDelegate
            // so they never fire while a text field has focus.
            CommandMenu("Switcher") {
                Button("Cut (Space)") {
                    appState.performCut()
                }

                Button("Auto Transition (Fade)") {
                    appState.performAutoTransition()
                }
                .keyboardShortcut("f", modifiers: [.command])
                
                Divider()
                
                Button("Fade to Black (FTB)") {
                    appState.isFTB.toggle()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                
                Button("Clear All Overlays (Esc)") {
                    appState.clearAllOverlays()
                }
            }

            CommandMenu("Presentation") {
                Button("Go Live (Return)") {
                    appState.fusion.goLive()
                }

                Button("Next Slide (→)") {
                    appState.fusion.nextSlide()
                }

                Button("Previous Slide (←)") {
                    appState.fusion.previousSlide()
                }

                Divider()

                // ⌘C stays Copy; ⇧⌘C hides slide text.
                Button("Toggle Text Clear") {
                    appState.fusion.isTextCleared.toggle()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                
                Button("Toggle Blackout") {
                    appState.fusion.isBlackout.toggle()
                }
                .keyboardShortcut("k", modifiers: [.command])
            }
            
            CommandMenu("Broadcast") {
                Button(appState.broadcast.isStreaming ? "Stop Live Stream" : "Start Live Stream") {
                    appState.broadcast.toggleStreamingFromUI()
                }
                .keyboardShortcut("l", modifiers: [.command, .shift]) // ⇧⌘S is Save As

                Button(appState.broadcast.isRecording ? "Stop Master Recording" : "Start Master Recording") {
                    appState.broadcast.toggleRecordingFromUI()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }
        
        // Front of House Sanctuary Projector Window
        Window("AetherCast - FOH Projector Display", id: "foh-window") {
            FOHProjectorView(appState: appState)
                .preferredColorScheme(.dark)
        }
        
        // Stage Display / Foldback Confidence Monitor Window
        Window("AetherCast - Stage Display", id: "stage-window") {
            StageDisplayView(appState: appState)
                .padding(16)
                .background(BroadcastColors.canvasBg)
                .preferredColorScheme(.dark)
        }
        
        // 9-Grid Multiviewer Window
        Window("AetherCast - Broadcast Multiviewer", id: "multiview-window") {
            MultiviewView(appState: appState)
                .preferredColorScheme(.dark)
        }
    }
}
