import SwiftUI

struct StudioStyles: View {
    @ObservedObject var editor: Editor
    @AppStorage("Focale.favoriteRecipes") private var favorites = ""
    @SceneStorage("Focale.printGallery") private var printGallery = true
    @State private var onlyFavorites = false
    @State private var thumbnails: [String: CGImage] = [:]
    @State private var thumbnailSource: ObjectIdentifier?

    private struct ThumbnailRequest: Equatable {
        let photo: ObjectIdentifier?
        let depth: Bool
        let prints: Bool
    }

    private var favoriteIDs: Set<String> { Set(favorites.split(separator: ",").map(String.init)) }
    private var selection: PhotoRecipe? {
        let d = editor.adjustments.development
        return PhotoRecipe.all.first { $0.camera == d.camera && $0.film == d.film }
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
                PrintInspector(editor: editor)
            } else {
                profile
            }
            Divider()
            HStack {
                Text(printGallery ? "Prints" : "Collection").font(.headline)
                Spacer()
                Toggle(isOn: $onlyFavorites) {
                    Label("Favorites", systemImage: onlyFavorites ? "heart.fill" : "heart")
                }
                .toggleStyle(.button).controlSize(.small)
                .help("Show favorite styles only")
            }
            if printGallery {
                printCollection
            } else if onlyFavorites && !PhotoRecipe.all.contains(where: { favoriteIDs.contains($0.id) }) {
                Text("Click the heart on a style to add it here.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                gallery
            }
        }
        .task(
            id: ThumbnailRequest(
                photo: editor.engine.map(ObjectIdentifier.init), depth: !printGallery && editor.depthAvailable,
                prints: printGallery)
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
            for recipe in PhotoRecipe.all {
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
        let looks = PrintLook.allCases.filter { !onlyFavorites || ids.contains($0.id) }
        if looks.isEmpty {
            Text("Click the heart on a print to add it here.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 12) {
                ForEach(looks) { look in
                    RecipeTile(
                        name: look.name, detail: look.detail, inspiration: look.settings.frame.name,
                        showFrame: true, thumbnail: thumbnails[look.id],
                        selected: current == look, favorite: ids.contains(look.id),
                        apply: { editor.adjustments.development.printSettings = look.settings },
                        toggleFavorite: { toggleFavorite(look.id) })
                }
            }
        }
    }

    private func toggleFavorite(_ id: String) {
        favorites = favoriteIDs.symmetricDifference([id]).sorted().joined(separator: ",")
    }

    private var gallery: some View {
        let families = PhotoRecipe.all.reduce(into: [String]()) { names, recipe in
            if !names.contains(recipe.family) { names.append(recipe.family) }
        }
        let ids = favoriteIDs
        let currentID = selection?.id
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(families, id: \.self) { family in
                let recipes = PhotoRecipe.all.filter { $0.family == family && (!onlyFavorites || ids.contains($0.id)) }
                if !recipes.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(family).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 12) {
                            ForEach(recipes) { recipe in
                                RecipeTile(
                                    name: recipe.name, detail: recipe.detail,
                                    inspiration: "\(recipe.camera.name) · \(recipe.film.name)",
                                    showFrame: false, thumbnail: thumbnails[recipe.id],
                                    selected: currentID == recipe.id, favorite: ids.contains(recipe.id),
                                    apply: {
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
    let showFrame: Bool
    let thumbnail: CGImage?
    let selected: Bool
    let favorite: Bool
    let apply: () -> Void
    let toggleFavorite: () -> Void
    @State private var showDetails = false

    private var aspect: CGFloat {
        guard showFrame else { return 1.33 }
        guard let thumbnail else { return 0.8 }
        return min(1.7, max(0.69, CGFloat(thumbnail.width) / CGFloat(thumbnail.height)))
    }

    var body: some View {
        VStack(spacing: 5) {
            Button(action: apply) {
                Rectangle().fill(.quaternary)
                    .aspectRatio(aspect, contentMode: .fit)
                    .overlay {
                        if let thumbnail, showFrame {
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
                Button(action: toggleFavorite) {
                    Image(systemName: favorite ? "heart.fill" : "heart")
                        .foregroundStyle(.white).font(.caption.weight(.semibold))
                        .frame(width: 22, height: 22).background(.black.opacity(0.48), in: Circle())
                }.buttonStyle(.plain).padding(5)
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
