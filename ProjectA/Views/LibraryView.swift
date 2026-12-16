import SwiftUI

// Справочник упражнений: для чего нужны, как делать, какие мышцы работают
struct ExerciseLibraryView: View {
    @EnvironmentObject var store: DataStore
    @State private var query = ""
    @State private var group = ""

    private func items(_ g: String) -> [LibraryExercise] {
        store.libraryOrder.compactMap { store.library[$0] }.filter { e in
            e.group == g && (query.isEmpty || ExerciseLibraryView.matches(e, query))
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
            ForEach(groups.filter { group.isEmpty || $0 == group }, id: \.self) { g in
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
    }
}

struct ExerciseLibraryRow: View {
    let e: LibraryExercise

    var body: some View {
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
    let id: String
    @AppStorage(Pref.body3D) private var show3D = true

    var body: some View {
        List {
            if let e = store.library[id] {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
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

    private func items(_ group: String) -> [LibraryExercise] {
        store.libraryOrder.compactMap { store.library[$0] }
            .filter { $0.group == group && ExerciseLibraryView.matches($0, query) }
    }

    var body: some View {
        List {
            if store.library.isEmpty {
                Text("Справочник пуст — загрузи данные с компьютера.").foregroundStyle(.secondary)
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
