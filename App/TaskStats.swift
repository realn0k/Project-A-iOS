import Charts
import SwiftUI

/// Numbers for the statistics page, counted once per opening.
private struct TaskReport {
    struct Bucket: Identifiable {
        var id: Int
        var label: String
        var done = 0
        var total = 0
        var share: Double { total == 0 ? 0 : Double(done) / Double(total) }
    }

    struct Habit: Identifiable {
        var task: TaskItem
        var done: Int
        var due: Int
        var streak: Int
        var id: String { task.id }
        var share: Double { due == 0 ? 0 : Double(done) / Double(due) }
    }

    struct MoodPoint: Identifiable {
        var day: Day
        var mood: Double
        var id: Int { day.ordinal }
    }

    var done = 0, total = 0, perfect = 0, focus = 0, mind = 0
    var before = 0.0
    var streak = 0
    var buckets: [Bucket] = []
    var hours = [Int](repeating: 0, count: 24)
    var habits: [Habit] = []
    var moods: [MoodPoint] = []
    var share: Double { total == 0 ? 0 : Double(done) / Double(total) }
    /// Completion on good and on bad days, when there is enough data.
    var moodLink: (good: Double, bad: Double)?

    init() {}

    init(_ book: TaskBook, today: Day, days: Int) {
        let from = today - (days - 1)
        var goodDone = 0, goodTotal = 0, badDone = 0, badTotal = 0, goodDays = 0, badDays = 0
        for i in 0..<days {
            let d = from + i
            let tasks = book.tasks(on: d)
            var dayDone = 0, dayTotal = 0
            for t in tasks {
                let s = book.state(t.id, d)
                focus += s.focus
                if book.isDone(t, d) {
                    dayDone += 1
                    dayTotal += 1
                    if let at = s.at { hours[Clock.minutes(of: Date(timeIntervalSince1970: at)) / 60] += 1 }
                } else if !s.skip && !(d == today && t.time.map { $0 > Clock.minutes(of: Date()) } ?? true) {
                    dayTotal += 1
                }
            }
            done += dayDone
            total += dayTotal
            if dayTotal > 0 && dayDone == dayTotal { perfect += 1 }
            mind += (book.sessions[d] ?? []).reduce(0, +)
            let key = days <= 31 ? d.ordinal : days <= 92 ? d.weekStart.ordinal : d.monthStart.ordinal
            if buckets.last?.id != key {
                let day = Day(ordinal: key)
                let label = days <= 7 ? Names.weekdaysShort[day.weekday] : days <= 92 ? Names.short(day) : Names.monthsShort[day.month - 1]
                buckets.append(Bucket(id: key, label: label))
            }
            buckets[buckets.count - 1].done += dayDone
            buckets[buckets.count - 1].total += dayTotal
            if let m = book.moods[d], m.mood > 0 {
                moods.append(MoodPoint(day: d, mood: Double(m.mood)))
                if m.mood >= 4 { goodDone += dayDone; goodTotal += dayTotal; goodDays += 1 }
                if m.mood <= 2 { badDone += dayDone; badTotal += dayTotal; badDays += 1 }
            }
        }
        if goodDays >= 3 && badDays >= 3 && goodTotal > 0 && badTotal > 0 { moodLink = (Double(goodDone) / Double(goodTotal), Double(badDone) / Double(badTotal)) }
        var oldDone = 0, oldTotal = 0
        for i in 1...days { let p = book.progress(from - i); oldDone += p.done; oldTotal += p.total }
        before = oldTotal == 0 ? -1 : Double(oldDone) / Double(oldTotal)
        streak = book.perfectStreak(today: today)
        habits = book.overview().filter { $0.repeats && !book.isEnded($0.id, today: today) }.map { t in
            let v = book.totals(t.id, from: from, to: today, today: today)
            let due = t.rule.kind == .quota ? max(v.done, Int((Double(days) / 7 * Double(t.rule.n)).rounded())) : v.due
            return Habit(task: t, done: v.done, due: due, streak: book.currentStreak(t.id, today: today))
        }.filter { $0.due > 0 }.sorted { ($0.share, $0.streak, $1.task.title) > ($1.share, $1.streak, $0.task.title) }
    }
}

struct TaskStatsView: View {
    @Environment(Store.self) private var store
    @State private var days = 30
    @State private var report = TaskReport()
    @State private var ready = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    range(7, L("Неделя", "Week"))
                    range(30, L("Месяц", "Month"))
                    range(90, L("3 месяца", "3 months"))
                    range(365, L("Год", "Year"))
                }
                if ready {
                    if report.done == 0 && report.habits.isEmpty {
                        EmptyState(icon: "chart.bar.fill", title: L("Пока нечего считать", "Nothing to count yet"), text: L("Отмечай задачи, и здесь появятся графики и серии.", "Tick tasks, and charts and streaks will show up here."))
                    } else {
                        content
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 6)
            .padding(.bottom, TabBar.height + 40)
        }
        .onAppear(perform: count)
    }

    private func range(_ n: Int, _ title: String) -> some View { Chip(text: title, on: days == n) { days = n; count() } }

    private func count() {
        let book = store.book, today = store.today, span = days
        Task { @MainActor in
            let r = await Task.detached(priority: .userInitiated) { TaskReport(book, today: today, days: span) }.value
            // Another period may have been chosen meanwhile.
            if span == days { Motion.run(Motion.soft) { report = r; ready = true } }
        }
    }

    @ViewBuilder
    private var content: some View {
        summary.staggered(0)
        chart.staggered(1)
        if !report.habits.isEmpty { habits.staggered(2) }
        year.staggered(3)
        if report.hours.reduce(0, +) >= 5 { clock.staggered(4) }
        if report.moods.count >= 3 { mood.staggered(5) }
    }

    private var summary: some View {
        Card {
            HStack(spacing: 18) {
                ZStack {
                    Ring(value: report.share, color: report.share >= 0.8 ? .good : .accent, width: 11)
                    VStack(spacing: 0) {
                        Rolling(text: "\(Int((report.share * 100).rounded()))%", value: report.share).font(.title2.weight(.bold))
                        if report.before >= 0 {
                            let delta = Int(((report.share - report.before) * 100).rounded())
                            Text("\(delta > 0 ? "+" : "")\(delta)").font(.caption.weight(.semibold)).foregroundStyle(delta >= 0 ? Color.good : .bad)
                        }
                    }
                }
                .frame(width: 112, height: 112)
                VStack(alignment: .leading, spacing: 9) {
                    line("checkmark.circle.fill", .good, L("Сделано", "Done"), "\(report.done)")
                    line("star.fill", .warn, L("Идеальных дней", "Perfect days"), "\(report.perfect)")
                    line("flame.fill", .bad, L("Дней подряд", "Days in a row"), "\(report.streak)")
                    if report.focus >= 60 { line("scope", .accent, L("В фокусе", "Focused"), Fmt.duration(minutes: report.focus / 60)) }
                    if report.mind >= 60 { line("leaf.fill", Color(hex: "#66D4CF"), L("Медитация", "Meditation"), Fmt.duration(minutes: report.mind / 60)) }
                }
            }
        }
    }

    private func line(_ icon: String, _ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.footnote).foregroundStyle(color).frame(width: 18)
            Text(title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private var chart: some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                Text(days <= 31 ? L("По дням", "By day") : days <= 92 ? L("По неделям", "By week") : L("По месяцам", "By month")).font(.headline)
                Chart(report.buckets) { b in
                    BarMark(x: .value("day", "\(b.id)"), y: .value("total", b.total), stacking: .unstacked).foregroundStyle(Color.accent.opacity(0.18)).cornerRadius(4)
                    BarMark(x: .value("day", "\(b.id)"), y: .value("done", b.done), stacking: .unstacked).foregroundStyle(Color.accent.gradient).cornerRadius(4)
                }
                .chartXAxis {
                    AxisMarks(values: labels) { v in
                        AxisValueLabel { if let id = v.as(String.self), let b = report.buckets.first(where: { "\($0.id)" == id }) { Text(b.label).font(.caption2) } }
                    }
                }
                .frame(height: 170)
            }
        }
    }

    /// About six labels under the chart, none at the very edge.
    private var labels: [String] {
        let step = max(1, Int((Double(report.buckets.count) / 7).rounded(.up)))
        return report.buckets.enumerated().filter { $0.offset % step == step / 2 }.map { "\($0.element.id)" }
    }

    private var habits: some View {
        Card {
            VStack(alignment: .leading, spacing: 13) {
                Text(L("Привычки", "Habits")).font(.headline)
                ForEach(report.habits.prefix(20)) { h in
                    Button { Router.shared.sheet = .task(h.task.id, store.today) } label: {
                        HStack(spacing: 11) {
                            IconBadge(icon: h.task.icon, color: h.task.color, size: 34)
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(h.task.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Spacer(minLength: 6)
                                    if h.streak > 1 { Label("\(h.streak)", systemImage: "flame.fill").labelStyle(TightLabel()).font(.caption.weight(.bold)).foregroundStyle(Color.warn) }
                                    Text("\(Int((h.share * 100).rounded()))%").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                                }
                                Bar(value: h.share, color: Color(hex: h.task.color), height: 6)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
            }
        }
    }

    private var year: some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Год по дням", "The year by day")).font(.headline)
                HeatMap(from: store.today - 364, to: store.today, value: { d in
                    let p = store.progress(d)
                    return p.total == 0 ? nil : Double(p.done) / Double(p.total)
                }, tap: { d in
                    Haptic.select()
                    let p = store.progress(d)
                    Snack.shared.show("\(Names.dayMonth(d, today: store.today)): \(p.done)/\(p.total)", icon: "calendar")
                })
            }
        }
    }

    private struct Hour: Identifiable {
        var id: Int
        var count: Int
    }

    private var clock: some View {
        let hours = report.hours.enumerated().map { Hour(id: $0.offset, count: $0.element) }
        let best = hours.max { $0.count < $1.count }?.id ?? 12
        return Card {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Когда ты делаешь дела", "When you get things done")).font(.headline)
                Chart(hours) { h in
                    BarMark(x: .value("hour", Double(h.id)), y: .value("count", h.count), width: .fixed(8)).foregroundStyle(h.id == best ? Color.accent : Color.accent.opacity(0.4)).cornerRadius(3)
                }
                .chartXScale(domain: -0.5...23.5)
                .chartXAxis { AxisMarks(values: [0.0, 6.0, 12.0, 18.0]) { v in AxisValueLabel { if let h = v.as(Double.self) { Text("\(Int(h)):00").font(.caption2) } } } }
                .chartYAxis(.hidden)
                .frame(height: 120)
                Text(L("Чаще всего — с \(best):00 до \(best + 1):00.", "Most often from \(best):00 to \(best + 1):00.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var mood: some View {
        let average = report.moods.map(\.mood).reduce(0, +) / Double(max(1, report.moods.count))
        return Card {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text(L("Настроение", "Mood")).font(.headline)
                    Spacer()
                    Text("\(MoodCard.faces[min(4, max(0, Int(average.rounded()) - 1))]) \(Fmt.num(average))").font(.subheadline.weight(.semibold))
                }
                Chart(report.moods) { m in
                    AreaMark(x: .value("day", m.day.date), yStart: .value("low", 0.5), yEnd: .value("mood", m.mood)).foregroundStyle(LinearGradient(colors: [Color.accent.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom)).interpolationMethod(.catmullRom)
                    LineMark(x: .value("day", m.day.date), y: .value("mood", m.mood)).foregroundStyle(Color.accent).interpolationMethod(.catmullRom).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                .chartYScale(domain: 0.5...5.5)
                .chartYAxis { AxisMarks(values: [1, 3, 5]) { v in AxisGridLine(); AxisValueLabel { if let n = v.as(Int.self) { Text(MoodCard.faces[n - 1]).font(.caption) } } } }
                .frame(height: 140)
                if let link = report.moodLink {
                    Text(L("В хорошие дни сделано \(Int(link.good * 100))% дел, в плохие — \(Int(link.bad * 100))%.", "On good days \(Int(link.good * 100))% of tasks get done, on bad ones \(Int(link.bad * 100))%.")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
