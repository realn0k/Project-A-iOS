import SwiftUI
import PhotosUI

// Своё упражнение: название, значок (или своя картинка из галереи), мышцы, тип, техника
struct CustomExerciseEditor: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    var existing: LibraryExercise? = nil
    var onSaved: ((String?) -> Void)? = nil

    @State private var name = ""
    @State private var group = ""
    @State private var primary: [String] = []
    @State private var secondary: [String] = []
    @State private var musclePart = 0
    @State private var kind = "base"
    @State private var bodyweight = false
    @State private var level = 1
    @State private var equip = ""
    @State private var purpose = ""
    @State private var tips = ""
    @State private var icon = ExIcons.sym("dumbbell", "#0A84FF")
    @State private var photo: PhotosPickerItem? = nil
    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var problem = ""
    @AppStorage(Pref.muscleSummary) private var showMuscles = true

    private let kinds = ["base", "iso", "core", "cardio"]
    private let kindNames = [tr("Базовое", "Compound"), tr("Изоляция", "Isolation"), tr("Кор", "Core"), tr("Кардио", "Cardio")]

    private var preview: LibraryExercise {
        LibraryExercise(id: "my_preview", name: name, group: group, primary: primary, secondary: secondary,
                        bodyweight: bodyweight, kind: kind, equip: equip, pattern: "custom", level: level,
                        purpose: purpose, tips: [], icon: icon)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ExerciseIconView(e: preview, size: 64)
                            .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                            .animation(Motion.bouncy, value: icon)
                        TextField(tr("Название упражнения", "Exercise Name"), text: $name)
                            .font(.title3.weight(.semibold))
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                        ForEach(ExIcons.keys, id: \.self) { key in
                            let cur = ExIcons.parse(icon)
                            let on = cur?.key == key
                            Button {
                                Haptic.tap()
                                icon = ExIcons.sym(key, cur?.color ?? ExIcons.colors[0])
                            } label: {
                                ExerciseIconView(e: nil, size: 34, spec: ExIcons.sym(key, cur?.color ?? ExIcons.colors[0]))
                                    .padding(2)
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(on ? Color.accentColor : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(PressStyle(scale: 0.9))
                        }
                    }
                    .padding(.vertical, 4)
                    HStack(spacing: 10) {
                        ForEach(ExIcons.colors, id: \.self) { hex in
                            let cur = ExIcons.parse(icon)
                            Button {
                                Haptic.tap()
                                icon = ExIcons.sym(cur?.key ?? "dumbbell", hex)
                            } label: {
                                Circle()
                                    .fill(Color(hexString: hex))
                                    .frame(width: 28, height: 28)
                                    .overlay(Circle().strokeBorder(cur?.color == hex ? Color.white : Color.clear, lineWidth: 2.5))
                            }
                            .buttonStyle(PressStyle(scale: 0.88))
                        }
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(icon.hasPrefix("img:") ? tr("Другая картинка из галереи", "Another image from the gallery") : tr("Своя картинка из галереи", "The artwork of the gallery"), systemImage: "photo.on.rectangle")
                    }
                } header: {
                    Text(tr("Значок", "Icon"))
                } footer: {
                    Text(tr("Выбери значок и цвет — или поставь любую картинку из галереи.", "Pick a badge and color or put any picture in the gallery."))
                }

                Section(tr("Группа мышц", "Muscle group")) {
                    FlowChips(items: DataStore.exerciseGroups, selected: group.isEmpty ? [] : [group], tint: { _ in Color.accentColor }) { g in
                        group = g
                    }
                }

                Section {
                    Picker(tr("Мышцы", "Muscles"), selection: $musclePart) {
                        Text(tr("Основные · \(primary.count)","Primary · \(primary.count)")).tag(0)
                        Text(tr("Помогают · \(secondary.count)","Secondary · \(secondary.count)")).tag(1)
                    }
                    .pickerStyle(.segmented)
                    FlowChips(items: store.muscleNames(), selected: musclePart == 0 ? primary : secondary, tint: { MuscleTint.color($0) }) { m in
                        toggleMuscle(m)
                    }
                    if showMuscles && !primary.isEmpty {
                        MuscleSummaryCard(title: tr("Что качает", "Target muscles"), exercises: [], directPrimary: primary, directSecondary: secondary)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                } header: {
                    Text(tr("Что качает", "Target muscles"))
                } footer: {
                    Text(tr("Основные — что работает больше всего, помогают — вспомогательные мышцы.", "The main ones that work most help are the auxiliary muscles."))
                }

                Section(tr("Тип", "Type")) {
                    Picker(tr("Тип", "Type"), selection: $kind) {
                        ForEach(kinds.indices, id: \.self) { i in Text(kindNames[i]).tag(kinds[i]) }
                    }
                    .pickerStyle(.segmented)
                    Toggle(tr("Со своим весом", "Body weight"), isOn: $bodyweight)
                    Picker(tr("Уровень", "Level"), selection: $level) {
                        Text(tr("Новичку", "Beginner")).tag(1)
                        Text(tr("Средний", "Intermediate")).tag(2)
                        Text(tr("Опытным", "Experienced")).tag(3)
                    }
                }

                Section(tr("Описание", "Description")) {
                    TextField(tr("Инвентарь (гантели, тренажёр…)", "Inventory (things, gymnasium...)"), text: $equip)
                    TextField(tr("Для чего", "Purpose"), text: $purpose, axis: .vertical)
                        .lineLimit(1...4)
                    TextField(tr("Техника — каждый пункт с новой строки", "Technology — Each Item From the New Line"), text: $tips, axis: .vertical)
                        .lineLimit(3...10)
                }

                if existing != nil {
                    Section {
                        Button(tr("Удалить упражнение", "Remove Exercise"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .themedList()
            .navigationTitle(existing == nil ? tr("Своё упражнение","Custom exercise") : tr("Изменить", "Edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Отмена", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? tr("Создать", "Create") : tr("Сохранить", "Save")) { save() }.bold()
                }
            }
            .alert(tr("Не хватает данных", "Data missing"), isPresented: Binding(get: { !problem.isEmpty }, set: { if !$0 { problem = "" } })) {
                Button(tr("Понятно", "Got it"), role: .cancel) {}
            } message: {
                Text(problem)
            }
            .confirmationDialog(tr("Удалить упражнение?", "Do you want to delete exercise?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Удалить", "Delete"), role: .destructive) {
                    if let e = existing {
                        store.deleteCustom(e.id)
                        Haptic.done()
                        onSaved?(nil)
                        dismiss()
                    }
                }
                Button(tr("Отмена", "Cancel"), role: .cancel) {}
            } message: {
                Text(deleteMessage)
            }
            .onChange(of: photo) { _, item in
                guard let item = item else { return }
                Task { @MainActor in
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data),
                       let spec = ExIcons.encode(img) {
                        withAnimation(Motion.bouncy) { icon = spec }
                        Haptic.success()
                    }
                }
            }
            .onAppear(perform: fill)
        }
    }

    private var deleteMessage: String {
        guard let e = existing else { return "" }
        let n = store.customUsage(e.id)
        return n > 0 ? tr("Оно уберётся и из программ (\(n)). Записи весов останутся.","Also removes it from \(n) programs. Weight history will be kept.") : tr("Записи весов останутся.", "The balance sheets are still there.")
    }

    private func fill() {
        guard !loaded else { return }
        loaded = true
        guard let e = existing else { return }
        name = e.name
        group = e.group
        primary = e.primary
        secondary = e.secondary
        kind = kinds.contains(e.kind) ? e.kind : "base"
        bodyweight = e.bodyweight
        level = e.level
        equip = e.equip
        purpose = e.purpose == "Своё упражнение" ? "" : e.purpose
        tips = e.tips.joined(separator: "\n")
        icon = e.icon.isEmpty ? ExIcons.sym(ExIcons.defaultKey(e.group), "#0A84FF") : e.icon
    }

    private func toggleMuscle(_ m: String) {
        Haptic.tap()
        withAnimation(Motion.smooth) {
            if musclePart == 0 {
                if let i = primary.firstIndex(of: m) { primary.remove(at: i) } else {
                    primary.append(m)
                    secondary.removeAll { $0 == m }
                }
            } else {
                if let i = secondary.firstIndex(of: m) { secondary.remove(at: i) } else {
                    secondary.append(m)
                    primary.removeAll { $0 == m }
                }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { problem = tr("Напиши название упражнения.", "Write the name of the exercise."); return }
        if group.isEmpty { problem = tr("Выбери группу мышц.", "Pick a group of muscles."); return }
        if primary.isEmpty { problem = tr("Отметь хотя бы одну основную мышцу.", "Mark at least one major muscle."); return }
        let tipList = tips.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let p = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        let e = LibraryExercise(id: existing?.id ?? DataStore.newCustomId(), name: n, group: group,
                                primary: primary, secondary: secondary.filter { !primary.contains($0) },
                                bodyweight: bodyweight, kind: kind, equip: equip.trimmingCharacters(in: .whitespaces),
                                pattern: "custom", level: level, purpose: p.isEmpty ? tr("Своё упражнение","Custom exercise") : p,
                                tips: tipList, icon: icon)
        store.saveCustom(e)
        Haptic.success()
        onSaved?(e.id)
        dismiss()
    }
}

// Фишки, которые переносятся на новую строку
struct FlowChips: View {
    let items: [String]
    let selected: [String]
    var tint: (String) -> Color
    var tap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { item in
                let on = selected.contains(item)
                Button {
                    tap(item)
                } label: {
                    Text(localizedContent(item))
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(on ? tint(item).opacity(0.85) : Color.cardHigh))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(PressStyle(scale: 0.92))
            }
        }
        .padding(.vertical, 4)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
