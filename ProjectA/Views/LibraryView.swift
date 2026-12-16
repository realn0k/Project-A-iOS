import SwiftUI

// Справочник упражнений: для чего нужны, как делать, какие мышцы работают
struct ExerciseLibraryView: View {
    @EnvironmentObject var store: DataStore
    @State private var query = ""
    @State private var group = ""
    @State private var creating = false

    private func items(_ g: String) -> [LibraryExercise] {
        store.libraryOrder.compactMap { store.library[$0] }.filter { e in
            !e.isCustom && e.group == g && (query.isEmpty || ExerciseLibraryView.matches(e, query))
        }
    }

    static func matches(_ e: LibraryExercise, _ q: String) -> Bool {
        let t = q.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return true }
        if e.name.localizedCaseInsensitiveContains(t) || e.group.localizedCaseInsensitiveContains(t) { return true }
        if e.equip.localizedCaseInsensitiveContains(t) { return true }
        return (e.primary + e.secondary).contains { $0.localizedCaseInsensitiveContains(t) }
    }

    var body: some View {
        let groups = store.libraryGroups()
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button {
                            group = ""
                        } label: {
                            Chip(text: "Все", selected: group.isEmpty)
                        }
                        .buttonStyle(.plain)
                        if !store.customExercises.isEmpty {
                            Button {
                                Haptic.tap()
                                group = "my"
                            } label: {
                                Chip(text: "Свои", selected: group == "my")
                            }
                            .buttonStyle(.plain)
                        }
                        ForEach(groups, id: \.self) { g in
                            Button {
                                Haptic.tap()
                                group = g
                            } label: {
                                Chip(text: g, selected: group == g)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } footer: {
                Text("\(store.library.count) упражнений: для чего нужны, как делать и какие мышцы работают")
            }
            let mine = store.customExercises.filter { ExerciseLibraryView.matches($0, query) }
            if (group.isEmpty || group == "my") && !mine.isEmpty {
                Section("Свои упражнения") {
                    ForEach(mine, id: \.id) { e in
                        NavigationLink {
                            ExerciseInfoView(id: e.id)
                        } label: {
                            ExerciseLibraryRow(e: e)
                        }
                    }
                }
            }
            Section {
                Button {
                    Haptic.tap()
                    creating = true
                } label: {
                    Label("Создать своё упражнение", systemImage: "plus.circle.fill")
                }
            }
            ForEach(groups.filter { (group.isEmpty || $0 == group) && group != "my" }, id: \.self) { g in
                let list = items(g)
                if !list.isEmpty {
                    Section(g) {
                        ForEach(list, id: \.id) { e in
                            NavigationLink {
                                ExerciseInfoView(id: e.id)
                            } label: {
                                ExerciseLibraryRow(e: e)
                            }
                        }
                    }
                }
            }
        }
        .themedList()
        .searchable(text: $query, prompt: "Название, мышца или инвентарь")
        .navigationTitle("Упражнения")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    creating = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Своё упражнение")
            }
        }
        .sheet(isPresented: $creating) {
            CustomExerciseEditor()
                .environmentObject(store)
        }
    }
}

struct ExerciseLibraryRow: View {
    let e: LibraryExercise

    var body: some View {
        HStack(spacing: 12) {
            ExerciseIconView(e: e, size: 36)
            rowText
        }
    }

    private var rowText: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(e.name).foregroundStyle(Color.primary)
            HStack(spacing: 6) {
                if !e.kind.isEmpty {
                    Text(Names.kind(e.kind))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                        .foregroundStyle(Color.accentColor)
                }
                Text((e.primary.isEmpty ? [e.group] : e.primary).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

// Одно упражнение: назначение, техника, мышцы, мои рекорды
struct ExerciseInfoView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let id: String
    @AppStorage(Pref.body3D) private var show3D = true
    @State private var editing = false

    var body: some View {
        List {
            if let e = store.library[id] {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            ExerciseIconView(e: e, size: 52)
                            if e.isCustom { Chip(text: "Своё упражнение") }
                        }
                        Text(e.group + (e.equip.isEmpty ? "" : " · " + e.equip))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        if !e.purpose.isEmpty { Text(e.purpose).font(.body) }
                        HStack(spacing: 8) {
                            if !e.kind.isEmpty { Chip(text: Names.kind(e.kind)) }
                            Chip(text: Names.exLevel(e.level))
                            if e.bodyweight { Chip(text: "Свой вес") }
                        }
                    }
                    .padding(.vertical, 4)
                    if !e.kind.isEmpty {
                        Text(Names.kindHint(e.kind)).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if !e.tips.isEmpty {
                    Section("Как делать") {
                        ForEach(Array(e.tips.enumerated()), id: \.offset) { i, t in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)")
                                    .font(.footnote.weight(.bold))
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Color.accentColor.opacity(0.2)))
                                    .foregroundStyle(Color.accentColor)
                                Text(t).font(.subheadline)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if show3D && !(e.primary.isEmpty && e.secondary.isEmpty) {
                    Section {
                        MuscleBodyCard(title: "Мышцы", exercises: [e.id], height: 260)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }

                Section("Мышцы") {
                    if !e.primary.isEmpty {
                        LabeledContent("Основные", value: e.primary.joined(separator: ", "))
                    }
                    if !e.secondary.isEmpty {
                        LabeledContent("Помогают", value: e.secondary.joined(separator: ", "))
                    }
                }

                Section("Повторения") {
                    Text(Names.repsAdvice(e.kind)).font(.subheadline)
                }

                let recs = store.records(id)
                if !recs.isEmpty {
                    Section("Мои записи") {
                        if let last = store.lastWorking(id) {
                            LabeledContent("Последний подход", value: store.formatSet(last, bodyweight: e.bodyweight))
                        }
                        if let best = store.bestMax(id) {
                            LabeledContent("Максимум", value: store.formatSet(best, bodyweight: e.bodyweight))
                        }
                        LabeledContent("Записей", value: String(recs.count))
                    }
                }
            } else {
                Text("Упражнение не найдено в справочнике.").foregroundStyle(.secondary)
            }
        }
        .themedList()
        .navigationTitle(store.exName(id))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.library[id]?.isCustom == true {
                ToolbarItem(placement: .primaryAction) {
                    Button("Изменить") { editing = true }
                }
            }
        }
        .sheet(isPresented: $editing) {
            CustomExerciseEditor(existing: store.library[id], onSaved: { newId in
                if newId == nil { dismiss() }
            })
            .environmentObject(store)
        }
    }
}

// MARK: - Выбор упражнения из библиотеки

struct IdBox: Identifiable {
    let id: String
}

struct ExercisePicker: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    var onPick: (String) -> Void
    @State private var query = ""
    @State private var info: IdBox? = nil
    @State private var creating = false

    private func items(_ group: String) -> [LibraryExercise] {
        store.libraryOrder.compactMap { store.library[$0] }
            .filter { $0.group == group && ExerciseLibraryView.matches($0, query) }
    }

    var body: some View {
        List {
            if store.library.isEmpty {
                Text("Справочник пуст — загрузи данные с компьютера.").foregroundStyle(.secondary)
            }
            Section {
                Button {
                    Haptic.tap()
                    creating = true
                } label: {
                    Label("Создать своё упражнение", systemImage: "plus.circle.fill")
                }
            }
            ForEach(store.libraryGroups(), id: \.self) { g in
                let list = items(g)
                if !list.isEmpty {
                    Section(g) {
                        ForEach(list, id: \.id) { e in
                            HStack(spacing: 10) {
                                Button {
                                    Haptic.done()
                                    onPick(e.id)
                                    dismiss()
                                } label: {
                                    ExerciseLibraryRow(e: e)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                Button {
                                    info = IdBox(id: e.id)
                                } label: {
                                    Image(systemName: "info.circle").font(.system(size: 19))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        .themedList()
        .searchable(text: $query, prompt: "Найти упражнение")
        .navigationTitle("Упражнения")
        .sheet(isPresented: $creating) {
            CustomExerciseEditor(onSaved: { newId in
                if let id = newId {
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        onPick(id)
                        dismiss()
                    }
                }
            })
            .environmentObject(store)
        }
        .sheet(item: $info) { box in
            NavigationStack {
                ExerciseInfoView(id: box.id)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") { info = nil }
                        }
                    }
            }
            .environmentObject(store)
        }
    }
}
