import AppIntents
import SwiftUI
import WidgetKit

// MARK: Tasks

struct TasksView: View {
    var data: Snapshot
    var plan: Snapshot.DayPlan
    var minute: Int
    @Environment(\.widgetFamily) private var family

    private var done: Int { plan.tasks.filter(\.done).count }
    private var share: Double { plan.tasks.isEmpty ? 0 : plan.tasks.map(\.fraction).reduce(0, +) / Double(plan.tasks.count) }
    private var open: [Snapshot.Item] { plan.tasks.filter { !$0.done } }
    /// The nearest task with a time, or the first one without.
    private var next: Snapshot.Item? { open.first { ($0.time ?? -1) >= minute } ?? open.first }
    private var link: URL? { URL(string: "projectaday://tasks") }

    private func title(_ t: Snapshot.Item) -> String { data.hideTitles ? L("Задача", "Task") : t.title }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: share) { Image(systemName: "checklist") } currentValueLabel: { Text("\(done)/\(plan.tasks.count)").minimumScaleFactor(0.6) }
                .gaugeStyle(.accessoryCircularCapacity).widgetURL(link)
        case .accessoryInline:
            if let next { Text("\(next.time.map { Clock.text($0) + " " } ?? "")\(title(next))") } else { Text(plan.tasks.isEmpty ? L("Дел нет", "No tasks") : L("Всё сделано", "All done")) }
        case .accessoryRectangular: lines.widgetURL(link)
        case .systemSmall: small.widgetURL(link)
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 8) {
                    ring.frame(width: 74, height: 74)
                    Text(Names.weekdays[Day(ordinal: plan.day).weekday]).font(.caption2.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    Link(destination: URL(string: "projectaday://new")!) { Image(systemName: "plus").font(.subheadline.weight(.bold)).foregroundStyle(.white).frame(width: 46, height: 26).background(Color(hex: data.accent).gradient, in: Capsule()) }
                }
                .frame(width: 78)
                list(4)
            }
        default:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ring.frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Names.weekdays[Day(ordinal: plan.day).weekday]).font(.headline)
                        Text(Names.dayMonth(Day(ordinal: plan.day))).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Link(destination: URL(string: "projectaday://new")!) { Image(systemName: "plus").font(.headline).foregroundStyle(.white).frame(width: 38, height: 38).background(Color(hex: data.accent).gradient, in: Circle()) }
                }
                list(9)
            }
        }
    }

    private var ring: some View {
        ZStack {
            WidgetRing(value: share, color: share >= 1 ? Color(hex: "#30D158") : Color(hex: data.accent), width: 7)
            Text("\(done)/\(plan.tasks.count)").font(.system(.subheadline, design: .rounded).weight(.bold)).minimumScaleFactor(0.6).padding(9)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(L("Сегодня", "Today")).font(.headline)
                Spacer()
                Text("\(done)/\(plan.tasks.count)").font(.caption.weight(.bold)).foregroundStyle(.secondary).monospacedDigit()
            }
            list(3)
        }
    }

    @ViewBuilder
    private func list(_ limit: Int) -> some View {
        // Finished tasks stay at the end while there is room.
        let rows = Array((open + plan.tasks.filter(\.done)).prefix(limit))
        VStack(alignment: .leading, spacing: family == .systemLarge ? 9 : 8) {
            ForEach(rows) { row($0) }
            if rows.isEmpty {
                Label(L("На сегодня дел нет", "Nothing for today"), systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
            } else if open.count > limit {
                Text(L("ещё \(open.count - limit)", "\(open.count - limit) more")).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ t: Snapshot.Item) -> some View {
        let color = Color(hex: t.color)
        let late = !t.done && (t.time.map { $0 < minute } ?? false)
        return HStack(spacing: 8) {
            tick(t, color)
            Text(title(t)).font(.caption.weight(.medium)).lineLimit(1).strikethrough(t.done).foregroundStyle(t.done ? .secondary : .primary)
            Spacer(minLength: 2)
            if t.goal > 1 { Text("\(t.count)/\(t.goal)").font(.caption2).foregroundStyle(.secondary).monospacedDigit() }
            if let time = t.time, family != .systemSmall { Text(Clock.text(time)).font(.caption2.weight(.medium)).monospacedDigit().foregroundStyle(late ? Color(hex: "#FF453A") : .secondary) }
        }
    }

    @ViewBuilder
    private func tick(_ t: Snapshot.Item, _ color: Color) -> some View {
        if t.auto {
            WidgetIcon(icon: t.icon, color: color, size: 11).frame(width: 22, height: 22).background(color.opacity(0.18), in: Circle())
        } else if t.goal > 1 && !t.done {
            Button(intent: ToggleTaskIntent(task: t.id, day: plan.day, add: true)) {
                ZStack {
                    WidgetRing(value: t.fraction, color: color, width: 3)
                    Image(systemName: "plus").font(.system(size: 9, weight: .heavy)).foregroundStyle(color)
                }
                .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title(t))
        } else {
            // A toggle shows the tick at once, before the app has answered.
            Toggle(isOn: t.done, intent: ToggleTaskIntent(task: t.id, day: plan.day, add: false)) { EmptyView() }.toggleStyle(TickStyle(color: color, icon: t.icon)).accessibilityLabel(title(t))
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: "checklist").font(.caption2.weight(.bold))
                Text(L("Задачи \(done)/\(plan.tasks.count)", "Tasks \(done)/\(plan.tasks.count)")).font(.caption.weight(.bold))
            }
            .widgetAccentable()
            ForEach(open.prefix(2)) { t in
                HStack(spacing: 4) {
                    if let time = t.time { Text(Clock.text(time)).monospacedDigit().foregroundStyle(.secondary) }
                    Text(title(t)).lineLimit(1)
                }
                .font(.caption)
            }
            if open.isEmpty { Text(plan.tasks.isEmpty ? L("Дел нет", "No tasks") : L("Всё сделано", "All done")).font(.caption) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TickStyle: ToggleStyle {
    var color: Color
    var icon: String

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            Circle().fill(color.opacity(configuration.isOn ? 1 : 0.18))
            if configuration.isOn {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
            } else {
                WidgetIcon(icon: icon, color: color, size: 11)
            }
        }
        .frame(width: 22, height: 22)
        .widgetAccentable()
    }
}

// MARK: Workout

struct WorkoutView: View {
    var data: Snapshot
    var plan: Snapshot.DayPlan
    @Environment(\.widgetFamily) private var family

    private var share: Double { plan.workoutTotal == 0 ? 0 : Double(plan.workoutDone) / Double(plan.workoutTotal) }
    private var name: String { plan.workout ?? L("День отдыха", "Rest day") }

    /// "Завтра: спина + бицепс"
    private var next: String? {
        guard let p = data.days.first(where: { $0.day > plan.day && $0.workout != nil }), let w = p.workout else { return nil }
        return "\(Names.relative(Day(ordinal: p.day), today: Day(ordinal: plan.day))): \(w)"
    }

    var body: some View {
        content.widgetURL(URL(string: "projectaday://training"))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: share) { Image(systemName: "dumbbell.fill") } currentValueLabel: { Image(systemName: plan.workout == nil ? "moon.zzz.fill" : "dumbbell.fill") }.gaugeStyle(.accessoryCircularCapacity)
        case .accessoryInline: Label(name, systemImage: "dumbbell.fill")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(plan.workout == nil ? L("Отдых", "Rest") : L("Тренировка", "Workout"), systemImage: "dumbbell.fill").font(.caption.weight(.bold)).widgetAccentable()
                Text(name).font(.caption).lineLimit(2)
                if plan.workoutTotal > 0 { Text(L("\(plan.workoutDone) из \(plan.workoutTotal)", "\(plan.workoutDone) of \(plan.workoutTotal)")).font(.caption2).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                main.frame(maxWidth: plan.exercises.isEmpty ? .infinity : 128)
                if !plan.exercises.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(plan.exercises.prefix(6), id: \.self) { e in
                            HStack(spacing: 6) {
                                Circle().fill(Color(hex: data.accent)).frame(width: 5, height: 5)
                                Text(e).font(.caption).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        default: main
        }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                if plan.workout == nil { Image(systemName: "moon.zzz.fill").font(.title).foregroundStyle(Color(hex: "#5E5CE6")) } else {
                    WidgetRing(value: share, color: share >= 1 ? Color(hex: "#30D158") : Color(hex: data.accent), width: 6)
                    Image(systemName: share >= 1 ? "checkmark" : "dumbbell.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(share >= 1 ? Color(hex: "#30D158") : Color(hex: data.accent))
                }
            }
            .frame(width: 52, height: 52)
            Spacer(minLength: 0)
            Text(name).font(.subheadline.weight(.bold)).lineLimit(3).minimumScaleFactor(0.8)
            if plan.workoutTotal > 0 { Text(L("Сделано \(plan.workoutDone) из \(plan.workoutTotal)", "\(plan.workoutDone) of \(plan.workoutTotal) done")).font(.caption2).foregroundStyle(.secondary) } else if let next { Text(next).font(.caption2).foregroundStyle(.secondary).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Food and water

struct NutritionView: View {
    var data: Snapshot
    var plan: Snapshot.DayPlan
    @Environment(\.widgetFamily) private var family

    /// After midnight yesterday's numbers no longer count.
    private var values: [Snapshot.Value] {
        guard data.days.first?.day != plan.day else { return data.nutrition }
        return data.nutrition.map { v in
            var n = v
            n.value = 0
            return n
        }
    }

    private var water: Snapshot.Value? { values.first { $0.id == 6 } }
    private func share(_ v: Snapshot.Value) -> Double { v.goal > 0 ? min(1, v.value / v.goal) : 0 }

    var body: some View {
        content.widgetURL(URL(string: "projectaday://food"))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            if let w = water { Gauge(value: share(w)) { Image(systemName: "drop.fill") } currentValueLabel: { Text(Fmt.num(w.value / 1000)) }.gaugeStyle(.accessoryCircular) }
        case .systemMedium:
            HStack(spacing: 14) {
                ForEach(values.filter { $0.id != 6 }.prefix(3)) { ring($0, 66) }
                Spacer(minLength: 0)
                waterBlock
            }
        default:
            VStack(alignment: .leading, spacing: 9) {
                ForEach(values.filter { $0.id != 6 }.prefix(2)) { line($0) }
                Spacer(minLength: 0)
                waterBlock
            }
        }
    }

    private func ring(_ v: Snapshot.Value, _ size: CGFloat) -> some View {
        VStack(spacing: 5) {
            ZStack {
                WidgetRing(value: share(v), color: Color(hex: v.color), width: 6)
                VStack(spacing: 0) {
                    Image(systemName: v.icon).font(.system(size: 10, weight: .bold)).foregroundStyle(Color(hex: v.color))
                    Text(Fmt.whole(v.value)).font(.caption.weight(.bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                }
                .padding(9)
            }
            .frame(width: size, height: size)
            Text(v.title).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func line(_ v: Snapshot.Value) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: v.icon).font(.system(size: 10, weight: .bold)).foregroundStyle(Color(hex: v.color))
                Text(v.title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 2)
                Text(v.goal > 0 ? "\(Fmt.whole(v.value))/\(Fmt.whole(v.goal))" : Fmt.whole(v.value)).font(.caption2.weight(.semibold)).monospacedDigit()
            }
            bar(v)
        }
    }

    private func bar(_ v: Snapshot.Value) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: v.color).opacity(0.2))
                Capsule().fill(Color(hex: v.color)).frame(width: geo.size.width * share(v)).widgetAccentable()
            }
        }
        .frame(height: 6)
    }

    @ViewBuilder
    private var waterBlock: some View {
        if let w = water {
            VStack(alignment: .leading, spacing: 6) {
                if family == .systemMedium { ring(w, 66) } else { line(w) }
                Button(intent: AddWaterIntent(amount: 250)) {
                    Label("250", systemImage: "plus").font(.caption.weight(.bold)).foregroundStyle(.white).frame(maxWidth: family == .systemMedium ? 66 : .infinity).padding(.vertical, 6).background(Color(hex: "#0A9BE0").gradient, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: Visits

struct YearView: View {
    var data: Snapshot
    var today: Day
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let visits = Set(data.visits)
        let weeks = family == .systemSmall ? 11 : 26
        let start = today.weekStart - (weeks - 1) * 7
        let color = Color(hex: data.accent)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill").foregroundStyle(Color(hex: "#FF7A45"))
                Text(countText(data.weekStreak, "неделя", "недели", "недель", "week", "weeks")).font(.subheadline.weight(.bold))
                Spacer()
                if family != .systemSmall { Text(L("Тренировок: \(data.visits.count)", "Workouts: \(data.visits.count)")).font(.caption).foregroundStyle(.secondary) }
            }
            GeometryReader { geo in
                let step = min(geo.size.width / Double(weeks), geo.size.height / 7)
                let cell = step * 0.8
                Canvas { ctx, _ in
                    for w in 0..<weeks {
                        for d in 0..<7 {
                            let day = start + w * 7 + d
                            guard day <= today else { continue }
                            let rect = CGRect(x: Double(w) * step, y: Double(d) * step, width: cell, height: cell)
                            let shade = visits.contains(day.ordinal) ? color : Color.primary.opacity(0.09)
                            ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.28), with: .color(shade))
                        }
                    }
                }
                .frame(width: step * Double(weeks), height: step * 7)
                .frame(maxWidth: .infinity)
                .widgetAccentable()
            }
        }
        .widgetURL(URL(string: "projectaday://progress"))
    }
}

// MARK: Meditation

struct MindView: View {
    var data: Snapshot
    var today: Day
    @Environment(\.widgetFamily) private var family

    private static let color = Color(hex: "#66D4CF")
    private var minutes: Int { Int((Double(data.mind[today.ordinal] ?? 0) / 60).rounded(.up)) }

    var body: some View {
        content.widgetURL(URL(string: "projectaday://meditation"))
    }

    @ViewBuilder
    private var content: some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "leaf.fill").font(.caption2)
                    Text("\(minutes)").font(.headline).monospacedDigit()
                }
                .widgetAccentable()
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Label(L("Медитация", "Meditation"), systemImage: "leaf.fill").font(.caption.weight(.bold)).foregroundStyle(MindView.color).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Text(L("\(minutes) мин", "\(minutes) min")).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Text(minutes > 0 ? L("сегодня", "today") : L("Сегодня ещё не было", "Not today yet")).font(.caption2).foregroundStyle(.secondary)
                bars(family == .systemSmall ? 7 : 14).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bars(_ count: Int) -> some View {
        let list = (0..<count).reversed().map { Double(data.mind[today.ordinal - $0] ?? 0) }
        let top = max(60, list.max() ?? 0)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, s in
                Capsule().fill(s > 0 ? MindView.color : Color.primary.opacity(0.12)).frame(height: s > 0 ? max(7, 32 * s / top) : 5).frame(maxWidth: .infinity)
            }
        }
        .frame(height: 32, alignment: .bottom)
        .widgetAccentable()
    }
}