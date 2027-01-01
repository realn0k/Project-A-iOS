import SwiftUI
import UniformTypeIdentifiers

/// First launch: what the app is for, a few questions, a program and reminders.
struct Onboarding: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var notifier = Notifier.shared
    @State private var step = Step.hello
    @State private var forward = true
    @State private var chosen: Set<TabID> = []
    @State private var picked: Set<String> = []
    @State private var q = Questionnaire()
    @State private var sheet: Extra?
    @State private var restoring = false
    @State private var restored = false
    @State private var float = false

    private enum Step: Int, CaseIterable { case hello, parts, about, tasks, program, alerts, done }

    private enum Extra: Int, Identifiable {
        case wizard, catalog, own, computer
        var id: Int { rawValue }
    }

    /// Steps that make sense for the chosen parts.
    private var steps: [Step] {
        Step.allCases.filter { s in
            if restored && [.about, .tasks, .program].contains(s) { return false }
            if s == .tasks { return chosen.contains(.tasks) }
            if s == .program { return chosen.contains(.training) }
            return true
        }
    }

    var body: some View {
        ZStack {
            PageBackground()
            VStack(spacing: 10) {
                if step != .hello && step != .done { top.transition(Motion.down) }
                ScrollView {
                    stage.padding(.horizontal, 20).padding(.vertical, 14).frame(maxWidth: 560).frame(maxWidth: .infinity)
                        .id(step)
                        .transition(slide)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                buttons.padding(.horizontal, 20).padding(.bottom, 12).frame(maxWidth: 560)
            }
            ConfettiLayer()
            VStack { Spacer(); SnackView().padding(.bottom, 96) }
        }
        .tint(.accent)
        .fontDesign(prefs.fontDesign)
        .preferredColorScheme(Theme.shared.scheme)
        .sheet(item: $sheet) { extra($0) }
        .fileImporter(isPresented: $restoring, allowedContentTypes: [.item]) { result in if let url = try? result.get() { restore(url) } }
        .modifier(IncomingFile(welcome: true, loaded: afterLoading))
        .onAppear(perform: fill)
    }

    // MARK: Frame

    private var slide: AnyTransition {
        guard Motion.full else { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity), removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }

    private var top: some View {
        let list = steps
        let now = list.firstIndex(of: step) ?? 0
        return HStack(spacing: 14) {
            Button { go(-1) } label: { Image(systemName: "chevron.left").font(.headline).frame(width: 40, height: 40).background(Color.raised, in: Circle()) }.buttonStyle(.press).accessibilityLabel(L("Назад", "Back"))
            HStack(spacing: 5) { ForEach(1..<max(2, list.count - 1), id: \.self) { i in Capsule().fill(i <= now ? Color.accent : Color.raised).frame(height: 5) } }
            Button(L("Пропустить", "Skip")) { go(1, save: false) }.font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .frame(maxWidth: 560)
        .animation(Motion.spring, value: step)
    }

    @ViewBuilder
    private var buttons: some View {
        switch step {
        case .hello:
            VStack(spacing: 12) {
                Button(L("Начать", "Start")) { go(1) }.buttonStyle(MainButton())
                Button(L("У меня есть копия данных", "I have a backup")) { restoring = true }.font(.subheadline.weight(.semibold)).padding(.vertical, 4)
            }
        case .alerts:
            if notifier.allowed == true { Button(L("Дальше", "Next")) { go(1) }.buttonStyle(MainButton()) } else {
                Button(L("Разрешить уведомления", "Allow notifications")) { notifier.ask { _ in go(1) } }.buttonStyle(MainButton())
            }
        case .done: Button(L("Открыть Project A", "Open Project A")) { finish() }.buttonStyle(MainButton())
        default: Button(L("Дальше", "Next")) { go(1) }.buttonStyle(MainButton())
        }
    }

    @ViewBuilder
    private var stage: some View {
        switch step {
        case .hello: hello
        case .parts: parts
        case .about: about
        case .tasks: tasks
        case .program: program
        case .alerts: alerts
        case .done: done
        }
    }

    private func heading(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.largeTitle.weight(.bold)).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.body).foregroundStyle(.secondary)
        }
        .padding(.bottom, 6)
        .staggered(0)
    }

    private func row(_ icon: String, _ color: String, _ title: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            IconBadge(icon: "sf:" + icon, color: color, size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).multilineTextAlignment(.leading)
                Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Pages

    private var hello: some View {
        @Bindable var prefs = prefs
        return VStack(spacing: 20) {
            Image("Preview-Main").resizable().frame(width: 124, height: 124).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: Color.accent.opacity(0.55), radius: 34, y: 12)
                .offset(y: float ? -7 : 5)
                .onAppear {
                    guard Motion.full else { return }
                    withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { float = true }
                }
                .padding(.top, 34)
            VStack(spacing: 8) {
                Text("Project A").font(.system(size: 40, weight: .heavy))
                Text(L("Тренировки и дела в одном месте", "Training and tasks in one place")).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .staggered(1)
            VStack(spacing: 16) {
                row("checklist", "#0A84FF", L("Задачи и привычки", "Tasks and habits"), L("Пункты, повтор, серии и таймер фокуса", "Steps, repeats, streaks and a focus timer")).staggered(2)
                row("dumbbell.fill", "#FF453A", L("Тренировки", "Workouts"), L("Программа под твою цель и журнал подходов", "A program for your goal and a set log")).staggered(3)
                row("fork.knife", "#FF9F0A", L("Питание и вода", "Food and water"), L("Нормы, продукты и сканер штрихкодов", "Goals, foods and a barcode scanner")).staggered(4)
                row("lock.fill", "#30D158", L("Только у тебя", "Only yours"), L("Без регистрации, данные остаются на iPhone", "No account, the data stays on the iPhone")).staggered(5)
            }
            .padding(.top, 8)
            Picker("Язык / Language", selection: $prefs.english) {
                Text("Русский").tag(false)
                Text("English").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    private var parts: some View {
        VStack(alignment: .leading, spacing: 11) {
            heading(L("Что тебе нужно?", "What do you need?"), L("Лишнее скроется. Вернуть вкладку можно в настройках.", "The rest will be hidden. Settings can bring a tab back."))
            part(.tasks, "#0A84FF", L("Дела на день, привычки, дневник, медитация", "Day plan, habits, journal, meditation"), 1)
            part(.training, "#FF453A", L("Программа, подходы, таймер отдыха", "Program, sets, rest timer"), 2)
            part(.food, "#FF9F0A", L("Белок, калории, вода", "Protein, calories, water"), 3)
            part(.supps, "#BF5AF2", L("Витамины и спортпит по расписанию", "Vitamins and supplements on schedule"), 4)
            part(.progress, "#30D158", L("Графики, вес, замеры, фото и награды", "Charts, weight, measurements, photos and awards"), 5)
        }
    }

    private func part(_ tab: TabID, _ color: String, _ text: String, _ index: Int) -> some View {
        let on = chosen.contains(tab)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            Haptic.select()
            Motion.run(Motion.snappy) { if chosen.remove(tab) == nil { chosen.insert(tab) } }
        } label: {
            HStack {
                row(tab.icon, color, tab.title, text)
                CheckCircle(done: on, color: Color(hex: color), size: 27)
            }
            .padding(14)
            .background(Color.card, in: shape)
            .overlay(shape.strokeBorder(on ? Color(hex: color).opacity(0.7) : .line, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
        .staggered(index)
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(L("Немного о тебе", "A little about you"), L("По этим числам считаются нормы белка, воды и калорий.", "Protein, water and calorie goals are counted from these numbers."))
            Card {
                VStack(alignment: .leading, spacing: 15) {
                    Picker(L("Пол", "Sex"), selection: $q.sex) {
                        Text(L("Мужской", "Male")).tag("m")
                        Text(L("Женский", "Female")).tag("f")
                    }
                    .pickerStyle(.segmented)
                    NumberField(title: L("Возраст", "Age"), value: Binding(get: { Double(q.age) }, set: { q.age = Int($0) }), step: 1, range: 10...100, digits: 0)
                    NumberField(title: L("Рост", "Height"), value: $q.height, step: 1, range: 100...230, unit: L("см", "cm"), digits: 0)
                    NumberField(title: L("Вес", "Weight"), value: $q.weight, step: 0.5, range: 25...300, unit: L("кг", "kg"), digits: 1)
                }
            }
            .staggered(1)
            Text(L("Чего хочешь добиться", "What do you want")).font(.headline).padding(.top, 4).staggered(2)
            Flow(spacing: 9) {
                ForEach(TrainingProgram.goals, id: \.self) { g in
                    Chip(text: TrainingProgram.goalTitle(g), icon: "sf:" + TrainingProgram.goalIcon(g), on: q.goal == g, color: Color(hex: TrainingProgram.goalColor(g))) { q.goal = g }
                }
            }
            .staggered(3)
            if chosen.contains(.food) {
                Card { Toggle(L("Считать калории и БЖУ за меня", "Count calories and macros for me"), isOn: store.profileFlag("autoMacros", true)) }.staggered(4)
            }
        }
        .keyboardDone()
    }

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(L("С чего начнём?", "Where to start?"), picked.isEmpty ? L("Открой набор и отметь, что хочешь делать. Свои дела добавишь потом.", "Open a set and tick what you want to do. Add your own later.") : L("Выбрано: \(picked.count)", "Chosen: \(picked.count)"))
            PackList(picked: $picked)
        }
    }

    private var program: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(L("Программа тренировок", "Training program"), L("План на неделю с упражнениями, подходами и повторами.", "A week plan with exercises, sets and reps."))
            if !store.programsAreDefault, let p = store.active {
                ProgramCard(program: p, active: true).transition(Motion.pop)
            }
            option("wand.and.stars", "#BF5AF2", L("Подобрать за меня", "Find one for me"), L("Пять вопросов — и три варианта", "Five questions, three options"), .wizard, 1)
            option("books.vertical.fill", "#0A84FF", L("Выбрать из каталога", "Choose from the catalog"), countText(store.catalog.count, "готовая программа", "готовые программы", "готовых программ", "ready program", "ready programs"), .catalog, 2)
            option("hammer.fill", "#FF9F0A", L("Собрать самому", "Build my own"), L("Свои дни и упражнения", "Your own days and exercises"), .own, 3)
            option("desktopcomputer", "#30D158", L("Данные уже на компьютере", "My data is on the computer"), L("Подключиться к Project A для Windows", "Connect to Project A for Windows"), .computer, 4)
        }
        .animation(Motion.spring, value: store.active?.id)
    }

    private func option(_ icon: String, _ color: String, _ title: String, _ text: String, _ extra: Extra, _ index: Int) -> some View {
        Button { Haptic.tap(); sheet = extra } label: {
            HStack { row(icon, color, title, text); Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) }
                .padding(14)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.press)
        .staggered(index)
    }

    @ViewBuilder
    private func extra(_ e: Extra) -> some View {
        switch e {
        case .wizard: ProgramWizard()
        case .catalog: NavigationStack { ProgramsView().page(L("Программы", "Programs"), inline: true).toolbar { CloseButton() } }.sheetStyle()
        case .own: ProgramEditor(program: store.newProgram(), isNew: true, activate: true)
        case .computer: NavigationStack { ComputerPage().toolbar { CloseButton() } }.sheetStyle()
        }
    }

    private var alerts: some View {
        @Bindable var prefs = prefs
        return VStack(alignment: .leading, spacing: 12) {
            heading(L("Напоминания", "Reminders"), L("С кнопками «Выполнено» и «Отложить» прямо в уведомлении.", "With Done and Snooze buttons right in the notification."))
            Card {
                VStack(spacing: 16) {
                    if chosen.contains(.tasks) { Toggle(isOn: $prefs.reminders.tasks) { NavRow(title: L("Задачи по времени", "Tasks with a time"), icon: "checklist", color: "#0A84FF") } }
                    Toggle(isOn: $prefs.reminders.morning) { NavRow(title: L("План на день", "Morning plan"), icon: "sunrise.fill", color: "#FF9F0A", note: L("В 8:00", "At 8:00")) }
                    if chosen.contains(.tasks) { Toggle(isOn: $prefs.reminders.evening) { NavRow(title: L("Итоги дня", "Day review"), icon: "moon.stars.fill", color: "#5E5CE6", note: L("В 21:00", "At 21:00")) } }
                    if chosen.contains(.training) { Toggle(isOn: store.profileFlag("remindWorkout", true)) { NavRow(title: L("Тренировка", "Workout"), icon: "dumbbell.fill", color: "#FF453A", note: L("В \(Clock.text(store.workoutTime)) в дни тренировок", "At \(Clock.text(store.workoutTime)) on workout days")) } }
                    if chosen.contains(.food) { Toggle(isOn: $prefs.reminders.water) { NavRow(title: L("Вода", "Water"), icon: "drop.fill", color: "#64D2FF", note: L("Каждые 2 часа, пока норма не выпита", "Every 2 hours until the goal is reached")) } }
                }
            }
            .staggered(1)
            Text(L("Время и всё остальное меняется в настройках.", "Times and the rest can be changed in Settings.")).font(.footnote).foregroundStyle(.secondary).staggered(2)
        }
    }

    private var done: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 92)).foregroundStyle(Color.good.gradient).symbolEffect(.bounce, value: step).padding(.top, 50)
            Text(L("Всё готово", "All set")).font(.largeTitle.weight(.bold))
            VStack(spacing: 16) {
                if chosen.contains(.tasks) { row("text.cursor", "#0A84FF", L("Пиши как говоришь", "Type as you speak"), L("«Купить хлеб завтра в 18» — дата и время поставятся сами", "“Buy bread tomorrow at 18” sets the date and time")).staggered(1) }
                if chosen.contains(.training) { row("timer", "#FF453A", L("Отмечай подходы", "Tick your sets"), L("Таймер отдыха запустится сам и будет на экране блокировки", "The rest timer starts itself and shows on the lock screen")).staggered(2) }
                row("rectangle.3.group.fill", "#66D4CF", L("Добавь виджет", "Add a widget"), L("Удерживай экран «Домой» → «Изменить» → Project A", "Hold the Home Screen → Edit → Project A")).staggered(3)
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Actions

    private func fill() {
        chosen = Set(prefs.tabs.compactMap(TabID.init(rawValue:)))
        let p = store.profile
        q.sex = p["sex"] ?? ""
        if let v = p["age"].flatMap({ Int($0) }) { q.age = v }
        if let v = p["height"].flatMap(Fmt.double) { q.height = v }
        if let v = store.bodyWeight { q.weight = v }
        if let g = p["goal"], TrainingProgram.goals.contains(g) { q.goal = g }
    }

    private func go(_ by: Int, save: Bool = true) {
        Haptic.select()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if step == .about && save && by > 0 { saveAbout() }
        if step == .tasks && !save { picked = [] }
        let list = steps
        guard let i = list.firstIndex(of: step), list.indices.contains(i + by) else { return }
        forward = by > 0
        Motion.run { step = list[i + by] }
        if step == .done { Party.shared.start() }
    }

    private func saveAbout() {
        if !q.sex.isEmpty { store.setProfile("sex", q.sex) }
        store.setProfile("age", "\(q.age)")
        store.setProfile("height", Fmt.file(q.height))
        store.setProfile("goal", q.goal)
        if q.weight != store.bodyWeight { store.setWeight(q.weight, on: store.today) }
    }

    private func restore(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let content = Backup.parse(String(decoding: data, as: UTF8.self)) else {
            Haptic.warning()
            Snack.shared.show(L("Это не файл Project A", "Not a Project A file"), icon: "exclamationmark.triangle.fill")
            return
        }
        store.apply(content, fromComputer: content.fromComputer)
        Snack.shared.show(L("Данные загружены", "Data loaded"))
        afterLoading()
    }

    /// The questions are already answered by the loaded data, only the tabs are left to choose.
    private func afterLoading() {
        restored = true
        picked = []
        forward = true
        Motion.run { step = .parts }
    }

    private func finish() {
        let order = prefs.tabs.compactMap(TabID.init(rawValue:))
        let all = order + TabID.allCases.filter { !order.contains($0) }
        prefs.tabs = all.filter { $0 == .today || chosen.contains($0) }.map(\.rawValue)
        if !Router.shared.visible.contains(Router.shared.tab) { Router.shared.go(.today) }
        if !picked.isEmpty { _ = store.addPacks(picked) }
        notifier.registerCategories()
        Launch.updateShortcuts()
        store.outside()
        prefs.welcomed = true
    }
}
