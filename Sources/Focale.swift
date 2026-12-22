import PhotosUI
import SwiftUI

@main
struct FocaleApp: App {
    @NSApplicationDelegateAdaptor(FocaleDelegate.self) private var lifecycle
    @StateObject private var editor = Editor()
    @StateObject private var updates = FocaleUpdates()
    @State private var choosingLibrary = false
    @State private var choosingCloud = false

    var body: some Scene {
        Window("Focale", id: "focale") {
            Workspace(editor: editor, choosingLibrary: $choosingLibrary, choosingCloud: $choosingCloud)
                .background(WindowGuard(editor: editor, lifecycle: lifecycle))
                .onAppear { updates.editor = editor }
                .overlay(alignment: .top) {
                    if editor.engine == nil && !editor.openingPhoto { SecretRoll() }
                }
                .onOpenURL { editor.openFromFinder($0) }
                .frame(minWidth: 820, minHeight: 575)
        }
        .defaultSize(width: 1080, height: 750)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            ToolbarCommands()
            CommandGroup(replacing: .appInfo) {
                Button("About Focale") {
                    NSApp.orderFrontStandardAboutPanel(options: [.version: ""])
                }
                Button(updates.restartPending ? "Restart to Finish Updating…" : "Check for Updates…") {
                    updates.check(editor: editor)
                }
                .disabled(
                    (!updates.canCheck && !updates.restartPending) || editor.busy != nil || editor.waitingForExport)
            }
            CommandGroup(replacing: .undoRedo) {
                Button(editor.undoTitle, action: editor.undo).keyboardShortcut("z")
                    .disabled(!editor.canUndo)
                Button(editor.redoTitle, action: editor.redo).keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!editor.canRedo)
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Files…", action: editor.choose).keyboardShortcut("o")
                    .disabled(editor.busy != nil)
                Button("Import from Photos…") { choosingLibrary = true }
                    .keyboardShortcut("o", modifiers: [.command, .option])
                    .disabled(editor.busy != nil)
                Button("Cloud Drives…") { choosingCloud = true }
                    .keyboardShortcut("o", modifiers: [.command, .option, .shift])
                    .disabled(editor.busy != nil)
                Button("Open Project…", action: editor.chooseProject)
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(editor.busy != nil)
                Button("Save Project…", action: editor.saveProject)
                    .keyboardShortcut("s", modifiers: [.command, .option])
                    .disabled(!editor.canExport)
                Divider()
                Button("Import Recipe…", action: editor.chooseRecipe).disabled(!editor.canUseRecipes)
                Button("Save Recipe…", action: editor.saveRecipe).disabled(!editor.canUseRecipes)
                Divider()
                if editor.showingExport {
                    Button("Cancel Export", action: editor.endExport)
                        .disabled(editor.busy != nil || editor.inspecting)
                } else {
                    Button("Export…", action: editor.beginExport).disabled(!editor.canExport)
                }
                Button("Export a Copy…", action: editor.export).keyboardShortcut("s")
                    .disabled(!editor.canExport)
                Button("Export Batch…", action: editor.exportBatch).keyboardShortcut(
                    "s", modifiers: [.command, .shift]
                )
                .disabled(!editor.canExport)
                Button("Reveal Last Export") {
                    if let url = editor.lastExport {
                        if url.hasDirectoryPath {
                            NSWorkspace.shared.open(url)
                        } else {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                }
                .disabled(editor.lastExport == nil)
            }
            CommandMenu("Photo") {
                Button("Compare Recipes…") { editor.recipePreview = PortableRecipe.collection[0] }
                    .disabled(!editor.canUseRecipes)
                Divider()
                ForEach(Array(Preview.allCases.enumerated()), id: \.offset) { index, mode in
                    Button(mode == .mask ? "Refine Mask" : mode.rawValue) { editor.selectPreview(mode) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                        .disabled(!editor.canChangeView || (mode == .mask && editor.mode == .mask))
                }
                if editor.mode == .mask {
                    Button("Done Refining Mask", action: editor.endMask).disabled(!editor.canChangeView)
                }
                Divider()
                Button(editor.inspectorVisible ? "Hide Inspector" : "Show Inspector") {
                    editor.inspectorVisible.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(!editor.canChangeView || editor.mode == .mask)
                Divider()
                Button("Reset Adjustments", action: editor.reset)
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(!editor.canChangeView || editor.mode == .original)
            }
        }
    }
}

private struct Workspace: View {
    @ObservedObject var editor: Editor
    @Binding var choosingLibrary: Bool
    @Binding var choosingCloud: Bool
    @State private var selection: [PhotosPickerItem] = []
    @State private var cloudFiles: [URL] = []
    @State private var dropping = false
    @State private var inspectorSession = InspectorSession()
    @State private var revealedOpening: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func importSelectionIfReady() {
        guard !choosingLibrary, !selection.isEmpty else { return }
        let items = selection
        selection = []
        Task { @MainActor in
            await Task.yield()
            editor.importPhotos(items)
        }
    }

    private var reference: some CustomizableToolbarContent {
        ToolbarItem(id: "reference", placement: .navigation) {
            if let name = editor.file?.lastPathComponent {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: name).font(.headline).truncationMode(.middle)
                    if let project = editor.projectURL, !editor.showingExport {
                        Text(project.lastPathComponent).truncationMode(.middle).font(.caption).foregroundStyle(
                            .secondary)
                    } else if !editor.referencePosition.isEmpty {
                        Text(editor.referencePosition).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 178, alignment: .leading).lineLimit(1)
                .accessibilityElement(children: .combine).help(name)
            }
        }
        .defaultCustomization(.visible, options: .alwaysAvailable)
    }

    var body: some View {
        GeometryReader { workspace in
            let inspectorWidth = min(368, max(320, (workspace.size.width * 0.32).rounded()))
            ZStack {
                if let preview = editor.loadingImage {
                    HStack(spacing: 0) {
                        Image(decorative: preview, scale: 1).resizable().scaledToFit()
                            .padding([.horizontal, .top], 16).padding(.bottom, 42)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(white: 0.085))
                        if editor.inspectorVisible {
                            Rectangle().fill(.regularMaterial).frame(width: inspectorWidth)
                        }
                    }
                } else if let engine = editor.engine, let photo = editor.image {
                    HStack(spacing: 0) {
                        Viewer(editor: editor, engine: engine, photo: photo)
                        if editor.inspectorVisible {
                            Divider()
                            Inspector(editor: editor, automatic: editor.automatic, session: inspectorSession)
                                .frame(width: inspectorWidth)
                        }
                    }
                } else {
                    Welcome(
                        dropping: dropping && editor.busy == nil, opening: editor.openingPhoto,
                        choose: editor.choose, library: { choosingLibrary = true }, cloud: { choosingCloud = true },
                        openProject: editor.chooseProject)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .disabled(editor.busy != nil)
        .photosPicker(
            isPresented: $choosingLibrary, selection: $selection, selectionBehavior: .ordered,
            matching: .images, preferredItemEncoding: .current)
        .onChange(of: selection) { importSelectionIfReady() }
        .onChange(of: choosingLibrary) { importSelectionIfReady() }
        .sheet(isPresented: $choosingCloud, onDismiss: {
            guard !cloudFiles.isEmpty else { return }
            editor.load(cloudFiles)
            cloudFiles = []
        }) {
            CloudLocationsView { cloudFiles = $0 }
        }
        .overlay {
            if let busy = editor.busy,
                editor.canStop || (editor.openingID != nil && editor.openingID == revealedOpening)
            {
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text(busy).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if editor.canStop {
                        Button("Stop", action: editor.stopExport)
                            .disabled(editor.isStopping)
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 16)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.13), radius: 16, y: 6)
                .padding(.horizontal, 32)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            if dropping && editor.busy == nil {
                RoundedRectangle(cornerRadius: 20).stroke(.tint, lineWidth: 3)
                    .padding(9).allowsHitTesting(false)
            }
        }
        .task(id: editor.openingID) {
            revealedOpening = nil
            guard let id = editor.openingID else { return }
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, editor.openingID == id else { return }
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: reduceMotion ? 0.09 : 0.14)) {
                revealedOpening = id
            }
        }
        .overlay(alignment: .bottom) {
            if (dropping && editor.busy != nil) || editor.waitingForExport || editor.exportStopped {
                HStack {
                    if dropping && editor.busy != nil {
                        Text("Wait for processing to finish before dropping photos.")
                    } else if editor.waitingForExport {
                        Text("Waiting for depth…")
                        Button("Cancel", action: editor.cancelWaitingExport)
                    } else {
                        Text("Export stopped")
                            .task {
                                try? await Task.sleep(for: .seconds(3))
                                if !Task.isCancelled { editor.exportStopped = false }
                            }
                    }
                }
                .padding(.vertical, 8).padding(.horizontal, 14)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 48)
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty, editor.busy == nil else { return false }
            editor.load(urls)
            return true
        } isTargeted: {
            dropping = $0
        }
        .alert(
            "Focale",
            isPresented: Binding(
                get: { editor.error != nil },
                set: { if !$0 { editor.error = nil } })
        ) {
            if editor.canRetryExport {
                Button("Choose Another Folder…") { Task { @MainActor in editor.export() } }
            }
            Button("Close", role: .cancel) {}
        } message: {
            Text(editor.error ?? "")
        }
        .alert(
            "Batch Export",
            isPresented: Binding(
                get: { editor.batchReport != nil },
                set: {
                    if !$0 { editor.batchReport = nil }
                })
        ) {
            if !editor.failedURLs.isEmpty {
                Button("Retry Failed Only…", action: editor.retryFailed)
            }
            if let folder = editor.batchFolder {
                Button("Open Folder") { NSWorkspace.shared.open(folder) }
            }
            Button("Close", role: .cancel) {}
        } message: {
            Text(editor.batchReport ?? "")
        }
        .navigationTitle(editor.projectURL?.lastPathComponent ?? editor.file?.lastPathComponent ?? "Focale")
        .sheet(item: $editor.recipePreview) { recipe in
            RecipeComparison(editor: editor, initial: recipe)
        }
        .onKeyPress(.escape) {
            guard editor.busy == nil, !editor.inspecting, editor.recipePreview == nil else { return .ignored }
            if editor.waitingForExport {
                editor.cancelWaitingExport()
            } else if editor.showingExport {
                editor.endExport()
            } else if editor.focusHint != nil && editor.tool == .select {
                editor.dismissFocusHint()
            } else if editor.mode == .mask {
                editor.endMask()
            } else {
                return .ignored
            }
            return .handled
        }
        .toolbar(id: "Focale.editor") {
            if editor.engine != nil {
                if #available(macOS 26, *) {
                    reference.sharedBackgroundVisibility(.hidden)
                } else {
                    reference
                }
                ToolbarItem(id: "open") {
                    Menu("Open", systemImage: "photo.badge.plus") {
                        Button("Import from Photos…", systemImage: "photo.on.rectangle") { choosingLibrary = true }
                        Button("Open Files…", systemImage: "folder", action: editor.choose)
                        Button("Cloud Drives…", systemImage: "icloud") { choosingCloud = true }
                        Divider()
                        Button("Open Project…", systemImage: "doc", action: editor.chooseProject)
                    }
                    .disabled(editor.busy != nil)
                    .help("Open a photo or project")
                }
                .defaultCustomization(.visible)
                ToolbarItem(id: "undo") {
                    Button(editor.undoTitle, systemImage: "arrow.uturn.backward", action: editor.undo)
                        .disabled(!editor.canUndo).help("\(editor.undoTitle) (⌘Z)")
                }
                .defaultCustomization(.hidden)
                ToolbarItem(id: "redo") {
                    Button(editor.redoTitle, systemImage: "arrow.uturn.forward", action: editor.redo)
                        .disabled(!editor.canRedo).help("\(editor.redoTitle) (⇧⌘Z)")
                }
                .defaultCustomization(.hidden)
                ToolbarItem(id: "preview", placement: .principal) {
                    if editor.showingExport {
                        Text("Edited Photo").padding(.horizontal, 10)
                    } else if editor.mode == .mask {
                        Label("Refine Mask", systemImage: "paintbrush").labelStyle(.titleAndIcon).padding(
                            .horizontal, 10)
                    } else {
                        Picker("Preview", selection: Binding(get: { editor.mode }, set: editor.selectPreview)) {
                            ForEach([Preview.original, .portrait, .split], id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.segmented).fixedSize()
                        .disabled(!editor.canChangeView)
                    }
                }
                ToolbarItem(id: "inspector", placement: .primaryAction) {
                    if editor.mode == .mask {
                        Button("Export…", action: editor.beginExport).disabled(!editor.canExport)
                    } else if !editor.showingExport {
                        Button(
                            editor.inspectorVisible ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.right"
                        ) {
                            editor.inspectorVisible.toggle()
                        }
                        .labelStyle(.iconOnly)
                        .help(editor.inspectorVisible ? "Hide the inspector (⌥⌘I)" : "Show the inspector (⌥⌘I)")
                        .disabled(!editor.canChangeView)
                    }
                }
                .defaultCustomization(.visible, options: .alwaysAvailable)
                ToolbarItem(id: "action", placement: .primaryAction) {
                    if editor.showingExport {
                        Button("Cancel", action: editor.endExport)
                            .disabled(editor.busy != nil || editor.inspecting).help("Cancel export (Esc)")
                    } else if editor.mode == .mask {
                        Button("Done", action: editor.endMask).buttonStyle(.borderedProminent)
                            .disabled(!editor.canChangeView).help("Finish refining the mask (Esc)")
                    } else {
                        Button("Export…", action: editor.beginExport).buttonStyle(.borderedProminent)
                            .disabled(!editor.canExport).help("Choose export settings and photos")
                    }
                }
                .defaultCustomization(.visible, options: .alwaysAvailable)
            }
        }
        .tint(.focaleAccent)
    }
}
