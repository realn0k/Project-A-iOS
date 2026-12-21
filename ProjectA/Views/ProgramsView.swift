import SwiftUI

// Мои программы: активная, список, каталог, подбор, новая
struct ProgramsView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var editing: TrainingProgram? = nil
    @State private var showWizard = false
    @State private var toDelete: TrainingProgram? = nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.programs) { p in
                        NavigationLink {
                            ProgramDetailView(program: p, fromCatalog: false)
                        } label: {
                            ProgramRow(program: p, active: p.id == store.activeProgramId)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                toDelete = p
                            } label: {
                                Label(tr("Удалить", "Delete"), systemImage: "trash")
                            }
                            Button {
                                store.duplicateProgram(p.id)
                            } label: {
                                Label(tr("Копия", "Backup"), systemImage: "plus.square.on.square")
                            }
                            .tint(.indigo)
                        }
                        .swipeActions(edge: .leading) {
                            if p.id != store.activeProgramId {
                                Button {
                                    Haptic.done()
                                    store.setActive(p.id)
                                } label: {
                                    Label(tr("Выбрать", "Choose"), systemImage: "checkmark.circle")
                                }
                                .tint(.green)
                            }
                        }
                    }
                } header: {
                    Text(tr("Мои программы", "My programs"))
                } footer: {
                    Text(tr("Свайп вправо — сделать активной, влево — копия или удаление. Активная программа показывается во вкладке «Тренировка».", "Swipe to the right, make active, make left, copy or delete. The active program is shown in the Trent."))
                }

                Section(tr("Новая программа", "New programme")) {
                    NavigationLink {
                        CatalogView()
                    } label: {
                        Label(tr("Каталог готовых программ", "Catalogue of ready-made programmes"), systemImage: "books.vertical.fill")
                    }
                    Button {
                        showWizard = true
                    } label: {
                        Label(tr("Подобрать под меня", "I want you to pick me up."), systemImage: "wand.and.stars")
                    }
                    Button {
                        editing = store.newEmptyProgram()
                    } label: {
                        Label(tr("Составить с нуля", "Build from scratch"), systemImage: "square.and.pencil")
                    }
                }
            }
            .themedList()
            .navigationTitle(tr("Программы", "Programs"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Готово", "Done")) { dismiss() }.bold()
                }
            }
            .sheet(item: $editing) { p in
                ProgramEditor(program: p, isNew: true)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showWizard) {
                WizardView()
                    .environmentObject(store)
            }
            .confirmationDialog(tr("Удалить программу?", "Do you want to delete the program?"), isPresented: deleteBinding, titleVisibility: .visible) {
                Button(tr("Удалить «\(toDelete?.name ?? "")»","Delete “\(toDelete?.displayTitle ?? "")”"), role: .destructive) {
                    if let p = toDelete { store.deleteProgram(p.id) }
                    toDelete = nil
                }
                Button(tr("Отмена", "Cancel"), role: .cancel) { toDelete = nil }
            } message: {
                Text(tr("Отметки и записи весов останутся.", "The scales and the balance sheets will remain."))
            }
        }
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })
    }
}

struct ProgramRow: View {
    @EnvironmentObject var store: DataStore
    let program: TrainingProgram
    var active = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(program.displayTitle).font(.headline).lineLimit(2)
                    if active {
                        Text(tr("активная", "Active"))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                            .foregroundStyle(Color.accentColor)
                    }
                    if program.recommended {
                        Text(tr("рекомендуем", "Recommended"))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.okGreen.opacity(0.2)))
                            .foregroundStyle(Color.okGreen)
                    }
                }
                Text(localizedContent(program.subtitle)).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                Text(meta).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            ScoreBadge(score: Rater.rate(program, store: store).total)
        }
        .padding(.vertical, 3)
    }

    private var meta: String {
        var parts: [String] = []
        if !program.goal.isEmpty { parts.append(Names.goal(program.goal)) }
        if !program.level.isEmpty { parts.append(Names.level(program.level)) }
        parts.append(Names.place(program.place))
        parts.append(tr("\(program.daysPerWeek) дн/нед","\(program.daysPerWeek) days/week"))
        return parts.joined(separator: " · ")
    }
}

// Программа: неделя, упражнения, действия
struct ProgramDetailView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let program: TrainingProgram
    let fromCatalog: Bool
    var onAdopt: (() -> Void)? = nil
    @State private var editing: TrainingProgram? = nil
    @State private var adopted = false

    private var current: TrainingProgram {
        fromCatalog ? program : (store.program(program.id) ?? program)
    }

    var body: some View {
        let p = current
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(localizedContent(p.subtitle)).font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Chip(text: Names.goal(p.goal.isEmpty ? store.goal : p.goal))
                        Chip(text: Names.level(p.level.isEmpty ? store.level : p.level))
                        Chip(text: Names.place(p.place))
                    }
                    Text("\(p.daysPerWeek) " + Fmt.plural(p.daysPerWeek, tr("тренировка", "workout"), tr("тренировки", "workouts"), tr("тренировок", "workouts")) + tr(" · \(p.exerciseCount) упражнений · \(p.setsPerWeek) подходов в неделю"," · \(p.exerciseCount) exercises · \(p.setsPerWeek) sets per week"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                NavigationLink {
                    RatingView(program: p)
                } label: {
                    HStack {
                        Label(tr("Оценка программы", "Programme evaluation"), systemImage: "gauge.with.dots.needle.67percent")
                        Spacer()
                        ScoreBadge(score: Rater.rate(p, store: store).total)
                    }
                }
            }

            Section {
                if fromCatalog {
                    Button {
                        Haptic.done()
                        store.adopt(p)
                        adopted = true
                        onAdopt?()
                    } label: {
                        Label(adopted ? tr("Выбрана — смотри «Тренировка»", "Selected - See \"Trening\"") : tr("Выбрать эту программу", "Select this program"), systemImage: adopted ? "checkmark.circle.fill" : "plus.circle.fill")
                            .font(.headline)
                    }
                    .disabled(adopted)
                } else {
                    if p.id != store.activeProgramId {
                        Button {
                            Haptic.done()
                            store.setActive(p.id)
                        } label: {
                            Label(tr("Сделать активной", "Make Active"), systemImage: "checkmark.circle.fill").font(.headline)
                        }
                    } else {
                        Label(tr("Это активная программа", "It's an active program."), systemImage: "checkmark.seal.fill").foregroundStyle(Color.okGreen)
                    }
                    Button {
                        editing = p
                    } label: {
                        Label(tr("Редактировать", "Edit"), systemImage: "pencil")
                    }
                    Button {
                        store.duplicateProgram(p.id)
                        Haptic.done()
                    } label: {
                        Label(tr("Сделать копию", "Create backup"), systemImage: "plus.square.on.square")
                    }
                }
            }

            ForEach(0..<7, id: \.self) { i in
                let d = p.days[i]
                Section {
                    if d.isRest {
                        Text(tr("Отдых", "Rest")).foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(d.exercises.enumerated()), id: \.offset) { _, e in
                            HStack {
                                Text(store.exName(e.id))
                                Spacer()
                                Text("\(e.sets) × \(localizedContent(e.reps))").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        let muscles = store.muscleList(d)
                        if !muscles.isEmpty {
                            Text(muscles.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(Days.full[i] + (d.isRest ? "" : " · " + localizedContent(d.focus)))
                }
            }
        }
        .themedList()
        .navigationTitle(p.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { prog in
            ProgramEditor(program: prog, isNew: false)
                .environmentObject(store)
        }
    }
}

struct Chip: View {
    let text: String
    var selected = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(selected ? Color.accentColor : Color.cardHigh))
            .foregroundStyle(selected ? Color.white : Color.primary)
    }
}

// Каталог готовых программ с фильтрами (как на компьютере)
struct CatalogView: View {
    @EnvironmentObject var store: DataStore
    @State private var goal = ""
    @State private var days = 0
    @State private var level = ""
    @State private var place = ""

    private var items: [TrainingProgram] {
        store.catalog.filter { p in
            (goal.isEmpty || p.goal == goal) &&
            (days == 0 || p.daysPerWeek == days) &&
            (level.isEmpty || p.level == level) &&
            (place.isEmpty || p.place == place)
        }
    }

    var body: some View {
        List {
            Section {
                filterRow(tr("Цель", "Goal"), options: [("", tr("Все", "All"))] + Names.goalKeys.map { ($0, Names.goal($0)) }, selection: $goal)
                filterRow(tr("Уровень", "Level"), options: [("", tr("Все", "All"))] + Names.levelKeys.map { ($0, Names.level($0)) }, selection: $level)
                filterRow(tr("Где", "Where?"), options: [("", tr("Все", "All")), ("gym", tr("Зал", "Gym")), ("home", tr("Дома", "Home"))], selection: $place)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text(tr("Дней", "Days")).font(.subheadline).foregroundStyle(.secondary).padding(.trailing, 4)
                        ForEach([0, 2, 3, 4, 5, 6], id: \.self) { n in
                            Button {
                                Haptic.tap()
                                days = n
                            } label: {
                                Chip(text: n == 0 ? tr("Все", "All") : "\(n)", selected: days == n)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Section {
                if items.isEmpty {
                    Text(tr("Ничего не нашлось — смягчи фильтры.", "Nothing was found, so soften the filters.")).foregroundStyle(.secondary)
                }
                ForEach(items) { p in
                    NavigationLink {
                        ProgramDetailView(program: p, fromCatalog: true)
                    } label: {
                        ProgramRow(program: p)
                    }
                }
            } header: {
                Text(tr("Найдено: \(items.count) из \(store.catalog.count)","Showing \(items.count) of \(store.catalog.count)"))
            }
        }
        .themedList()
        .navigationTitle(tr("Каталог", "Catalog"))
    }

    private func filterRow(_ title: String, options: [(String, String)], selection: Binding<String>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text(title).font(.subheadline).foregroundStyle(.secondary).padding(.trailing, 4)
                ForEach(options.indices, id: \.self) { i in
                    Button {
                        Haptic.tap()
                        selection.wrappedValue = options[i].0
                    } label: {
                        Chip(text: options[i].1, selected: selection.wrappedValue == options[i].0)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
