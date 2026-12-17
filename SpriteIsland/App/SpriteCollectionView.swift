import SwiftUI

private struct SpriteTile: View {
    let item: SpriteEntry
    let selected: Bool
    let theme: AppTheme
    var expanded = false

    private var shade: Color {
        switch item.name {
        case "Mochi": Color(hex: 0x6A404B)
        case "Clover": Color(hex: 0x34416B)
        case "Jelly": Color(hex: 0x52366E)
        case "Sunny": Color(hex: 0x644433)
        default: Color(hex: 0x3B3650)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: expanded ? 22 : 16)
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(colors: [shade, shade.opacity(0.5)], startPoint: .top, endPoint: .bottom)
                if let image = item.thumbnail {
                    Image(decorative: image, scale: 1)
                        .resizable().interpolation(.none).scaledToFit()
                        .padding(2)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                }
            }
            .frame(height: expanded ? 119 : 61)
            if expanded {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.headline).lineLimit(1)
                        Text("\(item.settings.position.trailing ? "Right" : "Left") · \(item.settings.zoomLabel)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 3)
                    if selected { badge } else {
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 66)
            }
        }
        .background(Color.panel)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.09), lineWidth: 0.7))
        .overlay {
            if selected {
                shape.strokeBorder(theme.accent, lineWidth: 2).padding(expanded ? 0 : -3)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if selected && !expanded { badge.offset(x: 4, y: 4) }
        }
        .accessibilityHidden(true)
    }

    private var badge: some View {
        Image(systemName: "checkmark").font(.system(size: expanded ? 12 : 10, weight: .heavy))
            .frame(width: expanded ? 24 : 20, height: expanded ? 24 : 20)
            .foregroundStyle(theme.ink).background(theme.swatch, in: Circle())
            .overlay(Circle().strokeBorder(theme.edge))
            .background(Circle().fill(Color.night).padding(-1.5))
    }
}

struct SpriteStrip: View {
    let library: SpriteLibrary
    let theme: AppTheme
    let seeAll: () -> Void
    let select: (SpriteEntry) -> Void

    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text("My sprites").font(.system(.title3, design: .rounded, weight: .bold))
                Spacer()
                Button(action: seeAll) {
                    HStack(spacing: 5) {
                        Text("See all").font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.right").font(.caption2.bold())
                    }.frame(minHeight: 40)
                }
                .foregroundStyle(theme.accent)
                .accessibilityLabel("See all")
            }
            .padding(.horizontal, 20)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(library.items) { item in
                            let selected = library.selected?.id == item.id
                            Button { select(item) } label: {
                                VStack(spacing: 7) {
                                    SpriteTile(item: item, selected: selected, theme: theme)
                                    Text(item.name)
                                        .font(.footnote.weight(selected ? .semibold : .medium))
                                        .foregroundStyle(selected ? theme.accent : Color(hex: 0xBDBBCD))
                                        .lineLimit(1)
                                }
                                .containerRelativeFrame(.horizontal, count: 4, span: 1, spacing: 14)
                                .padding(.vertical, 4)
                            }
                            .accessibilityLabel(item.name)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .id(item.id)
                        }
                    }
                }
                .contentMargins(.horizontal, 22, for: .scrollContent)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .onChange(of: library.selected?.id, initial: true) { _, id in
                    if let id { reader.scrollTo(id) }
                }
            }
        }
    }
}

struct SpriteCollectionView: View {
    let library: SpriteLibrary
    let theme: AppTheme
    let select: (SpriteEntry) -> Void
    let remove: (SpriteEntry) -> Void
    let pick: (ImportSource) -> Void
    @State private var deletion: SpriteEntry?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ZStack {
                    Text("My sprites").font(.system(.title3, design: .rounded, weight: .bold))
                        .padding(.horizontal, 44).multilineTextAlignment(.center)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left").font(.headline).roundTool()
                        }.accessibilityLabel("Back to editor")
                        Spacer()
                    }
                }
                Text("Starter sprites").font(.system(.title2, design: .rounded, weight: .bold)).padding(.top, 8)
                Text("Each sprite remembers your settings.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.top, -10)
                grid(library.items.filter(\.isStarter))
                Text("My imports").font(.system(.title2, design: .rounded, weight: .bold)).padding(.top, 8)
                let imports = library.items.filter { !$0.isStarter }
                if !imports.isEmpty { grid(imports) }
                VStack(spacing: 9) {
                    Text("Add your own photo or GIF").font(.headline)
                    if imports.isEmpty {
                        Text("Your imported sprites will appear here.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                    layout {
                        ForEach(ImportSource.allCases) { source in
                            Button { pick(source) } label: {
                                Label(source.rawValue, systemImage: source.icon).font(.callout.weight(.semibold))
                                    .padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 49)
                                    .foregroundStyle(theme.accent)
                                    .background(theme.selection, in: Capsule())
                            }
                        }
                    }.padding(.top, 7)
                }
                .padding(16).studioPanel()
            }
            .padding(.horizontal, 20).padding(.bottom, 18)
        }
        .background(alignment: .top) { Twilight(height: 245) }
        .background(Color.night)
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .confirmationDialog("Delete this imported sprite?", isPresented: Binding(
            get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), titleVisibility: .visible, presenting: deletion) { item in
            Button("Delete \(item.name)", role: .destructive) { remove(item) }
        }
    }

    private func grid(_ items: [SpriteEntry]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14),
                                 count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 16) {
            ForEach(items) { item in
                let selected = library.selected?.id == item.id
                Button { select(item) } label: {
                    SpriteTile(item: item, selected: selected, theme: theme, expanded: true)
                }
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .overlay(alignment: .topTrailing) {
                    if !item.isStarter {
                        Button { deletion = item } label: {
                            Image(systemName: "trash").font(.subheadline.weight(.semibold))
                                .padding(8).background(.black.opacity(0.65), in: Circle())
                                .frame(width: 46, height: 46)
                        }.accessibilityLabel("Delete \(item.name)")
                    }
                }
            }
        }
    }
}
