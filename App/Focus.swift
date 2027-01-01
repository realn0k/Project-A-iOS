import SwiftUI

/// Focus timer in the pomodoro way. Time goes to the chosen task.
struct FocusView: View {
    var taskId: String?
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @Environment(\.dismiss) private var dismiss
    @State private var timer = FocusTimer.shared
    @State private var picked: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    if timer.state == nil { setup } else { running }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .page(L("Фокус", "Focus"), tint: timer.state?.rest == true ? .good : nil, inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle()
        .onAppear {
            picked = taskId
            // Opened from a task with its own length: ready to start.
            if let taskId, let l = store.book.version(taskId, on: store.today)?.length, (5...180).contains(l) { prefs.focusMinutes = l }
        }
    }

    // MARK: Before the start

    private var setup: some View {
        @Bindable var prefs = prefs
        let open = store.sorted(store.book.tasks(on: store.today).filter { $0.kind == .manual && !store.book.isDone($0, store.today) }, store.today)
        return Group {
            ZStack {
                Ring(value: 1, color: .accent.opacity(0.5), width: 14)
                VStack(spacing: 2) {
                    Rolling(text: "\(prefs.focusMinutes)", value: Double(prefs.focusMinutes)).font(.system(size: 68, weight: .bold, design: .rounded))
                    Text(L("минут", "minutes")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(width: 232, height: 232)
            .padding(.top, 12)
            HStack(spacing: 8) {
                ForEach([15, 25, 45, 60, 90], id: \.self) { m in Chip(text: "\(m)", on: prefs.focusMinutes == m) { Motion.run { prefs.focusMinutes = m } } }
            }
            Card {
                VStack(spacing: 12) {
                    Stepper(value: $prefs.focusMinutes, in: 5...180, step: 5) { LabeledContent(L("Работа", "Work")) { Text(Fmt.duration(minutes: prefs.focusMinutes)) } }
                    Divider()
                    Stepper(value: $prefs.breakMinutes, in: 1...60) { LabeledContent(L("Перерыв", "Break")) { Text(Fmt.duration(minutes: prefs.breakMinutes)) } }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(L("Над чем работаешь", "What you work on"))
                choice(nil, L("Без задачи", "No task"), "sf:scope", Theme.shared.accentHex)
                ForEach(open) { t in choice(t.id, t.title, t.icon, t.color) }
            }
            Button { start() } label: { Label(L("Начать", "Start"), systemImage: "play.fill") }.buttonStyle(MainButton())
            today
        }
    }

    private func choice(_ id: String?, _ title: String, _ icon: String, _ color: String) -> some View {
        let on = picked == id
        return Button {
            Haptic.select()
            Motion.run(Motion.snappy) { picked = id }
        } label: {
            HStack(spacing: 11) {
                IconBadge(icon: icon, color: color, size: 34)
                Text(title).lineLimit(1)
                Spacer()
                if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(.accent).transition(Motion.pop) }
            }
            .padding(10)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(on ? Color.accent : .line, lineWidth: on ? 1.5 : 1))
        }
        .buttonStyle(.press)
    }

    private func start() {
        let task = picked.flatMap { store.book.version($0, on: store.today) ?? store.book.latest($0) }
        timer.begin(task, minutes: prefs.focusMinutes)
        if Notifier.shared.allowed == nil { Notifier.shared.ask() }
    }

    @ViewBuilder
    private var today: some View {
        let list = store.book.tasks(on: store.today).map { ($0, store.book.state($0.id, store.today).focus) }.filter { $0.1 >= 60 }.sorted { $0.1 > $1.1 }
        if !list.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 9) {
                    Text(L("Сегодня в фокусе: ", "Focused today: ") + Fmt.duration(minutes: list.reduce(0) { $0 + $1.1 } / 60)).font(.headline)
                    ForEach(list, id: \.0.id) { row in
                        HStack { Text(row.0.title).lineLimit(1); Spacer(); Text(Fmt.duration(minutes: row.1 / 60)).foregroundStyle(.secondary) }.font(.subheadline)
                    }
                }
            }
        }
    }

    // MARK: While running

    private var running: some View {
        let s = timer.state
        let rest = s?.rest ?? false
        let color: Color = rest ? .good : .accent
        let task = rest ? nil : s?.taskId.flatMap { store.book.version($0, on: store.today) ?? store.book.latest($0) }
        return Group {
            TimelineView(.animation(minimumInterval: 0.25, paused: timer.paused)) { time in
                let left = timer.left(time.date)
                ZStack {
                    BreathGlow(color: color, active: !timer.paused)
                    Circle().stroke(color.opacity(0.16), lineWidth: 14)
                    Circle().trim(from: 0, to: max(0.001, left / max(1, timer.length))).stroke(color.gradient, style: StrokeStyle(lineWidth: 14, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.linear(duration: 0.25), value: left)
                    VStack(spacing: 4) {
                        Text(Fmt.timer(Int(left.rounded(.up)))).font(.system(size: 58, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(countsDown: true)).animation(Motion.snappy, value: Int(left.rounded(.up)))
                        Text(timer.paused ? L("Пауза", "Paused") : rest ? L("Перерыв", "Break") : L("Раунд \(s?.round ?? 1)", "Round \(s?.round ?? 1)")).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 256, height: 256)
            }
            .padding(.top, 14)
            if let title = s?.title, !title.isEmpty, !rest { Text(title).font(.title3.weight(.semibold)).multilineTextAlignment(.center) }
            HStack(spacing: 14) {
                round("stop.fill", .bad, L("Стоп", "Stop")) { timer.stop() }
                round(timer.paused ? "play.fill" : "pause.fill", color, timer.paused ? L("Дальше", "Resume") : L("Пауза", "Pause"), big: true) { if timer.paused { timer.resume() } else { timer.pause() } }
                round("goforward.5", .warn, L("+5 мин", "+5 min")) { timer.add(300) }
            }
            if let task {
                if !task.subtasks.isEmpty {
                    let subs = store.book.state(task.id, store.today).subs
                    Card {
                        VStack(alignment: .leading, spacing: 13) {
                            ForEach(task.subtasks) { step in
                                let on = subs.contains(step.id)
                                Button { Motion.run { store.toggleSubtask(step.id, of: task, store.today) } } label: {
                                    HStack(spacing: 11) {
                                        CheckCircle(done: on, color: Color(hex: task.color), size: 23)
                                        Text(step.title).strikethrough(on).foregroundStyle(on ? .secondary : .primary)
                                        Spacer(minLength: 0)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                if !store.book.isDone(task, store.today) {
                    Button { Motion.run { store.toggleTask(task, store.today); timer.stop() } } label: { Label(L("Задача сделана", "The task is done"), systemImage: "checkmark") }.buttonStyle(MainButton(color: .good, filled: false))
                }
            }
            if rest { Text(L("Встань, пройдись, посмотри вдаль.", "Stand up, walk around, look far away.")).font(.subheadline).foregroundStyle(.secondary) }
        }
    }

    private func round(_ icon: String, _ color: Color, _ title: String, big: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptic.firm()
            Motion.run { action() }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(big ? .title.weight(.bold) : .title3.weight(.bold)).foregroundStyle(big ? Color.white : color).contentTransition(.symbolEffect(.replace))
                    .frame(width: big ? 78 : 60, height: big ? 78 : 60)
                    .background(big ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.15)), in: Circle())
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 92)
        }
        .buttonStyle(.press)
    }
}

/// Slow pulse behind a timer.
struct BreathGlow: View {
    var color: Color
    var active: Bool
    @State private var big = false

    var body: some View {
        Circle().fill(RadialGradient(colors: [color.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 170))
            .scaleEffect(big ? 1.18 : 0.92)
            .opacity(active ? 1 : 0.3)
            .onAppear {
                guard Motion.full else { return }
                withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { big = true }
            }
            .allowsHitTesting(false)
    }
}

/// Shown when a period is over.
struct FocusDoneView: View {
    var state: FocusTimer.State
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let task = state.taskId.flatMap { store.book.version($0, on: state.day) }
        VStack(spacing: 16) {
            Image(systemName: state.rest ? "cup.and.saucer.fill" : "checkmark.seal.fill").font(.system(size: 50)).foregroundStyle(state.rest ? Color.good.gradient : Color.accent.gradient).symbolEffect(.bounce, value: state.id)
            Text(state.rest ? L("Перерыв окончен", "Break is over") : L("Раунд \(state.round) завершён", "Round \(state.round) complete")).font(.title2.weight(.bold))
            if !state.title.isEmpty { Text(state.title).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center) }
            Spacer(minLength: 0)
            if state.rest {
                Button { again(task, state.round + 1) } label: { Label(L("Следующий раунд", "Next round"), systemImage: "play.fill") }.buttonStyle(MainButton())
            } else {
                // Every fourth break is longer.
                let long = state.round % 4 == 0
                let minutes = Prefs.shared.breakMinutes * (long ? 3 : 1)
                Button { FocusTimer.shared.begin(nil, minutes: minutes, rest: true, round: state.round); dismiss() } label: { Label(L("Перерыв \(minutes) мин", "Break, \(minutes) min"), systemImage: "cup.and.saucer.fill") }.buttonStyle(MainButton(color: .good))
                HStack(spacing: 10) {
                    Button(L("Ещё раунд", "One more round")) { again(task, state.round + 1) }.buttonStyle(MainButton(filled: false))
                    if let task, task.kind == .manual, !store.book.isDone(task, state.day) {
                        Button(L("Задача сделана", "Task done")) { Motion.run { store.toggleTask(task, state.day) }; dismiss() }.buttonStyle(MainButton(color: .good, filled: false))
                    }
                }
            }
            Button(L("Закончить", "Finish")) { dismiss() }.foregroundStyle(.secondary)
        }
        .padding(24)
        .padding(.top, 14)
        .sheetStyle([.height(390)])
    }

    private func again(_ task: TaskItem?, _ round: Int) {
        FocusTimer.shared.begin(task, minutes: Prefs.shared.focusMinutes, round: round)
        dismiss()
    }
}

/// Small bar above the tabs while a timer is running.
struct TimerBar: View {
    @State private var rest = RestTimer.shared
    @State private var focus = FocusTimer.shared
    @State private var mind = MindTimer.shared

    var body: some View {
        VStack(spacing: 8) {
            if let end = rest.end { restBar(end).transition(Motion.up) }
            if let s = focus.state { focusBar(s).transition(Motion.up) }
            if let end = mind.end { mindBar(end).transition(Motion.up) }
        }
        .padding(.horizontal, 14)
    }

    private func restBar(_ end: Date) -> some View {
        TimelineView(.animation(minimumInterval: 0.2)) { time in
            let left = max(0, end.timeIntervalSince(time.date))
            HStack(spacing: 12) {
                ring(left / rest.total, .accent, "timer")
                VStack(alignment: .leading, spacing: 1) {
                    Text(left > 0 ? Fmt.timer(Int(left.rounded(.up))) : L("Пора!", "Go!")).font(.headline).monospacedDigit().contentTransition(.numericText(countsDown: true))
                    if !rest.label.isEmpty { Text(rest.label).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 4)
                small("−15") { rest.add(-15) }
                small("+30") { rest.add(30) }
                close { rest.stop() }
            }
            .modifier(BarShape(color: left > 0 ? .accent : .good))
        }
    }

    private func focusBar(_ s: FocusTimer.State) -> some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: focus.paused)) { time in
            let left = focus.left(time.date)
            HStack(spacing: 12) {
                ring(left / max(1, focus.length), s.rest ? .good : .accent, s.rest ? "cup.and.saucer.fill" : "scope")
                VStack(alignment: .leading, spacing: 1) {
                    Text(Fmt.timer(Int(left.rounded(.up)))).font(.headline).monospacedDigit().contentTransition(.numericText(countsDown: true))
                    Text(s.rest ? L("Перерыв", "Break") : s.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { Haptic.tap(); if focus.paused { focus.resume() } else { focus.pause() } } label: {
                    Image(systemName: focus.paused ? "play.fill" : "pause.fill").contentTransition(.symbolEffect(.replace)).frame(width: 36, height: 36).background(Color.raised, in: Circle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(focus.paused ? L("Дальше", "Resume") : L("Пауза", "Pause"))
                close { focus.stop() }
            }
            .modifier(BarShape(color: s.rest ? .good : .accent))
            .contentShape(Rectangle())
            .onTapGesture { Router.shared.sheet = .focus(s.taskId) }
        }
    }

    private func mindBar(_ end: Date) -> some View {
        TimelineView(.animation(minimumInterval: 0.5)) { time in
            let left = max(0, end.timeIntervalSince(time.date))
            HStack(spacing: 12) {
                ring(left / Double(max(1, mind.seconds)), Color(hex: "#66D4CF"), "leaf.fill")
                Text(L("Медитация", "Meditation")).font(.subheadline.weight(.semibold))
                Spacer()
                Text(Fmt.timer(Int(left.rounded(.up)))).font(.headline).monospacedDigit()
            }
            .modifier(BarShape(color: Color(hex: "#66D4CF")))
            .contentShape(Rectangle())
            .onTapGesture { Router.shared.sheet = .meditation }
        }
    }

    private func ring(_ value: Double, _ color: Color, _ icon: String) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: 4)
            Circle().trim(from: 0, to: max(0.001, min(1, value))).stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.linear(duration: 0.25), value: value)
            Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(color)
        }
        .frame(width: 38, height: 38)
    }

    private func small(_ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(text).font(.subheadline.weight(.semibold)).monospacedDigit().padding(.horizontal, 10).frame(height: 36).background(Color.raised, in: Capsule()) }.buttonStyle(.press)
    }

    private func close(_ action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)).frame(width: 36, height: 36).background(Color.raised, in: Circle()) }.buttonStyle(.press).accessibilityLabel(L("Остановить", "Stop"))
    }

    private struct BarShape: ViewModifier {
        var color: Color

        func body(content: Content) -> some View {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            content.padding(.horizontal, 12).padding(.vertical, 9).background(.ultraThinMaterial, in: shape).overlay(shape.strokeBorder(color.opacity(0.35), lineWidth: 1)).shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        }
    }
}
