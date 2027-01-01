import SwiftUI

struct TrainingScreen: View {
    enum Mode: String, CaseIterable, Identifiable {
        case day, calendar, programs, library
        var id: String { rawValue }
        var title: String {
            switch self {
            case .day: return L("День", "Day")
            case .calendar: return L("Календарь", "Calendar")
            case .programs: return L("Программы", "Programs")
            case .library: return L("Упражнения", "Exercises")
            }
        }
        var icon: String {
            switch self {
            case .day: return "dumbbell.fill"
            case .calendar: return "calendar"
            case .programs: return "list.bullet.clipboard.fill"
            case .library: return "books.vertical.fill"
            }
        }
    }

    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var router = Router.shared
    @State private var mode: Mode = .day

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Segments(items: Mode.allCases, selection: $mode, title: { $0.title }, icon: { $0.icon }).padding(.horizontal).padding(.vertical, 6)
                Group {
                    switch mode {
                    case .day: WorkoutDayView()
                    case .calendar: TrainingCalendar { day in router.trainingDay = day; Motion.run { mode = .day } }
                    case .programs: ProgramsView()
                    case .library: ExerciseLibraryView()
                    }
                }
                .id(mode)
                .transition(Motion.swap)
            }
            .page(L("Тренировка", "Training"), inline: true)
            .toolbar { SettingsButton() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tabTapped)) { note in
            guard note.object as? String == TabID.training.rawValue else { return }
            Motion.run { mode = .day; router.trainingDay = store.today }
        }
        .onChange(of: prefs.keepAwake && store.training && router.tab == .training, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
    }
}

// MARK: Day

struct WorkoutDayView: View {
    enum DaySheet: Identifiable {
        case add, edit, swap, program, detail(String), replace(String), plates(Double)
        var id: String {
            switch self {
            case .add: return "add"
            case .edit: return "edit"
            case .swap: return "swap"
            case .program: return "program"
            case .detail(let x): return "d" + x
            case .replace(let x): return "r" + x
            case .plates: return "plates"
            }
        }
    }

    private struct Block: Identifiable {
        var id: String
        var items: [PlanExercise]
        var together: Bool
    }

    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var router = Router.shared
    @State private var open: String?
    @State private var sheet: DaySheet?
    @State private var noting: String?
    @State private var note = ""
    @State private var resetting = false

    private var day: Day { router.trainingDay }

    var body: some View {
        let list = store.exercises(day)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 13) {
                    if prefs.weekStrip { strip }
                    VStack(spacing: 13) {
                        WorkoutHeader(day: day, list: list, swap: { sheet = .swap })
                        if list.isEmpty { rest } else {
                            if prefs.muscleSummary { MuscleSummary(day: day, list: list) }
                            if prefs.dayNotes { notes }
                            ForEach(blocks(list)) { block in
                                if block.together { group(block, list) } else { ForEach(block.items, id: \.exId) { card($0, list) } }
                            }
                            bottom(list)
                        }
                    }
                    // The sets of an open card scroll sideways themselves.
                    .swipeDays($router.trainingDay, on: open == nil)
                    Color.clear.frame(height: TabBar.height + 24)
                }
                .padding(.horizontal)
                .animation(Motion.spring, value: list.map(\.exId))
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: open) { _, new in
                guard let new else { return }
                Motion.run(Motion.soft) { proxy.scrollTo(new, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            }
        }
        .keyboardDone()
        .toolbar { ToolbarItem(placement: .topBarLeading) { menu(list) } }
        .onChange(of: day) { _, _ in open = nil }
        .sheet(item: $sheet) { content($0) }
        .alert(L("Заметка к упражнению", "Exercise note"), isPresented: Binding(get: { noting != nil }, set: { if !$0 { noting = nil } })) {
            TextField(L("Например: сиденье на 4", "For example: seat at 4"), text: $note)
            Button(L("Сохранить", "Save")) { saveNote() }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        }
        .confirmationDialog(L("Очистить этот день? Отметки, подходы и замены пропадут.", "Clear this day? Ticks, sets and changes will be lost."), isPresented: $resetting, titleVisibility: .visible) {
            Button(L("Очистить", "Clear"), role: .destructive) { Motion.run { store.resetDay(day) } }
        }
    }

    private var strip: some View {
        WeekStrip(day: $router.trainingDay, progress: { d in
            if store.visits.contains(d) { return 1 }
            guard store.isTraining(d) else { return nil }
            let p = store.workoutProgress(d)
            return p.total == 0 ? 0 : Double(p.done) / Double(p.total)
        }, marked: { store.visits.contains($0) })
    }

    // MARK: Cards

    private func blocks(_ list: [PlanExercise]) -> [Block] {
        var out: [Block] = [], used = Set<String>()
        for e in list {
            if used.contains(e.exId) { continue }
            if let ids = store.superset(of: e.exId, day) {
                let items = list.filter { ids.contains($0.exId) }
                if items.count > 1 {
                    used.formUnion(items.map(\.exId))
                    out.append(Block(id: "s" + e.exId, items: items, together: true))
                    continue
                }
            }
            used.insert(e.exId)
            out.append(Block(id: e.exId, items: [e], together: false))
        }
        return out
    }

    private func group(_ block: Block, _ list: [PlanExercise]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "link").font(.caption.weight(.bold))
                Text(block.items.count > 2 ? L("Круг: отдых после последнего", "Circuit: rest after the last one") : L("Суперсет: без отдыха между ними", "Superset: no rest in between")).font(.caption.weight(.semibold))
                Spacer()
                Button(L("Разделить", "Split")) { Motion.run { store.setSuperset([block.items[0].exId], day); unlink(block.items) } }.font(.caption.weight(.semibold))
            }
            .foregroundStyle(.accent)
            .padding(.horizontal, 4)
            ForEach(block.items, id: \.exId) { card($0, list) }
        }
        .padding(9)
        .background(Color.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: CGFloat(prefs.corners) + 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CGFloat(prefs.corners) + 7, style: .continuous).strokeBorder(Color.accent.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }

    private func unlink(_ items: [PlanExercise]) { for e in items { store.setSuperset([e.exId], day) } }

    private func card(_ e: PlanExercise, _ list: [PlanExercise]) -> some View {
        ExerciseCard(e: e, day: day, open: open == e.exId, canLink: list.last?.exId != e.exId,
                     toggle: { Motion.run { open = open == e.exId ? nil : e.exId } }, act: { act($0, e, list) }, checked: { checked(e, $0) })
            .id(e.exId)
            .transition(Motion.pop)
    }

    private func act(_ a: CardAction, _ e: PlanExercise, _ list: [PlanExercise]) {
        switch a {
        case .detail: sheet = .detail(e.exId)
        case .replace: sheet = .replace(e.exId)
        case .remove:
            Motion.run { store.removeExercise(e.exId, day) }
            let (id, d) = (e.exId, day)
            Snack.shared.show(L("Упражнение убрано из этого дня", "Exercise removed from this day"), icon: "trash.fill") { store.addExercise(id, d) }
        case .note:
            note = store.sessions[day]?.notes[e.exId] ?? ""
            noting = e.exId
        case .linkNext:
            guard let i = list.firstIndex(where: { $0.exId == e.exId }), i + 1 < list.count else { return }
            let next = list[i + 1].exId
            let others = store.superset(of: next, day) ?? [next]
            Motion.run { store.setSuperset([e.exId] + others, day) }
        case .unlink:
            let rest = (store.superset(of: e.exId, day) ?? []).filter { $0 != e.exId }
            Motion.run { store.setSuperset([e.exId], day); store.setSuperset(rest, day) }
        case .plates(let w): sheet = .plates(w)
        }
    }

    /// After a set: rest timer, then the next exercise of the superset or of the plan.
    private func checked(_ e: PlanExercise, _ s: SetEntry) {
        let list = store.exercises(day)
        let finished = store.isComplete(e, day)
        let partners = list.filter { x in store.superset(of: e.exId, day)?.contains(x.exId) ?? false }
        let next = list.first { !store.isComplete($0, day) }
        if partners.count > 1 {
            let round = store.doneSets(e.exId, day)
            if let other = partners.first(where: { $0.exId != e.exId && store.doneSets($0.exId, day) < round && !store.isComplete($0, day) }) {
                Motion.run { open = other.exId }
                return
            }
        }
        if day == store.today && prefs.restAuto, let next {
            let upcoming = finished ? next : e
            RestTimer.shared.run(store.rest(after: e, warm: s.kind == .warm), label: store.library[upcoming.exId]?.title ?? "")
        }
        if partners.count > 1, let first = partners.first(where: { !store.isComplete($0, day) }) {
            Motion.run { open = first.exId }
        } else if finished {
            Motion.run(Motion.soft) { open = next?.exId }
        }
    }

    private func saveNote() {
        guard let id = noting else { return }
        var info = store.sessions[day] ?? SessionInfo()
        info.notes[id] = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : note
        store.setSession(day, info)
    }

    // MARK: Around the list

    @ViewBuilder
    private var notes: some View {
        let list = store.actual(day).noteList
        if !list.isEmpty {
            Card(padding: 13) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(list, id: \.self) { line in
                        Label(line, systemImage: "lightbulb.fill").labelStyle(TightLabel()).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var rest: some View {
        VStack(spacing: 11) {
            EmptyState(icon: "bed.double.fill", title: L("День отдыха", "Rest day"), text: L("Мышцы растут, пока отдыхают. Если всё же тренируешься — выбери день программы или собери тренировку сам.", "Muscles grow while they rest. If you train anyway, pick a day of the program or build your own."))
            HStack(spacing: 10) {
                Button(L("День программы", "Program day")) { sheet = .swap }.buttonStyle(MainButton(filled: false))
                Button(L("Собрать самому", "Build my own")) { sheet = .add }.buttonStyle(MainButton())
            }
        }
    }

    private func bottom(_ list: [PlanExercise]) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { sheet = .add } label: { Label(L("Упражнение", "Exercise"), systemImage: "plus") }.buttonStyle(MainButton(filled: false))
                Button { sheet = .edit } label: { Label(L("Порядок", "Order"), systemImage: "arrow.up.arrow.down") }.buttonStyle(MainButton(filled: false))
            }
            if store.training && day == store.today {
                Button { store.finishWorkout(day) } label: { Label(L("Завершить тренировку", "Finish the workout"), systemImage: "flag.checkered") }.buttonStyle(MainButton(color: .good))
            } else if store.sessions[day]?.end != nil || store.workoutProgress(day).done > 0 {
                Button { router.finishedDay = day } label: { Label(L("Итоги тренировки", "Workout summary"), systemImage: "chart.bar.fill") }.buttonStyle(MainButton(color: .good, filled: false))
            }
        }
        .padding(.top, 4)
    }

    private func menu(_ list: [PlanExercise]) -> some View {
        Menu {
            Button(L("Что было на самом деле", "What I really trained"), systemImage: "arrow.left.arrow.right") { sheet = .swap }
            Button(L("Добавить упражнение", "Add an exercise"), systemImage: "plus") { sheet = .add }
            if store.active != nil { Button(L("Изменить день в программе", "Edit this day of the program"), systemImage: "pencil") { sheet = .program } }
            if !list.isEmpty { Button(L("Порядок и суперсеты", "Order and supersets"), systemImage: "arrow.up.arrow.down") { sheet = .edit } }
            Button(store.visits.contains(day) ? L("Не был в зале", "I was not there") : L("Отметить посещение", "Mark the visit"), systemImage: "checkmark.seal") { Motion.run { store.toggleVisit(day) } }
            if !list.isEmpty { ShareLink(item: planText(list)) { Label(L("Поделиться планом", "Share the plan"), systemImage: "square.and.arrow.up") } }
            if day != store.today { Button(L("К сегодняшнему дню", "Back to today"), systemImage: "arrow.uturn.backward") { Motion.run { router.trainingDay = store.today } } }
            Divider()
            Button(L("Очистить день", "Clear the day"), systemImage: "trash", role: .destructive) { resetting = true }
        } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel(L("Действия с днём", "Day actions"))
    }

    private func planText(_ list: [PlanExercise]) -> String {
        var out = ["\(store.workoutTitle(day)) — \(Names.dayMonth(day, today: store.today))"]
        for (i, e) in list.enumerated() {
            let sets = (store.sets[day]?[e.exId] ?? []).filter { $0.done && $0.kind != .warm }
            let done = sets.map { $0.weight > 0 ? "\(Fmt.num($0.weight))×\($0.reps)" : "\($0.reps)" }.joined(separator: ", ")
            out.append("\(i + 1). \(store.library[e.exId]?.title ?? e.exId): \(done.isEmpty ? "\(e.sets) × \(e.repsText)" : done)")
        }
        return out.joined(separator: "\n")
    }

    @ViewBuilder
    private func content(_ s: DaySheet) -> some View {
        switch s {
        case .add:
            ExercisePicker(title: L("Добавить упражнения", "Add exercises"), hidden: Set(store.exercises(day).map(\.exId))) { ids in Motion.run { for id in ids { store.addExercise(id, day) } } }
        case .edit: DayOrder(day: day)
        case .swap: SwapDay(day: day)
        case .program:
            if let program = store.active {
                let plan = store.actual(day)
                ActiveDayEditor(program: program, index: plan.isRest ? day.weekday : plan.index)
            }
        case .detail(let id): NavigationStack { ExerciseDetail(id: id).toolbar { CloseButton() } }.sheetStyle()
        case .replace(let id):
            ExercisePicker(title: L("Чем заменить", "Replace with"), multiple: false, group: store.library[id]?.group ?? "", hidden: Set(store.exercises(day).map(\.exId))) { ids in
                if let new = ids.first { Motion.run { store.replaceExercise(id, with: new, day) } }
            }
        case .plates(let w):
            ScrollView { PlateCalculator(total: w).padding(20).padding(.top, 14) }.keyboardDone().sheetStyle([.medium, .large])
        }
    }
}

/// Focus of the day, progress and the session clock.
struct WorkoutHeader: View {
    var day: Day
    var list: [PlanExercise]
    var swap: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let p = store.workoutProgress(day)
        let swapped = (store.logs[day]?.day ?? -1) != -1
        Card {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Names.relative(day, today: store.today)), \(Names.dayMonth(day, today: store.today))").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        Text(store.workoutTitle(day)).font(.title2.weight(.bold)).contentTransition(.opacity)
                        if swapped {
                            Button(action: swap) { Label(L("Вместо: \(store.planned(day).isRest ? "отдых" : store.planned(day).focusTitle)", "Instead of: \(store.planned(day).isRest ? "rest" : store.planned(day).focusTitle)"), systemImage: "arrow.left.arrow.right").labelStyle(TightLabel()).font(.caption) }
                        } else if let a = store.active { Text(a.title).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    if p.total > 0 {
                        ZStack {
                            Ring(value: Double(p.done) / Double(p.total), color: p.done == p.total ? .good : .accent, width: 7)
                            Rolling(text: "\(p.done)/\(p.total)", value: Double(p.done)).font(.subheadline.weight(.bold))
                        }
                        .frame(width: 66, height: 66)
                    } else if store.visits.contains(day) {
                        Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(Color.good)
                    }
                }
                if !list.isEmpty {
                    HStack(spacing: 14) {
                        fact("list.bullet", countText(list.count, "упражнение", "упражнения", "упражнений", "exercise", "exercises"))
                        fact("square.stack.3d.up", countText(list.reduce(0) { $0 + $1.sets }, "подход", "подхода", "подходов", "set", "sets"))
                        fact("clock", "≈ " + Fmt.duration(minutes: store.minutes(list)))
                    }
                    session
                }
            }
        }
    }

    private func fact(_ icon: String, _ text: String) -> some View { Label(text, systemImage: icon).labelStyle(TightLabel()).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }

    @ViewBuilder
    private var session: some View {
        let info = store.sessions[day] ?? SessionInfo()
        if day == store.today, let start = info.start, info.end == nil {
            HStack(spacing: 12) {
                Circle().fill(Color.bad).frame(width: 8, height: 8).phaseAnimator([1.0, 0.25]) { v, o in v.opacity(Motion.on ? o : 1) } animation: { _ in .easeInOut(duration: 0.8) }
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    Text(Fmt.timer(max(0, Int(t.date.timeIntervalSince1970 - start)))).font(.title3.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                }
                Spacer()
                let v = store.volume(day)
                if v > 0 { Text(L("\(Fmt.whole(v)) кг поднято", "\(Fmt.whole(v)) kg lifted")).font(.caption).foregroundStyle(.secondary).contentTransition(.numericText()) }
            }
        } else if day == store.today && info.end == nil {
            Button { Motion.run { store.startWorkout(day) } } label: { Label(L("Начать тренировку", "Start the workout"), systemImage: "play.fill") }.buttonStyle(MainButton())
        } else if let m = info.minutes {
            HStack(spacing: 14) {
                fact("stopwatch.fill", Fmt.duration(minutes: m))
                let v = store.volume(day)
                if v > 0 { fact("scalemass.fill", L("\(Fmt.whole(v)) кг", "\(Fmt.whole(v)) kg")) }
                Spacer()
                if day == store.today { Button(L("Продолжить", "Resume")) { Motion.run { store.startWorkout(day) } }.font(.caption.weight(.semibold)) }
            }
        }
    }
}

/// Planned and done sets of every muscle group.
struct MuscleSummary: View {
    var day: Day
    var list: [PlanExercise]
    @Environment(Store.self) private var store
    @State private var open = false

    var body: some View {
        let plan = store.muscleSets(list)
        let done = Dictionary(store.muscleSets(list, done: day).map { ($0.group, $0.sets) }, uniquingKeysWith: { a, _ in a })
        let top = plan.first?.sets ?? 1
        Card(padding: 13) {
            VStack(alignment: .leading, spacing: 10) {
                Button { Haptic.select(); Motion.run { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        ForEach(plan.prefix(open ? 0 : 4), id: \.group) { m in
                            HStack(spacing: 4) {
                                Circle().fill(Color(hex: Muscles.color(m.group))).frame(width: 7, height: 7)
                                Text(Muscles.groupTitle(m.group)).font(.caption.weight(.medium)).lineLimit(1)
                            }
                        }
                        if open { Text(L("Нагрузка на мышцы, подходы", "Muscle load, sets")).font(.subheadline.weight(.semibold)) }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary).rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open {
                    ForEach(plan, id: \.group) { m in
                        let color = Color(hex: Muscles.color(m.group)), n = done[m.group] ?? 0
                        VStack(spacing: 4) {
                            HStack {
                                Text(Muscles.groupTitle(m.group)).font(.caption.weight(.medium))
                                Spacer()
                                Text(L("\(Fmt.num(n)) из \(Fmt.num(m.sets))", "\(Fmt.num(n)) of \(Fmt.num(m.sets))")).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(color.opacity(0.22)).frame(width: geo.size.width * m.sets / top)
                                    Capsule().fill(color.gradient).frame(width: geo.size.width * min(n, m.sets) / top)
                                }
                            }
                            .frame(height: 7)
                        }
                    }
                }
            }
        }
    }
}

// MARK: Changing the day

/// Order, supersets and removing.
struct DayOrder: View {
    var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []

    var body: some View {
        let list = store.exercises(day)
        NavigationStack {
            List {
                Section {
                    ForEach(list, id: \.exId) { e in
                        let on = picked.contains(e.exId), ex = store.library[e.exId]
                        Button { Haptic.select(); Motion.run(Motion.snappy) { if picked.remove(e.exId) == nil { picked.insert(e.exId) } } } label: {
                            HStack(spacing: 11) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.accent : .secondary).font(.title3).contentTransition(.symbolEffect(.replace))
                                IconBadge(icon: ex?.iconId ?? "sf:dumbbell.fill", color: ex?.iconColor ?? "", size: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ex?.title ?? e.exId).font(.subheadline.weight(.medium)).lineLimit(2)
                                    if store.superset(of: e.exId, day) != nil { Label(L("суперсет", "superset"), systemImage: "link").labelStyle(TightLabel()).font(.caption2).foregroundStyle(.accent) }
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .onMove { from, to in
                        var ids = list.map(\.exId)
                        ids.move(fromOffsets: from, toOffset: to)
                        store.setExerciseOrder(ids, day)
                    }
                    .onDelete { set in for i in set { store.removeExercise(list[i].exId, day) } }
                } footer: { Text(L("Тяни за полоски, чтобы поменять порядок. Отметь два и больше упражнений, чтобы делать их подряд без отдыха.", "Drag to reorder. Select two or more exercises to do them back to back.")) }
                .rowBackground()
            }
            .environment(\.editMode, .constant(.active))
            .page(L("Порядок и суперсеты", "Order and supersets"), inline: true)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L("Готово", "Done")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if picked.count > 1 {
                    HStack(spacing: 10) {
                        Button(L("В суперсет", "Make a superset")) { link(list) }.buttonStyle(MainButton())
                        Button(L("Разделить", "Split")) { Motion.run { for id in picked { store.setSuperset([id], day) }; picked = [] } }.buttonStyle(MainButton(filled: false))
                    }
                    .padding()
                    .transition(Motion.up)
                }
            }
        }
        .sheetStyle()
    }

    /// Exercises of a superset stand next to each other.
    private func link(_ list: [PlanExercise]) {
        let ids = list.map(\.exId), chosen = ids.filter(picked.contains)
        guard let first = ids.firstIndex(where: picked.contains) else { return }
        var order = ids.filter { !picked.contains($0) }
        order.insert(contentsOf: chosen, at: min(first, order.count))
        Motion.run {
            store.setExerciseOrder(order, day)
            store.setSuperset(chosen, day)
            picked = []
        }
        Haptic.success()
    }
}

/// Another day of the program was trained, or none.
struct SwapDay: View {
    var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let current = store.logs[day]?.day ?? -1
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Text(L("Перепутал дни или пришёл в другой? Выбери, что тренировал на самом деле. Программа не изменится.", "Trained something else that day? Pick what it really was. The program stays the same.")).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(store.active?.trainingDays ?? []) { d in
                        let on = current == d.index || current == -1 && day.weekday == d.index
                        Button {
                            Motion.run { store.swapDay(day, to: d.index) }
                            dismiss()
                        } label: {
                            Card(padding: 13) {
                                HStack(spacing: 12) {
                                    Text(Names.weekdaysShort[d.index]).font(.subheadline.weight(.bold)).foregroundStyle(.accent).frame(width: 38, height: 38).background(Color.accent.opacity(0.14), in: Circle())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(d.focusTitle).font(.subheadline.weight(.semibold))
                                        Text(d.exercises.prefix(3).compactMap { store.library[$0.exId]?.title }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(.accent) }
                                }
                            }
                        }
                        .buttonStyle(.press)
                    }
                    if !store.planned(day).isRest {
                        Button {
                            Motion.run { store.swapDay(day, to: WorkoutLog.rest) }
                            dismiss()
                        } label: {
                            Card(padding: 13) {
                                HStack(spacing: 12) {
                                    Image(systemName: "bed.double.fill").font(.subheadline).foregroundStyle(.accent).frame(width: 38, height: 38).background(Color.accent.opacity(0.14), in: Circle())
                                    Text(L("Отдых", "Rest")).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    if current == WorkoutLog.rest { Image(systemName: "checkmark.circle.fill").foregroundStyle(.accent) }
                                }
                            }
                        }
                        .buttonStyle(.press)
                    }
                    if current != -1 { Button(L("Вернуть день по плану", "Back to the planned day")) { Motion.run { store.swapDay(day, to: nil) }; dismiss() }.buttonStyle(MainButton(filled: false)) }
                }
                .padding()
            }
            .page(L("Что было на самом деле", "What I really trained"), inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle([.medium, .large])
    }
}

// MARK: Calendar

struct TrainingCalendar: View {
    var open: (Day) -> Void
    @Environment(Store.self) private var store
    @State private var month = Day.today.monthStart

    var body: some View {
        let from = month.monthStart, to = from + (from.daysInMonth - 1)
        let visits = store.visits.filter { $0 >= from && $0 <= to }
        let minutes = visits.reduce(0) { $0 + (store.sessions[$1]?.minutes ?? 0) }
        let volume = visits.reduce(0.0) { $0 + store.volume($1) }
        ScrollView {
            VStack(spacing: 14) {
                Card { MonthView(month: $month, tap: open) { cell($0) } }.staggered(0)
                Tiles {
                    StatTile(title: L("Тренировок", "Workouts"), value: "\(visits.count)", icon: "flame.fill", color: .warn, note: planned(from, to))
                    StatTile(title: L("Время", "Time"), value: minutes > 0 ? Fmt.duration(minutes: minutes) : "—", icon: "clock.fill")
                    StatTile(title: L("Поднято", "Lifted"), value: volume > 0 ? L("\(Fmt.num(volume / 1000)) т", "\(Fmt.num(volume / 1000)) t") : "—", icon: "scalemass.fill", color: .good)
                }
                .staggered(1)
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L("Год", "Year"), icon: "square.grid.3x3.fill") { Text(countText(year, "тренировка", "тренировки", "тренировок", "workout", "workouts")).font(.caption).foregroundStyle(.secondary) }
                        HeatMap(from: store.today - 364, to: store.today, value: { d in
                            guard store.visits.contains(d) else { return nil }
                            let v = store.volume(d)
                            return v > 0 ? 0.45 + min(0.55, v / 14000) : 0.6
                        }, tap: open)
                    }
                }
                .staggered(2)
                history.staggered(3)
                Color.clear.frame(height: TabBar.height + 24)
            }
            .padding(.horizontal)
            .padding(.top, 6)
        }
    }

    private var year: Int { VisitStats.count(store.visits, from: store.today - 364, to: store.today) }

    private func planned(_ from: Day, _ to: Day) -> String {
        guard let p = store.active else { return "" }
        let n = (0..<from.daysInMonth).filter { !p.days[(from + $0).weekday].isRest }.count
        return L("по плану \(n)", "planned \(n)")
    }

    private func cell(_ d: Day) -> some View {
        let visited = store.visits.contains(d), today = store.today
        let training = store.isTraining(d)
        return VStack(spacing: 2) {
            Text("\(d.dayOfMonth)").font(.subheadline.weight(visited || d == today ? .bold : .regular)).monospacedDigit().foregroundStyle(visited ? Color.white : .primary)
            Circle().fill(visited ? Color.white.opacity(0.8) : training ? Color.accent.opacity(d < today ? 0.3 : 0.9) : .clear).frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 42)
        .background(visited ? AnyShapeStyle(Color.accent.gradient) : AnyShapeStyle(Color.raised.opacity(training ? 0.8 : 0.35)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { if d == today { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.6), lineWidth: 1.5) } }
    }

    @ViewBuilder
    private var history: some View {
        let last = Array(store.visits.sorted(by: >).prefix(12))
        if !last.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(L("Последние тренировки", "Recent workouts"), icon: "clock.arrow.circlepath")
                ForEach(last) { d in
                    Button { open(d) } label: {
                        Card(padding: 12) {
                            HStack(spacing: 12) {
                                VStack(spacing: 0) {
                                    Text("\(d.dayOfMonth)").font(.headline).monospacedDigit()
                                    Text(Names.monthsShort[d.month - 1]).font(.caption2).foregroundStyle(.secondary)
                                }
                                .frame(width: 42)
                                VStack(alignment: .leading, spacing: 2) {
                                    let plan = store.actual(d)
                                    Text(plan.isRest ? L("Своя тренировка", "My workout") : plan.focusTitle).font(.subheadline.weight(.semibold))
                                    Text(facts(d)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if let f = store.sessions[d]?.feel, f > 0 { Text(MoodCard.faces[f - 1]) }
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .buttonStyle(.press)
                }
            }
        }
    }

    private func facts(_ d: Day) -> String {
        var out: [String] = []
        if let n = store.logs[d]?.done.count, n > 0 { out.append(countText(n, "упражнение", "упражнения", "упражнений", "exercise", "exercises")) }
        if let m = store.sessions[d]?.minutes { out.append(Fmt.duration(minutes: m)) }
        let v = store.volume(d)
        if v > 0 { out.append(L("\(Fmt.whole(v)) кг", "\(Fmt.whole(v)) kg")) }
        return out.isEmpty ? L("отмечено посещение", "visit marked") : out.joined(separator: " · ")
    }
}

// MARK: Summary

struct WorkoutSummary: View {
    var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var shot: UIImage?

    var body: some View {
        let list = store.exercises(day).filter { store.doneSets($0.exId, day) > 0 }
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    hero.staggered(0)
                    tiles(list).staggered(1)
                    records(list).staggered(2)
                    feel.staggered(3)
                    if !list.isEmpty { muscles(list).staggered(4) }
                    exercises(list).staggered(5)
                }
                .padding()
            }
            .page(L("Итоги", "Summary"), tint: .good, inline: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let shot { ShareLink(item: Image(uiImage: shot), preview: SharePreview(L("Тренировка", "Workout"), image: Image(uiImage: shot))) { Image(systemName: "square.and.arrow.up") } }
                }
                ToolbarItem(placement: .confirmationAction) { Button(L("Готово", "Done")) { save(); dismiss() } }
            }
            .keyboardDone()
        }
        .sheetStyle()
        .onAppear {
            note = store.sessions[day]?.note ?? ""
            render(list)
        }
        .onDisappear { save() }
    }

    private func save() {
        var info = store.sessions[day] ?? SessionInfo()
        guard info.note != note else { return }
        info.note = note
        store.setSession(day, info)
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 54, weight: .semibold)).foregroundStyle(Color.good.gradient).symbolEffect(.bounce, options: .nonRepeating, value: day)
            Text(store.workoutProgress(day).done == store.workoutProgress(day).total ? L("Тренировка выполнена", "Workout complete") : L("Хорошая работа", "Good work")).font(.title2.weight(.bold))
            Text("\(store.workoutTitle(day)) · \(Names.dayMonth(day, today: store.today))").font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    /// The same program day before this one.
    private var before: Day? {
        let index = store.logs[day].map { $0.day >= 0 ? $0.day : day.weekday } ?? day.weekday
        return store.logs.keys.filter { d in
            guard d < day, let l = store.logs[d], !l.done.isEmpty else { return false }
            return (l.day >= 0 ? l.day : d.weekday) == index && store.volume(d) > 0
        }.max()
    }

    private func tiles(_ list: [PlanExercise]) -> some View {
        let v = store.volume(day), old = before.map { store.volume($0) } ?? 0
        let sets = list.reduce(0) { $0 + store.doneSets($1.exId, day) }
        let change = old > 0 && v > 0 ? "\(Fmt.signed((v / old - 1) * 100, 0))% " + L("к прошлой", "vs last") : ""
        return VStack(spacing: 10) {
            Tiles {
                StatTile(title: L("Длительность", "Duration"), value: store.sessions[day]?.minutes.map { Fmt.duration(minutes: $0) } ?? "—", icon: "clock.fill")
                StatTile(title: L("Поднято", "Lifted"), value: v > 0 ? L("\(Fmt.whole(v)) кг", "\(Fmt.whole(v)) kg") : "—", icon: "scalemass.fill", color: .good, note: change)
            }
            Tiles {
                StatTile(title: L("Упражнения", "Exercises"), value: "\(list.count)", icon: "list.bullet", color: .warn)
                StatTile(title: L("Подходы", "Sets"), value: "\(sets)", icon: "square.stack.3d.up.fill", color: Color(hex: "#BF5AF2"))
            }
        }
    }

    private struct Best: Identifiable { var id: String; var title: String; var value: Double; var gain: Double }

    private func newRecords(_ list: [PlanExercise]) -> [Best] {
        list.compactMap { e in
            let all = store.records(e.exId)
            let now = all.filter { $0.day == day }.map(\.oneRepMax).max() ?? 0
            let old = all.filter { $0.day < day }.map(\.oneRepMax).max() ?? 0
            guard now > old * 1.001, old > 0 else { return nil }
            return Best(id: e.exId, title: store.library[e.exId]?.title ?? e.exId, value: now, gain: now - old)
        }
    }

    @ViewBuilder
    private func records(_ list: [PlanExercise]) -> some View {
        let best = newRecords(list)
        if !best.isEmpty {
            Card(fill: Color.warn.opacity(0.13)) {
                VStack(alignment: .leading, spacing: 10) {
                    Label(countText(best.count, "новый рекорд", "новых рекорда", "новых рекордов", "new record", "new records"), systemImage: "trophy.fill").font(.headline).foregroundStyle(Color.warn)
                    ForEach(best) { r in
                        HStack {
                            Text(r.title).font(.subheadline).lineLimit(2)
                            Spacer()
                            Text("\(Fmt.num(r.value)) \(L("кг", "kg"))").font(.subheadline.weight(.bold)).monospacedDigit()
                            Text("+\(Fmt.num(r.gain))").font(.caption.weight(.semibold)).foregroundStyle(Color.good)
                        }
                    }
                }
            }
        }
    }

    private var feel: some View {
        let now = store.sessions[day]?.feel ?? 0
        return Card {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Как прошло?", "How did it go?")).font(.headline)
                HStack {
                    ForEach(1...5, id: \.self) { n in
                        Button {
                            Haptic.select()
                            var info = store.sessions[day] ?? SessionInfo()
                            info.feel = info.feel == n ? 0 : n
                            Motion.run(Motion.bouncy) { store.setSession(day, info) }
                        } label: { Text(MoodCard.faces[n - 1]).font(.system(size: now == n ? 36 : 28)).saturation(now == 0 || now == n ? 1 : 0.1).frame(maxWidth: .infinity).frame(height: 44) }
                            .buttonStyle(.press)
                    }
                }
                TextField(L("Заметка о тренировке", "Workout note"), text: $note, axis: .vertical).lineLimit(1...5).padding(11).background(Color.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func muscles(_ list: [PlanExercise]) -> some View {
        let load = store.muscleSets(list, done: day)
        let top = load.first?.sets ?? 1
        return Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(L("Мышцы", "Muscles"), icon: "figure.arms.open")
                ForEach(load, id: \.group) { m in
                    HStack(spacing: 10) {
                        Text(Muscles.groupTitle(m.group)).font(.caption).frame(width: 62, alignment: .leading)
                        Bar(value: m.sets / top, color: Color(hex: Muscles.color(m.group)))
                        Text(Fmt.num(m.sets)).font(.caption.weight(.semibold)).monospacedDigit().frame(width: 32, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func exercises(_ list: [PlanExercise]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                ForEach(list, id: \.exId) { e in
                    let sets = (store.sets[day]?[e.exId] ?? []).filter { $0.done && $0.kind != .warm }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.library[e.exId]?.title ?? e.exId).font(.subheadline.weight(.semibold))
                        Text(sets.isEmpty ? countText(store.doneSets(e.exId, day), "подход", "подхода", "подходов", "set", "sets") : sets.map { $0.weight > 0 ? "\(Fmt.num($0.weight))×\($0.reps)" : "\($0.reps)" }.joined(separator: "  "))
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }

    /// Picture for sharing.
    private func render(_ list: [PlanExercise]) {
        let v = store.volume(day)
        let view = VStack(alignment: .leading, spacing: 16) {
            HStack { Image(systemName: "dumbbell.fill"); Text("Project A") }.font(.headline).foregroundStyle(.accent)
            Text(store.workoutTitle(day)).font(.title.weight(.bold))
            Text(Names.dayMonth(day, today: store.today)).foregroundStyle(.secondary)
            HStack(spacing: 24) {
                if let m = store.sessions[day]?.minutes { VStack(alignment: .leading) { Text(Fmt.duration(minutes: m)).font(.title2.weight(.bold)); Text(L("время", "time")).font(.caption).foregroundStyle(.secondary) } }
                if v > 0 { VStack(alignment: .leading) { Text(L("\(Fmt.whole(v)) кг", "\(Fmt.whole(v)) kg")).font(.title2.weight(.bold)); Text(L("поднято", "lifted")).font(.caption).foregroundStyle(.secondary) } }
            }
            ForEach(list.prefix(9), id: \.exId) { e in Text("• " + (store.library[e.exId]?.title ?? e.exId)).font(.subheadline) }
        }
        .padding(28)
        .frame(width: 390, alignment: .leading)
        .background(Color.page)
        .environment(\.colorScheme, Theme.shared.light ? .light : .dark)
        let r = ImageRenderer(content: view)
        r.scale = 3
        shot = r.uiImage
    }
}
