import SwiftUI

// Редактор программы: название, цель, дни и упражнения. Сохраняется по «Сохранить».
struct ProgramEditor: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var p: TrainingProgram
    let isNew: Bool
    @State private var swapFrom: Int? = nil

    init(program: TrainingProgram, isNew: Bool) {
        _p = State(initialValue: program)
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Программа") {
                    TextField("Название", text: $p.name)
                    TextField("Описание (необязательно)", text: $p.description, axis: .vertical)
                    Picker("Цель", selection: $p.goal) {
                        Text("—").tag("")
                        ForEach(Names.goalKeys, id: \.self) { Text(Names.goal($0)).tag($0) }
                    }
                    Picker("Уровень", selection: $p.level) {
                        Text("—").tag("")
                        ForEach(Names.levelKeys, id: \.self) { Text(Names.level($0)).tag($0) }
                    }
                    Picker("Где", selection: $p.place) {
                        Text("Зал").tag("gym")
                        Text("Дома").tag("home")
                    }
                }

                Section {
                    NavigationLink {
                        RatingView(program: p)
                    } label: {
                        HStack {
                            Label("Оценка", systemImage: "gauge.with.dots.needle.67percent")
                            Spacer()
                            ScoreBadge(score: Rater.rate(p, store: store).total)
                        }
                    }
                } footer: {
                    Text("Оценка пересчитывается сразу, пока ты меняешь программу.")
                }

                Section {
                    ForEach(0..<7, id: \.self) { i in
                        NavigationLink {
                            DayEditor(day: dayBinding(i))
                        } label: {
                            HStack(spacing: 12) {
                                Text(Days.short[i])
                                    .font(.subheadline.weight(.bold))
                                    .frame(width: 30)
                                    .foregroundStyle(p.days[i].isRest ? Color.secondary : Color.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.days[i].isRest ? "Отдых" : p.days[i].focus)
                                    if !p.days[i].isRest {
                                        Text("\(p.days[i].exercises.count) упр. · \(p.days[i].totalSets) подх.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if swapFrom == i {
                                    Spacer()
                                    Image(systemName: "arrow.up.arrow.down.circle.fill").foregroundStyle(Color.warnOrange)
                                }
                            }
                        }
                        .contextMenu {
                            Button {
                                swapFrom = i
                            } label: {
                                Label("Поменять местами…", systemImage: "arrow.up.arrow.down")
                            }
                            if let from = swapFrom, from != i {
                                Button {
                                    swap(from, i)
                                } label: {
                                    Label("Поменять с «\(Days.short[from])»", systemImage: "checkmark")
                                }
                            }
                            Button(role: .destructive) {
                                p.days[i].exercises = []
                                p.days[i].short = "Отдых"
                                p.days[i].focus = "Отдых"
                            } label: {
                                Label("Сделать днём отдыха", systemImage: "moon.zzz")
                            }
                        }
                    }
                } header: {
                    Text("Неделя")
                } footer: {
                    Text(swapHint)
                }
            }
            .themedList()
            .navigationTitle(isNew ? "Новая программа" : "Редактор")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }.bold()
                }
            }
        }
    }

    private var swapHint: String {
        guard let from = swapFrom else { return "Нажми и подержи день, чтобы поменять его местами с другим или сделать отдыхом." }
        return "Теперь нажми и подержи день, с которым поменять «" + Days.short[from] + "»."
    }

    private func dayBinding(_ i: Int) -> Binding<PlanDay> {
        Binding(get: { p.days[i] }, set: { p.days[i] = $0 })
    }

    private func swap(_ a: Int, _ b: Int) {
        var x = p.days[a]
        var y = p.days[b]
        x.index = b
        y.index = a
        p.days[a] = y
        p.days[b] = x
        swapFrom = nil
        Haptic.done()
    }

    private func save() {
        if p.name.trimmingCharacters(in: .whitespaces).isEmpty { p.name = "Моя программа" }
        store.replaceProgram(p)
        if isNew { store.setActive(p.id) }
        Haptic.done()
        dismiss()
    }
}

// Один день: название, упражнения, подходы и повторы, заметки
struct DayEditor: View {
    @EnvironmentObject var store: DataStore
    @Binding var day: PlanDay

    var body: some View {
        Form {
            Section {
                TextField("Коротко (Верх, Ноги…)", text: $day.short)
                TextField("Название (Грудь + трицепс…)", text: $day.focus)
                if !day.isRest {
                    Button(role: .destructive) {
                        day.exercises = []
                        day.short = "Отдых"
                        day.focus = "Отдых"
                        day.notes = []
                    } label: {
                        Label("Сделать днём отдыха", systemImage: "moon.zzz")
                    }
                }
            } header: {
                Text(Days.full[day.index])
            } footer: {
                if day.isRest {
                    Text("Сейчас это день отдыха. Добавь упражнение — день станет тренировочным.")
                }
            }

            Section {
                ForEach(Array(day.exercises.enumerated()), id: \.offset) { i, e in
                    NavigationLink {
                        PlanExerciseEditor(ex: exBinding(i))
                    } label: {
                        HStack {
                            Text("\(i + 1)").font(.footnote.weight(.bold)).foregroundStyle(.secondary).frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.exName(e.id))
                                if !e.note.isEmpty {
                                    Text(e.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                            Text("\(e.sets) × \(e.reps)").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { day.exercises.remove(atOffsets: $0) }
                .onMove { day.exercises.move(fromOffsets: $0, toOffset: $1) }
                NavigationLink {
                    ExercisePicker { id in
                        let s = store.defaultScheme(id)
                        if day.isRest {
                            if day.short == "Отдых" { day.short = "День" }
                            if day.focus == "Отдых" { day.focus = "Тренировка" }
                        }
                        day.exercises.append(PlanExercise(id: id, sets: s.sets, reps: s.reps, note: ""))
                    }
                } label: {
                    Label("Добавить упражнение", systemImage: "plus.circle.fill")
                }
            } header: {
                HStack {
                    Text("Упражнения")
                    Spacer()
                    if day.exercises.count > 1 { EditButton().font(.caption.weight(.semibold)) }
                }
            } footer: {
                if !day.isRest {
                    Text("Мышцы: " + store.muscleList(PlanDay(index: day.index, exercises: day.exercises)).joined(separator: ", ") + " · \(day.totalSets) подходов")
                }
            }

            if !day.isRest {
                Section {
                    ForEach(day.notes.indices, id: \.self) { i in
                        TextField("Заметка", text: noteBinding(i), axis: .vertical)
                    }
                    .onDelete { day.notes.remove(atOffsets: $0) }
                    Button {
                        day.notes.append("")
                    } label: {
                        Label("Добавить заметку", systemImage: "text.badge.plus")
                    }
                } header: {
                    Text("Заметки ко дню")
                }
            }
        }
        .themedList()
        .navigationTitle(Days.full[day.index])
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            day.notes = day.notes.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
    }

    private func exBinding(_ i: Int) -> Binding<PlanExercise> {
        Binding(get: { i < day.exercises.count ? day.exercises[i] : PlanExercise(id: "", sets: 3, reps: "", note: "") },
                set: { if i < day.exercises.count { day.exercises[i] = $0 } })
    }

    private func noteBinding(_ i: Int) -> Binding<String> {
        Binding(get: { i < day.notes.count ? day.notes[i] : "" },
                set: { if i < day.notes.count { day.notes[i] = $0 } })
    }
}

// Подходы, повторы и заметка к упражнению в программе
struct PlanExerciseEditor: View {
    @EnvironmentObject var store: DataStore
    @Binding var ex: PlanExercise

    private let repsChoices = ["3–5", "5", "6–8", "8–10", "10–12", "12–15", "15–20", "30–60 с", "20–30 мин"]

    var body: some View {
        Form {
            Section {
                Stepper(value: $ex.sets, in: 1...10) {
                    HStack {
                        Text("Подходов")
                        Spacer()
                        Text("\(ex.sets)").font(.headline.monospacedDigit())
                    }
                }
                TextField("Повторений", text: $ex.reps)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(repsChoices, id: \.self) { r in
                            Button {
                                Haptic.tap()
                                ex.reps = r
                            } label: {
                                Chip(text: r, selected: ex.reps == r)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } header: {
                Text("Схема")
            } footer: {
                if let info = store.exInfo(ex.id) {
                    Text(Names.repsAdvice(info.kind))
                }
            }
            Section("Заметка") {
                TextField("Например: широким хватом", text: $ex.note, axis: .vertical)
            }
            if store.exInfo(ex.id) != nil {
                Section {
                    NavigationLink {
                        ExerciseInfoView(id: ex.id)
                    } label: {
                        Label("Как делать", systemImage: "info.circle")
                    }
                }
            }
        }
        .themedList()
        .navigationTitle(store.exName(ex.id))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// Быстрая правка дня активной программы прямо из «Тренировки»
struct QuickDayEditor: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let dayIndex: Int
    @State private var day: PlanDay
    @State private var programId: String

    init(day: PlanDay, programId: String) {
        dayIndex = day.index
        _day = State(initialValue: day)
        _programId = State(initialValue: programId)
    }

    var body: some View {
        NavigationStack {
            DayEditor(day: $day)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") {
                            guard var p = store.program(programId) else {
                                dismiss()
                                return
                            }
                            var d = day
                            d.notes = d.notes.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                            p.days[dayIndex] = d
                            store.replaceProgram(p)
                            Haptic.done()
                            dismiss()
                        }
                        .bold()
                    }
                }
        }
    }
}
