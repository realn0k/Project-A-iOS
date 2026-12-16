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
                                Text(store.userName.isEmpty ? "Профиль" : store.userName).font(.title3.bold())
                                Text(profileLine).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Тренировки") {
                    Button {
                        showPrograms = true
                    } label: {
                        row("Программы", "list.bullet.rectangle.portrait.fill", .blue, value: store.programName)
                    }
                    NavigationLink {
                        ExerciseLibraryView()
                    } label: {
                        row("Справочник упражнений", "book.fill", .orange, value: String(store.library.count))
                    }
                    NavigationLink {
                        TrainingSettingsView()
                    } label: {
                        row("Тренировка и таймер", "timer", .green)
                    }
                }

                Section("Питание и напоминания") {
                    NavigationLink {
                        NutritionSettingsView()
                    } label: {
                        row("Нормы питания", "fork.knife", .green)
                    }
                    NavigationLink {
                        RemindersView()
                    } label: {
                        row("Напоминания", "bell.badge.fill", .red, value: store.remindOn ? "вкл" : "выкл")
                    }
                }

                Section("Оформление и защита") {
                    NavigationLink {
                        FeaturesView()
                    } label: {
                        row("Функции", "switch.2", .pink)
                    }
                    NavigationLink {
                        AppearanceView()
                    } label: {
                        row("Оформление", "paintpalette.fill", .purple, value: Palette.accentNames[Palette.accentIndex])
                    }
                    NavigationLink {
                        IconPickerView()
                    } label: {
                        row("Иконка приложения", "app.badge.fill", .indigo)
                    }
                    NavigationLink {
                        SecuritySettingsView()
                    } label: {
                        row("Код-пароль", "lock.fill", .gray, value: lock.enabled ? "вкл" : "выкл")
                    }
                }

                Section("Данные") {
                    NavigationLink {
                        SyncView()
                    } label: {
                        row("Компьютер и обновления", "arrow.triangle.2.circlepath", .teal, value: syncValue)
                            .symbolEffect(.pulse, isActive: sync.autoBusy)
                    }
                    NavigationLink {
                        DataView()
                    } label: {
                        row("Резервная копия и сброс", "externaldrive.fill", .brown)
                    }
                }

                Section {
                    LabeledContent("Версия", value: AppInfo.label)
                } footer: {
                    Text("Project A для iPhone 13 · iOS 17+. Те же данные, что на компьютере: автосинхронизация по Wi-Fi, режиму модема (USB, Bluetooth) или файлом.")
                }
            }
            .themedList()
            .navigationTitle("Ещё")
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
        if store.bodyWeight > 0 { parts.append(Fmt.show(store.bodyWeight) + " кг") }
        return parts.isEmpty ? "Заполни, чтобы считать нормы" : parts.joined(separator: " · ")
    }

    private var syncValue: String {
        if sync.autoBusy { return "синхронизация…" }
        if !store.changedFiles.isEmpty { return sync.autoOn ? "отправляю…" : "есть изменения" }
        if sync.autoOn && sync.online { return "авто" }
        return sync.online ? "на связи" : ""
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
            Section("О себе") {
                TextField("Имя", text: $name)
                Picker("Пол", selection: $sex) {
                    Text("—").tag("")
                    Text("Мужской").tag("m")
                    Text("Женский").tag("f")
                }
                numberRow("Возраст", $age, "лет", .numberPad)
                numberRow("Вес", $weight, "кг", .decimalPad)
                numberRow("Рост", $height, "см", .decimalPad)
            }
            Section("Цель и опыт") {
                Picker("Цель", selection: $goal) {
                    Text("—").tag("")
                    ForEach(Names.goalKeys, id: \.self) { Text(Names.goal($0)).tag($0) }
                }
                Picker("Опыт", selection: $level) {
                    Text("—").tag("")
                    ForEach(Names.levelKeys, id: \.self) { Text(Names.level($0)).tag($0) }
                }
            }
            Section {
                Toggle("Своё значение", isOn: $customPerKg)
                if customPerKg {
                    Stepper(value: $perKg, in: 1.0...3.0, step: 0.1) {
                        Text(Fmt.show(perKg) + " г на 1 кг")
                    }
                }
                LabeledContent("Дневная норма", value: proteinText)
            } header: {
                Text("Белок")
            } footer: {
                Text("Рекомендация для тебя: " + Fmt.show(recommended) + " г на 1 кг — по цели, полу и возрасту.")
            }
            Section {
                Text(bmiText).foregroundStyle(.secondary)
            }
        }
        .themedList()
        .navigationTitle("Профиль")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") { save() }.bold()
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
        return w > 0 ? Fmt.whole(w * k) + " г в день" : "укажи вес"
    }

    private var bmiText: String {
        let h = (Fmt.parse(height) ?? 0) / 100
        guard w > 0, h > 0 else { return "Введи вес и рост — посчитаю индекс массы тела." }
        let b = w / (h * h)
        let label = b < 18.5 ? "ниже нормы" : (b < 25 ? "норма" : (b < 30 ? "выше нормы" : "ожирение"))
        return "ИМТ " + Fmt.show(b) + " — " + label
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
            Section("Акцент") {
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
                Text("Фон")
            } footer: {
                Text("Те же темы, что на компьютере — после синхронизации совпадут.")
            }
        }
        .themedList()
        .navigationTitle("Оформление")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Напоминания

struct RemindersView: View {
    @EnvironmentObject var store: DataStore
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Form {
            if status == .denied {
                Section {
                    Label("Уведомления выключены в настройках iPhone", systemImage: "bell.slash.fill")
                        .foregroundStyle(Color.warnOrange)
                    Button("Открыть настройки iPhone") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                }
            }
            Section {
                Toggle("Напоминания", isOn: Binding(get: { store.remindOn }, set: { store.setProfile([("remind", $0 ? "1" : "0")]) }))
            } footer: {
                Text("Добавки, тренировка и питание. Приходят, даже когда приложение закрыто.")
            }
            if store.remindOn {
                Section {
                    Toggle("Цели на тренировку", isOn: Binding(get: { store.remindWorkout }, set: { store.setProfile([("remindWorkout", $0 ? "1" : "0")]) }))
                    if store.remindWorkout {
                        DatePicker("Во сколько", selection: Binding(get: { Days.timeDate(store.workoutTime) },
                                                                    set: { store.setProfile([("workoutTime", Days.timeString($0))]) }),
                                   displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Тренировка")
                } footer: {
                    Text("В день тренировки: что сегодня делать и где прибавить вес или повторы.")
                }

                Section {
                    Toggle("Добрать норму", isOn: Binding(get: { store.remindNutr }, set: { store.setProfile([("remindNutr", $0 ? "1" : "0")]) }))
                    if store.remindNutr {
                        ForEach(store.remindNutrTimes.indices, id: \.self) { i in
                            DatePicker("Проверка \(i + 1)", selection: nutrTimeBinding(i), displayedComponents: .hourAndMinute)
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
                                Label("Добавить время", systemImage: "plus.circle")
                            }
                        }
                        ForEach(store.trackedList.filter { !Nutr.isLimit[$0] }, id: \.self) { n in
                            Toggle(Nutr.titles[n], isOn: nutrKeyBinding(n))
                        }
                    }
                } header: {
                    Text("Питание")
                } footer: {
                    Text("Напомню, если к этому времени не добрал выбранное. Смахни время влево, чтобы удалить.")
                }

                Section {
                    let count = store.supplements.filter { $0.remind && $0.active }.count
                    LabeledContent("Добавки с напоминанием", value: String(count))
                } footer: {
                    Text("Время и напоминание для каждой добавки — во вкладке «Добавки», в настройке добавки.")
                }
            }
            Section {
                Button {
                    RestTimer.askPermission()
                    Reminders.test()
                } label: {
                    Label("Проверить уведомление", systemImage: "bell.and.waves.left.and.right")
                }
            }
        }
        .themedList()
        .navigationTitle("Напоминания")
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
                Picker("Таймер отдыха", selection: $restSeconds) {
                    Text("1 мин").tag(60)
                    Text("1,5 мин").tag(90)
                    Text("2 мин").tag(120)
                    Text("3 мин").tag(180)
                }
                Toggle("Таймер после галочки", isOn: $restAuto)
            } header: {
                Text("Отдых между подходами")
            } footer: {
                Text("Когда таймер закончится, придёт уведомление — даже если телефон заблокирован.")
            }
            Section {
                Toggle("Спрашивать вес и повторы", isOn: $askLog)
            } footer: {
                Text("После галочки откроется запись подхода — по ней считаются цели: +1–2 повтора или +2,5–5 кг.")
            }
        }
        .themedList()
        .navigationTitle("Тренировка")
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
                    Label("Сохранить копию", systemImage: "square.and.arrow.down")
                }
                if let u = backupURL {
                    ShareLink(item: u) {
                        Label("Отправить «\(u.lastPathComponent)»", systemImage: "square.and.arrow.up")
                    }
                }
                Button {
                    importing = true
                } label: {
                    Label("Восстановить из копии…", systemImage: "clock.arrow.circlepath")
                }
            } header: {
                Text("Резервная копия")
            } footer: {
                Text("Копия — один файл .pab со всеми данными. Его же понимает компьютер («Восстановить из копии»).")
            }

            if !message.isEmpty {
                Section {
                    Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(Color.okGreen)
                }
            }

            Section {
                Toggle("Питание", isOn: $food)
                Toggle("Добавки и отметки", isOn: $supps)
                Toggle("Тренировки, веса, вес тела", isOn: $training)
                Toggle("Программы", isOn: $programs)
                Toggle("Профиль и настройки", isOn: $profile)
                Button("Сбросить выбранное", role: .destructive) { confirmReset = true }
                    .disabled(!(food || supps || training || programs || profile))
            } header: {
                Text("Сброс данных")
            } footer: {
                Text("Выбери, что обнулить на iPhone. Остальное останется. Если потом отправить данные на компьютер, сброс перейдёт и туда — компьютер сделает копию перед изменением.")
            }

            Section {
                Button(role: .destructive) {
                    confirmWipe = true
                } label: {
                    Label("Сбросить приложение полностью", systemImage: "trash.fill")
                }
            } footer: {
                Text("Удалит с iPhone все данные, программы, настройки, код-пароль, связь с компьютером и иконку — приложение станет как новое. Данные на компьютере не тронет. Перед сбросом можно сохранить копию выше.")
            }
        }
        .themedList()
        .navigationTitle("Данные")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [DataView.dataType, .data, .plainText]) { result in
            if case .success(let url) = result { restoreURL = url }
        }
        .alert("Восстановить из копии?", isPresented: restoreBinding) {
            Button("Восстановить", role: .destructive) {
                if let u = restoreURL { restore(u) }
                restoreURL = nil
            }
            Button("Отмена", role: .cancel) { restoreURL = nil }
        } message: {
            Text("Текущие данные на iPhone будут заменены данными из файла.")
        }
        .confirmationDialog("Сбросить приложение полностью?", isPresented: $confirmWipe, titleVisibility: .visible) {
            Button("Стереть всё на iPhone", role: .destructive) {
                Haptic.done()
                dismiss()
                AppReset.run(store: store, sync: sync, lock: lock, rest: rest)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Это нельзя отменить. На компьютере всё останется.")
        }
        .confirmationDialog("Точно сбросить?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Сбросить", role: .destructive) {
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
                message = "Готово — выбранное сброшено"
                Haptic.done()
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    private var restoreBinding: Binding<Bool> {
        Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } })
    }

    private func makeBackup() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ProjectA-копия-\(Days.key(Date())).pab")
        do {
            try store.makeFullBundle(device: "iPhone").write(to: url, atomically: true, encoding: .utf8)
            message = "Копия готова — отправь её себе или сохрани в «Файлы»"
            return url
        } catch {
            message = "Не удалось сохранить: " + error.localizedDescription
            return nil
        }
    }

    private func restore(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) else { throw SyncError.message("Файл не читается") }
            try store.applyBundle(text)
            message = "Данные восстановлены"
            Haptic.done()
        } catch {
            message = error.localizedDescription
            Haptic.error()
        }
    }
}
