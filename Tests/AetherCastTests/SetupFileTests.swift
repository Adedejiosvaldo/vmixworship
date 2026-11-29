import Foundation
import Testing

@testable import AetherCast

/// Answers the app's questions and remembers what was asked.
@MainActor
private final class FakePrompts {
    var answer = ReplaceSetupAnswer.cancel
    var saveURL: URL?
    var openURL: URL?
    var questions: [ReplaceSetupQuestion] = []
    var errors: [String] = []
    var suggestedNames: [String] = []

    var prompts: SetupPrompts {
        SetupPrompts(
            replace: { self.questions.append($0); return self.answer },
            saveLocation: { self.suggestedNames.append($0); return self.saveURL },
            openLocation: { self.openURL },
            error: { title, _ in self.errors.append(title) }
        )
    }
}

@Suite(.serialized) @MainActor struct SetupFileTests {
    private let folder: URL
    private let fake = FakePrompts()
    private let state = AppState(fusion: FusionEngine())

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("SetupFiles-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        state.setupPrompts = fake.prompts
        state.newSetup()
        state.savedContents = nil
        state.refreshEdited()
    }

    private func file(_ name: String) -> URL { folder.appendingPathComponent("\(name).aethercast") }
    private func add(_ name: String) { state.addInput(VideoInput(channelIndex: 1, name: name, type: .colorBars)) }
    private func names(_ url: URL) throws -> [String] { try state.persistence.readSetup(at: url).inputs.map(\.name) }

    @Test("Edited means different from the file, and normal use during a service isn't an edit")
    func testEdited() async throws {
        #expect(!state.refreshEdited()) // blank
        add("A")
        add("B")
        #expect(state.refreshEdited())
        fake.saveURL = file("Sunday")
        #expect(await state.saveSetup())
        #expect(fake.suggestedNames == ["Sunday Service"])
        #expect(state.currentProjectName == "Sunday" && !state.hasUnsavedChanges)

        state.selectProgramInput(2)
        state.isFTB = true
        state.tBarPosition = 0.5
        state.activeStudioTab = StudioTab.settings.rawValue
        #expect(!state.refreshEdited())
        state.tBarPosition = 0
        state.isFTB = false

        // The automatic backup must not make it look saved.
        state.inputs[0].name = "Pulpit"
        #expect(state.refreshEdited())
        state.saveSessionNow()
        #expect(state.refreshEdited())
        #expect(try names(file("Sunday")) == ["A", "B"])
        state.inputs[0].name = "A"
        #expect(!state.refreshEdited()) // changed back

        // Save goes straight to the same file.
        state.inputs[0].name = "Pulpit"
        fake.saveURL = nil
        #expect(await state.saveSetup())
        #expect(try names(file("Sunday")) == ["Pulpit", "B"])
        #expect(try state.persistence.readSetup(at: file("Sunday")).filePath == nil)
    }

    @Test("New, Open and templates ask first; Cancel, or a cancelled save, keeps everything")
    func testAsksBeforeReplacing() async throws {
        add("Other")
        fake.saveURL = file("Other")
        #expect(await state.saveSetup())
        await state.startNewSetup()
        #expect(fake.questions.allSatisfy { !$0.hasUnsavedChanges }) // it was saved
        if !state.inputs.isEmpty { state.newSetup() } // another test may have made outputs look live
        fake.questions = []

        add("Mine")
        fake.answer = .cancel
        await state.startNewSetup()
        await state.startNewSetup(from: .sunday)
        await state.startNewSetup(from: .file(file("Other")))
        await state.openSetupFile(file("Other"))
        #expect(fake.questions.count == 4)
        #expect(fake.questions.allSatisfy { $0.hasUnsavedChanges && $0.name == AppState.untitledName })
        #expect(state.inputs.map(\.name) == ["Mine"])

        fake.answer = .save
        fake.saveURL = nil // Save, then Cancel in the save window
        await state.openSetupFile(file("Other"))
        #expect(state.inputs.map(\.name) == ["Mine"])

        fake.saveURL = file("Mine")
        await state.openSetupFile(file("Other"))
        #expect(try names(file("Mine")) == ["Mine"])
        #expect(state.inputs.map(\.name) == ["Other"])
        #expect(state.currentProjectName == "Other" && state.currentProjectURL == file("Other") && !state.hasUnsavedChanges)
    }

    @Test("Templates open as copies, so Save can never overwrite the setup that was open")
    func testTemplatesAreCopies() async throws {
        add("Original")
        fake.saveURL = file("Original")
        #expect(await state.saveSetup())
        fake.answer = .replace
        fake.saveURL = nil

        await state.startNewSetup(from: .sunday)
        #expect(state.inputs.count == 8)
        #expect(state.currentProjectURL == nil && state.currentProjectName == AppState.untitledName)
        #expect(!state.hasUnsavedChanges) // nothing of the operator's to lose yet
        #expect(!(await state.saveSetup())) // asks where, rather than using the old file
        #expect(try names(file("Original")) == ["Original"])

        await state.startNewSetup(from: .file(file("Original")))
        #expect(state.inputs.map(\.name) == ["Original"])
        #expect(state.currentProjectURL == nil)
        state.inputs[0].name = "Changed"
        fake.saveURL = file("Copy")
        #expect(await state.saveSetup())
        #expect(try names(file("Original")) == ["Original"])
        #expect(try names(file("Copy")) == ["Changed"])
    }

    @Test("A damaged or missing file never costs the open setup, and failed saves say so")
    func testErrors() async throws {
        add("Mine")
        try Data("not a setup".utf8).write(to: file("Broken"))
        fake.answer = .replace
        await state.openSetupFile(file("Broken"))
        await state.openSetupFile(file("Missing"))
        #expect(fake.errors == ["“Broken” couldn't be opened", "“Missing” couldn't be opened"])
        #expect(fake.questions.isEmpty)
        #expect(state.inputs.map(\.name) == ["Mine"])

        fake.saveURL = folder.appendingPathComponent("No Such Folder/Mine.aethercast")
        #expect(!(await state.saveSetup()))
        #expect(fake.errors.last == "“Mine” wasn't saved")
        #expect(state.refreshEdited() && state.currentProjectURL == nil)
    }

    @Test("Opening keeps Fade to Black and the page, drops old undo, and ignores the file that's already open")
    func testOpenIsSafeLive() async throws {
        add("One")
        fake.saveURL = file("One")
        #expect(await state.saveSetup())
        fake.answer = .replace
        await state.startNewSetup()
        add("Two")
        add("Three")
        state.removeInput(id: state.inputs[1].id)
        #expect(state.lastRemovedInput != nil)
        state.isFTB = true
        state.activeStudioTab = StudioTab.presentation.rawValue
        await state.openSetupFile(file("One"))
        #expect(state.inputs.map(\.name) == ["One"])
        #expect(state.isFTB && state.activeStudioTab == StudioTab.presentation.rawValue)
        #expect(state.lastRemovedInput == nil)
        state.isFTB = false

        state.inputs[0].name = "Unsaved"
        fake.questions = []
        await state.openSetupFile(file("One"))
        #expect(state.inputs.map(\.name) == ["Unsaved"] && fake.questions.isEmpty)
    }

    @Test("Rename: names a new setup, renames a saved file, and never overwrites another")
    func testRename() async throws {
        #expect(AppState.fileName(from: "  Sunday 9/11: AM.aethercast ") == "Sunday 9-11- AM")
        #expect(AppState.fileName(from: "..hidden") == "hidden")
        #expect(AppState.fileName(from: " / ") == "-")
        #expect(AppState.fileName(from: "   ") == nil && AppState.fileName(from: "...") == nil)

        // The setups folder is a throwaway one here, never the operator's.
        let setups = state.persistence.defaultSetupsDirectory
        #expect(!setups.path.contains("/Documents/"))
        let unique = "Easter \(UUID().uuidString.prefix(6))"
        add("A")
        #expect(await state.renameSetup(to: unique))
        let saved = setups.appendingPathComponent("\(unique).aethercast")
        #expect(state.currentProjectName == unique && !state.hasUnsavedChanges)
        #expect(state.persistence.savedSetups.contains { $0.lastPathComponent == saved.lastPathComponent })

        // Renaming moves the file without saving unsaved changes into it.
        state.inputs[0].name = "B"
        #expect(await state.renameSetup(to: "\(unique) PM"))
        #expect(!FileManager.default.fileExists(atPath: saved.path))
        let renamed = setups.appendingPathComponent("\(unique) PM.aethercast")
        #expect(try names(renamed) == ["A"])
        #expect(state.refreshEdited())

        #expect(await state.renameSetup(to: "\(unique) pm")) // only capitals changed
        #expect(try FileManager.default.contentsOfDirectory(atPath: setups.path).contains("\(unique) pm.aethercast"))

        try Data().write(to: setups.appendingPathComponent("\(unique) Taken.aethercast"))
        #expect(!(await state.renameSetup(to: "\(unique) Taken")))
        #expect(!(await state.renameSetup(to: "  ")))
        #expect(fake.errors == ["“\(unique) Taken” already exists", "Type a name"])
        #expect(state.currentProjectName == "\(unique) pm")
    }

    @Test("After a restart, Save still goes to the same file, and unsaved changes still show")
    func testReconnectsAfterRestart() async throws {
        add("A")
        fake.saveURL = file("Sunday")
        #expect(await state.saveSetup())
        func restart() -> AppState {
            var session = state.buildCurrentPreset()
            session.filePath = state.currentProjectURL?.path
            let next = AppState(fusion: FusionEngine())
            next.applyPreset(session, isAutoSave: true)
            next.currentProjectURL = nil
            next.reconnectFile(from: session)
            return next
        }
        var next = restart()
        #expect(next.currentProjectName == "Sunday" && next.currentProjectURL == file("Sunday") && !next.hasUnsavedChanges)

        state.inputs[0].name = "Changed"
        next = restart()
        #expect(next.currentProjectURL == file("Sunday") && next.hasUnsavedChanges)

        try FileManager.default.removeItem(at: file("Sunday"))
        next = restart()
        #expect(next.currentProjectURL == nil && next.currentProjectName == "Sunday" && next.hasUnsavedChanges)
    }
}
