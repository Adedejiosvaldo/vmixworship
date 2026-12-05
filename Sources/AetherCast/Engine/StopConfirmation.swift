import AppKit

/// Starting is one click; stopping something that is running asks first.
/// The alert is a sheet, not a modal loop, so the output keeps running behind it.
/// (The phone remote and Companion call the plain toggles: they have no one to ask.)
@MainActor
extension BroadcastEngine {
    private static var isAsking = false

    public func toggleStreamingFromUI() {
        // Cancelling a connection that never went live needs no question.
        guard isStreaming else { return toggleStreaming() }
        confirmStop(title: "Stop the live stream?",
                    message: "People watching will be cut off.",
                    keep: "Keep Streaming", stop: "Stop Stream") { [weak self] in
            if self?.isStreaming == true { self?.toggleStreaming() }
        }
    }

    public func toggleRecordingFromUI() {
        guard isRecording else { return toggleRecording() }
        confirmStop(title: "Stop recording?",
                    message: "What you've recorded so far is kept. Recording again starts a new file.",
                    keep: "Keep Recording", stop: "Stop Recording") { [weak self] in
            if self?.isRecording == true { self?.toggleRecording() }
        }
    }

    private func confirmStop(title: String, message: String, keep: String, stop: String,
                             action: @escaping @MainActor () -> Void) {
        guard !Self.isAsking else { return }
        guard var window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: \.isVisible) else { return }
        while let sheet = window.attachedSheet { window = sheet }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: keep) // default: Return keeps going
        alert.addButton(withTitle: stop).hasDestructiveAction = true

        Self.isAsking = true
        Task { @MainActor in
            let response = await alert.beginSheetModal(for: window)
            Self.isAsking = false
            if response == .alertSecondButtonReturn { action() }
        }
    }
}
