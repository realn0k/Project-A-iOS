import SwiftUI

extension TrainingProgram {
    static func goalIcon(_ g: String) -> String {
        switch g {
        case "strength": return "bolt.fill"
        case "fat": return "flame.fill"
        case "tone": return "figure.mind.and.body"
        default: return "dumbbell.fill"
        }
    }

    static func goalColor(_ g: String) -> String {
        switch g {
        case "strength": return "#FF453A"
        case "fat": return "#FF9F0A"
        case "tone": return "#66D4CF"
        default: return "#0A84FF"
        }
    }

    /// Plain text for sharing.
    func text(_ library: [String: LibraryExercise]) -> String {
        var out = [title, facts]
        for d in trainingDays {
            out.append("")
            out.append("\(Names.weekdays[d.index]) — \(d.focusTitle)")
            for (i, e) in d.exercises.enumerated() { out.append("\(i + 1). \(library[e.exId]?.title ?? e.exId): \(e.sets) × \(e.repsText)") }
        }
        return out.joined(separator: "\n")
    }
}

/// Seven dots, one for each day of the week.
struct WeekDots: View {
    var program: TrainingProgram
    @Environment(Store.self) private var store

    var body: some View {
        HStack(spacing: 5) {
            ForEach(program.days) { d in
                let muscle = d.exercises.first.flatMap { store.library[$0.exId] }
                VStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(d.isRest ? AnyShapeStyle(Color.raised) : AnyShapeStyle(Color(hex: muscle?.groupColor ?? "#0A84FF").gradient)).frame(height: 15)
                    Text(Names.weekdaysShort[d.index]).font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Score of a program as a coloured number from 0 to 10.
struct ScoreBadge: View {
    var value: Double

    static func color(_ v: Double) -> Color { v >= 7.5 ? .good : v >= 5 ? .warn : .bad }

    var body: some View {
        let color = ScoreBadge.color(value)
        Text(Fmt.num(value)).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(color).padding(.horizontal, 9).padding(.vertical, 5).background(color.opacity(0.15), in: Capsule())
            .accessibilityLabel(L("Оценка \(Fmt.num(value)) из 10", "Score \(Fmt.num(value)) of 10"))
    }
}

struct ProgramCard: View {
    var program: TrainingProgram
    var active = false
    /// The best match of the wizard.
    var best = false
    @Environment(Store.self) private var store

    var body: some View {
        let color = TrainingProgram.goalColor(program.goal)
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(icon: "sf:" + TrainingProgram.goalIcon(program.goal), color: color, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(program.title).font(.headline).multilineTextAlignment(.leading)
                        Text(program.facts).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    ScoreBadge(value: store.score(program).score)
                }
                WeekDots(program: program)
                HStack(spacing: 12) {
                    Label(countText(program.daysPerWeek, "день", "дня", "дней", "day", "days") + L(" в неделю", " a week"), systemImage: "calendar").labelStyle(TightLabel())
                    Label(countText(program.weeklySets, "подход", "подхода", "подходов", "set", "sets"), systemImage: "square.stack.3d.up").labelStyle(TightLabel())
                    Spacer(minLength: 0)
                    if active || best {
                        Text(active ? L("Активна", "Active") : L("Советую", "Best fit")).font(.caption2.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 9).padding(.vertical, 4).background(active ? Color.good.gradient : Color.accent.gradient, in: Capsule())
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}

struct ProgramsView: View {
    @Environment(Store.self) private var store
    @State private var goal = ""
    @State private var level = ""
    @State private var place = ""
    @State private var days = 0
    @State private var wizard = false
    @State private var creating = false

    var body: some View {
        let active = store.active
        let mine = store.programs.filter { $0.id != active?.id }
        let found = store.catalog.filter { p in
            (goal.isEmpty || p.goal == goal) && (level.isEmpty || p.level == level) && (place.isEmpty || p.place == place) && (days == 0 || p.daysPerWeek == days)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 11) {
                if let active {
                    SectionTitle(L("Сейчас", "Current"), icon: "play.fill")
                    link(active, active: true)
                }
                HStack(spacing: 10) {
                    Button { wizard = true } label: { Label(L("Подобрать мне", "Find me one"), systemImage: "wand.and.stars") }.buttonStyle(MainButton())
                    Button { creating = true } label: { Label(L("Создать", "Create"), systemImage: "plus") }.buttonStyle(MainButton(filled: false))
                }
                .padding(.vertical, 4)
                if !mine.isEmpty {
                    SectionTitle(L("Мои программы", "My programs"), icon: "folder.fill")
                    ForEach(mine) { link($0, active: false) }
                }
                SectionTitle(L("Каталог", "Catalog"), icon: "books.vertical.fill") { Text(L("\(found.count) из \(store.catalog.count)", "\(found.count) of \(store.catalog.count)")).font(.caption).foregroundStyle(.secondary) }.padding(.top, 6)
                filters
                if found.isEmpty { EmptyState(icon: "magnifyingglass", title: L("Таких программ нет", "No such programs"), text: L("Убери один из фильтров или собери свою.", "Remove a filter or build your own.")) }
                ForEach(found) { link($0, active: false) }
                Color.clear.frame(height: TabBar.height + 24)
            }
            .padding(.horizontal)
            .padding(.top, 6)
            .animation(Motion.spring, value: "\(goal)\(level)\(place)\(days)")
        }
        .sheet(isPresented: $wizard) { ProgramWizard() }
        .sheet(isPresented: $creating) { ProgramEditor(program: store.newProgram(), isNew: true) }
    }

    private func link(_ p: TrainingProgram, active: Bool) -> some View {
        NavigationLink { ProgramDetail(id: p.id) } label: { ProgramCard(program: p, active: active) }.buttonStyle(.press).transition(Motion.pop)
    }

    private var filters: some View {
        VStack(spacing: 8) {
            chips {
                ForEach(TrainingProgram.goals, id: \.self) { g in Chip(text: TrainingProgram.goalTitle(g), icon: "sf:" + TrainingProgram.goalIcon(g), on: goal == g, color: Color(hex: TrainingProgram.goalColor(g))) { goal = goal == g ? "" : g } }
                Divider().frame(height: 22)
                ForEach(TrainingProgram.levels, id: \.self) { l in Chip(text: TrainingProgram.levelTitle(l), on: level == l) { level = level == l ? "" : l } }
            }
            chips {
                ForEach(["gym", "home"], id: \.self) { p in Chip(text: TrainingProgram.placeTitle(p), on: place == p) { place = place == p ? "" : p } }
                Divider().frame(height: 22)
                ForEach(2...6, id: \.self) { n in Chip(text: countText(n, "день", "дня", "дней", "day", "days"), on: days == n) { days = days == n ? 0 : n } }
            }
        }
    }

    private func chips<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 7) { content() }.padding(.horizontal) }.padding(.horizontal, -16)
    }
}

// MARK: Detail

struct ProgramDetail: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing: TrainingProgram?
    @State private var removing = false

    private var own: Bool { store.programs.contains { $0.id == id } }

    var body: some View {
        ScrollView {
            if let p = store.program(id) {
                let active = store.active?.id == id
                VStack(spacing: 14) {
                    ProgramCard(program: p, active: active).staggered(0)
                    if !p.aboutText.isEmpty { Card { Text(p.aboutText).font(.subheadline) }.staggered(1) }
                    if active {
                        Label(L("Эта программа сейчас на вкладке «День»", "This program is on the Day tab now"), systemImage: "checkmark.circle.fill").font(.subheadline.weight(.medium)).foregroundStyle(Color.good)
                    } else {
                        Button(own ? L("Сделать активной", "Make active") : L("Взять эту программу", "Use this program")) { take(p) }.buttonStyle(MainButton())
                    }
                    ScoreCard(program: p).staggered(2)
                    ForEach(p.trainingDays) { DayCard(day: $0) }
                    Color.clear.frame(height: TabBar.height + 20)
                }
                .padding(.horizontal)
            } else {
                EmptyState(icon: "questionmark.circle", title: L("Программа удалена", "The program was deleted"))
            }
        }
        .page(L("Программа", "Program"), inline: true)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let p = store.program(id) {
                        if own { Button(L("Изменить", "Edit"), systemImage: "pencil") { editing = p } } else {
                            Button(L("Скопировать и изменить", "Copy and edit"), systemImage: "pencil") { editing = store.copyProgram(p, activate: false) }
                        }
                        if own {
                            Button(L("Сделать копию", "Duplicate"), systemImage: "plus.square.on.square") {
                                _ = store.copyProgram(p, activate: false)
                                Snack.shared.show(L("Копия создана", "Copy created"), icon: "plus.square.on.square")
                            }
                        }
                        ShareLink(item: p.text(store.library)) { Label(L("Поделиться", "Share"), systemImage: "square.and.arrow.up") }
                        if own && store.programs.count > 1 { Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) { removing = true } }
                    }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel(L("Действия", "Actions"))
            }
        }
        .sheet(item: $editing) { ProgramEditor(program: $0, isNew: false) }
        .confirmationDialog(L("Удалить программу? Журнал тренировок останется.", "Delete the program? The workout log stays."), isPresented: $removing, titleVisibility: .visible) {
            Button(L("Удалить", "Delete"), role: .destructive) { store.deleteProgram(id); dismiss() }
        }
    }

    private func take(_ p: TrainingProgram) {
        Motion.run {
            if own { store.setActive(p.id) } else { _ = store.copyProgram(p, activate: true) }
        }
        Party.shared.start()
        Snack.shared.show(L("Программа теперь активна", "The program is active now"), icon: "checkmark.circle.fill")
        if !own { dismiss() }
    }
}

/// One day of a program with its exercises.
struct DayCard: View {
    var day: PlanDay
    @Environment(Store.self) private var store
    @State private var detail: LibraryExercise?

    var body: some View {
        Card(padding: 13) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(Names.weekdaysShort[day.index]).font(.caption.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 9).padding(.vertical, 5).background(Color.accent.gradient, in: Capsule())
                    Text(day.focusTitle).font(.headline)
                    Spacer()
                    Text(countText(day.sets, "подход", "подхода", "подходов", "set", "sets")).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(day.exercises) { e in
                    let ex = store.library[e.exId]
                    Button { detail = ex } label: {
                        HStack(spacing: 10) {
                            IconBadge(icon: ex?.iconId ?? "sf:dumbbell.fill", color: ex?.iconColor ?? "", size: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(ex?.title ?? e.exId).font(.subheadline).multilineTextAlignment(.leading)
                                if !e.note.isEmpty { Text(e.noteText).font(.caption2).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            Text("\(e.sets) × \(e.repsText)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
                ForEach(day.noteList, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .sheet(item: $detail) { e in NavigationStack { ExerciseDetail(id: e.id).toolbar { CloseButton() } }.sheetStyle() }
    }
}

/// Score of a program with the parts and tips behind it.
struct ScoreCard: View {
    var program: TrainingProgram
    @Environment(Store.self) private var store
    @State private var open = false

    var body: some View {
        let s = store.score(program)
        let color = ScoreBadge.color(s.score)
        Card {
            VStack(alignment: .leading, spacing: 13) {
                Button { Haptic.select(); Motion.run { open.toggle() } } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            Ring(value: s.score / 10, color: color, width: 7)
                            Rolling(text: Fmt.num(s.score), value: s.score).font(.title3.weight(.bold))
                        }
                        .frame(width: 66, height: 66)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L("Оценка программы", "Program score")).font(.caption).foregroundStyle(.secondary)
                            Text(s.title).font(.headline).multilineTextAlignment(.leading)
                            let n = s.tips.filter { $0.mark != .good }.count
                            if n > 0 { Text(countText(n, "совет", "совета", "советов", "tip", "tips")).font(.caption).foregroundStyle(.accent) }
                        }
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary).rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open {
                    ForEach(s.parts) { part in
                        VStack(spacing: 4) {
                            HStack { Text(part.title).font(.caption.weight(.medium)); Spacer(); Text(Fmt.num(part.value)).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                            Bar(value: part.value / 10, color: ScoreBadge.color(part.value), height: 6)
                        }
                    }
                    if s.penalty > 0 { Text(L("За замечания вычтено \(Fmt.num(s.penalty))", "\(Fmt.num(s.penalty)) taken off for the remarks")).font(.caption).foregroundStyle(.secondary) }
                    if !s.muscles.isEmpty { loads(s.muscles) }
                    ForEach(s.tips) { t in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: icon(t.mark)).font(.caption).foregroundStyle(tint(t.mark))
                            Text(t.text).font(.subheadline)
                        }
                    }
                }
            }
        }
    }

    /// Weekly sets against the range that suits the goal.
    private func loads(_ list: [ProgramScore.MuscleLoad]) -> some View {
        let top = max(1, list.map { max($0.sets, $0.high) }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text(L("Подходы и тренировки мышцы в неделю. Полоса — рекомендуемый диапазон", "Sets and sessions of a muscle in a week. The band is the advised range")).font(.caption2).foregroundStyle(.secondary)
            ForEach(list) { m in
                let ok = m.sets >= m.low && m.sets <= m.high
                HStack(spacing: 8) {
                    Text(m.muscle).font(.caption).frame(width: 104, alignment: .leading).lineLimit(2).minimumScaleFactor(0.8)
                    GeometryReader { geo in
                        let w = Double(geo.size.width)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.raised)
                            Capsule().fill(Color.primary.opacity(0.12)).frame(width: w * (m.high - m.low) / top).offset(x: w * m.low / top)
                            Capsule().fill(ok ? Color.good : Color.warn).frame(width: max(4, w * m.sets / top), height: 5)
                        }
                    }
                    .frame(height: 12)
                    Text(Fmt.num(m.sets)).font(.caption.weight(.semibold)).monospacedDigit().frame(width: 32, alignment: .trailing)
                    Text("\(m.times)×").font(.caption2).foregroundStyle(.secondary).monospacedDigit().frame(width: 20, alignment: .trailing)
                }
            }
        }
    }

    private func icon(_ m: ProgramScore.Mark) -> String {
        switch m {
        case .good: return "checkmark.circle.fill"
        case .note: return "lightbulb.fill"
        case .bad: return "exclamationmark.triangle.fill"
        }
    }

    private func tint(_ m: ProgramScore.Mark) -> Color {
        switch m {
        case .good: return .good
        case .note: return .warn
        case .bad: return .bad
        }
    }
}

// MARK: Editor

struct ProgramEditor: View {
    @State var program: TrainingProgram
    var isNew: Bool
    var activate = false
    var saved: (() -> Void)? = nil
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField(L("Название", "Name"), text: $program.name).font(.title3.weight(.semibold))
                    TextField(L("Описание", "Description"), text: $program.about, axis: .vertical).lineLimit(1...5)
                }
                .rowBackground()
                Section {
                    Picker(L("Цель", "Goal"), selection: $program.goal) { Text("—").tag(""); ForEach(TrainingProgram.goals, id: \.self) { Text(TrainingProgram.goalTitle($0)).tag($0) } }
                    Picker(L("Уровень", "Level"), selection: $program.level) { Text("—").tag(""); ForEach(TrainingProgram.levels, id: \.self) { Text(TrainingProgram.levelTitle($0)).tag($0) } }
                    Picker(L("Где", "Where"), selection: $program.place) { Text(TrainingProgram.placeTitle("gym")).tag("gym"); Text(TrainingProgram.placeTitle("home")).tag("home") }
                }
                .rowBackground()
                Section {
                    ForEach($program.days) { $d in
                        NavigationLink { PlanDayEditor(day: $d, all: program.days) } label: { row(d) }
                    }
                    .onMove(perform: move)
                } header: { Text(L("Дни недели", "Week")) } footer: { Text(L("Нажми на день, чтобы собрать его. Удерживай и тяни, чтобы поменять дни местами.", "Tap a day to fill it. Hold and drag to swap days.")) }
                .rowBackground()
                ScoreCard(program: program).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            .page(isNew ? L("Новая программа", "New program") : L("Изменить программу", "Edit program"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить", "Save")) {
                        program.name = program.name.trimmingCharacters(in: .whitespaces)
                        store.saveProgram(program, activate: activate || isNew && store.programsAreDefault)
                        Haptic.success()
                        dismiss()
                        saved?()
                    }
                    .disabled(program.name.trimmingCharacters(in: .whitespaces).isEmpty || program.trainingDays.isEmpty)
                }
            }
            .keyboardDone()
        }
        .sheetStyle()
        .interactiveDismissDisabled()
    }

    private func row(_ d: PlanDay) -> some View {
        HStack(spacing: 12) {
            Text(Names.weekdaysShort[d.index]).font(.subheadline.weight(.bold)).foregroundStyle(d.isRest ? Color.secondary : .accent).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(d.isRest ? L("Отдых", "Rest") : d.focusTitle).font(.subheadline.weight(.medium)).foregroundStyle(d.isRest ? .secondary : .primary)
                if !d.isRest { Text("\(countText(d.exercises.count, "упражнение", "упражнения", "упражнений", "exercise", "exercises")) · \(countText(d.sets, "подход", "подхода", "подходов", "set", "sets"))").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    /// The days keep their places in the week, their contents move.
    private func move(from: IndexSet, to: Int) {
        var list = program.days
        list.move(fromOffsets: from, toOffset: to)
        for i in list.indices { list[i].index = i }
        program.days = list
        Haptic.firm()
    }
}

/// One day of the active program, opened from the training tab.
struct ActiveDayEditor: View {
    @State private var program: TrainingProgram
    private let index: Int
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    init(program: TrainingProgram, index: Int) {
        _program = State(initialValue: program)
        self.index = index
    }

    var body: some View {
        NavigationStack {
            if let i = program.days.firstIndex(where: { $0.index == index }) {
                PlanDayEditor(day: $program.days[i], all: program.days)
                    .toolbar {
                        CloseButton()
                        ToolbarItem(placement: .confirmationAction) { Button(L("Сохранить", "Save"), action: save).disabled(program.trainingDays.isEmpty) }
                    }
                    .keyboardDone()
            }
        }
        .sheetStyle()
    }

    private func save() {
        Motion.run { store.saveProgram(program, activate: false) }
        Haptic.success()
        dismiss()
    }
}

struct PlanDayEditor: View {
    @Binding var day: PlanDay
    var all: [PlanDay]
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var notes = ""

    private static let presets = ["3–5", "5", "6–8", "8–10", "8–12", "10–12", "12–15", "15–20", "30–45 с", "30–60 с", "15–20 мин", "20–30 мин"]

    var body: some View {
        List {
            Section {
                TextField(L("Что тренируем: грудь и трицепс", "Focus: chest and triceps"), text: $day.focus)
                if !day.exercises.isEmpty {
                    Flow(spacing: 6) { ForEach(Generator.muscles(day, store.library), id: \.self) { m in Text(Muscles.title(m)).font(.caption.weight(.medium)).padding(.horizontal, 9).padding(.vertical, 5).background(Color(hex: Muscles.color(Muscles.group(of: m))).opacity(0.18), in: Capsule()) } }
                }
            }
            .rowBackground()
            Section {
                ForEach($day.exercises) { $e in exercise($e) }
                    .onMove { day.exercises.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { day.exercises.remove(atOffsets: $0) }
                Button { adding = true } label: { Label(L("Добавить упражнения", "Add exercises"), systemImage: "plus.circle.fill") }
            } header: { Text(L("Упражнения", "Exercises")) } footer: { if !day.exercises.isEmpty { Text(L("Примерно \(Fmt.duration(minutes: store.minutes(day.exercises)))", "About \(Fmt.duration(minutes: store.minutes(day.exercises)))")) } }
            .rowBackground()
            Section(L("Заметки к дню, каждая с новой строки", "Day notes, one per line")) { TextField(L("Разминка 5 минут…", "5 minutes warm-up…"), text: $notes, axis: .vertical).lineLimit(1...6) }.rowBackground()
            Section {
                let others = all.filter { !$0.isRest && $0.index != day.index }
                if !others.isEmpty {
                    Menu {
                        ForEach(others) { d in Button("\(Names.weekdays[d.index]) — \(d.focusTitle)") { copy(d) } }
                    } label: { Label(L("Скопировать из другого дня", "Copy another day"), systemImage: "plus.square.on.square") }
                }
                if !day.isRest { Button(L("Сделать днём отдыха", "Make it a rest day"), systemImage: "bed.double.fill", role: .destructive) { Motion.run { day = .rest(day.index); notes = "" } } }
            }
            .rowBackground()
        }
        .page(Names.weekdays[day.index], inline: true)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
        .sheet(isPresented: $adding) {
            ExercisePicker(title: L("Добавить упражнения", "Add exercises"), hidden: Set(day.exercises.map(\.exId))) { ids in
                Motion.run {
                    day.exercises.append(contentsOf: ids.map(store.standardPlan))
                    name()
                }
            }
        }
        .onAppear { notes = day.notes.joined(separator: "\n") }
        .onChange(of: notes) { _, new in day.notes = new.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        .onChange(of: day.exercises) { _, _ in day.muscles = Generator.muscles(day, store.library) }
        .onChange(of: day.focus) { _, new in day.short = String(new.prefix(14)) }
    }

    private func copy(_ d: PlanDay) {
        Motion.run {
            var n = d
            n.index = day.index
            n.exercises = d.exercises.map { PlanExercise(exId: $0.exId, sets: $0.sets, reps: $0.reps, note: $0.note) }
            day = n
            notes = n.notes.joined(separator: "\n")
        }
    }

    /// A name for a day that has none yet.
    private func name() {
        guard day.focus.isEmpty || day.focus == PlanDay.rest(day.index).focus else { return }
        var groups: [String] = []
        for e in day.exercises { if let g = store.library[e.exId]?.group, !groups.contains(g) { groups.append(g) } }
        day.focus = groups.prefix(3).map(Muscles.groupTitle).joined(separator: " + ")
    }

    private func exercise(_ e: Binding<PlanExercise>) -> some View {
        let ex = store.library[e.wrappedValue.exId]
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                IconBadge(icon: ex?.iconId ?? "sf:dumbbell.fill", color: ex?.iconColor ?? "", size: 34)
                Text(ex?.title ?? e.wrappedValue.exId).font(.subheadline.weight(.medium))
                Spacer()
            }
            HStack(spacing: 10) {
                Stepper(value: e.sets, in: 1...12) { Text(countText(e.wrappedValue.sets, "подход", "подхода", "подходов", "set", "sets")).font(.subheadline).monospacedDigit() }.fixedSize()
                Spacer(minLength: 0)
                TextField(L("повторы", "reps"), text: e.reps).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).frame(width: 86).padding(.vertical, 7).background(Color.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Menu {
                    ForEach(PlanDayEditor.presets, id: \.self) { r in Button(English.reps(r)) { e.wrappedValue.reps = r } }
                } label: { Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary).frame(width: 24, height: 30) }
            }
            TextField(L("Подсказка к упражнению", "Hint for the exercise"), text: e.note).font(.caption)
        }
        .padding(.vertical, 3)
        .buttonStyle(.borderless)
    }
}

// MARK: Wizard

/// A few questions, then three programs to choose from.
struct ProgramWizard: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var forward = true
    @State private var q = Questionnaire()
    /// The answers before the user touched them.
    @State private var start = Questionnaire()
    @State private var results: [TrainingProgram] = []
    /// The one with the highest rating.
    @State private var best: String?
    @State private var preview: TrainingProgram?
    @State private var chosen = false

    private static let last = 4

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                HStack(spacing: 5) {
                    ForEach(0...ProgramWizard.last, id: \.self) { i in Capsule().fill(i <= step ? Color.accent : Color.raised).frame(height: 5) }
                }
                .padding(.horizontal)
                .animation(Motion.spring, value: step)
                ScrollView {
                    stage.padding(.horizontal).id(step)
                        .transition(Motion.full ? .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity), removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)) : .opacity)
                }
                .scrollClipDisabled()
                HStack(spacing: 10) {
                    if step > 0 { Button(L("Назад", "Back")) { go(-1) }.buttonStyle(MainButton(filled: false)).frame(maxWidth: 130) }
                    if step < ProgramWizard.last { Button(step == ProgramWizard.last - 1 ? L("Подобрать", "Find") : L("Дальше", "Next")) { go(1) }.buttonStyle(MainButton()).disabled(step == 2 && q.weekdays.count < 2) }
                }
                .padding(.horizontal)
                .padding(.bottom, 10)
            }
            .padding(.top, 8)
            .page(L("Подбор программы", "Program finder"), inline: true)
            .keyboardDone()
            .toolbar { CloseButton() }
            .sheet(item: $preview) { p in ProgramEditor(program: p, isNew: true, activate: true) { chosen = true; remember() } }
            .onChange(of: preview == nil) { _, closed in if closed && chosen { dismiss() } }
        }
        .sheetStyle()
        .onAppear(perform: fill)
    }

    private func fill() {
        let p = store.profile
        q.name = p["name"] ?? ""
        q.sex = p["sex"] ?? ""
        if let v = p["age"].flatMap({ Int($0) }) { q.age = v }
        if let v = store.bodyWeight { q.weight = v }
        if let v = p["height"].flatMap(Fmt.double) { q.height = v }
        if let g = p["goal"], TrainingProgram.goals.contains(g) { q.goal = g }
        if let l = p["level"], TrainingProgram.levels.contains(l) { q.level = l }
        if let x = store.active?.place, !store.programsAreDefault { q.place = x }
        start = q
    }

    /// The profile is shared with the computer. Numbers that were not touched are not the user's.
    private func remember() {
        for (key, value) in ["name": q.name, "sex": q.sex, "goal": q.goal, "level": q.level] where !value.isEmpty { store.setProfile(key, value) }
        if q.age != start.age { store.setProfile("age", "\(q.age)") }
        if q.height != start.height { store.setProfile("height", Fmt.file(q.height)) }
        if q.weight != start.weight { store.setWeight(q.weight, on: store.today) }
    }

    private func go(_ by: Int) {
        Haptic.select()
        forward = by > 0
        if step + by == ProgramWizard.last { find() }
        Motion.run { step += by }
    }

    private func find() {
        results = Generator.make(q, library: store.library)
        best = nil
        guard results.count > 1 else { return }
        var top = -1.0
        for p in results {
            let score = store.score(p).score
            if score > top { top = score; best = p.id }
        }
    }

    @ViewBuilder
    private var stage: some View {
        switch step {
        case 0:
            question(L("Какая цель?", "What is the goal?"), L("От неё зависят повторения и выбор упражнений.", "Reps and exercises depend on it.")) {
                option("mass", L("Набрать мышцы", "Build muscle"), L("Средние повторения, больше подходов", "Medium reps, more sets"), $q.goal)
                option("strength", L("Стать сильнее", "Get stronger"), L("Тяжёлые базовые упражнения", "Heavy main lifts"), $q.goal)
                option("fat", L("Похудеть", "Lose fat"), L("Короткий отдых и кардио", "Short rest and cardio"), $q.goal)
                option("tone", L("Быть в форме", "Stay in shape"), L("Спокойный темп для здоровья", "Easy pace for health"), $q.goal)
            }
        case 1:
            question(L("Опыт и место", "Experience and place"), L("Новичку хватит меньшего объёма.", "A beginner needs less volume.")) {
                HStack(spacing: 9) { ForEach(TrainingProgram.levels, id: \.self) { l in pick(TrainingProgram.levelTitle(l), l == "beginner" ? "leaf.fill" : l == "advanced" ? "flame.fill" : "bolt.fill", q.level == l) { q.level = l } } }
                HStack(spacing: 9) {
                    pick(L("Зал", "Gym"), "dumbbell.fill", q.place == "gym") { q.place = "gym" }
                    pick(L("Дома", "Home"), "house.fill", q.place == "home") { q.place = "home" }
                }
            }
        case 2:
            question(L("В какие дни?", "Which days?"), L("Выбери от двух до шести. Лучше чередовать с отдыхом.", "Pick two to six. Leave rest days in between.")) {
                HStack(spacing: 7) {
                    ForEach(0..<7, id: \.self) { i in
                        let on = q.weekdays.contains(i)
                        Button {
                            Haptic.select()
                            Motion.run(Motion.bouncy) { if on { q.weekdays.removeAll { $0 == i } } else if q.weekdays.count < 6 { q.weekdays.append(i) } }
                        } label: {
                            Text(Names.weekdaysShort[i]).font(.subheadline.weight(.bold)).foregroundStyle(on ? Color.white : .primary).frame(maxWidth: .infinity).frame(height: 54)
                                .background(on ? AnyShapeStyle(Color.accent.gradient) : AnyShapeStyle(Color.card), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.press)
                    }
                }
                Text(countText(q.weekdays.count, "тренировка", "тренировки", "тренировок", "workout", "workouts") + L(" в неделю", " a week")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).contentTransition(.numericText())
            }
        case 3:
            question(L("Немного о тебе", "About you"), L("Для безопасного подбора упражнений. Остаётся только в приложении.", "To choose safe exercises. Stays in the app.")) {
                HStack(spacing: 9) {
                    pick(L("Мужской", "Male"), "figure.stand", q.sex == "m") { q.sex = "m" }
                    pick(L("Женский", "Female"), "figure.dress.line.vertical.figure", q.sex == "f") { q.sex = "f" }
                }
                Card {
                    VStack(spacing: 12) {
                        TextField(L("Имя, если хочешь", "Name, if you like"), text: $q.name).textContentType(.givenName).submitLabel(.done)
                        Divider()
                        NumberField(title: L("Возраст", "Age"), value: Binding(get: { Double(q.age) }, set: { q.age = Int($0) }), step: 1, range: 10...100, digits: 0)
                        NumberField(title: L("Вес", "Weight"), value: $q.weight, step: 1, range: 25...300, unit: L("кг", "kg"))
                        NumberField(title: L("Рост", "Height"), value: $q.height, step: 1, range: 100...230, unit: L("см", "cm"), digits: 0)
                    }
                }
            }
        default:
            question(L("Подходящие программы", "Programs for you"), L("Выбери одну — перед сохранением её можно поправить.", "Pick one. You can adjust it before saving.")) {
                ForEach(results) { p in Button { preview = p } label: { ProgramCard(program: p, best: p.id == best) }.buttonStyle(.press) }
            }
        }
    }

    private func question<C: View>(_ title: String, _ text: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title2.weight(.bold))
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func option(_ id: String, _ title: String, _ note: String, _ value: Binding<String>) -> some View {
        let on = value.wrappedValue == id
        return Button {
            Haptic.select()
            Motion.run(Motion.snappy) { value.wrappedValue = id }
        } label: {
            HStack(spacing: 13) {
                IconBadge(icon: "sf:" + TrainingProgram.goalIcon(id), color: TrainingProgram.goalColor(id), size: 46)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); Text(note).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                CheckCircle(done: on, size: 25)
            }
            .padding(13)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Color.accent : .line, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.press)
    }

    private func pick(_ title: String, _ icon: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptic.select(); Motion.run(Motion.snappy) { action() } } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(on ? Color.white : .accent)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(on ? Color.white : .primary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(on ? AnyShapeStyle(Color.accent.gradient) : AnyShapeStyle(Color.card), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.press)
    }
}
