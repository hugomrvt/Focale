import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let focaleRecipe = UTType(exportedAs: "com.hugomrvt.focale.recipe", conformingTo: .json)
}

extension PortableRecipe: Identifiable {
    var id: String { style.name }
}

extension Editor {
    func chooseRecipe() {
        guard canUseRecipes else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.focaleRecipe]
        panel.prompt = "Preview Recipe"
        if panel.runModal() == .OK { load(panel.urls) }
    }

    func saveRecipe() {
        guard canUseRecipes else { return }
        do { try writeRecipe(PortableRecipe(name: "My Recipe", settings: adjustments)) } catch {
            self.error = error.localizedDescription
        }
    }

    func writeRecipe(_ recipe: PortableRecipe) throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.focaleRecipe]
        panel.nameFieldStringValue = recipe.style.name + ".focalerecipe"
        panel.title = "Save Recipe"
        panel.message = "The filename names your recipe. Only the look and portrait settings are shared."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let named = try PortableRecipe(
            name: url.deletingPathExtension().lastPathComponent,
            settings: recipe.applying(to: Adjustments()))
        try writeProof(named.encoded(), to: url)
    }

    func writeProof(_ data: Data, to url: URL) throws {
        let originals = batch + outputFiles + [file, projectURL].compactMap { $0 }
        try PortraitEngine.protectFiles(originals, at: url)
        try data.write(to: url, options: .atomic)
    }
}

struct RecipeGallery: View {
    @ObservedObject var editor: Editor

    var body: some View {
        let size = editor.displayedSize
        let ratio = min(1.7, max(0.85, size.width / max(1, size.height)))
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Button(action: editor.chooseRecipe) {
                    Label("Import…", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .accessibilityLabel("Import Recipe")
                .help("Preview a .focalerecipe file")
                Button(action: editor.saveRecipe) {
                    Label("Save Recipe…", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .help("Save the current look without the photo")
            }
            Text("Select a recipe to compare four looks.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [.init(.flexible(), spacing: 14), .init(.flexible())], spacing: 16) {
                ForEach(PortableRecipe.collection) { recipe in
                    Button {
                        editor.recipePreview = recipe
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            RecipeImage(editor: editor, recipe: recipe, small: true)
                                .aspectRatio(ratio, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(recipe.style.name).font(.callout.weight(.medium))
                                .lineLimit(1).minimumScaleFactor(0.82)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Preview \(recipe.style.name) alongside three other looks")
                    .accessibilityHint("Opens comparison without changing the photo")
                }
            }
        }
        .disabled(!editor.canUseRecipes)
    }
}

private struct RecipeImage: View {
    @ObservedObject var editor: Editor
    let recipe: PortableRecipe
    let small: Bool
    @State private var image: CGImage?
    @State private var failed = false

    private struct Input: Equatable {
        let engine: ObjectIdentifier?
        let settings: Adjustments
        let depth: Bool
    }

    var body: some View {
        let input = Input(
            engine: editor.engine.map(ObjectIdentifier.init),
            settings: recipe.applying(to: editor.adjustments), depth: editor.depthAvailable)
        Color(white: 0.095)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                } else if failed {
                    Text("No preview").foregroundStyle(.white).font(.caption)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .task(id: input) {
                image = nil
                failed = false
                guard let engine = editor.engine else { return }
                do {
                    let result =
                        try await
                        (small
                        ? engine.thumbnail(for: input.settings)
                        : engine.render(input.settings, interactive: true))
                    if !Task.isCancelled { image = result }
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            }
    }
}

struct RecipeComparison: View {
    @ObservedObject var editor: Editor
    let choices: [PortableRecipe]
    @State private var slots: [Int]
    @State private var selected = 0
    @State private var writing = false
    @State private var issue: String?
    @Environment(\.dismiss) private var dismiss

    init(editor: Editor, initial: PortableRecipe) {
        self.editor = editor
        var options = [initial]
        if let current = try? PortableRecipe(name: "Current Edit", settings: editor.adjustments) {
            options.append(current)
        }
        for item in PortableRecipe.collection where item != initial { options.append(item) }
        choices = options
        _slots = State(initialValue: [0, 1, 2, 3])
    }

    var body: some View {
        let recipe = choices[slots[selected]]
        let look = recipe.style.development ?? Development()
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Compare Recipes").font(.title2.bold())
                Spacer()
                Button("Save Contact Sheet…", action: saveSheet).help("Save all four previews as one PNG photo")
            }
            Grid(horizontalSpacing: 14, verticalSpacing: 9) {
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        ForEach(0..<2, id: \.self) { column in panel(row * 2 + column) }
                    }
                }
            }
            HStack {
                if let filter = look.filter {
                    Text("\(filter.name) · \(Int(filter.intensity))%")
                }
                Text(look.camera.name + " · " + look.film.name)
                Text(
                    recipe.style.portraitEnabled == true ? String(format: "ƒ/%.1f", recipe.style.aperture) : "Blur off")
                Text(look.printing?.look?.name ?? "No Print")
                Text(look.printSettings.frame.name)
            }.font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
            Text("Apply replaces the look and portrait settings. Your crop, focus point and mask stay in place.")
                .foregroundStyle(.secondary).font(.callout)
            HStack {
                Button("Save Recipe…") {
                    do { try editor.writeRecipe(recipe) } catch { issue = error.localizedDescription }
                }.help("Save settings only, without the photo")
                if writing { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply Recipe") {
                    editor.endGesture()
                    editor.adjustments = recipe.applying(to: editor.adjustments)
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 720, height: 525)
        .disabled(writing).interactiveDismissDisabled(writing)
        .alert("Couldn’t Save", isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(issue ?? "")
        }
    }

    private func panel(_ slot: Int) -> some View {
        let recipe = choices[slots[slot]]
        return VStack(spacing: 4) {
            Button {
                selected = slot
            } label: {
                RecipeImage(editor: editor, recipe: recipe, small: false)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        if selected == slot {
                            RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 3)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if selected == slot {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(Color.focaleActionText, Color.focaleAccent).font(.title2).padding(7)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Select \(recipe.style.name)")
            .accessibilityAddTraits(selected == slot ? .isSelected : [])
            Picker(
                "Recipe \(slot + 1)",
                selection: Binding(
                    get: { slots[slot] },
                    set: {
                        slots[slot] = $0
                        selected = slot
                    })
            ) {
                ForEach(choices.indices, id: \.self) { i in Text(choices[i].style.name).tag(i) }
            }
            .labelsHidden().frame(maxWidth: .infinity)
        }
    }

    private func saveSheet() {
        guard let engine = editor.engine else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Focale Contact Sheet.png"
        panel.message = "This PNG includes your photo in four looks and their recipe names."
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let settings = editor.adjustments
        let recipes = slots.map { choices[$0] }
        writing = true
        Task {
            defer { writing = false }
            do {
                let data = try await engine.contactSheet(recipes, for: settings)
                try editor.writeProof(data, to: destination)
                NSWorkspace.shared.activateFileViewerSelecting([destination])
            } catch { issue = error.localizedDescription }
        }
    }
}
