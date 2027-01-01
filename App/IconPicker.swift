import PhotosUI
import SwiftUI

/// Catalog of icons from `icons.txt`: SF Symbols and emoji in categories, with search words.
struct IconCatalog {
    struct Item: Identifiable, Hashable {
        var id: String
        var words: String
    }

    struct Group: Identifiable {
        var id: String
        var ru: String
        var en: String
        var icon: String
        var items: [Item]
        var emoji: Bool { id.hasPrefix("emoji") }
        var title: String { L(ru, en) }
    }

    static let groups: [Group] = {
        guard let url = Bundle.main.url(forResource: "icons", withExtension: "txt"), let data = try? Data(contentsOf: url) else { return [] }
        var out: [Group] = []
        for line in Lines.split(String(decoding: data, as: UTF8.self)) {
            if line.hasPrefix("#") {
                let p = line.dropFirst().components(separatedBy: "|")
                guard p.count == 4 else { continue }
                out.append(Group(id: p[0], ru: p[1], en: p[2], icon: p[0].hasPrefix("emoji") ? p[3] : "sf:" + p[3], items: []))
            } else if let i = line.firstIndex(of: "|"), !out.isEmpty {
                let name = String(line[..<i])
                let emoji = out[out.count - 1].emoji
                // A symbol that this iOS version lacks is left out.
                if !emoji && UIImage(systemName: name) == nil { continue }
                out[out.count - 1].items.append(Item(id: emoji ? name : "sf:" + name, words: String(line[line.index(after: i)...])))
            }
        }
        return out
    }()

    static var count: Int { groups.reduce(0) { $0 + $1.items.count } }

    static func search(_ text: String) -> [Item] {
        let words = text.lowercased().replacingOccurrences(of: "ё", with: "е").split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var seen = Set<String>()
        return groups.flatMap(\.items).filter { item in
            let hay = (item.id + " " + item.words).lowercased().replacingOccurrences(of: "ё", with: "е")
            return words.allSatisfy { hay.contains($0) } && seen.insert(item.id).inserted
        }
    }

    /// Suggests an icon from the words of a title.
    static func guess(_ title: String) -> String? {
        if let known = TaskIcons.guess(title).first(where: { UIImage(systemName: $0) != nil }) { return "sf:" + known }
        let words = title.lowercased().replacingOccurrences(of: "ё", with: "е").components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 4 }
        for word in words {
            // Four to six letters are enough to survive Russian endings.
            let stem = String(word.prefix(max(4, min(6, word.count - 1))))
            for g in groups where !g.emoji {
                for item in g.items {
                    let hay = item.words.replacingOccurrences(of: "ё", with: "е").components(separatedBy: " ") + (Lang.english ? item.id.dropFirst(3).components(separatedBy: ".") : [])
                    if hay.contains(where: { $0.hasPrefix(stem) }) { return item.id }
                }
            }
        }
        return nil
    }
}

struct IconPicker: View {
    @Binding var icon: String
    @Binding var color: String
    var colors: [String] = TaskPalette.extended
    var allowPhoto = true
    @State private var query = ""
    @State private var group: String?
    @State private var photo: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 50), spacing: 9)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                IconBadge(icon: icon, color: color, size: 78)
                    .id(icon + color)
                    .transition(Motion.pop)
                    .animation(Motion.bouncy, value: icon + color)
                ColorRow(color: $color, colors: colors)
                HStack(spacing: 9) {
                    SearchField(text: $query, prompt: L("Поиск: бег, книга, вода…", "Search: run, book, water…"))
                    if allowPhoto {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Image(systemName: "photo.badge.plus").font(.title3).frame(width: 44, height: 44).background(Color.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .accessibilityLabel(L("Своя картинка", "Own picture"))
                    }
                }
                .padding(.horizontal)
                if query.isEmpty { tabs }
                grid
            }
            .padding(.top, 8)
            .page(L("Значок и цвет", "Icon and colour"), inline: true)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово", "Done")) { dismiss() }.fontWeight(.semibold) } }
            .onChange(of: photo) { _, item in
                Task { @MainActor in
                    if let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data), let id = IconFiles.save(image) { icon = id }
                }
            }
        }
        .sheetStyle()
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(text: L("Все", "All"), icon: "sf:square.grid.2x2.fill", on: group == nil) { group = nil }
                ForEach(IconCatalog.groups) { g in Chip(text: g.title, icon: g.icon, on: group == g.id) { group = g.id } }
            }
            .padding(.horizontal)
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 9, pinnedViews: .sectionHeaders) {
                if !query.isEmpty {
                    let found = IconCatalog.search(query)
                    ForEach(found) { cell($0.id) }
                    if found.isEmpty { Section { EmptyView() } header: { Text(L("Ничего не нашлось", "Nothing found")).foregroundStyle(.secondary).padding(.top, 30) } }
                } else {
                    let recent = Prefs.shared.recentIcons
                    if group == nil && !recent.isEmpty {
                        Section { ForEach(recent, id: \.self) { cell($0) } } header: { header(L("Недавние", "Recent")) }
                    }
                    ForEach(IconCatalog.groups.filter { group == nil || $0.id == group }) { g in
                        Section { ForEach(g.items) { cell($0.id) } } header: { header(g.title) }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 30)
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5).background(Color.page.opacity(0.92))
    }

    private func cell(_ id: String) -> some View {
        let on = icon == id
        return Button {
            Haptic.select()
            Motion.run(Motion.bouncy) { icon = id }
            var recent = Prefs.shared.recentIcons.filter { $0 != id }
            recent.insert(id, at: 0)
            Prefs.shared.recentIcons = Array(recent.prefix(16))
        } label: {
            IconView(icon: id, size: 21, color: on ? .white : Color(hex: color))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(on ? AnyShapeStyle(Color(hex: color).gradient) : AnyShapeStyle(Color.card), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityLabel(id)
    }
}

struct ColorRow: View {
    @Binding var color: String
    var colors: [String] = TaskPalette.extended

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 11) {
                ForEach(colors, id: \.self) { hex in
                    let on = color.uppercased() == hex.uppercased()
                    Button {
                        Haptic.select()
                        Motion.run(Motion.bouncy) { color = hex }
                    } label: {
                        Circle().fill(Color(hex: hex).gradient).frame(width: 34, height: 34)
                            .overlay { if on { Image(systemName: "checkmark").font(.footnote.weight(.heavy)).foregroundStyle(.white) } }
                            .padding(3)
                            .overlay(Circle().strokeBorder(on ? Color(hex: hex) : .clear, lineWidth: 2))
                            .scaleEffect(on ? 1.06 : 1)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(hex)
                }
            }
            .padding(.horizontal)
        }
    }
}

/// Button that opens the picker, for editors.
struct IconButton: View {
    @Binding var icon: String
    @Binding var color: String
    var size: CGFloat = 56
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            IconBadge(icon: icon, color: color, size: size)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pencil.circle.fill").font(.system(size: size * 0.32)).symbolRenderingMode(.palette).foregroundStyle(.white, Color(hex: color)).offset(x: 4, y: 4)
                }
        }
        .buttonStyle(.press)
        .accessibilityLabel(L("Выбрать значок и цвет", "Choose icon and colour"))
        .sheet(isPresented: $open) { IconPicker(icon: $icon, color: $color) }
    }
}
