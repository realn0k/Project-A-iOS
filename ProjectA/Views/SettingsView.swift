import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

// «Ещё»: профиль и все настройки, как «Настройки» на компьютере
struct SettingsView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService
    @EnvironmentObject var lock: LockManager
    @State private var showPrograms = false
    @AppStorage("startTab") private var startTab = 0
    @AppStorage("english") private var english = false
    @AppStorage("lcMode") private var lcMode = false
    @AppStorage("shareJournal") private var shareJournal = false
    @State private var progressSheet = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        ProfileView()
                    } label: {
                        HStack(spacing: 14) {
                            Text(initial)
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .frame(width: 56, height: 56)
                                .background(Circle().fill(Color.accentColor.gradient))
                                .foregroundStyle(.white)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.userName.isEmpty ? tr("Профиль", "Profile") : store.userName).font(.title3.bold())
                                Text(profileLine).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    Button { progressSheet = true } label: { Label(tr("Прогресс и календарь","Progress and calendar"),systemImage:"chart.bar.fill") }
                        .sheet(isPresented:$progressSheet) { ProgressTab() }
                }
                Section {
                    Picker("Язык / Language",selection:$english) {
                        Text("Русский").tag(false)
                        Text("English").tag(true)
                    }
                    Picker(tr("Экран при запуске","Start screen"),selection:$startTab) {
                        Text(tr("Тренировка","Workout")).tag(0)
                        Text(tr("Задачи","Tasks")).tag(5)
                        Text(tr("Питание","Nutrition")).tag(1)
                        Text(tr("Добавки","Supplements")).tag(2)
                    }
                    Toggle("LiveContainer",isOn:$lcMode)
                } header: { Text(tr("Приложение","App")) } footer: {
                    Text(tr("Режим LiveContainer использует код вместо Face ID и отключает смену иконки и системные виджеты.","LiveContainer mode uses your PIN instead of Face ID and disables icon changes and system widgets."))
                }
                Section(tr("Конфиденциальность","Privacy")) {
                    Toggle(tr("Отправлять дневник на ПК без шифрования","Send journal to PC without encryption"),isOn:$shareJournal)
                        .onChange(of:shareJournal) { _,on in
                            if on { store.write(DayBook.file,store.book.lines) }
                        }
                }

                Section(tr("Тренировки", "Workouts")) {
                    Button {
                        showPrograms = true
                    } label: {
                        row(tr("Программы", "Programs"), "list.bullet.rectangle.portrait.fill", .blue, value: store.programName)
                    }
                    NavigationLink {
                        ExerciseLibraryView()
                    } label: {
                        row(tr("Справочник упражнений", "Exercise library"), "book.fill", .orange, value: String(store.library.count))
                    }
                    NavigationLink {
                        TrainingSettingsView()
                    } label: {
                        row(tr("Тренировка и таймер", "Workout and timer"), "timer", .green)
                    }
                }

                Section(tr("Питание и напоминания", "Nutrition and reminders")) {
                    NavigationLink {
                        NutritionSettingsView()
                    } label: {
                        row(tr("Нормы питания", "Nutrition targets"), "fork.knife", .green)
                    }
                    NavigationLink {
                        RemindersView()
                    } label: {
                        row(tr("Напоминания", "Reminders"), "bell.badge.fill", .red, value: store.remindOn ? tr("вкл", "on") : tr("выкл", "off"))
                    }
                }

                Section(tr("Оформление и защита", "Appearance and security")) {
                    NavigationLink {
                        FeaturesView()
                    } label: {
                        row(tr("Функции", "Features"), "switch.2", .pink)
                    }
                    NavigationLink {
                        AppearanceView()
                    } label: {
                        row(tr("Оформление", "Appearance"), "paintpalette.fill", .purple, value: Palette.accentNames[Palette.accentIndex])
                    }
                    NavigationLink {
                        IconPickerView()
                    } label: {
                        row(tr("Иконка приложения", "App icon"), "app.badge.fill", .indigo)
                    }
                    NavigationLink {
                        SecuritySettingsView()
                    } label: {
                        row(tr("Код-пароль", "Passcode"), "lock.fill", .gray, value: lock.enabled ? tr("вкл", "on") : tr("выкл", "off"))
                    }
                }

                Section(tr("Данные", "Data")) {
                    NavigationLink {
                        SyncView()
                    } label: {
                        row(tr("Компьютер и обновления", "Computer and updates"), "arrow.triangle.2.circlepath", .teal, value: syncValue)
                            .symbolEffect(.pulse, isActive: sync.autoBusy)
                    }
                    NavigationLink {
                        DataView()
                    } label: {
                        row(tr("Резервная копия и сброс", "Backup and reset"), "externaldrive.fill", .brown)
                    }
                }

                Section {
                    LabeledContent(tr("Версия", "Version"), value: AppInfo.label)
                } footer: {
                    Text(tr("Project A для iPhone 13 · iOS 17+. Те же данные, что на компьютере: автосинхронизация по Wi-Fi, режиму модема (USB, Bluetooth) или файлом.", "Project A for iPhone · iOS 17+. Sync over Wi-Fi, Personal Hotspot (USB, Bluetooth) or by file."))
                }
            }
            .themedList()
            .navigationTitle(tr("Ещё", "More"))
            .sheet(isPresented: $showPrograms) {
                ProgramsView()
                    .environmentObject(store)
            }
        }
    }

    private var initial: String {
        let n = store.userName.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "A" : String(n.prefix(1)).uppercased()
    }

    private var profileLine: String {
        var parts: [String] = []
        if !store.goal.isEmpty { parts.append(Names.goal(store.goal)) }
        if !store.level.isEmpty { parts.append(Names.level(store.level)) }
        if store.bodyWeight > 0 { parts.append(Fmt.show(store.bodyWeight) + tr(" кг", " kg")) }
        return parts.isEmpty ? tr("Заполни, чтобы считать нормы", "Fill it up to count the standards.") : parts.joined(separator: " · ")
    }

    private var syncValue: String {
        if sync.autoBusy { return tr("синхронизация…", "Synchronization...") }
        if !store.changedFiles.isEmpty { return sync.autoOn ? tr("отправляю…", "I'm sending...") : tr("есть изменения", "There are changes.") }
        if sync.autoOn && sync.online { return tr("авто", "auto") }
        return sync.online ? tr("на связи", "Communications") : ""
    }

    private func row(_ title: String, _ icon: String, _ color: Color, value: String = "") -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color))
            Text(title).foregroundStyle(Color.primary)
            Spacer()
            if !value.isEmpty {
                Text(value).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

// MARK: - Профиль

struct ProfileView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var sex = ""
    @State private var age = ""
    @State private var weight = ""
    @State private var height = ""
    @State private var goal = ""
    @State private var level = ""
    @State private var customPerKg = false
    @State private var perKg = 1.8
    @State private var loaded = false

    var body: some View {
        Form {
            Section(tr("О себе", "About you")) {
                TextField(tr("Имя", "Name"), text: $name)
                Picker(tr("Пол", "Sex"), selection: $sex) {
                    Text("—").tag("")
                    Text(tr("Мужской", "Male")).tag("m")
                    Text(tr("Женский", "Female")).tag("f")
                }
                numberRow(tr("Возраст", "Age"), $age, tr("лет", "years"), .numberPad)
                numberRow(tr("Вес", "Weight"), $weight, tr("кг", "kg"), .decimalPad)
                numberRow(tr("Рост", "Height"), $height, tr("см", "cm"), .decimalPad)
            }
            Section(tr("Цель и опыт", "Goal and experience")) {
                Picker(tr("Цель", "Goal"), selection: $goal) {
                    Text("—").tag("")
                    ForEach(Names.goalKeys, id: \.self) { Text(Names.goal($0)).tag($0) }
                }
                Picker(tr("Опыт", "Experience"), selection: $level) {
                    Text("—").tag("")
                    ForEach(Names.levelKeys, id: \.self) { Text(Names.level($0)).tag($0) }
                }
            }
            Section {
                Toggle(tr("Своё значение", "Custom value"), isOn: $customPerKg)
                if customPerKg {
                    Stepper(value: $perKg, in: 1.0...3.0, step: 0.1) {
                        Text(Fmt.show(perKg) + tr(" г на 1 кг", " g/ 1 kg"))
                    }
                }
                LabeledContent(tr("Дневная норма", "Daytime"), value: proteinText)
            } header: {
                Text(tr("Белок", "Protein"))
            } footer: {
                Text(tr("Рекомендация для тебя: ", "Recommendation for you: ") + Fmt.show(recommended) + tr(" г на 1 кг — по цели, полу и возрасту.", " g per kg based on goal, sex and age."))
            }
            Section {
                Text(bmiText).foregroundStyle(.secondary)
            }
        }
        .themedList()
        .navigationTitle(tr("Профиль", "Profile"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Сохранить", "Save")) { save() }.bold()
            }
        }
        .onAppear(perform: load)
    }

    private func numberRow(_ title: String, _ text: Binding<String>, _ unit: String, _ kb: UIKeyboardType) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", text: text)
                .keyboardType(kb)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            Text(unit).foregroundStyle(.secondary).frame(width: 30, alignment: .leading)
        }
    }

    private var w: Double { Fmt.parse(weight) ?? 0 }
    private var recommended: Double { DataStore.recommendPerKg(sex: sex, age: Int(age) ?? 0, goal: goal) }
    private var proteinText: String {
        let k = customPerKg ? perKg : recommended
        return w > 0 ? Fmt.whole(w * k) + tr(" г в день", " g/day") : tr("укажи вес", "Show me the weight.")
    }

    private var bmiText: String {
        let h = (Fmt.parse(height) ?? 0) / 100
        guard w > 0, h > 0 else { return tr("Введи вес и рост — посчитаю индекс массы тела.", "Enter weight and height, I'll calculate the body weight index.") }
        let b = w / (h * h)
        let label = b < 18.5 ? tr("ниже нормы", "below standard") : (b < 25 ? tr("норма", "target") : (b < 30 ? tr("выше нормы", "above") : tr("ожирение", "Obesity")))
        return tr("ИМТ ", "BMI ") + Fmt.show(b) + " — " + label
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        name = store.userName
        sex = store.sex
        age = store.age > 0 ? String(store.age) : ""
        weight = store.bodyWeight > 0 ? Fmt.show(store.bodyWeight) : ""
        height = store.height > 0 ? Fmt.show(store.height) : ""
        goal = store.goal
        level = store.level
        customPerKg = store.customPerKg
        perKg = store.proteinPerKg
    }

    private func save() {
        let a = Int(age.trimmingCharacters(in: .whitespaces)) ?? 0
        let h = Fmt.parse(height) ?? 0
        if (!age.isEmpty && (a < 10 || a > 100)) || (!weight.isEmpty && (w < 25 || w > 350)) || (!height.isEmpty && (h < 100 || h > 250)) {
            Haptic.error()
            return
        }
        store.setProfile([
            ("name", name.trimmingCharacters(in: .whitespaces)),
            ("sex", sex),
            ("age", String(a)),
            ("height", Fmt.file(h)),
            ("goal", goal),
            ("level", level),
            ("customPerKg", customPerKg ? "1" : "0"),
            ("proteinPerKg", Fmt.file(perKg))
        ])
        if w > 0 && abs(w - store.bodyWeight) > 0.001 { store.setBodyWeight(w) }
        Haptic.done()
        dismiss()
    }
}

// MARK: - Оформление

struct AppearanceView: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        Form {
            Section(tr("Акцент", "Focus")) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                    ForEach(Palette.accentKeys.indices, id: \.self) { i in
                        Button {
                            Haptic.tap()
                            store.setProfile([("themeAccent", Palette.accentKeys[i])])
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: Palette.accentHex[i]))
                                    .frame(width: 40, height: 40)
                                    .overlay(
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundStyle(.white)
                                            .opacity(store.themeAccent == Palette.accentKeys[i] ? 1 : 0)
                                    )
                                Text(Palette.accentNames[i]).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 8)
            }
            Section {
                ForEach(Palette.bgKeys.indices, id: \.self) { i in
                    Button {
                        Haptic.tap()
                        store.setProfile([("themeBg", Palette.bgKeys[i])])
                    } label: {
                        HStack(spacing: 14) {
                            ZStack(alignment: .bottomTrailing) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(hex: Palette.bgHex[i][0]))
                                    .frame(width: 54, height: 38)
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(hex: Palette.bgHex[i][1]))
                                    .frame(width: 34, height: 20)
                                    .padding(5)
                            }
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.15)))
                            Text(Palette.bgNames[i]).foregroundStyle(Color.primary)
                            Spacer()
                            if store.themeBg == Palette.bgKeys[i] {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor).font(.headline)
                            }
                        }
                    }
                }
            } header: {
                Text(tr("Фон", "Background"))
            } footer: {
                Text(tr("Те же темы, что на компьютере — после синхронизации совпадут.", "The same topics that are on the computer will match after sync."))
            }
        }
        .themedList()
        .navigationTitle(tr("Оформление", "Appearance"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Напоминания

struct RemindersView: View {
    @AppStorage("quietHours") private var quietHours = 0
    @AppStorage("privateTasks") private var privateTasks = false
    @EnvironmentObject var store: DataStore
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Form {
            if status == .denied {
                Section {
                    Label(tr("Уведомления выключены в настройках iPhone", "Notifications are off in iPhone settings"), systemImage: "bell.slash.fill")
                        .foregroundStyle(Color.warnOrange)
                    Button(tr("Открыть настройки iPhone", "Open iPhone settings")) {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                }
            }
            Section {
                Toggle(tr("Напоминания", "Reminders"), isOn: Binding(get: { store.remindOn }, set: { store.setProfile([("remind", $0 ? "1" : "0")]) }))
            } footer: {
                Text(tr("Добавки, тренировка и питание. Приходят, даже когда приложение закрыто.", "Tasks, supplements, workouts and nutrition."))
            }
            if store.remindOn {
                Section {
                    Picker(selection:$quietHours) {
                        Text(tr("Выкл","Off")).tag(0)
                        Text("22:00 – 08:00").tag(1)
                        Text("23:00 – 07:00").tag(2)
                        Text("21:00 – 09:00").tag(3)
                    } label: { Label(tr("Тихие часы","Quiet hours"),systemImage:"moon.stars.fill") }
                    .onChange(of:quietHours) { _,_ in Reminders.reschedule(store) }
                } footer: {
                    Text(tr("В это время пропускаем плановые уведомления. Таймеры продолжают работать.","Scheduled reminders are skipped during quiet hours. Active timers still ring."))
                }
                Section {
                    Toggle(tr("Цели на тренировку", "Targets for training"), isOn: Binding(get: { store.remindWorkout }, set: { store.setProfile([("remindWorkout", $0 ? "1" : "0")]) }))
                    if store.remindWorkout {
                        DatePicker(tr("Во сколько", "What time?"), selection: Binding(get: { Days.timeDate(store.workoutTime) },
                                                                    set: { store.setProfile([("workoutTime", Days.timeString($0))]) }),
                                   displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text(tr("Тренировка", "Workout"))
                } footer: {
                    Text(tr("В день тренировки: что сегодня делать и где прибавить вес или повторы.", "On the day of training, what to do today and where to add weight or re-play."))
                }

                Section {
                    Toggle(tr("Добрать норму", "Reach target"), isOn: Binding(get: { store.remindNutr }, set: { store.setProfile([("remindNutr", $0 ? "1" : "0")]) }))
                    if store.remindNutr {
                        ForEach(store.remindNutrTimes.indices, id: \.self) { i in
                            DatePicker(tr("Проверка \(i + 1)","Check \(i + 1)"), selection: nutrTimeBinding(i), displayedComponents: .hourAndMinute)
                        }
                        .onDelete { offsets in
                            var list = store.remindNutrTimes
                            list.remove(atOffsets: offsets)
                            store.setProfile([("remindNutrTimes", list.joined(separator: ","))])
                        }
                        if store.remindNutrTimes.count < 4 {
                            Button {
                                var list = store.remindNutrTimes
                                for t in ["20:00", "14:00", "17:00", "22:00", "12:00"] where !list.contains(t) {
                                    list.append(t)
                                    break
                                }
                                store.setProfile([("remindNutrTimes", list.sorted().joined(separator: ","))])
                            } label: {
                                Label(tr("Добавить время", "Add Time"), systemImage: "plus.circle")
                            }
                        }
                        ForEach(store.trackedList.filter { !Nutr.isLimit[$0] }, id: \.self) { n in
                            Toggle(Nutr.titles[n], isOn: nutrKeyBinding(n))
                        }
                    }
                } header: {
                    Text(tr("Питание", "Nutrition"))
                } footer: {
                    Text(tr("Напомню, если к этому времени не добрал выбранное. Смахни время влево, чтобы удалить.", "Get a reminder if you are below target by this time. Swipe left to remove a time."))
                }

                Section {
                    Toggle(tr("Скрывать названия задач","Hide task names"),isOn:$privateTasks)
                        .onChange(of:privateTasks) { _,_ in Reminders.reschedule(store) }
                } footer: {
                    Text(tr("Укажите время в задаче. Выполненные задачи пропускаются. Напоминания на одно время объединяются.","Set a time in each task. Completed tasks are skipped. Tasks due together share one reminder."))
                }
                Section {
                    let count = store.supplements.filter { $0.remind && $0.active }.count
                    LabeledContent(tr("Добавки с напоминанием", "Supplements with reminders"), value: String(count))
                } footer: {
                    Text(tr("Время и напоминание для каждой добавки — во вкладке «Добавки», в настройке добавки.", "Edit reminder times in the Supplements tab."))
                }
            }
            Section {
                Button {
                    RestTimer.askPermission()
                    Reminders.test()
                } label: {
                    Label(tr("Проверить уведомление", "Test notification"), systemImage: "bell.and.waves.left.and.right")
                }
            }
        }
        .themedList()
        .navigationTitle(tr("Напоминания", "Reminders"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Reminders.status { status = $0 }
        }
    }

    private func nutrTimeBinding(_ i: Int) -> Binding<Date> {
        Binding(get: {
            let list = store.remindNutrTimes
            return i < list.count ? Days.timeDate(list[i]) : Days.today
        }, set: { d in
            var list = store.remindNutrTimes
            if i < list.count { list[i] = Days.timeString(d) }
            store.setProfile([("remindNutrTimes", DataStore.parseTimes(list.joined(separator: ",")).joined(separator: ","))])
        })
    }

    private func nutrKeyBinding(_ n: Int) -> Binding<Bool> {
        Binding(get: { store.remindNutrKeys.contains(n) }, set: { on in
            var keys = store.remindNutrKeys
            if on { if !keys.contains(n) { keys.append(n) } } else { keys.removeAll { $0 == n } }
            store.setProfile([("remindNutrKeys", keys.sorted().map { Nutr.keys[$0] }.joined(separator: ","))])
        })
    }
}

// MARK: - Тренировка и таймер (настройки этого iPhone)

struct TrainingSettingsView: View {
    @AppStorage("rest.seconds") private var restSeconds = 90
    @AppStorage("rest.auto") private var restAuto = false
    @AppStorage("askLog") private var askLog = true

    var body: some View {
        Form {
            Section {
                Picker(tr("Таймер отдыха", "Rest timer"), selection: $restSeconds) {
                    Text(tr("1 мин", "1 min")).tag(60)
                    Text(tr("1,5 мин", "1.5 min")).tag(90)
                    Text(tr("2 мин", "2 min")).tag(120)
                    Text(tr("3 мин", "3 minutes")).tag(180)
                }
                Toggle(tr("Таймер после галочки", "Timer after tick"), isOn: $restAuto)
            } header: {
                Text(tr("Отдых между подходами", "Rest between sets"))
            } footer: {
                Text(tr("Когда таймер закончится, придёт уведомление — даже если телефон заблокирован.", "When the timer is over, the notice will come, even if the phone is blocked."))
            }
            Section {
                Toggle(tr("Спрашивать вес и повторы", "Asking weight and repetition"), isOn: $askLog)
            } footer: {
                Text(tr("После галочки откроется запись подхода — по ней считаются цели: +1–2 повтора или +2,5–5 кг.", "The entry will open the entry for the set, which is defined as the objectives: +1–2 repeat or +2.5–5 kg."))
            }
        }
        .themedList()
        .navigationTitle(tr("Тренировка", "Workout"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Резервная копия и сброс

struct DataView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService
    @EnvironmentObject var lock: LockManager
    @EnvironmentObject var rest: RestTimer
    @Environment(\.dismiss) private var dismiss
    @State private var confirmWipe = false
    @State private var backupURL: URL? = nil
    @State private var importing = false
    @State private var restoreURL: URL? = nil
    @State private var message = ""
    @State private var food = false
    @State private var supps = false
    @State private var training = false
    @State private var programs = false
    @State private var profile = false
    @State private var confirmReset = false

    private static let dataType = UTType(exportedAs: "com.alikhan.projecta.data")

    var body: some View {
        Form {
            Section {
                Button {
                    backupURL = makeBackup()
                } label: {
                    Label(tr("Сохранить копию", "Save backup"), systemImage: "square.and.arrow.down")
                }
                if let u = backupURL {
                    ShareLink(item: u) {
                        Label(tr("Отправить «\(u.lastPathComponent)»","Share “\(u.lastPathComponent)”"), systemImage: "square.and.arrow.up")
                    }
                }
                Button {
                    importing = true
                } label: {
                    Label(tr("Восстановить из копии…", "Re-establish from the copy..."), systemImage: "clock.arrow.circlepath")
                }
            } header: {
                Text(tr("Резервная копия", "Backup"))
            } footer: {
                Text(tr("Копия — один файл .pab со всеми данными. Его же понимает компьютер («Восстановить из копии»).", "A copy is one file.pab with all the data. It is understood by the computer (Reset from the copy)."))
            }

            if !message.isEmpty {
                Section {
                    Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(Color.okGreen)
                }
            }

            Section {
                Toggle(tr("Питание", "Nutrition"), isOn: $food)
                Toggle(tr("Добавки и отметки", "Added and marked"), isOn: $supps)
                Toggle(tr("Тренировки, веса, вес тела", "Training, weight, weight of body"), isOn: $training)
                Toggle(tr("Программы", "Programs"), isOn: $programs)
                Toggle(tr("Профиль и настройки", "Profiles and settings"), isOn: $profile)
                Button(tr("Сбросить выбранное", "Dissettle Selected"), role: .destructive) { confirmReset = true }
                    .disabled(!(food || supps || training || programs || profile))
            } header: {
                Text(tr("Сброс данных", "Reset data"))
            } footer: {
                Text(tr("Выбери, что обнулить на iPhone. Остальное останется. Если потом отправить данные на компьютер, сброс перейдёт и туда — компьютер сделает копию перед изменением.", "Select data to reset. Other data stays on the phone. Syncing may apply the reset to your computer after it creates a backup."))
            }

            Section {
                Button(role: .destructive) {
                    confirmWipe = true
                } label: {
                    Label(tr("Сбросить приложение полностью", "Disable the application completely"), systemImage: "trash.fill")
                }
            } footer: {
                Text(tr("Удалит с iPhone все данные, программы, настройки, код-пароль, связь с компьютером и иконку — приложение станет как новое. Данные на компьютере не тронет. Перед сбросом можно сохранить копию выше.", "This removes all data, programs, settings, passcode, computer connection and custom icon from this iPhone. Computer data stays intact. You can save a backup first."))
            }
        }
        .themedList()
        .navigationTitle(tr("Данные", "Data"))
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [DataView.dataType, .data, .plainText]) { result in
            if case .success(let url) = result { restoreURL = url }
        }
        .alert(tr("Восстановить из копии?", "Re-establish it from the copy?"), isPresented: restoreBinding) {
            Button(tr("Восстановить", "Restore"), role: .destructive) {
                if let u = restoreURL { restore(u) }
                restoreURL = nil
            }
            Button(tr("Отмена", "Cancel"), role: .cancel) { restoreURL = nil }
        } message: {
            Text(tr("Текущие данные на iPhone будут заменены данными из файла.", "The current iPhone data will be replaced by the file data."))
        }
        .confirmationDialog(tr("Сбросить приложение полностью?", "Drop the app completely?"), isPresented: $confirmWipe, titleVisibility: .visible) {
            Button(tr("Стереть всё на iPhone", "Wipe everything on iPhone"), role: .destructive) {
                Haptic.done()
                dismiss()
                AppReset.run(store: store, sync: sync, lock: lock, rest: rest)
            }
            Button(tr("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Это нельзя отменить. На компьютере всё останется.", "You can't cancel it."))
        }
        .confirmationDialog(tr("Точно сбросить?", "You sure you want to drop it?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(tr("Сбросить", "Reset"), role: .destructive) {
                store.resetParts(food: food, supps: supps, training: training, programs: programs, profile: profile)
                if programs {
                    // программы сброшены — сразу предложить собрать новую
                    UserDefaults.standard.set(true, forKey: "onboard.afterReset")
                    UserDefaults.standard.set(true, forKey: "onboard.checked")
                    UserDefaults.standard.set(false, forKey: Pref.onboarded)
                }
                food = false
                supps = false
                training = false
                programs = false
                profile = false
                message = tr("Готово — выбранное сброшено", "Ready — The Selected Dropped")
                Haptic.done()
            }
            Button(tr("Отмена", "Cancel"), role: .cancel) {}
        }
    }

    private var restoreBinding: Binding<Bool> {
        Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } })
    }

    private func makeBackup() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(tr("ProjectA-копия-\(Days.key(Date())).pab","ProjectA-backup-\(Days.key(Date())).pab"))
        do {
            try store.makeFullBundle(device: "iPhone").write(to: url, atomically: true, encoding: .utf8)
            message = tr("Копия готова — отправь её себе или сохрани в «Файлы»", "Copy ready, send it to yourself or save it in the Files.")
            return url
        } catch {
            message = tr("Не удалось сохранить: ", "Unable to save: ") + error.localizedDescription
            return nil
        }
    }

    private func restore(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) else { throw SyncError.message(tr("Файл не читается", "File not read")) }
            try store.applyBundle(text)
            message = tr("Данные восстановлены", "Data restored")
            Haptic.done()
        } catch {
            message = error.localizedDescription
            Haptic.error()
        }
    }
}
