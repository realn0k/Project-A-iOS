import SwiftUI

/// Every settings screen. The list and the search are built from this.
enum SettingsPage: String, CaseIterable, Identifiable {
    case profile, reminders, tasks, training, look, icon, tabs, lock, computer, updates, backup, export, reset, widgets, news, about

    struct Group: Identifiable {
        var id: String { title }
        var title: String
        var pages: [SettingsPage]
    }

    static var groups: [Group] {
        [
            Group(title: L("Работа приложения", "How it works"), pages: [.reminders, .tasks, .training]),
            Group(title: L("Вид", "Look"), pages: [.look, .icon, .tabs, .widgets]),
            Group(title: L("Данные и защита", "Data and privacy"), pages: [.lock, .computer, .backup, .export, .reset]),
            Group(title: L("Приложение", "App"), pages: [.updates, .news, .about]),
        ]
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .profile: return L("Профиль и нормы", "Profile and goals")
        case .reminders: return L("Уведомления", "Notifications")
        case .tasks: return L("Задачи и фокус", "Tasks and focus")
        case .training: return L("Тренировка и отдых", "Workout and rest")
        case .look: return L("Оформление", "Appearance")
        case .icon: return L("Иконка приложения", "App icon")
        case .tabs: return L("Вкладки и главный экран", "Tabs and home screen")
        case .lock: return L("Код-пароль", "Passcode")
        case .computer: return L("Компьютер", "Computer")
        case .updates: return L("Обновления", "Updates")
        case .backup: return L("Резервные копии", "Backups")
        case .export: return L("Таблицы для Excel", "Spreadsheets")
        case .reset: return L("Сброс", "Reset")
        case .widgets: return L("Виджеты и Siri", "Widgets and Siri")
        case .news: return L("Что нового", "What is new")
        case .about: return L("О приложении", "About")
        }
    }

    var icon: String {
        switch self {
        case .profile: return "person.fill"
        case .reminders: return "bell.badge.fill"
        case .tasks: return "checklist"
        case .training: return "dumbbell.fill"
        case .look: return "paintpalette.fill"
        case .icon: return "app.fill"
        case .tabs: return "square.grid.2x2.fill"
        case .lock: return "lock.fill"
        case .computer: return "desktopcomputer"
        case .updates: return "arrow.down.circle.fill"
        case .backup: return "externaldrive.fill"
        case .export: return "tablecells.fill"
        case .reset: return "trash.fill"
        case .widgets: return "rectangle.3.group.fill"
        case .news: return "sparkles"
        case .about: return "info.circle.fill"
        }
    }

    var color: String {
        switch self {
        case .profile, .tasks, .computer: return "#0A84FF"
        case .reminders, .training, .reset: return "#FF453A"
        case .look: return "#BF5AF2"
        case .icon: return "#5E5CE6"
        case .tabs, .export: return "#30D158"
        case .lock, .about: return "#8E8E93"
        case .updates: return "#64D2FF"
        case .backup: return "#FF9F0A"
        case .widgets: return "#66D4CF"
        case .news: return "#FF9F0A"
        }
    }

    /// Extra words for the search, in both languages.
    var words: String {
        switch self {
        case .profile: return "вес рост возраст пол цель белок калории бжу вода норма weight height age sex protein calories macros"
        case .reminders: return "напоминания тихие часы звук бейдж утро вечер вода отложить reminders quiet hours sound badge snooze morning evening"
        case .tasks: return "свайп группировка порядок перенос пункты помодоро перерыв swipe group order carry pomodoro break"
        case .training: return "таймер отдых гриф rpe подход экран timer rest bar set screen awake"
        case .look: return "тема цвет фон шрифт анимация размытие вибрация звук свечение theme color font animation blur haptics sound glow"
        case .icon: return "значок ярлык home screen"
        case .tabs: return "порядок скрыть запуск подписи сегодня order hide start labels today"
        case .lock: return "face id пин пароль блокировка pin lock"
        case .computer: return "windows синхронизация wifi код адрес файл sync code address file"
        case .updates: return "github altstore версия version"
        case .backup: return "копия восстановить файл сохранить restore save"
        case .export: return "csv excel экспорт таблица export table"
        case .reset: return "удалить очистить стереть delete erase clear"
        case .widgets: return "экран блокировки команды shortcuts lock screen"
        case .news: return "версия изменения changes"
        case .about: return "версия приветствие данные version welcome privacy"
        }
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var notifier = Notifier.shared
    @State private var sync = Sync.shared
    @State private var lock = Lock.shared
    @State private var theme = Theme.shared
    @State private var query = ""

    var body: some View {
        @Bindable var prefs = prefs
        NavigationStack {
            List {
                if query.isEmpty {
                    Section { NavigationLink(value: SettingsPage.profile) { profile } }.rowBackground()
                    ForEach(SettingsPage.groups) { g in
                        Section(g.title) { ForEach(g.pages) { row($0) } }.rowBackground()
                    }
                    Section("Язык / Language") {
                        Picker("Язык / Language", selection: $prefs.english) {
                            Text("Русский").tag(false)
                            Text("English").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    .rowBackground()
                    Text("Project A \(AppInfo.version) (\(AppInfo.build))").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity).listRowBackground(Color.clear)
                } else {
                    let list = found
                    ForEach(list) { row($0) }.rowBackground()
                    if list.isEmpty { Text(L("Ничего не нашлось", "Nothing found")).foregroundStyle(.secondary).listRowBackground(Color.clear) }
                }
            }
            .page(L("Настройки", "Settings"), inline: true)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Найти настройку", "Find a setting"))
            .toolbar { CloseButton() }
            .navigationDestination(for: SettingsPage.self) { SettingsContent(kind: $0) }
            .animation(Motion.spring, value: query)
        }
        .sheetStyle()
        .onChange(of: prefs.english) { _, _ in
            // Texts that iOS keeps for us are made again in the new language.
            notifier.registerCategories()
            Launch.updateShortcuts()
            store.outside()
        }
    }

    private var found: [SettingsPage] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        return SettingsPage.allCases.filter { p in
            let hay = (p.title + " " + p.words).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    private func row(_ p: SettingsPage) -> some View {
        NavigationLink(value: p) { NavRow(title: p.title, icon: p.icon, color: p.color, note: note(p)) }
    }

    private var profile: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.fill").font(.title2).foregroundStyle(.white).frame(width: 54, height: 54).background(Color.accent.gradient, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(store.profile["name"].flatMap { $0.isEmpty ? nil : $0 } ?? SettingsPage.profile.title).font(.headline)
                Text(facts).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 5)
    }

    private var facts: String {
        var parts: [String] = []
        if let w = store.bodyWeight { parts.append("\(Fmt.num(w)) \(L("кг", "kg"))") }
        for m in store.tracked.prefix(3) {
            let g = store.goal(m)
            if g > 0 { parts.append("\(m.title.lowercased()) \(Fmt.whole(g)) \(m.unit)") }
        }
        return parts.isEmpty ? L("Укажи вес и цель, и я посчитаю нормы", "Add your weight and goal to get daily targets") : parts.joined(separator: " · ")
    }

    private func note(_ p: SettingsPage) -> String {
        switch p {
        case .reminders:
            if notifier.allowed == false { return L("Выключены в настройках iPhone", "Off in iPhone settings") }
            if !store.remindersOn { return L("Выключены", "Off") }
            let n = notifier.planned.filter { $0.kind != .refresh }.count
            return n == 0 ? "" : L("Запланировано: \(n)", "Scheduled: \(n)")
        case .look:
            let accent = AccentChoice.all.first { $0.id == theme.accentId }?.title ?? ""
            return "\(BackgroundChoice.find(theme.backgroundId).title) · \(accent.lowercased())"
        case .lock: return lock.enabled ? L("Включён", "On") : L("Выключен", "Off")
        case .computer: return sync.ready ? sync.status : L("Не подключён", "Not connected")
        case .updates: return sync.waiting.map { L("Есть версия \($0)", "Version \($0) is out") } ?? ""
        default: return ""
        }
    }
}

private struct SettingsContent: View {
    var kind: SettingsPage

    var body: some View {
        switch kind {
        case .profile: NormsView()
        case .reminders: ReminderPage()
        case .tasks: TaskPage()
        case .training: TrainingPage()
        case .look: LookPage()
        case .icon: AppIconPage()
        case .tabs: TabPage()
        case .lock: LockPage()
        case .computer: ComputerPage()
        case .updates: UpdatePage()
        case .backup: BackupPage()
        case .export: ExportPage()
        case .reset: ResetPage()
        case .widgets: WidgetPage()
        case .news: NewsPage()
        case .about: AboutPage()
        }
    }
}

// MARK: Notifications

struct ReminderPage: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var notifier = Notifier.shared

    var body: some View {
        @Bindable var prefs = prefs
        List {
            access
            Section {
                Toggle(isOn: store.profileFlag("remind", true)) { NavRow(title: L("Присылать напоминания", "Send reminders"), icon: "bell.fill", color: "#FF453A") }
                if store.remindersOn {
                    NavigationLink { PlannedPage() } label: { NavRow(title: L("Что запланировано", "What is scheduled"), icon: "list.bullet", color: "#0A84FF", note: planned) }
                    Button {
                        notifier.test()
                        Haptic.tap()
                        Snack.shared.show(L("Придёт через 3 секунды", "Arrives in 3 seconds"), icon: "bell.fill")
                    } label: { Label(L("Проверить уведомление", "Test notification"), systemImage: "bell.and.waves.left.and.right") }
                }
            }
            .rowBackground()
            if store.remindersOn {
                TaskReminders(r: $prefs.reminders)
                DayReminders(r: $prefs.reminders)
                WorkoutReminders(r: $prefs.reminders)
                FoodReminders(r: $prefs.reminders)
                BodyReminders(r: $prefs.reminders)
                QuietHours(r: $prefs.reminders)
                AlertLook(r: $prefs.reminders)
            }
        }
        .page(SettingsPage.reminders.title, inline: true)
        .animation(Motion.spring, value: prefs.reminders)
        .animation(Motion.spring, value: store.profile)
        .onAppear { notifier.refreshStatus() }
        .onChange(of: prefs.reminders) { old, new in
            if old.snooze != new.snooze { notifier.registerCategories() }
            store.outside()
        }
    }

    private var planned: String {
        let list = notifier.planned.filter { $0.kind != .refresh }
        guard let next = list.first(where: { $0.at > Date() }) else { return L("Пока ничего", "Nothing yet") }
        let when = "\(Names.relative(Day(next.at), today: store.today).lowercased()) \(Clock.text(Clock.minutes(of: next.at)))"
        return L("Всего \(list.count), ближайшее \(when)", "\(list.count) in total, next \(when)")
    }

    @ViewBuilder
    private var access: some View {
        if notifier.allowed != true {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label(notifier.allowed == nil ? L("Нужно разрешение iPhone", "iPhone needs your permission") : L("Уведомления выключены в настройках iPhone", "Notifications are off in iPhone settings"), systemImage: "bell.slash.fill").font(.headline).foregroundStyle(Color.warn)
                    Button(notifier.allowed == nil ? L("Разрешить", "Allow") : L("Открыть настройки iPhone", "Open iPhone settings")) {
                        if notifier.allowed == nil { notifier.ask() } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .buttonStyle(MainButton())
                }
                .padding(.vertical, 6)
            }
            .rowBackground()
        }
    }
}

/// Switch with a time that appears under it.
private struct TimedToggle: View {
    var title: String
    var icon: String
    var color: String
    var note: String = ""
    @Binding var on: Bool
    @Binding var time: Int

    var body: some View {
        Toggle(isOn: $on) { NavRow(title: title, icon: icon, color: color, note: note) }
        if on { TimeField(title: L("Во сколько", "At"), minutes: $time) }
    }
}

private struct TaskReminders: View {
    @Binding var r: ReminderSettings

    var body: some View {
        Section {
            Toggle(isOn: $r.tasks) { NavRow(title: L("Задачи по времени", "Tasks with a time"), icon: "checklist", color: "#0A84FF") }
            if r.tasks {
                TimedToggle(title: L("Задачи без времени", "Tasks without a time"), icon: "circle.dotted", color: "#8E8E93", on: Binding(get: { r.untimed != nil }, set: { r.untimed = $0 ? 12 * 60 : nil }),
                            time: Binding(get: { r.untimed ?? 720 }, set: { r.untimed = $0 }))
                Picker(L("Кнопка «Отложить»", "Snooze button"), selection: $r.snooze) { ForEach([5, 10, 15, 20, 30, 45, 60], id: \.self) { Text(Fmt.duration(minutes: $0)).tag($0) } }
                Toggle(L("Важные — ещё раз через 30 минут", "Important ones again after 30 minutes"), isOn: $r.again)
                Toggle(L("Скрывать названия задач", "Hide task titles"), isOn: $r.hideTitles)
            }
        } header: { Text(L("Задачи", "Tasks")) } footer: {
            Text(L("В самом уведомлении есть кнопки «Выполнено», «Отложить», «Через час» и «Завтра». Повтор до выполнения и несколько напоминаний задаются в задаче.", "The notification has Done, Snooze, In an hour and Tomorrow buttons. Several reminders and repeating until done are set in the task."))
        }
        .rowBackground()
    }
}

private struct DayReminders: View {
    @Binding var r: ReminderSettings

    var body: some View {
        Section {
            TimedToggle(title: L("План на день", "Morning plan"), icon: "sunrise.fill", color: "#FF9F0A", note: L("Задачи, тренировка и добавки одним сообщением", "Tasks, workout and supplements in one message"), on: $r.morning, time: $r.morningTime)
            TimedToggle(title: L("Итоги дня", "Day review"), icon: "moon.stars.fill", color: "#5E5CE6", note: L("Что сделано и что осталось", "What is done and what is left"), on: $r.evening, time: $r.eveningTime)
            TimedToggle(title: L("Серия под угрозой", "Streak at risk"), icon: "flame.fill", color: "#FF7A45", note: L("Если привычка от 3 дней ещё не отмечена", "When a habit of 3 days or more is not ticked"), on: $r.streak, time: $r.streakTime)
            TimedToggle(title: L("Запись в дневник", "Journal entry"), icon: "book.closed.fill", color: "#AC8E68", on: $r.journal, time: $r.journalTime)
            TimedToggle(title: L("Итоги недели", "Week in review"), icon: "chart.bar.fill", color: "#30D158", note: L("По воскресеньям", "On Sundays"), on: $r.weekly, time: $r.weeklyTime)
        } header: { Text(L("Ритм дня", "Daily rhythm")) }
        .rowBackground()
    }
}

private struct WorkoutReminders: View {
    @Binding var r: ReminderSettings
    @Environment(Store.self) private var store

    var body: some View {
        Section {
            TimedToggle(title: L("Тренировка", "Workout"), icon: "dumbbell.fill", color: "#FF453A", note: L("В день тренировки: что делать и где прибавить вес", "On workout days: what to do and where to add weight"), on: store.profileFlag("remindWorkout", true),
                        time: Binding(get: { store.workoutTime }, set: { store.setProfile("workoutTime", Clock.text($0)) }))
            if store.flag("remindWorkout", true) {
                Picker(L("Предупредить заранее", "Warn in advance"), selection: $r.workoutBefore) {
                    Text(L("Нет", "No")).tag(0)
                    ForEach([15, 30, 45, 60, 90, 120], id: \.self) { Text(L("За \(Fmt.duration(minutes: $0))", "\(Fmt.duration(minutes: $0)) before")).tag($0) }
                }
            }
            Toggle(isOn: $r.missedWorkout) { NavRow(title: L("Тренировка не отмечена", "Workout is not logged"), icon: "questionmark.circle.fill", color: "#8E8E93", note: L("Вечером в 21:30, если день остался пустым", "At 21:30 when the day stayed empty")) }
        } header: { Text(L("Тренировки", "Workouts")) }
        .rowBackground()
    }
}

private struct FoodReminders: View {
    @Binding var r: ReminderSettings
    @Environment(Store.self) private var store

    var body: some View {
        let times = store.foodTimes, keys = store.foodKeys
        Section {
            Toggle(isOn: store.profileFlag("remindNutr", true)) { NavRow(title: L("Добрать норму", "Reach the goals"), icon: "fork.knife", color: "#FF9F0A", note: L("Если к этому времени чего-то не хватает", "When something is missing by that time")) }
            if store.flag("remindNutr", true) {
                ForEach(Array(times.enumerated()), id: \.offset) { i, m in
                    TimeField(title: L("Проверка \(i + 1)", "Check \(i + 1)"), minutes: Binding(get: { m }, set: { new in
                        var list = times
                        if list.indices.contains(i) { list[i] = new }
                        save(list)
                    }))
                }
                .onDelete { set in
                    var list = times
                    list.remove(atOffsets: set)
                    save(list)
                }
                if times.count < 5 { Button(L("Добавить время", "Add a time"), systemImage: "plus") { save(times + [min(23 * 60, (times.last ?? 720) + 120)]) } }
                Flow(spacing: 7) {
                    ForEach(store.tracked.filter { !$0.isLimit }) { m in
                        Chip(text: m.title, icon: "sf:" + m.icon, on: keys.contains(m), color: Color(hex: m.color)) {
                            let list = keys.contains(m) ? keys.filter { $0 != m } : keys + [m]
                            store.setProfile("remindNutrKeys", list.isEmpty ? "-" : list.map(\.key).joined(separator: ","))
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            Toggle(isOn: $r.water) { NavRow(title: L("Вода", "Water"), icon: "drop.fill", color: "#64D2FF", note: L("Пока дневная норма не выпита", "Until the daily goal is reached")) }
            if r.water {
                TimeField(title: L("С", "From"), minutes: $r.waterFrom)
                TimeField(title: L("До", "To"), minutes: $r.waterTo)
                Picker(L("Как часто", "How often"), selection: $r.waterEvery) { ForEach([60, 90, 120, 180, 240], id: \.self) { Text(L("Каждые \(Fmt.duration(minutes: $0))", "Every \(Fmt.duration(minutes: $0))")).tag($0) } }
            }
            Toggle(isOn: $r.supplements) { NavRow(title: L("Добавки", "Supplements"), icon: "pills.fill", color: "#BF5AF2", note: L("Время задаётся в карточке добавки", "The time is set in each supplement")) }
        } header: { Text(L("Питание и добавки", "Food and supplements")) } footer: { Text(L("Время проверки удаляется свайпом влево.", "Swipe a check left to delete it.")) }
        .rowBackground()
    }

    private func save(_ list: [Int]) { store.setProfile("remindNutrTimes", list.isEmpty ? "-" : Set(list).sorted().map(Clock.text).joined(separator: ",")) }
}

private struct BodyReminders: View {
    @Binding var r: ReminderSettings

    var body: some View {
        Section(L("Тело", "Body")) {
            TimedToggle(title: L("Взвеситься", "Weigh in"), icon: "scalemass.fill", color: "#AC8E68", on: $r.weigh, time: $r.weighTime)
            if r.weigh { WeekdayPicker(mask: $r.weighMask).padding(.vertical, 4) }
            Toggle(isOn: $r.measure) { NavRow(title: L("Замеры и фото", "Measurements and photos"), icon: "ruler.fill", color: "#66D4CF", note: L("Первого числа каждого месяца", "On the first day of each month")) }
        }
        .rowBackground()
    }
}

private struct QuietHours: View {
    @Binding var r: ReminderSettings

    var body: some View {
        Section {
            Toggle(isOn: $r.quiet) { NavRow(title: L("Тихие часы", "Quiet hours"), icon: "moon.zzz.fill", color: "#312E81") }
            if r.quiet {
                TimeField(title: L("С", "From"), minutes: $r.quietFrom)
                TimeField(title: L("До", "To"), minutes: $r.quietTo)
                Picker(L("Задачи и добавки", "Tasks and supplements"), selection: $r.quietMode) {
                    Text(L("Прислать после", "Send afterwards")).tag(ReminderSettings.Quiet.shift)
                    Text(L("Не присылать", "Do not send")).tag(ReminderSettings.Quiet.skip)
                }
            }
        } footer: { if r.quiet { Text(L("Остальные напоминания в это время не приходят. Таймеры отдыха и фокуса звонят всегда.", "Other reminders are skipped during this time. Rest and focus timers always ring.")) } }
        .rowBackground()
    }
}

private struct AlertLook: View {
    @Binding var r: ReminderSettings

    var body: some View {
        Section(L("Звук и значок", "Sound and badge")) {
            Picker(selection: $r.sound) {
                ForEach(Notifier.sounds, id: \.id) { s in Text(L(s.ru, s.en)).tag(s.id) }
            } label: { Label(L("Звук", "Sound"), systemImage: "speaker.wave.2.fill") }
            Toggle(L("Число дел на иконке", "Task count on the icon"), isOn: $r.badge)
        }
        .rowBackground()
        .onChange(of: r.sound) { _, id in Sound.play(id, force: true) }
    }
}

/// The nearest reminders by day.
struct PlannedPage: View {
    @State private var notifier = Notifier.shared

    private struct DayGroup: Identifiable {
        var day: Day
        var list: [Reminder]
        var id: Day { day }
    }

    var body: some View {
        let now = Date()
        let live = notifier.planned.filter { $0.kind != .refresh && $0.at > now }
        let groups = Dictionary(grouping: live) { Day($0.at) }.map { DayGroup(day: $0.key, list: $0.value) }.sorted { $0.day < $1.day }
        List {
            ForEach(groups) { g in
                Section(Names.relative(g.day, today: Store.shared.today)) {
                    ForEach(g.list) { r in
                        HStack(alignment: .top, spacing: 12) {
                            Text(Clock.text(Clock.minutes(of: r.at))).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.accent).frame(width: 48, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.title).font(.subheadline.weight(.medium))
                                if !r.body.isEmpty { Text(r.body).font(.caption).foregroundStyle(.secondary).lineLimit(3) }
                            }
                        }
                    }
                }
                .rowBackground()
            }
            if groups.isEmpty { EmptyState(icon: "bell.slash", title: L("Ничего не запланировано", "Nothing is scheduled")).listRowBackground(Color.clear) }
        }
        .page(L("Запланировано", "Scheduled"), inline: true)
        .safeAreaInset(edge: .bottom) {
            Text(L("iPhone хранит до 64 уведомлений, поэтому план обновляется при каждом изменении и раз в день.", "iPhone keeps up to 64 notifications, so the plan is renewed with every change and once a day.")).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
        }
    }
}

// MARK: Tasks and workouts

struct TaskPage: View {
    @Environment(Prefs.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        List {
            Section(L("Список на день", "Day list")) {
                Picker(L("Группировать", "Group by"), selection: $prefs.taskGroup) {
                    Text(L("По времени дня", "Time of day")).tag("time")
                    Text(L("По спискам", "Lists")).tag("list")
                    Text(L("По важности", "Priority")).tag("priority")
                    Text(L("Не группировать", "No groups")).tag("none")
                }
                Picker(L("Порядок", "Order"), selection: $prefs.taskSort) {
                    Text(L("По времени", "By time")).tag("auto")
                    Text(L("По важности", "By priority")).tag("priority")
                    Text(L("Вручную", "Manual")).tag("manual")
                }
                Toggle(L("Показывать сделанные", "Show finished"), isOn: $prefs.showDone)
                Toggle(L("Компактные строки", "Compact rows"), isOn: $prefs.compactTasks)
            }
            .rowBackground()
            Section {
                swipe(L("Вправо", "Right"), "arrow.right", $prefs.swipeRight)
                swipe(L("Влево", "Left"), "arrow.left", $prefs.swipeLeft)
            } header: { Text(L("Свайп по задаче", "Swipes")) } footer: { Text(L("Проведи до конца, чтобы действие сработало сразу.", "Swipe all the way to run the action at once.")) }
            .rowBackground()
            Section {
                Toggle(L("Переносить несделанное на сегодня", "Carry unfinished tasks to today"), isOn: $prefs.carryOver)
                Toggle(L("Все пункты сделаны — задача сделана", "Finish the task with its last step"), isOn: $prefs.subtasksFinish)
                Picker(L("Напоминание", "Reminder"), selection: $prefs.defaultAlert) { ForEach([0, 5, 10, 15, 30, 60, 120, 1440], id: \.self) { Text(AlertText.title($0)).tag($0) } }
            } header: { Text(L("Поведение", "Behaviour")) } footer: { Text(L("Переносятся только разовые задачи, повторяющиеся остаются в своих днях. Напоминание ставится само, когда у новой задачи есть время.", "Only one-off tasks are carried over, repeating ones stay on their days. The reminder is set when a new task has a time.")) }
            .rowBackground()
            Section {
                Stepper(value: $prefs.focusMinutes, in: 5...180, step: 5) { LabeledContent(L("Работа", "Work"), value: Fmt.duration(minutes: prefs.focusMinutes)) }
                Stepper(value: $prefs.breakMinutes, in: 1...60, step: 1) { LabeledContent(L("Перерыв", "Break"), value: Fmt.duration(minutes: prefs.breakMinutes)) }
            } header: { Text(L("Таймер фокуса", "Focus timer")) } footer: { Text(L("Время фокуса записывается в задачу и попадает в статистику.", "Focus time is saved to the task and counted in statistics.")) }
            .rowBackground()
        }
        .page(SettingsPage.tasks.title, inline: true)
    }

    private func swipe(_ title: String, _ icon: String, _ value: Binding<String>) -> some View {
        Picker(selection: value) {
            Text(L("Выполнить", "Done")).tag("done")
            Text(L("Перенести на завтра", "Move to tomorrow")).tag("tomorrow")
            Text(L("Пропустить", "Skip")).tag("skip")
            Text(L("Начать фокус", "Start focus")).tag("focus")
            Text(L("Изменить", "Edit")).tag("edit")
            Text(L("Удалить", "Delete")).tag("delete")
        } label: { Label(title, systemImage: icon) }
    }
}

struct TrainingPage: View {
    @Environment(Prefs.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        List {
            Section {
                Toggle(L("Запускать после подхода", "Start after a set"), isOn: $prefs.restAuto)
                Picker(L("Базовые упражнения", "Compound lifts"), selection: $prefs.restSeconds) { ForEach(seconds(prefs.restSeconds), id: \.self) { Text(Fmt.timer($0)).tag($0) } }
                Picker(L("Изолирующие", "Isolation"), selection: $prefs.restIso) {
                    Text(L("Столько же", "The same")).tag(0)
                    ForEach(seconds(prefs.restIso), id: \.self) { Text(Fmt.timer($0)).tag($0) }
                }
            } header: { Text(L("Таймер отдыха", "Rest timer")) } footer: { Text(L("Идёт на экране блокировки. Когда закончится, придёт уведомление с кнопкой «+30 секунд».", "It runs on the lock screen and ends with a notification that has a +30 seconds button.")) }
            .rowBackground()
            Section {
                Toggle(L("Галочка записывает вес и повторы", "Ticking logs weight and reps"), isOn: $prefs.askLog)
                Toggle(L("Записывать усилие (RPE)", "Log effort (RPE)"), isOn: $prefs.askEffort)
                Toggle(L("Не гасить экран на тренировке", "Keep the screen on"), isOn: $prefs.keepAwake)
                NumberField(title: L("Вес грифа", "Bar weight"), value: $prefs.barWeight, step: 2.5, range: 0...50, unit: L("кг", "kg"), digits: 1)
            } header: { Text(L("Запись", "Logging")) } footer: { Text(L("Галочка на упражнении отмечает все подходы с числами, которые видны в карточке. По ним считается прибавка на следующий раз.", "Ticking an exercise logs all its sets with the numbers on its card. The next targets are based on them.")) }
            .rowBackground()
            Section(L("Что показывать", "What to show")) {
                Toggle(L("Полоса недели", "Week strip"), isOn: $prefs.weekStrip)
                Toggle(L("Сводка по мышцам", "Muscle summary"), isOn: $prefs.muscleSummary)
                Toggle(L("Цели прогрессии", "Progression targets"), isOn: $prefs.targets)
                Toggle(L("Прошлый результат", "Last result"), isOn: $prefs.lastResult)
                Toggle(L("Заметки дня", "Day notes"), isOn: $prefs.dayNotes)
            }
            .rowBackground()
        }
        .page(SettingsPage.training.title, inline: true)
        .keyboardDone()
    }

    /// The usual steps, plus the value set before.
    private func seconds(_ now: Int) -> [Int] {
        let list = [30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300]
        return list.contains(now) || now <= 0 ? list : (list + [now]).sorted()
    }
}
