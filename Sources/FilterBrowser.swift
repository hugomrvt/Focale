import SwiftUI
import UniformTypeIdentifiers

/// The host keeps this row outside the scrolling gallery, including on compact phones.
struct FilterStrength: View {
    @Binding var edits: Adjustments
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        if let selected = edits.development.filter {
            VStack(spacing: 4) {
                HStack {
                    Text(selected.name).font(.headline).lineLimit(1)
                    Text("\(Int(selected.intensity))%").monospacedDigit().foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button("Remove", systemImage: "xmark.circle.fill") { edits.development.filter = nil }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove filter")
                        .accessibilityIdentifier("filter.remove")
                }
                Slider(
                    value: Binding(
                        get: { edits.development.filter?.intensity ?? 0 },
                        set: { edits.development.filter?.intensity = $0.rounded() }),
                    in: 0...100
                ) {
                    Text("Filter intensity")
                } onEditingChanged: {
                    onEditingChanged($0)
                }
                .labelsHidden()
                .accessibilityValue("\(Int(selected.intensity)) percent")
                .accessibilityIdentifier("filter.intensity")
            }
        }
    }
}

struct FilterBrowser: View {
    let engine: PortraitEngine
    @Binding var edits: Adjustments
    @AppStorage("Focale.favoriteFilters") private var saved = ""
    @State private var category = "All Filters"
    @State private var favoritesOnly = false
    @State private var matching = false
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var width
    #endif

    private var tileWidth: CGFloat {
        if typeSize.isAccessibilitySize { return 210 }
        #if os(iOS)
            if width == .compact { return 100 }
        #endif
        return 120
    }

    private var favorites: Set<String> { Set(saved.split(separator: ",").map(String.init)) }
    private var categories: [String] {
        FilterPreset.all.reduce(into: ["All Filters"]) { if !$0.contains($1.collection) { $0.append($1.collection) } }
    }

    var body: some View {
        let ids = favorites
        let filters = FilterPreset.all.filter {
            (category == "All Filters" || category == $0.collection) && (!favoritesOnly || ids.contains($0.id))
        }
        // Filter changes shouldn't regenerate the entire grid or interrupt other renders.
        let base = unfiltered
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Menu {
                    Picker("Collection", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0) }
                    }
                } label: {
                    Text(category).font(.headline)
                    #if os(iOS)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    #endif
                }
                .fixedSize()
                .accessibilityIdentifier("filter.collection")
                Text("\(filters.count)").monospacedDigit().foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("Match…") { matching = true }
                    .buttonStyle(.borderless)
                    .frame(minHeight: target)
                    .help("Find a filter using an edited copy of this photo")
                    .accessibilityIdentifier("filter.match")
                Button {
                    favoritesOnly.toggle()
                } label: {
                    Image(systemName: favoritesOnly ? "heart.fill" : "heart")
                        .foregroundStyle(favoritesOnly ? Color.focaleAccent : Color.secondary)
                        .frame(minWidth: target, minHeight: target).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(favoritesOnly ? "Show all filters" : "Show favorite filters")
                .accessibilityIdentifier("filter.favorites")
                .help(favoritesOnly ? "Show all filters" : "Show favorite filters")
            }
            if FilterPreset.all.isEmpty {
                Text("Filters unavailable. Reinstall Focale to restore the filter collection.")
            } else if filters.isEmpty {
                Text("No favorites in this collection").font(.headline)
                Button("Show All Filters") {
                    favoritesOnly = false
                    category = "All Filters"
                }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 14)],
                    spacing: 18
                ) {
                    ForEach(filters) { preset in
                        FilterTile(
                            preset: preset, engine: engine, base: base,
                            selected: edits.development.filter?.id == preset.id, favorite: ids.contains(preset.id),
                            target: target,
                            choose: { edits.development.filter = preset.selection },
                            toggle: {
                                var updated = favorites
                                if !updated.insert(preset.id).inserted { updated.remove(preset.id) }
                                saved = updated.sorted().joined(separator: ",")
                            })
                    }
                }
            }
        }
        .sheet(isPresented: $matching) {
            FilterMatchSheet(engine: engine) { selection in
                edits.development.filter = selection
                category = "All Filters"
                favoritesOnly = false
            }
        }
        .onChange(of: ObjectIdentifier(engine)) { matching = false }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: edits.development.filter?.id)
        #endif
    }

    private var unfiltered: Adjustments {
        var base = edits
        base.development.filter = nil
        return base
    }

    private var target: CGFloat {
        #if os(macOS)
            28
        #else
            44
        #endif
    }
}

private struct FilterTile: View {
    let preset: FilterPreset
    let engine: PortraitEngine
    let base: Adjustments
    let selected: Bool
    let favorite: Bool
    let target: CGFloat
    let choose: () -> Void
    let toggle: () -> Void
    @State private var preview: CGImage?
    @State private var failed = false

    private struct Input: Equatable {
        let engine: ObjectIdentifier
        let base: Adjustments
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: choose) {
            VStack(spacing: 8) {
                shape.fill(.quaternary)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay {
                        if let preview {
                            Image(decorative: preview, scale: 1).resizable().scaledToFill()
                        } else if failed {
                            Image(systemName: "photo.badge.exclamationmark")
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                    .clipShape(shape)
                    .overlay {
                        if selected { shape.strokeBorder(.tint, lineWidth: 3) }
                    }
                    .overlay(alignment: .topLeading) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(Color.focaleActionText, Color.focaleAccent).font(.title3).padding(7)
                        }
                    }
                Text(preset.name).font(.callout.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.focaleAccent : Color.primary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.name)
        .accessibilityValue(failed ? "Preview unavailable" : preview == nil ? "Loading" : preset.collection)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("filter.\(preset.id)")
        .overlay(alignment: .topTrailing) {
            Button(action: toggle) {
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(.black.opacity(0.52), in: Circle())
                    .frame(width: target, height: target).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(target < 44 ? 5 : 0)
            .accessibilityLabel(favorite ? "Remove \(preset.name) from favorites" : "Favorite \(preset.name)")
            .accessibilityIdentifier("filter.favorite.\(preset.id)")
        }
        .task(id: Input(engine: ObjectIdentifier(engine), base: base), priority: .utility) {
            var settings = base
            settings.development.filter = preset.selection
            preview = nil
            failed = false
            do {
                let frame = try await engine.thumbnail(for: settings)
                if !Task.isCancelled { preview = frame }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

private struct FilterMatchSheet: View {
    let engine: PortraitEngine
    let apply: (FilterSelection) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var url: URL?
    @State private var match: PortraitEngine.FilterMatch?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Match a Filter").font(.title2.bold())
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(20)
            ScrollView {
                VStack(spacing: 18) {
                    if let match {
                        HStack(alignment: .top, spacing: 12) {
                            swatch(match.reference, "Your copy")
                            swatch(match.preview, match.selection.name)
                        }
                        Text("Closest filter · \(match.selection.name) · \(Int(match.selection.intensity))%")
                            .font(.headline)
                        Text(
                            "These previews use the original photo. Applying the suggestion keeps your existing camera, print and adjustments, which may change the result."
                        )
                        .foregroundStyle(.secondary)
                        Button("Apply Filter") {
                            apply(match.selection)
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                        #if os(iOS)
                            .foregroundStyle(.black)
                        #endif
                        .accessibilityIdentifier("filter.match.apply")
                        Button("Choose Another Copy…") { importing = true }
                    } else if url != nil {
                        ProgressView("Comparing filters…").padding(.top, 40)
                    } else {
                        Image(systemName: "photo.on.rectangle.angled").font(.largeTitle).foregroundStyle(.secondary)
                        Text(
                            "Choose a filtered copy of the photo you opened. Keep the same crop and orientation. A smaller copy works too."
                        )
                        Text(
                            "Focale estimates the closest filter and intensity on this device. Both photos stay unchanged."
                        )
                        .foregroundStyle(.secondary)
                        if let error { Text(error).font(.callout).foregroundStyle(.red) }
                        Button("Choose Filtered Copy…") { importing = true }
                            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                            #if os(iOS)
                                .foregroundStyle(.black)
                            #endif
                            .accessibilityIdentifier("filter.match.choose")
                    }
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22).padding(.bottom, 22)
            }
        }
        #if os(macOS)
            .frame(width: 440, height: match == nil ? 330 : 425)
        #else
            .presentationDetents([.medium, .large])
        #endif
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            do {
                url = try result.get()
                error = nil
                match = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
        .task(id: url) {
            guard let url else { return }
            do {
                let found = try await engine.matchFilter(at: url)
                if !Task.isCancelled { match = found }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
            self.url = nil
        }
    }

    private func swatch(_ image: CGImage, _ name: String) -> some View {
        VStack {
            Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxHeight: 145)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(name).font(.caption)
        }
    }
}
