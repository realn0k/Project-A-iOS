import SwiftUI

/// One task in a list: check mark, title, details, steps and quick buttons.
struct TaskRow: View {
    var task: TaskItem
    var day: Day
    var selecting = false
    var picked = false
    var showDate = false
    var open: () -> Void
    @Environment(Store.self) private var store
    @State private var expanded = false

    var body: some View {
        let done = store.book.isDone(task, day)
        let state = store.book.state(task.id, day)
        let color = Color(hex: task.color)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                check(done, state, color)
                Button(action: open) { label(done, state, color) }.buttonStyle(.plain)
                trailing(done, state, color)
            }
            if expanded && !task.subtasks.isEmpty { steps(state, color).padding(.leading, 40).padding(.top, 10).transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, Prefs.shared.compactTasks ? 9 : 13)
        .background {
            let shape = RoundedRectangle(cornerRadius: CGFloat(Prefs.shared.corners) - 2, style: .continuous)
            shape.fill(Color.card)
                .overlay(alignment: .leading) { if task.priority == .high && !done { Rectangle().fill(Color.bad.gradient).frame(width: 3) } }
                .clipShape(shape)
                .overlay(shape.strokeBorder(picked ? Color.accent : .line, lineWidth: picked ? 2 : 1))
        }
        .opacity(done || state.skip ? 0.62 : 1)
        .contentShape(Rectangle())
        .animation(Motion.spring, value: expanded)
        .animation(Motion.spring, value: done)
    }

    @ViewBuilder
    private func check(_ done: Bool, _ state: TaskState, _ color: Color) -> some View {
        if selecting {
            Image(systemName: picked ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(picked ? Color.accent : .secondary).contentTransition(.symbolEffect(.replace))
        } else {
            Button {
                switch task.kind {
                case .journal: Router.shared.sheet = .journal(day)
                case .meditation: Router.shared.sheet = .meditation
                case .manual: Motion.run { if state.skip { store.skipTask(task, day, false) } else { store.toggleTask(task, day) } }
                }
            } label: {
                CheckCircle(done: done, fraction: store.book.fraction(task, day), color: color, skipped: state.skip && !done).padding(4).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(-4)
            .accessibilityLabel(done ? L("Снять отметку", "Mark as not done") : L("Отметить выполненной", "Mark as done"))
        }
    }

    private func label(_ done: Bool, _ state: TaskState, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                IconView(icon: task.icon, size: 14, color: color)
                Text(task.title.isEmpty ? L("Без названия", "Untitled") : task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(done, color: .secondary)
                    .foregroundStyle(done ? .secondary : .primary)
                    .lineLimit(Prefs.shared.compactTasks ? 1 : 3)
                    .multilineTextAlignment(.leading)
                if task.priority != .none && !done {
                    Text(String(repeating: "!", count: task.priority.rawValue)).font(.subheadline.weight(.heavy)).foregroundStyle(task.priority == .high ? Color.bad : task.priority == .medium ? .warn : .accent)
                }
            }
            details(state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func details(_ state: TaskState) -> some View {
        let late = day == store.today && !store.book.isDone(task, day) && (task.time.map { $0 < Clock.minutes(of: Date()) } ?? false)
        let text = task.details()
        let list = store.list(task.list)
        let extra = showDate || state.skip || !text.isEmpty || list != nil || !task.tags.isEmpty || !task.note.isEmpty || task.carried > 0 || state.focus > 0
        if extra && !Prefs.shared.compactTasks || showDate || (Prefs.shared.compactTasks && task.time != nil) {
            HStack(spacing: 8) {
                if showDate { Text(Names.relative(task.from, today: store.today)) }
                if state.skip { Text(L("пропущено", "skipped")) }
                if !text.isEmpty { Text(text).foregroundStyle(late ? Color.warn : .secondary) }
                if let list { HStack(spacing: 3) { IconView(icon: list.icon, size: 10, color: Color(hex: list.color)); Text(list.name) } }
                if let tag = task.tags.first { Text("#\(tag)").foregroundStyle(Color.accent) }
                if !task.note.isEmpty { Image(systemName: "text.alignleft") }
                if task.carried > 0 { Label("\(task.carried)", systemImage: "arrow.uturn.right").foregroundStyle(task.carried > 3 ? Color.warn : .secondary) }
                if state.focus > 0 { Label(Fmt.duration(minutes: max(1, state.focus / 60)), systemImage: "scope") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(TightLabel())
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func trailing(_ done: Bool, _ state: TaskState, _ color: Color) -> some View {
        if !selecting {
            HStack(spacing: 8) {
                if !task.subtasks.isEmpty {
                    let n = task.subtasks.filter { state.subs.contains($0.id) }.count
                    Button {
                        Haptic.select()
                        expanded.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(n)/\(task.subtasks.count)").monospacedDigit()
                            Image(systemName: "chevron.down").font(.caption2.weight(.bold)).rotationEffect(.degrees(expanded ? 180 : 0))
                        }
                        .font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 6).background(Color.raised, in: Capsule())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(L("Пункты: \(n) из \(task.subtasks.count)", "Steps: \(n) of \(task.subtasks.count)"))
                }
                if task.counts {
                    Button { Motion.run { store.countTask(task, 1, day) } } label: {
                        HStack(spacing: 5) {
                            Rolling(text: "\(state.count)/\(task.goal)", value: Double(state.count))
                            Image(systemName: "plus").font(.caption2.weight(.heavy))
                        }
                        .font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 7).background(color.opacity(0.16), in: Capsule()).foregroundStyle(color)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(L("Добавить один", "Add one"))
                } else if task.length != nil && !done && day == store.today && task.subtasks.isEmpty {
                    Button { Router.shared.sheet = .focus(task.id) } label: {
                        Image(systemName: "play.fill").font(.caption.weight(.bold)).foregroundStyle(color).frame(width: 30, height: 30).background(color.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(L("Таймер фокуса", "Focus timer"))
                }
                if task.repeats { StreakBadge(task: task) }
            }
        }
    }

    private func steps(_ state: TaskState, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(task.subtasks) { s in
                let on = state.subs.contains(s.id)
                Button { Motion.run { store.toggleSubtask(s.id, of: task, day) } } label: {
                    HStack(spacing: 9) {
                        CheckCircle(done: on, color: color, size: 20)
                        Text(s.title).font(.subheadline).strikethrough(on).foregroundStyle(on ? .secondary : .primary).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Days in a row, shown from two on.
struct StreakBadge: View {
    var task: TaskItem
    @Environment(Store.self) private var store

    var body: some View {
        let n = store.book.streak(task.id, today: store.today).current
        if n > 1 {
            HStack(spacing: 2) {
                Image(systemName: "flame.fill").foregroundStyle(Color.warn.gradient)
                Text("\(n)").monospacedDigit().contentTransition(.numericText())
            }
            .font(.caption.weight(.bold))
            .accessibilityLabel(L("Серия \(n)", "Streak \(n)"))
        }
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}

/// Menu with everything that can be done with a task.
struct TaskMenu: View {
    var task: TaskItem
    var day: Day
    var edit: () -> Void
    var remove: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let done = store.book.isDone(task, day)
        let skipped = store.book.state(task.id, day).skip
        if task.kind == .manual {
            Button(done ? L("Снять отметку", "Mark as not done") : L("Выполнено", "Done"), systemImage: done ? "arrow.uturn.backward" : "checkmark.circle") { Motion.run { store.toggleTask(task, day) } }
        }
        if !done {
            Button(skipped ? L("Вернуть", "Bring back") : L("Пропустить", "Skip"), systemImage: "forward") { Motion.run { store.skipTask(task, day, !skipped) } }
            Menu(L("Перенести", "Move"), systemImage: "arrow.right.circle") {
                if day != store.today { Button(L("На сегодня", "To today"), systemImage: "sun.max") { move(store.today) } }
                Button(L("На завтра", "To tomorrow"), systemImage: "sunrise") { move(store.today + 1) }
                Button(L("На послезавтра", "In two days"), systemImage: "calendar") { move(store.today + 2) }
                Button(L("На субботу", "To Saturday"), systemImage: "sofa") { move(store.today + (5 - store.today.weekday + 6) % 7 + 1) }
                Button(L("На понедельник", "To Monday"), systemImage: "briefcase") { move(store.today.weekStart + 7) }
                Button(L("Через неделю", "In a week"), systemImage: "calendar.badge.plus") { move(day + 7) }
            }
        }
        if task.kind == .manual { Button(L("Фокус на задаче", "Focus on it"), systemImage: "scope") { Router.shared.sheet = .focus(task.id) } }
        Divider()
        Menu(L("Приоритет", "Priority"), systemImage: "exclamationmark.circle") {
            ForEach(TaskPriority.allCases.reversed(), id: \.self) { p in
                Button { Motion.run { store.setPriority([task], p) } } label: { if task.priority == p { Label(p.title, systemImage: "checkmark") } else { Text(p.title) } }
            }
        }
        if !store.book.lists.isEmpty {
            Menu(L("Список", "List"), systemImage: "folder") {
                Button(L("Без списка", "No list")) { store.setList([task], nil) }
                ForEach(store.book.lists) { l in Button { store.setList([task], l.id) } label: { if task.list == l.id { Label(l.name, systemImage: "checkmark") } else { Text(l.name) } } }
            }
        }
        Button(L("Изменить", "Edit"), systemImage: "pencil", action: edit)
        Button(L("Дублировать", "Duplicate"), systemImage: "plus.square.on.square") { store.duplicateTask(task, on: day) }
        Button(L("В шаблоны", "Save as template"), systemImage: "doc.badge.plus") { store.saveTemplate(task) }
        Divider()
        Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive, action: remove)
    }

    private func move(_ target: Day) { Motion.run { store.moveTask(task, from: day, to: target) } }
}

/// Asks how to delete a repeating task; a one-off one goes at once, with a way back.
struct TaskDeletion: ViewModifier {
    @Binding var task: TaskItem?
    var day: Day
    var after: () -> Void = {}
    @Environment(Store.self) private var store

    func body(content: Content) -> some View {
        content.confirmationDialog(task?.title ?? "", isPresented: Binding(get: { task != nil }, set: { if !$0 { task = nil } }), titleVisibility: .visible, presenting: task) { t in
            Button(L("Завершить с этого дня", "End from this day")) { Motion.run { store.endTask(t, from: day) }; after() }
            Button(L("Удалить вместе с историей", "Delete with its history"), role: .destructive) { Motion.run { store.deleteTask(t) }; after() }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(L("Завершённая задача останется в архиве вместе с отметками и серией.", "An ended task stays in the archive with its marks and streak."))
        }
    }
}

extension View {
    func taskDeletion(_ task: Binding<TaskItem?>, day: Day, after: @escaping () -> Void = {}) -> some View { modifier(TaskDeletion(task: task, day: day, after: after)) }
}
