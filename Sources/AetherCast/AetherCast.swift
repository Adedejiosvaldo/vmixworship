import SwiftUI
import AppKit

@main
struct AetherCastApp: App {
    @StateObject private var appState = AppState.shared
    
    var body: some Scene {
        WindowGroup {
            MainStudioView(appState: appState)
                .frame(minWidth: 1280, minHeight: 800)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            SidebarCommands()
            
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
                
                Button("Restore Church Sunday Template") {
                    appState.loadDemoSetup()
                }
            }
            
            CommandMenu("Switcher") {
                Button("Cut (Space)") {
                    appState.performCut()
                }
                .keyboardShortcut(.space, modifiers: [])
                
                Button("Auto Transition (Fade)") {
                    appState.performAutoTransition()
                }
                .keyboardShortcut("f", modifiers: [.command])
                
                Divider()
                
                Button("Fade to Black (FTB)") {
                    appState.isFTB.toggle()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                
                Button("Clear All Overlays") {
                    appState.clearAllOverlays()
                }
                .keyboardShortcut(.escape, modifiers: [])
            }
            
            CommandMenu("Presentation") {
                Button("Next Slide") {
                    appState.fusion.nextSlide()
                }
                .keyboardShortcut(.rightArrow, modifiers: [])
                
                Button("Previous Slide") {
                    appState.fusion.previousSlide()
                }
                .keyboardShortcut(.leftArrow, modifiers: [])
                
                Divider()
                
                Button("Toggle Text Clear") {
                    appState.fusion.isTextCleared.toggle()
                }
                .keyboardShortcut("c", modifiers: [.command])
                
                Button("Toggle Blackout") {
                    appState.fusion.isBlackout.toggle()
                }
                .keyboardShortcut("k", modifiers: [.command])
            }
            
            CommandMenu("Broadcast") {
                Button(appState.broadcast.isStreaming ? "Stop Live Stream" : "Start Live Stream") {
                    appState.broadcast.toggleStreaming()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                
                Button(appState.broadcast.isRecording ? "Stop Master Recording" : "Start Master Recording") {
                    appState.broadcast.toggleRecording()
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
