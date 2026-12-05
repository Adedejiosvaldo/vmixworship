import AppKit

/// Asked before the open setup is replaced.
struct ReplaceSetupQuestion: Equatable {
    var name: String
    var hasUnsavedChanges: Bool
    /// People can see the result straight away.
    var isLive: Bool
}

enum ReplaceSetupAnswer { case save, replace, cancel }

/// Where a new setup can start from. A copy is opened, so the original is never changed.
enum SetupTemplate: Equatable {
    case sunday
    case file(URL)
}

/// Everything that needs the operator. Replaced in tests.
/// All are sheets, not modal loops, so the outputs keep running behind them.
@MainActor
struct SetupPrompts {
    var replace: @MainActor (ReplaceSetupQuestion) async -> ReplaceSetupAnswer
    var saveLocation: @MainActor (String) async -> URL?
    var openLocation: @MainActor () async -> URL?
    var error: @MainActor (_ title: String, _ detail: String) async -> Void

    static let onScreen = SetupPrompts(
        replace: { question in
            let alert = NSAlert()
            alert.alertStyle = .warning
            let live = "You're live, so people will see the change straight away."
            if question.hasUnsavedChanges {
                alert.messageText = "Save changes to “\(question.name)”?"
                alert.informativeText = "If you don't save, your changes will be lost." + (question.isLive ? "\n\n\(live)" : "")
            } else {
                alert.messageText = "Change setup while you're live?"
                alert.informativeText = live
            }
            var answers: [ReplaceSetupAnswer] = []
            func add(_ title: String, _ answer: ReplaceSetupAnswer, isDestructive: Bool = false) {
                alert.addButton(withTitle: title).hasDestructiveAction = isDestructive
                answers.append(answer)
            }
            // The first button is what Return does. While live, that's always the safe one.
            if question.isLive { add("Keep This Setup", .cancel) }
            if question.hasUnsavedChanges { add(question.isLive ? "Save and Change" : "Save", .save) }
            if !question.isLive { add("Cancel", .cancel) }
            add(question.hasUnsavedChanges ? "Don't Save" : "Change Setup", .replace, isDestructive: true)
            let index = await show(alert).rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            return answers.indices.contains(index) ? answers[index] : .cancel
        },
        saveLocation: { name in
            let panel = NSSavePanel()
            panel.prompt = "Save"
            panel.message = "Save this setup, with its inputs and order of service"
            panel.directoryURL = ProjectPersistenceManager.shared.defaultSetupsDirectory
            panel.allowedContentTypes = [ProjectPersistenceManager.aethercastType]
            panel.nameFieldStringValue = name
            panel.canCreateDirectories = true
            return await show(panel) == .OK ? panel.url : nil
        },
        openLocation: {
            let panel = NSOpenPanel()
            panel.prompt = "Open"
            panel.message = "Choose a setup"
            panel.directoryURL = ProjectPersistenceManager.shared.defaultSetupsDirectory
            panel.allowedContentTypes = [ProjectPersistenceManager.aethercastType]
            panel.canChooseDirectories = false
            return await show(panel) == .OK ? panel.url : nil
        },
        error: { title, detail in
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = title
            alert.informativeText = detail
            _ = await show(alert)
        }
    )

    /// The operator's window. Never the projector, stage or multiview window, even if one of
    /// them was clicked last: a question there would be shown to the congregation.
    private static var window: NSWindow? {
        let outputs = ["foh-window", "stage-window", "multiview-window"]
        let candidates = [NSApp.mainWindow, NSApp.keyWindow].compactMap { $0 } + NSApp.windows
        guard var window = candidates.first(where: { window in
            let id = window.identifier?.rawValue ?? ""
            return window.isVisible && window.styleMask.contains(.titled) && !window.isSheet && !(window is NSPanel)
                && !outputs.contains { id.contains($0) }
        }) else { return nil }
        while let sheet = window.attachedSheet { window = sheet }
        return window
    }

    private static func show(_ alert: NSAlert) async -> NSApplication.ModalResponse {
        guard let window else { return .abort }
        return await alert.beginSheetModal(for: window)
    }

    private static func show(_ panel: NSSavePanel) async -> NSApplication.ModalResponse {
        guard let window else { return .abort }
        return await panel.beginSheetModal(for: window)
    }
}

extension StudioPreset {
    /// What a setup contains, ignoring its name and whatever is only happening right now
    /// (what's live, the current slide, levels). Two setups with equal contents match.
    @MainActor
    func contents() -> Data? {
        var copy = StudioPreset(id: UUID(uuid: UUID_NULL), name: "", savedAt: Date(timeIntervalSince1970: 0))
        copy.inputs = inputs.map {
            var input = $0
            input.audioLevel = 0
            input.isPlaying = true
            return input
        }
        copy.transition = TransitionConfig(type: transition.type, durationMs: transition.durationMs)
        copy.overlays = AppState.defaultOverlays.map { overlay in
            var overlay = overlay
            overlay.assignedInputId = overlays.first { $0.placement == overlay.placement }?.assignedInputId
            return overlay
        }
        copy.doubleClickSendsToLive = doubleClickSendsToLive
        copy.fohSource = fohSource
        copy.isNDIOutputActive = isNDIOutputActive
        copy.ndiChannelName = ndiChannelName
        copy.schedule = (schedule ?? []).map {
            var item = $0
            item.activeSlideIndex = 0
            item.isLiveFOH = false
            item.isLiveStreamOverlay = false
            return item
        }
        copy.graphics = (graphics ?? []).map {
            var graphic = $0
            graphic.isOnAir = false
            return graphic
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(copy)
    }
}

extension AppState {
    static let untitledName = "Untitled Setup"

    // MARK: Menu actions

    func chooseNewSetup() { runSetupAction { await $0.startNewSetup() } }
    func chooseNewSetup(from template: SetupTemplate) { runSetupAction { await $0.startNewSetup(from: template) } }
    func chooseOpenSetup(_ url: URL? = nil) { runSetupAction { await $0.openSetupFile(url) } }
    func chooseSave() { runSetupAction { await $0.saveSetup() } }
    func chooseSaveAs() { runSetupAction { await $0.saveSetupAs() } }
    func chooseRename(to name: String) { runSetupAction { await $0.renameSetup(to: name) } }

    /// One at a time, so a second shortcut can't start while a question is open.
    private func runSetupAction(_ action: @escaping @MainActor (AppState) async -> Void) {
        guard !isSetupActionRunning else { return }
        isSetupActionRunning = true
        Task { @MainActor in
            await action(self)
            isSetupActionRunning = false
        }
    }

    // MARK: State

    private var isLiveNow: Bool {
        let routing = OutputRoutingManager.shared
        return broadcast.isStreaming || broadcast.isConnectingStream || broadcast.isRecording
            || broadcast.isNDIOutputRunning || routing.isFOHFullscreenActive || routing.isStageFullscreenActive
    }

    /// "Edited" means different from the saved file, not just from the automatic backup.
    @discardableResult
    func refreshEdited() -> Bool {
        let isEmpty = inputs.isEmpty && fusion.schedule.isEmpty && graphics.isEmpty
        let edited = !(currentProjectURL == nil && isEmpty) && buildCurrentPreset().contents() != savedContents
        if hasUnsavedChanges != edited { hasUnsavedChanges = edited }
        return edited
    }

    /// True when it's fine to replace the open setup.
    private func mayReplaceSetup() async -> Bool {
        let question = ReplaceSetupQuestion(name: currentProjectName, hasUnsavedChanges: refreshEdited(), isLive: isLiveNow)
        guard question.hasUnsavedChanges || question.isLive else { return true }
        switch await setupPrompts.replace(question) {
        case .cancel: return false
        case .replace: return true
        case .save: return await saveSetup()
        }
    }

    // MARK: New and open

    func startNewSetup() async {
        guard await mayReplaceSetup() else { return }
        let wasFTB = isFTB
        newSetup()
        isFTB = wasFTB
        finishedReplacing()
    }

    func startNewSetup(from template: SetupTemplate) async {
        switch template {
        case .sunday:
            guard await mayReplaceSetup() else { return }
            loadDemoSetup()
            finishedReplacing()
        case .file(let url):
            await replaceSetup(with: url, asCopy: true)
        }
    }

    func openSetupFile(_ chosen: URL? = nil) async {
        var url = chosen
        if url == nil { url = await setupPrompts.openLocation() }
        guard let url else { return }
        // Already open: reading it again would throw away unsaved changes.
        if let current = currentProjectURL, current.standardizedFileURL == url.standardizedFileURL { return }
        await replaceSetup(with: url, asCopy: false)
    }

    private func replaceSetup(with url: URL, asCopy: Bool) async {
        do {
            // Read it before asking anything, so a damaged file never costs the open setup.
            _ = try persistence.readSetup(at: url)
            guard await mayReplaceSetup() else { return }
            // Read again: saving just now may have changed this same file.
            let preset = try persistence.readSetup(at: url)

            // Opening a file never un-blacks the outputs or moves the operator to another page.
            let wasFTB = isFTB, page = activeStudioTab
            applyPreset(preset)
            isFTB = wasFTB
            activeStudioTab = page
            currentProjectURL = asCopy ? nil : url
            currentProjectName = asCopy ? Self.untitledName : url.deletingPathExtension().lastPathComponent
            if !asCopy { persistence.noteOpened(url) }
            finishedReplacing()
        } catch {
            persistence.refreshSavedSetups()
            let name = url.deletingPathExtension().lastPathComponent
            let isMissing = !FileManager.default.fileExists(atPath: url.path)
            await setupPrompts.error("“\(name)” couldn't be opened",
                                     isMissing ? "It's been moved or deleted. Your current setup hasn't changed."
                                         : "The file is damaged or isn't an AetherCast setup. Your current setup hasn't changed.")
        }
    }

    private func finishedReplacing() {
        // Undo must not bring something back from the setup that was just closed.
        lastRemovedInput = nil
        fusion.lastRemovedItem = nil
        savedContents = buildCurrentPreset().contents()
        refreshEdited()
        saveSessionNow()
    }

    // MARK: Save and rename

    @discardableResult
    func saveSetup() async -> Bool {
        guard let url = currentProjectURL else { return await saveSetupAs() }
        return await writeSetup(to: url)
    }

    @discardableResult
    func saveSetupAs() async -> Bool {
        let name = currentProjectName == Self.untitledName ? "Sunday Service" : currentProjectName
        guard let url = await setupPrompts.saveLocation(name) else { return false }
        return await writeSetup(to: url)
    }

    private func writeSetup(to url: URL) async -> Bool {
        let name = url.deletingPathExtension().lastPathComponent
        var preset = buildCurrentPreset()
        preset.name = name
        preset.filePath = nil // only the automatic backup needs this
        do {
            try persistence.saveToFile(preset: preset, url: url)
        } catch {
            await setupPrompts.error("“\(name)” wasn't saved", error.localizedDescription)
            return false
        }
        currentProjectURL = url
        currentProjectName = name
        savedContents = preset.contents()
        refreshEdited()
        saveSessionNow()
        showNotice(OperatorNotice(message: "Saved “\(name)”"))
        return true
    }

    /// Renames the saved file. A setup that was never saved is saved under the new name.
    @discardableResult
    func renameSetup(to newName: String) async -> Bool {
        guard let name = Self.fileName(from: newName) else {
            await setupPrompts.error("Type a name", "A setup's name can't be empty.")
            return false
        }
        let folder = currentProjectURL?.deletingLastPathComponent() ?? persistence.defaultSetupsDirectory
        let target = folder.appendingPathComponent(name).appendingPathExtension("aethercast")
        if let current = currentProjectURL, current.lastPathComponent == target.lastPathComponent { return true }
        // Changing only capitals (sunday → Sunday) finds the same file, which is fine.
        let isSameFile = currentProjectURL?.path.lowercased() == target.path.lowercased()
        if !isSameFile, FileManager.default.fileExists(atPath: target.path) {
            await setupPrompts.error("“\(name)” already exists", "Choose a different name. Nothing was changed.")
            return false
        }
        guard let current = currentProjectURL else { return await writeSetup(to: target) }
        do {
            try FileManager.default.moveItem(at: current, to: target)
        } catch {
            await setupPrompts.error("The setup couldn't be renamed", error.localizedDescription)
            return false
        }
        persistence.noteRenamed(from: current, to: target)
        currentProjectURL = target
        currentProjectName = name
        refreshEdited()
        saveSessionNow()
        return true
    }

    /// A safe file name, or nil if nothing is left.
    nonisolated static func fileName(from text: String) -> String? {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(".aethercast") { name = String(name.dropLast(11)) }
        name = name.components(separatedBy: CharacterSet(charactersIn: "/:").union(.newlines)).joined(separator: "-")
        while name.hasPrefix(".") { name.removeFirst() } // a leading dot would hide the file
        name = String(name.prefix(100)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    // MARK: Starting up

    /// Reconnects the restored session to its file, so Save still goes to the right place.
    func reconnectFile(from session: StudioPreset) {
        currentProjectName = session.name.isEmpty ? Self.untitledName : session.name
        guard let path = session.filePath else { return refreshEditedAtLaunch(nil) }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return refreshEditedAtLaunch(nil) }
        currentProjectURL = url
        currentProjectName = url.deletingPathExtension().lastPathComponent
        refreshEditedAtLaunch(try? persistence.readSetup(at: url))
    }

    private func refreshEditedAtLaunch(_ saved: StudioPreset?) {
        savedContents = saved?.contents()
        refreshEdited()
    }
}
