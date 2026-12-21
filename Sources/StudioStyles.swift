import SwiftUI

struct SecretRoll: View {
    @AppStorage(SecretCode.preference) private var unlocked = false
    @State private var announced = false

    var body: some View {
        if !unlocked {
            RollKeys {
                unlocked = true
                announced = true
            }
            .frame(width: 0, height: 0)
        } else if announced {
            Label("Afterglow 400 unlocked in My Styles", systemImage: "film")
                .font(.headline).padding(14).background(.regularMaterial, in: Capsule())
                .padding(.top, 24).allowsHitTesting(false)
                .task {
                    try? await Task.sleep(for: .seconds(6))
                    if !Task.isCancelled { announced = false }
                }
        }
    }
}

private struct RollKeys: NSViewRepresentable {
    let unlock: () -> Void

    final class Coordinator {
        var monitor: Any?
        var code = SecretCode()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let tracker = context.coordinator
        tracker.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view] event in
            guard let window = view?.window, event.window === window, window.isKeyWindow,
                window.attachedSheet == nil, !(window.firstResponder is NSText),
                event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                !event.isARepeat, let key = event.charactersIgnoringModifiers?.lowercased().first
            else {
                tracker.code = SecretCode()
                return event
            }
            if tracker.code.accept(KeyEquivalent(key), at: event.timestamp) {
                unlock()
                return nil
            }
            return event
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }
}

struct StudioStyles: View {
    @ObservedObject var editor: Editor
    @Bindable var session: InspectorSession
    let requestAfterglow: () -> Void
    @AppStorage("Focale.favoriteRecipes") private var favorites = ""
    @AppStorage(SecretCode.preference) private var rollUnlocked = false
    @SceneStorage("Focale.printGallery") private var printGallery = true
    @FocusState private var filterFocused: Bool
    @AccessibilityFocusState private var filterAccessibilityFocused: Bool
    @State private var thumbnails: [String: CGImage] = [:]
    @State private var thumbnailSource: ObjectIdentifier?

    private struct ThumbnailRequest: Equatable {
        let photo: ObjectIdentifier?
        let depth: Bool
        let prints: Bool
        let unlocked: Bool
    }

    private var favoriteIDs: Set<String> { Set(favorites.split(separator: ",").map(String.init)) }
    private var collection: [PhotoRecipe] { PhotoRecipe.collection(unlocked: rollUnlocked) }
    private var emptyFavorites: Bool {
        guard session.onlyFavorites else { return false }
        let ids = favoriteIDs
        let available = printGallery ? PrintLook.allCases.map(\.id) : collection.map(\.id)
        return ids.isDisjoint(with: available)
    }

    // Print frames sit inside the uncropped source. Size every slot before rendering starts.
    private var printAspect: CGFloat {
        guard let size = editor.engine?.size, size.height > 0 else { return 0.8 }
        return min(1.7, max(0.69, size.width / size.height))
    }

    private func thumbnail(_ id: String) -> CGImage? {
        guard thumbnailSource == editor.engine.map(ObjectIdentifier.init) else { return nil }
        return thumbnails[id]
    }

    private var selection: PhotoRecipe? {
        let d = editor.adjustments.development
        return collection.first { recipe in
            recipe == .afterglow
                ? d == Development().applying(.afterglow)
                : recipe.camera == d.camera && recipe.film == d.film
        }
    }
    private var isNeutral: Bool {
        let d = editor.adjustments.development
        return d.camera == .neutral && d.film == .neutral
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Collection", selection: $printGallery) {
                Text("Cameras").tag(false)
                Text("Prints").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented)
            if printGallery {
                PrintInspector(editor: editor, session: session)
            } else {
                profile
            }
            Divider()
            HStack {
                Text(printGallery ? "Prints" : "Collection").font(.headline)
                Spacer()
                Toggle(isOn: $session.onlyFavorites) {
                    Label("Favorites", systemImage: session.onlyFavorites ? "heart.fill" : "heart")
                }
                .toggleStyle(.button).controlSize(.small)
                .focused($filterFocused)
                .accessibilityFocused($filterAccessibilityFocused)
                .help("Show favorite styles only")
            }
            if emptyFavorites {
                Text(
                    printGallery
                        ? "Click the heart on a print to add it here." : "Click the heart on a style to add it here."
                )
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Show All") { session.onlyFavorites = false }
            } else if printGallery {
                printCollection
            } else {
                gallery
            }
        }
        .onChange(of: favorites) {
            if emptyFavorites {
                filterFocused = true
                filterAccessibilityFocused = true
            }
        }
        .task(
            id: ThumbnailRequest(
                photo: editor.engine.map(ObjectIdentifier.init), depth: !printGallery && editor.depthAvailable,
                prints: printGallery, unlocked: rollUnlocked)
        ) {
            let source = editor.engine.map(ObjectIdentifier.init)
            if source != thumbnailSource {
                thumbnails = [:]
                thumbnailSource = source
            }
            // Request one thumbnail at a time so editor previews can run in between.
            if printGallery {
                for look in PrintLook.allCases {
                    guard !Task.isCancelled else { return }
                    let thumbnail = try? await editor.engine?.thumbnail(for: look)
                    guard !Task.isCancelled else { return }
                    if let thumbnail { thumbnails[look.id] = thumbnail }
                }
                return
            }
            for recipe in collection {
                guard !Task.isCancelled else { return }
                let thumbnail = await editor.thumbnail(for: recipe)
                guard !Task.isCancelled else { return }
                if let thumbnail { thumbnails[recipe.id] = thumbnail }
            }
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(selection?.name ?? (isNeutral ? "No Profile" : "Custom")).font(.headline)
                Spacer()
                Button("Remove Profile") {
                    editor.adjustments.development = editor.adjustments.development.withoutCamera
                }
                .buttonStyle(.link).controlSize(.small).disabled(isNeutral)
                .help("Keep the print, manual adjustments, and portrait settings")
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Text("Camera")
                    Picker("Camera", selection: $editor.adjustments.development.camera) {
                        ForEach(CameraProfile.allCases, id: \.self) { Text($0.name).tag($0) }
                    }.labelsHidden().frame(maxWidth: .infinity, alignment: .trailing)
                }
                GridRow {
                    Text("Film")
                    Picker("Film", selection: $editor.adjustments.development.film) {
                        ForEach(FilmProfile.allCases, id: \.self) { Text($0.name).tag($0) }
                    }.labelsHidden().frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            StudioSlider(
                label: "Intensity", value: $editor.adjustments.development.intensity,
                range: 0...100, reset: 100, editor: editor
            )
            .disabled(isNeutral)
        }
    }

    @ViewBuilder private var printCollection: some View {
        let ids = favoriteIDs
        let current = editor.adjustments.development.printing?.look
        let looks = PrintLook.allCases.filter { !session.onlyFavorites || ids.contains($0.id) }
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 12) {
            ForEach(looks) { look in
                RecipeTile(
                    name: look.name, detail: look.detail, inspiration: look.settings.frame.name,
                    printAspect: printAspect, thumbnail: thumbnail(look.id),
                    selected: current == look, favorite: ids.contains(look.id),
                    apply: { editor.adjustments.development.printSettings = look.settings },
                    toggleFavorite: { toggleFavorite(look.id) })
            }
        }
    }

    private func toggleFavorite(_ id: String) {
        favorites = favoriteIDs.symmetricDifference([id]).sorted().joined(separator: ",")
    }

    private var gallery: some View {
        let families = collection.reduce(into: [String]()) { names, recipe in
            if !names.contains(recipe.family) { names.append(recipe.family) }
        }
        let ids = favoriteIDs
        let currentID = selection?.id
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(families, id: \.self) { family in
                let recipes = collection.filter {
                    $0.family == family && (!session.onlyFavorites || ids.contains($0.id))
                }
                if !recipes.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(family).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 12) {
                            ForEach(recipes) { recipe in
                                RecipeTile(
                                    name: recipe.name, detail: recipe.detail,
                                    inspiration: "\(recipe.camera.name) · \(recipe.film.name)",
                                    printAspect: nil, thumbnail: thumbnail(recipe.id),
                                    selected: currentID == recipe.id, favorite: ids.contains(recipe.id),
                                    apply: {
                                        if recipe == .afterglow {
                                            requestAfterglow()
                                            return
                                        }
                                        editor.adjustments.development = editor.adjustments.development.applying(recipe)
                                    },
                                    toggleFavorite: { toggleFavorite(recipe.id) })
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct RecipeTile: View {
    let name: String
    let detail: String
    let inspiration: String
    let printAspect: CGFloat?
    let thumbnail: CGImage?
    let selected: Bool
    let favorite: Bool
    let apply: () -> Void
    let toggleFavorite: () -> Void
    @State private var showDetails = false
    @State private var addingFavorite = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 5) {
            Button(action: apply) {
                Rectangle().fill(.quaternary)
                    .aspectRatio(printAspect ?? 1.33, contentMode: .fit)
                    .overlay {
                        if let thumbnail, printAspect != nil {
                            Image(decorative: thumbnail, scale: 1).resizable().scaledToFit()
                        } else if let thumbnail {
                            GeometryReader { tile in
                                let size = tile.size
                                let scale = max(
                                    size.width / CGFloat(thumbnail.width), size.height / CGFloat(thumbnail.height))
                                let width = CGFloat(thumbnail.width) * scale
                                let height = CGFloat(thumbnail.height) * scale
                                // Favor the upper third of portraits to keep faces in view.
                                let anchor = thumbnail.height > thumbnail.width ? 1.0 / 3 : 0.5
                                Image(decorative: thumbnail, scale: 1).resizable()
                                    .frame(width: width, height: height)
                                    .offset(x: (size.width - width) / 2, y: (size.height - height) * anchor)
                            }
                        } else {
                            Image(systemName: "photo").foregroundStyle(.tertiary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 3)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                                .font(.system(size: 16)).padding(6)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .help("\(inspiration)\n\(detail)")
            .accessibilityLabel(name)
            .accessibilityHint(inspiration)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .overlay(alignment: .topTrailing) {
                Button {
                    addingFavorite = !favorite && NSApp.currentEvent?.type == .leftMouseUp
                    toggleFavorite()
                } label: {
                    Image(systemName: favorite ? "heart.fill" : "heart")
                        .foregroundStyle(.white).font(.caption.weight(.semibold))
                        .scaleEffect(addingFavorite && !reduceMotion ? 0.9 : 1)
                        .opacity(addingFavorite && reduceMotion ? 0.75 : 1)
                        .id(favorite)
                        .frame(width: 22, height: 22).background(.black.opacity(0.48), in: Circle())
                }.buttonStyle(.plain).padding(5)
                    .onChange(of: favorite) {
                        guard addingFavorite else { return }
                        withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: reduceMotion ? 0.09 : 0.12)) {
                            addingFavorite = false
                        }
                    }
                    .accessibilityLabel(
                        favorite ? "Remove \(name) from Favorites" : "Add \(name) to Favorites"
                    )
                    .help(favorite ? "Remove from Favorites" : "Add to Favorites")
            }
            HStack(spacing: 4) {
                Button(name, action: apply)
                    .buttonStyle(.plain).font(.callout.weight(selected ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Button("Details for \(name)", systemImage: "info.circle") { showDetails = true }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .help("Show style details")
                    .popover(isPresented: $showDetails) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(name).font(.headline)
                            Text(inspiration).font(.callout).foregroundStyle(.secondary)
                            Text(detail)
                        }.fixedSize(horizontal: false, vertical: true).frame(width: 218, alignment: .leading).padding()
                    }
            }
        }
    }
}
