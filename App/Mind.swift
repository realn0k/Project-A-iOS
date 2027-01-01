import SwiftUI

/// Journal of one day with mood, energy and tags. Saves by itself.
struct JournalView: View {
    @State var day: Day
    @Environment(Store.self) private var store
    @State private var text = ""
    @State private var loaded: Day?
    @State private var saving: Task<Void, Never>?
    @State private var history = false
    @FocusState private var writing: Bool

    private static let tags: [(String, String, String)] = [
        ("Работа", "Work", "💼"), ("Учёба", "Study", "📚"), ("Спорт", "Sport", "🏋️"), ("Семья", "Family", "👨‍👩‍👧"), ("Друзья", "Friends", "🤝"), ("Любовь", "Love", "❤️"),
        ("Отдых", "Rest", "🛋️"), ("Прогулка", "Walk", "🌳"), ("Дорога", "Travel", "✈️"), ("Болезнь", "Illness", "🤒"), ("Стресс", "Stress", "⚡️"), ("Плохой сон", "Bad sleep", "🥱"),
        ("Вкусная еда", "Good food", "🍕"), ("Праздник", "Party", "🎉"), ("Победа", "A win", "🏆"), ("Ничего не делал", "Did nothing", "🫠"),
    ]
    private static let prompts: [(String, String)] = [
        ("Что сегодня получилось?", "What went well today?"), ("За что я благодарен?", "What am I grateful for?"), ("Что меня порадовало?", "What made me happy?"),
        ("Чему я научился?", "What did I learn?"), ("Что сделал бы иначе?", "What would I do differently?"), ("Что важно завтра?", "What matters tomorrow?"),
    ]

    var body: some View {
        let mood = store.book.moods[day] ?? DayMood()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switcher
                    MoodCard(day: day)
                    energy(mood)
                    editor
                    prompts
                    SectionTitle(L("Что было", "What happened"))
                    Flow {
                        ForEach(JournalView.tags, id: \.0) { t in
                            Chip(text: L(t.0, t.1), icon: t.2, on: mood.tags.contains(t.0)) {
                                var m = mood
                                if m.tags.contains(t.0) { m.tags.removeAll { $0 == t.0 } } else { m.tags.append(t.0) }
                                Motion.run(Motion.snappy) { store.setMood(day, m) }
                            }
                        }
                    }
                    let before = memories
                    if !before.isEmpty {
                        SectionTitle(L("В этот день раньше", "On this day before"), icon: "clock.arrow.circlepath").padding(.top, 6)
                        ForEach(before) { entry($0) }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 40)
            }
            .page(L("Дневник", "Journal"), tint: Color(hex: "#AC8E68"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .topBarTrailing) { Button { save(); history = true } label: { Image(systemName: "clock.arrow.circlepath") }.accessibilityLabel(L("Все записи", "All entries")) }
            }
            .keyboardDone()
        }
        .sheetStyle()
        .onAppear(perform: load)
        .onChange(of: day) { _, _ in load() }
        .onChange(of: text) { _, _ in later() }
        .onDisappear(perform: save)
        .sheet(isPresented: $history) { JournalHistory { d in Motion.run { day = d } } }
    }

    private var switcher: some View {
        HStack {
            arrow("chevron.left", L("Предыдущий день", "Previous day")) { change(day - 1) }
            Spacer()
            VStack(spacing: 2) {
                Text(Names.relative(day, today: store.today)).font(.title3.weight(.bold)).contentTransition(.numericText())
                Text("\(Names.weekdays[day.weekday]), \(Names.dayMonth(day, today: store.today))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            arrow("chevron.right", L("Следующий день", "Next day")) { change(day + 1) }.disabled(day >= store.today).opacity(day >= store.today ? 0.3 : 1)
        }
        .padding(.top, 4)
    }

    private func arrow(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.body.weight(.bold)).frame(width: 42, height: 42).background(Color.raised, in: Circle()) }.buttonStyle(.press).accessibilityLabel(label)
    }

    private func change(_ to: Day) {
        save()
        Haptic.select()
        Motion.run { day = to }
    }

    private func energy(_ mood: DayMood) -> some View {
        Card(padding: 13) {
            HStack {
                Text(L("Энергия", "Energy")).font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: 7) {
                    ForEach(1...5, id: \.self) { n in
                        Button {
                            Haptic.select()
                            var m = mood
                            m.energy = m.energy == n ? 0 : n
                            Motion.run(Motion.bouncy) { store.setMood(day, m) }
                        } label: {
                            Image(systemName: "bolt.fill").font(.title3).foregroundStyle(n <= mood.energy ? AnyShapeStyle(Color.warn.gradient) : AnyShapeStyle(Color.primary.opacity(0.15))).scaleEffect(n == mood.energy ? 1.18 : 1).frame(width: 34, height: 38)
                        }
                        .buttonStyle(.press)
                        .accessibilityLabel(L("Энергия \(n) из 5", "Energy \(n) of 5"))
                    }
                }
            }
        }
    }

    private var editor: some View {
        let words = text.split(whereSeparator: \.isWhitespace).count
        return Card {
            VStack(alignment: .trailing, spacing: 8) {
                TextField(L("Как прошёл день?", "How was your day?"), text: $text, axis: .vertical).lineLimit(7...40).focused($writing).frame(maxWidth: .infinity, alignment: .leading)
                if words > 0 { Text(countText(words, "слово", "слова", "слов", "word", "words")).font(.caption).foregroundStyle(.secondary).contentTransition(.numericText()) }
            }
        }
    }

    private var prompts: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(JournalView.prompts, id: \.0) { p in
                    Chip(text: L(p.0, p.1)) {
                        text += (text.isEmpty ? "" : "\n\n") + L(p.0, p.1) + "\n"
                        writing = true
                    }
                }
            }
        }
    }

    /// The same date a month, half a year and years ago.
    private var memories: [Day] {
        var out: [Day] = [day.addingMonths(-1), day.addingMonths(-6)]
        for y in 1...5 { out.append(day.addingMonths(-12 * y)) }
        return out.filter { store.book.journalDays.contains($0) }
    }

    private func entry(_ d: Day) -> some View {
        Button { change(d) } label: {
            Card(padding: 13) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Names.dayMonth(d, today: store.today)).font(.subheadline.weight(.semibold))
                    Text(store.book.note(d)).font(.subheadline).foregroundStyle(.secondary).lineLimit(4).multilineTextAlignment(.leading)
                }
            }
        }
        .buttonStyle(.press)
    }

    private func load() {
        saving?.cancel()
        text = store.book.note(day)
        loaded = day
    }

    private func later() {
        saving?.cancel()
        saving = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { save() }
        }
    }

    private func save() {
        saving?.cancel()
        // Never writes the text of one day into another.
        if loaded == day { store.setNote(day, text) }
    }
}

struct JournalHistory: View {
    var open: (Day) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let days = store.book.journalDays.union(store.book.moods.keys).sorted(by: >)
        let shown = query.isEmpty ? days : days.filter { store.book.note($0).localizedCaseInsensitiveContains(query) }
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    SearchField(text: $query, prompt: L("Найти в дневнике", "Search the journal"))
                    if query.isEmpty {
                        HStack(spacing: 10) {
                            StatTile(title: L("Записей", "Entries"), value: "\(store.book.journalDays.count)", icon: "book.closed.fill", color: Color(hex: "#AC8E68"))
                            StatTile(title: L("Дней подряд", "Days in a row"), value: "\(streak)", icon: "flame.fill", color: .warn)
                        }
                        Card(padding: 13) {
                            HeatMap(from: store.today - 364, to: store.today, color: Color(hex: "#FFD60A"), value: { d in
                                if let m = store.book.moods[d], m.mood > 0 { return Double(m.mood) / 5 }
                                return store.book.journalDays.contains(d) ? 0.4 : nil
                            }, tap: { pick($0) })
                        }
                    }
                    if shown.isEmpty { EmptyState(icon: "book.closed", title: L("Записей нет", "No entries")) }
                    ForEach(shown) { row($0) }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .page(L("Все записи", "All entries"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .topBarTrailing) { ShareLink(item: export) { Image(systemName: "square.and.arrow.up") } }
            }
        }
        .sheetStyle()
    }

    private func pick(_ d: Day) {
        guard d <= store.today else { return }
        open(d)
        dismiss()
    }

    private func row(_ d: Day) -> some View {
        let m = store.book.moods[d] ?? DayMood()
        let note = store.book.note(d)
        return Button { pick(d) } label: {
            Card(padding: 13) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(Names.dayMonth(d, today: store.today)), \(Names.weekdaysShort[d.weekday].lowercased())").font(.subheadline.weight(.semibold))
                        Spacer()
                        if m.energy > 0 { Label("\(m.energy)", systemImage: "bolt.fill").labelStyle(TightLabel()).font(.caption).foregroundStyle(Color.warn) }
                        if m.mood > 0 { Text(MoodCard.faces[min(5, m.mood) - 1]) }
                    }
                    if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary).lineLimit(5).multilineTextAlignment(.leading) }
                    if !m.tags.isEmpty { Text(m.tags.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        .buttonStyle(.press)
    }

    private var streak: Int {
        var n = 0, d = store.today
        if !store.book.journalDays.contains(d) { d = d - 1 }
        while store.book.journalDays.contains(d) { n += 1; d = d - 1 }
        return n
    }

    private var export: String {
        store.book.journalDays.sorted().map { "\(Names.dayMonth($0, today: store.today))\n\(store.book.note($0))" }.joined(separator: "\n\n")
    }
}

/// Meditation with a breathing guide.
struct MeditationView: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var timer = MindTimer.shared
    @AppStorage("mind.breath") private var pattern = "free"

    struct Breath: Identifiable {
        var id: String
        var ru: String
        var en: String
        /// Inhale, hold, exhale, hold, in seconds.
        var steps: [Double]
        var title: String { L(ru, en) }

        static let all = [
            Breath(id: "free", ru: "Свободно", en: "Free", steps: []),
            Breath(id: "calm", ru: "Спокойное 4–6", en: "Calm 4–6", steps: [4, 0, 6, 0]),
            Breath(id: "box", ru: "Квадрат 4–4–4–4", en: "Box 4–4–4–4", steps: [4, 4, 4, 4]),
            Breath(id: "sleep", ru: "Для сна 4–7–8", en: "Sleep 4–7–8", steps: [4, 7, 8, 0]),
        ]
    }

    private static let hue = Color(hex: "#66D4CF")

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    circle.padding(.top, 16)
                    if timer.end == nil { setup } else { Button(L("Прервать", "Stop")) { Motion.run { timer.cancel() } }.buttonStyle(MainButton(color: .bad, filled: false)).frame(maxWidth: 240) }
                    breaths
                    if timer.end == nil { history }
                }
                .padding(.horizontal)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .page(L("Медитация", "Meditation"), tint: MeditationView.hue, inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle()
    }

    private var breath: Breath { Breath.all.first { $0.id == pattern } ?? Breath.all[0] }

    private var circle: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: timer.end == nil)) { time in
            let left = timer.end.map { max(0, $0.timeIntervalSince(time.date)) } ?? Double(prefs.meditationSeconds)
            let total = Double(timer.end == nil ? prefs.meditationSeconds : timer.seconds)
            let guide = phase(total - left)
            ZStack {
                ForEach(0..<3, id: \.self) { i in petal(i, timer.end == nil ? nil : guide.size) }
                Circle().stroke(MeditationView.hue.opacity(0.15), lineWidth: 6)
                Circle().trim(from: 0, to: max(0.001, total <= 0 ? 0 : left / total)).stroke(MeditationView.hue.gradient, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 5) {
                    Text(Fmt.timer(Int(left.rounded(.up)))).font(.system(size: 50, weight: .semibold, design: .rounded)).monospacedDigit()
                    if timer.end != nil && !guide.text.isEmpty { Text(guide.text).font(.title3.weight(.medium)).foregroundStyle(MeditationView.hue).id(guide.text).transition(.opacity) }
                }
                .animation(.easeInOut(duration: 0.5), value: guide.text)
            }
            .frame(width: 264, height: 264)
        }
    }

    private func petal(_ i: Int, _ size: Double?) -> some View {
        let step = Double(i)
        let scale: Double = size.map { $0 * (0.8 + step * 0.17) } ?? (0.72 + step * 0.12)
        return Circle().fill(MeditationView.hue.opacity(0.16 - step * 0.04)).scaleEffect(scale)
    }

    /// Size of the circle and the command at this second.
    private func phase(_ passed: Double) -> (size: Double, text: String) {
        let steps = breath.steps
        let cycle = steps.reduce(0, +)
        guard cycle > 0 else { return (0.84 + 0.12 * sin(passed * 0.7), "") }
        var t = passed.truncatingRemainder(dividingBy: cycle)
        let names = [L("Вдох", "Breathe in"), L("Задержи", "Hold"), L("Выдох", "Breathe out"), L("Пауза", "Pause")]
        for i in 0..<4 {
            if t < steps[i] {
                let f: Double = t / steps[i]
                let smooth: Double = f * f * (3 - 2 * f)
                switch i {
                case 0: return (0.62 + 0.38 * smooth, names[0])
                case 1: return (1, names[1])
                case 2: return (1 - 0.38 * smooth, names[2])
                default: return (0.62, names[3])
                }
            }
            t -= steps[i]
        }
        return (0.62, "")
    }

    private var setup: some View {
        @Bindable var prefs = prefs
        let last = store.book.sessions.keys.max().flatMap { store.book.sessions[$0]?.last }
        return VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let last, last != prefs.meditationSeconds { Chip(text: L("+15 с к прошлой", "+15 s to the last"), icon: "sf:arrow.up.right", on: prefs.meditationSeconds == last + 15, color: MeditationView.hue) { prefs.meditationSeconds = min(86400, last + 15) } }
                    ForEach([1, 3, 5, 10, 15, 20, 30, 45, 60], id: \.self) { m in
                        Chip(text: L("\(m) мин", "\(m) min"), on: prefs.meditationSeconds == m * 60, color: MeditationView.hue) { prefs.meditationSeconds = m * 60 }
                    }
                }
            }
            HStack {
                Stepper(value: $prefs.meditationSeconds, in: 15...7200, step: 15) { Text(L("Точнее: ", "Exactly: ") + Fmt.timer(prefs.meditationSeconds)).font(.subheadline) }
            }
            Toggle(L("Колокол в начале и в конце", "Bell at the start and the end"), isOn: $prefs.meditationBell).font(.subheadline)
            Button { timer.begin(prefs.meditationSeconds); Haptic.firm() } label: { Label(L("Начать", "Start"), systemImage: "play.fill") }.buttonStyle(MainButton(color: MeditationView.hue))
        }
    }

    private var breaths: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach(Breath.all) { b in Chip(text: b.title, on: pattern == b.id, color: MeditationView.hue) { pattern = b.id } } }
        }
    }

    private var history: some View {
        let sessions = store.book.sessions
        let total = sessions.values.flatMap { $0 }.reduce(0, +)
        var streak = 0, d = store.today
        if (sessions[d] ?? []).isEmpty { d = d - 1 }
        while !(sessions[d] ?? []).isEmpty { streak += 1; d = d - 1 }
        return VStack(spacing: 11) {
            HStack(spacing: 10) {
                StatTile(title: L("Дней подряд", "Days in a row"), value: "\(streak)", icon: "flame.fill", color: .warn)
                StatTile(title: L("Сеансов", "Sessions"), value: "\(sessions.values.reduce(0) { $0 + $1.count })", icon: "leaf.fill", color: MeditationView.hue)
                StatTile(title: L("Всего", "Total"), value: Fmt.duration(minutes: total / 60), icon: "clock.fill")
            }
            Card(padding: 13) {
                HeatMap(from: store.today - 364, to: store.today, color: MeditationView.hue, value: { d in
                    let s = (sessions[d] ?? []).reduce(0, +)
                    return s == 0 ? nil : min(1, Double(s) / 900)
                }, tap: { d in
                    let s = (sessions[d] ?? []).reduce(0, +)
                    Snack.shared.show("\(Names.dayMonth(d, today: store.today)): \(Fmt.timer(s))", icon: "leaf.fill")
                })
            }
        }
    }
}
