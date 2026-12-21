import SwiftUI

@main
struct FocaleApp: App {
    @NSApplicationDelegateAdaptor(FocaleDelegate.self) private var lifecycle
    @StateObject private var editor = Editor()
    @StateObject private var updates = FocaleUpdates()

    var body: some Scene {
        Window("Focale", id: "focale") {
            Workspace(editor: editor)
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
            CommandGroup(replacing: .appInfo) {
                Button("About Focale") {
                    if let release = Bundle.main.object(forInfoDictionaryKey: "FocaleRelease") as? String {
                        NSApp.orderFrontStandardAboutPanel(options: [.applicationVersion: release])
                    } else {
                        NSApp.orderFrontStandardAboutPanel(nil)
                    }
                }
                Button(updates.restartPending ? "Restart to Finish Updating…" : "Check for Updates…") {
                    updates.check(editor: editor)
                }
                .disabled(
                    (!updates.canCheck && !updates.restartPending) || editor.busy != nil || editor.waitingForExport)
            }
            CommandGroup(replacing: .undoRedo) {
                Button(editor.undoTitle, action: editor.undo).keyboardShortcut("z")
                    .disabled(!editor.canUndo || editor.mode == .original)
                Button(editor.redoTitle, action: editor.redo).keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!editor.canRedo || editor.mode == .original)
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Photos…", action: editor.choose).keyboardShortcut("o")
                    .disabled(editor.busy != nil)
                Button("Export a Copy…", action: editor.export).keyboardShortcut("s")
                    .disabled(editor.engine == nil || editor.busy != nil || editor.waitingForExport)
                Button("Export Batch…", action: editor.exportBatch).keyboardShortcut(
                    "s", modifiers: [.command, .shift]
                )
                .disabled(editor.engine == nil || editor.busy != nil || editor.waitingForExport)
            }
            CommandMenu("Photo") {
                ForEach(Array(Preview.allCases.enumerated()), id: \.offset) { index, mode in
                    Button(mode.rawValue) { editor.mode = mode }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                        .disabled(editor.engine == nil || editor.busy != nil)
                }
                Divider()
                Button(editor.inspectorVisible ? "Hide Inspector" : "Show Inspector") {
                    editor.inspectorVisible.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(editor.engine == nil)
                Divider()
                Button("Reset Adjustments", action: editor.reset)
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(editor.engine == nil || editor.busy != nil || editor.mode == .original)
            }
        }
    }
}

private struct Workspace: View {
    @ObservedObject var editor: Editor
    @State private var dropping = false
    @State private var inspectorSession = InspectorSession()
    @State private var revealedOpening: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let preview = editor.loadingImage {
                HStack(spacing: 0) {
                    Image(decorative: preview, scale: 1).resizable().scaledToFit()
                        .padding([.horizontal, .top], 16).padding(.bottom, 42)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(white: 0.085))
                    if editor.inspectorVisible {
                        Rectangle().fill(.regularMaterial).frame(width: 300)
                    }
                }
            } else if let engine = editor.engine, let photo = editor.image {
                HStack(spacing: 0) {
                    Viewer(editor: editor, engine: engine, photo: photo)
                    if editor.inspectorVisible {
                        Divider()
                        Inspector(editor: editor, automatic: editor.automatic, session: inspectorSession)
                    }
                }
            } else {
                Welcome(dropping: dropping && editor.busy == nil, opening: editor.openingPhoto, choose: editor.choose)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(editor.busy != nil)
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
            if let folder = editor.batchFolder {
                Button("Open Folder") { NSWorkspace.shared.open(folder) }
            }
            Button("Close", role: .cancel) {}
        } message: {
            Text(editor.batchReport ?? "")
        }
        .toolbar {
            if editor.engine != nil {
                ToolbarItem(placement: .navigation) {
                    Button(action: editor.choose) {
                        Label("Open", systemImage: "folder").labelStyle(.titleAndIcon)
                    }.help("Open another photo (⌘O)")
                        .disabled(editor.busy != nil)
                }
                ToolbarItemGroup(placement: .navigation) {
                    Button(editor.undoTitle, systemImage: "arrow.uturn.backward", action: editor.undo)
                        .labelStyle(.iconOnly)
                        .disabled(!editor.canUndo || editor.mode == .original).help("\(editor.undoTitle) (⌘Z)")
                    Button(editor.redoTitle, systemImage: "arrow.uturn.forward", action: editor.redo)
                        .labelStyle(.iconOnly)
                        .disabled(!editor.canRedo || editor.mode == .original).help("\(editor.redoTitle) (⇧⌘Z)")
                }
                ToolbarItem(placement: .principal) {
                    Picker("Preview", selection: $editor.mode) {
                        ForEach(Preview.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                        .disabled(editor.busy != nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: editor.export) {
                        Label("Export…", systemImage: "square.and.arrow.up")
                            .labelStyle(.titleAndIcon)
                    }.buttonStyle(.borderedProminent).help("Export a copy (⌘S)")
                        .disabled(editor.busy != nil || editor.waitingForExport)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(
                        editor.inspectorVisible ? "Hide Inspector" : "Show Inspector",
                        systemImage: "sidebar.right"
                    ) { editor.inspectorVisible.toggle() }
                    .labelStyle(.iconOnly)
                    .help(editor.inspectorVisible ? "Hide the inspector (⌥⌘I)" : "Show the inspector (⌥⌘I)")
                }
            }
        }
    }
}
