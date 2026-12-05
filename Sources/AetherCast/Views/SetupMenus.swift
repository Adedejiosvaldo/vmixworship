import SwiftUI

/// The setup's name in the window's title bar. Click it to rename, save, or open another.
struct SetupTitleMenu: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var persistence = ProjectPersistenceManager.shared

    var body: some View {
        Menu {
            Button(appState.currentProjectURL == nil ? "Name and Save…" : "Rename…") { appState.isRenamingSetup = true }
            Button("Save") { appState.chooseSave() }
            Button("Save As…") { appState.chooseSaveAs() }
            Divider()
            if !persistence.savedSetups.isEmpty {
                Section("Your Setups") { SavedSetupButtons(appState: appState) }
            }
            Button("Open Other…") { appState.chooseOpenSetup() }
            Divider()
            Button("New Setup") { appState.chooseNewSetup() }
            Menu("New From") { TemplateButtons(appState: appState) }
            Divider()
            Button("Show Setups in Finder") { NSWorkspace.shared.open(persistence.defaultSetupsDirectory) }
        } label: {
            HStack(spacing: 6) {
                Text(appState.currentProjectName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BroadcastColors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if appState.hasUnsavedChanges {
                    Text("Edited")
                        .font(.system(size: 12))
                        .foregroundStyle(BroadcastColors.textSecondary)
                        .fixedSize()
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(BroadcastColors.textSecondary)
            }
            .frame(maxWidth: 240, alignment: .leading)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .help("\(appState.currentProjectName): rename, save or open another setup")
        .accessibilityLabel("Setup: \(appState.currentProjectName)\(appState.hasUnsavedChanges ? ", edited" : "")")
    }
}

/// Saved setups, newest first, with a tick beside the open one.
private struct SavedSetupButtons: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var persistence = ProjectPersistenceManager.shared

    var body: some View {
        let current = appState.currentProjectURL?.standardizedFileURL
        ForEach(persistence.savedSetups.prefix(15), id: \.self) { url in
            Toggle(persistence.menuTitle(for: url), isOn: Binding(
                get: { url.standardizedFileURL == current },
                set: { _ in appState.chooseOpenSetup(url) }
            ))
        }
    }
}

/// Starting points. Each opens as a copy, so the original is never changed.
private struct TemplateButtons: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var persistence = ProjectPersistenceManager.shared

    var body: some View {
        Button("Sunday Template") { appState.chooseNewSetup(from: .sunday) }
        if !persistence.savedSetups.isEmpty {
            Section("Copy of Your Setups") {
                ForEach(persistence.savedSetups.prefix(15), id: \.self) { url in
                    Button(persistence.menuTitle(for: url)) { appState.chooseNewSetup(from: .file(url)) }
                }
            }
        }
    }
}

/// The standard File menu.
struct FileCommands: Commands {
    @ObservedObject var appState: AppState
    @ObservedObject private var persistence = ProjectPersistenceManager.shared

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Setup") { appState.chooseNewSetup() }
                .keyboardShortcut("n", modifiers: .command)
            Menu("New From") { TemplateButtons(appState: appState) }
            Button("Open…") { appState.chooseOpenSetup() }
                .keyboardShortcut("o", modifiers: .command)
            Menu("Open Recent") {
                ForEach(persistence.recentProjects, id: \.self) { url in
                    Button(persistence.menuTitle(for: url)) { appState.chooseOpenSetup(url) }
                }
                Divider()
                Button("Clear Menu") { persistence.clearRecentProjects() }
            }
            .disabled(persistence.recentProjects.isEmpty)
        }
        CommandGroup(after: .saveItem) {
            Button("Save") { appState.chooseSave() }
                .keyboardShortcut("s", modifiers: .command)
            Button("Save As…") { appState.chooseSaveAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button(appState.currentProjectURL == nil ? "Name and Save…" : "Rename…") { appState.isRenamingSetup = true }
            Button("Show Setups in Finder") { NSWorkspace.shared.open(persistence.defaultSetupsDirectory) }
        }
        CommandGroup(replacing: .importExport) {
            Button("Open Service File…") { Interchange.importServiceWithPanel(appState) }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Export Service File…") { Interchange.exportServiceWithPanel(appState) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Divider()
            Button("Import Song Library…") { Interchange.importLibraryWithPanel() }
            Button("Export Song Library…") { Interchange.exportLibraryWithPanel() }
        }
        CommandGroup(after: .undoRedo) {
            // The key itself is handled by AppDelegate, so ⌘Z still works while typing.
            Button("Undo Remove (⌘Z)") { appState.undoLastRemoval() }
                .disabled(appState.lastRemovedInput == nil && appState.fusion.lastRemovedItem == nil)
        }
    }
}

/// Asks for the setup's name.
struct RenameSetupAlert: ViewModifier {
    @ObservedObject var appState: AppState
    @State private var name = ""

    func body(content: Content) -> some View {
        let isNew = appState.currentProjectURL == nil
        content
            .alert(isNew ? "Name this setup" : "Rename setup", isPresented: $appState.isRenamingSetup) {
                TextField("Name", text: $name)
                Button(isNew ? "Save" : "Rename") { appState.chooseRename(to: name) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(isNew ? "It's saved in your AetherCast Setups folder, so you can open it again any time."
                     : "This renames the saved file too.")
            }
            .onChange(of: appState.isRenamingSetup) { _, isShown in
                if isShown { name = isNew && appState.currentProjectName == AppState.untitledName ? "" : appState.currentProjectName }
            }
    }
}
