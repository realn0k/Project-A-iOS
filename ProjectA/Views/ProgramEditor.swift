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
                Section(tr("Программа", "Program")) {
                    TextField(tr("Название", "Name"), text: $p.name)
                    TextField(tr("Описание (необязательно)", "Description (optional)"), text: $p.description, axis: .vertical)
                    Picker(tr("Цель", "Goal"), selection: $p.goal) {
                        Text("—").tag("")
                        ForEach(Names.goalKeys, id: \.self) { Text(Names.goal($0)).tag($0) }
                    }
                    Picker(tr("Уровень", "Level"), selection: $p.level) {
                        Text("—").tag("")
                        ForEach(Names.levelKeys, id: \.self) { Text(Names.level($0)).tag($0) }
                    }
                    Picker(tr("Где", "Where?"), selection: $p.place) {
                        Text(tr("Зал", "Gym")).tag("gym")
                        Text(tr("Дома", "Home")).tag("home")
                    }
                }

                Section {
                    NavigationLink {
                        RatingView(program: p)
                    } label: {
                        HStack {
                            Label(tr("Оценка", "Evaluation"), systemImage: "gauge.with.dots.needle.67percent")
                            Spacer()
                            ScoreBadge(score: Rater.rate(p, store: store).total)
                        }
                    }
                } footer: {
                    Text(tr("Оценка пересчитывается сразу, пока ты меняешь программу.", "The score is recalculated as you change the program."))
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
                                    Text(p.days[i].isRest ? tr("Отдых", "Rest") : localizedContent(p.days[i].focus))
                                    if !p.days[i].isRest {
                                        Text(tr("\(p.days[i].exercises.count) упр. · \(p.days[i].totalSets) подх.","\(p.days[i].exercises.count) exercises · \(p.days[i].totalSets) sets"))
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
                                Label(tr("Поменять местами…", "Change the order..."), systemImage: "arrow.up.arrow.down")
                            }
                            if let from = swapFrom, from != i {
                                Button {
                                    swap(from, i)
                                } label: {
                                    Label(tr("Поменять с «\(Days.short[from])»","Swap with \(Days.short[from])"), systemImage: "checkmark")
                                }
                            }
                            Button(role: .destructive) {
                                p.days[i].exercises = []
                                p.days[i].short = tr("Отдых", "Rest")
                                p.days[i].focus = tr("Отдых", "Rest")
                            } label: {
                                Label(tr("Сделать днём отдыха", "Make a day of rest"), systemImage: "moon.zzz")
                            }
                        }
                    }
                } header: {
                    Text(tr("Неделя", "Week"))
                } footer: {
                    Text(swapHint)
                }
            }
            .themedList()
            .navigationTitle(isNew ? tr("Новая программа", "New program") : tr("Редактор", "Editor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Отмена", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Сохранить", "Save")) { save() }.bold()
                }
            }
        }
    }

    private var swapHint: String {
        guard let from = swapFrom else { return tr("Нажми и подержи день, чтобы поменять его местами с другим или сделать отдыхом.", "Touch and hold a day to swap it with another day or make it a rest day.") }
        return tr("Теперь нажми и подержи день, с которым поменять «", "Now press and hold the day with which to change \"") + Days.short[from] + "»."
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
        if p.name.trimmingCharacters(in: .whitespaces).isEmpty { p.name = tr("Моя программа", "My program") }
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
                TextField(tr("Коротко (Верх, Ноги…)", "Short label (Upper body, Legs…)"), text: $day.short)
                TextField(tr("Название (Грудь + трицепс…)", "Name (Chest + triceps…)"), text: $day.focus)
                if !day.isRest {
                    Button(role: .destructive) {
                        day.exercises = []
                        day.short = "Отдых"
                        day.focus = "Отдых"
                        day.notes = []
                    } label: {
                        Label(tr("Сделать днём отдыха", "Make a day of rest"), systemImage: "moon.zzz")
                    }
                }
            } header: {
                Text(Days.full[day.index])
            } footer: {
                if day.isRest {
                    Text(tr("Сейчас это день отдыха. Добавь упражнение — день станет тренировочным.", "Rest day. Add an exercise to turn it into a workout day."))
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
                            Text("\(e.sets) × \(localizedContent(e.reps))").font(.subheadline).foregroundStyle(.secondary)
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
                    Label(tr("Добавить упражнение", "Add exercise"), systemImage: "plus.circle.fill")
                }
            } header: {
                HStack {
                    Text(tr("Упражнения", "Exercises"))
                    Spacer()
                    if day.exercises.count > 1 { EditButton().font(.caption.weight(.semibold)) }
                }
            } footer: {
                if !day.isRest {
                    Text(tr("Мышцы: ", "Muscles: ") + store.muscleList(PlanDay(index: day.index, exercises: day.exercises)).joined(separator: ", ") + tr(" · \(day.totalSets) подходов"," · \(day.totalSets) sets"))
                }
            }

            if !day.isRest {
                Section {
                    ForEach(day.notes.indices, id: \.self) { i in
                        TextField(tr("Заметка", "Note"), text: noteBinding(i), axis: .vertical)
                    }
                    .onDelete { day.notes.remove(atOffsets: $0) }
                    Button {
                        day.notes.append("")
                    } label: {
                        Label(tr("Добавить заметку", "Add Note"), systemImage: "text.badge.plus")
                    }
                } header: {
                    Text(tr("Заметки ко дню", "Notes by day"))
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

    private let repsChoices = ["3–5", "5", "6–8", "8–10", "10–12", "12–15", "15–20", tr("30–60 с", "30-60 s"), tr("20–30 мин", "20 - 30 minutes")]

    var body: some View {
        Form {
            Section {
                Stepper(value: $ex.sets, in: 1...10) {
                    HStack {
                        Text(tr("Подходов", "Sets"))
                        Spacer()
                        Text("\(ex.sets)").font(.headline.monospacedDigit())
                    }
                }
                TextField(tr("Повторений", "Repeat"), text: $ex.reps)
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
                Text(tr("Схема", "Scheme"))
            } footer: {
                if let info = store.exInfo(ex.id) {
                    Text(Names.repsAdvice(info.kind))
                }
            }
            Section(tr("Заметка", "Note")) {
                TextField(tr("Например: широким хватом", "For example: wide grip"), text: $ex.note, axis: .vertical)
            }
            if store.exInfo(ex.id) != nil {
                Section {
                    NavigationLink {
                        ExerciseInfoView(id: ex.id)
                    } label: {
                        Label(tr("Как делать", "How to Do"), systemImage: "info.circle")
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
                        Button(tr("Отмена", "Cancel")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Сохранить", "Save")) {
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
