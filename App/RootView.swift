import SwiftUI

struct RootView: View {
    @State private var store = Store.shared
    @State private var prefs = Prefs.shared
    @State private var router = Router.shared
    @State private var theme = Theme.shared
    @State private var lock = Lock.shared
    @State private var sync = Sync.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            MainView().id(prefs.english)
            ConfettiLayer()
            // The lock itself is in a window above, this only hides the first frame.
            if lock.closed { PageBackground().zIndex(5) }
        }
        .sheet(item: $router.sheet) { SheetContent(sheet: $0) }
        .sheet(item: $router.finishedDay) { WorkoutSummary(day: $0) }
        .sheet(item: $router.focusDone) { FocusDoneView(state: $0) }
        .fullScreenCover(isPresented: Binding(get: { !prefs.welcomed && !lock.locked }, set: { if !$0 { prefs.welcomed = true } })) { Onboarding() }
        .modifier(IncomingFile())
        .alert(L("Компьютер предлагает загрузить данные", "The computer offers its data"), isPresented: $sync.offer) {
            Button(L("Загрузить", "Load")) { Task { await sync.pullNow() } }
            Button(L("Не сейчас", "Not now"), role: .cancel) { sync.decline() }
        } message: {
            Text(L("Данные на iPhone заменятся, задачи объединятся. Копия сохранится в «Файлах».", "Data on the iPhone will be replaced and tasks merged. A copy is kept in Files."))
        }
        .environment(store)
        .environment(prefs)
        .environment(\.locale, Locale(identifier: prefs.english ? "en_GB" : "ru_RU"))
        .environment(\.calendar, Day.calendar)
        .tint(.accent)
        .fontDesign(prefs.fontDesign)
        .preferredColorScheme(theme.scheme)
        .onOpenURL { Launch.open($0) }
        .onAppear { theme.system(dark: scheme == .dark); Launch.opened() }
        .onChange(of: scheme) { _, new in theme.system(dark: new == .dark) }
        .onChange(of: phase) { _, new in Launch.moved(to: new) }
        .onChange(of: lock.closed, initial: true) { _, on in LockWindow.shared.show(on) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in Launch.dayChanged() }
    }
}

/// Asks before a backup file replaces the data. The welcome screen lies over everything else,
/// so while it is open it asks itself.
struct IncomingFile: ViewModifier {
    var welcome = false
    var loaded: () -> Void = {}
    @State private var router = Router.shared
    @State private var prefs = Prefs.shared

    func body(content: Content) -> some View {
        let here = prefs.welcomed != welcome
        content.alert(L("Загрузить данные из файла?", "Load data from the file?"), isPresented: Binding(get: { here && router.incoming != nil }, set: { if !$0 { router.incoming = nil } }), presenting: router.incoming) { file in
            Button(L("Загрузить", "Load")) {
                Store.shared.apply(file, fromComputer: file.fromComputer)
                Haptic.success()
                Snack.shared.show(L("Данные загружены", "Data loaded"))
                loaded()
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: { file in
            Text(file.summary + "\n" + L("Нынешние данные заменятся, перед этим сохраню их копию в «Файлах».", "Current data will be replaced; a copy is saved in Files first."))
        }
    }
}

struct SheetContent: View {
    var sheet: Router.Sheet

    var body: some View {
        switch sheet {
        case .newTask(let t): TaskEditor(task: t, old: nil, day: t.from)
        case .task(let id, let day): TaskDetail(id: id, day: day)
        case .focus(let id): FocusView(taskId: id)
        case .settings: SettingsView()
        case .journal(let day): JournalView(day: day)
        case .meditation: MeditationView()
        case .review(let day): ReviewView(day: day)
        case .addFood(let day): AddFoodView(day: day)
        case .weight: WeightSheet()
        case .measures: NavigationStack { MeasuresView().toolbar { CloseButton() } }.sheetStyle()
        case .awards: AwardsView()
        case .templates: TemplatesView()
        case .news: NewsSheet()
        }
    }
}

struct MainView: View {
    @State private var router = Router.shared
    /// Tabs that stay alive behind the open one, so scroll positions are kept. Each of them follows
    /// every change of the data, so only the last three are kept.
    @State private var alive: [TabID] = []
    @State private var typing = false

    var body: some View {
        ZStack {
            PageBackground()
            ForEach(TabID.allCases) { tab in
                if alive.contains(tab) || tab == router.tab {
                    let on = tab == router.tab
                    screen(tab)
                        .environment(\.tabShown, on)
                        .frame(maxWidth: 820)
                        .opacity(on ? 1 : 0)
                        .scaleEffect(on || !Motion.full ? 1 : 0.975)
                        .allowsHitTesting(on)
                        .accessibilityHidden(!on)
                        .zIndex(on ? 1 : 0)
                }
            }
            VStack(spacing: 9) {
                Spacer(minLength: 0)
                SnackView()
                if !typing {
                    if router.tab == .tasks { Color.clear.frame(height: 58).allowsHitTesting(false) }
                    TimerBar()
                    TabBar()
                }
            }
            .animation(Motion.spring, value: RestTimer.shared.end == nil)
            .ignoresSafeArea(.keyboard)
            .zIndex(2)
        }
        .onChange(of: router.tab, initial: true) { _, new in
            alive.removeAll { $0 == new }
            alive.append(new)
            // Taking a screen apart costs time too, it waits until the new one has come.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if alive.count > 3 { alive.removeFirst(alive.count - 3) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in Motion.run(Motion.snappy) { typing = false } }
    }

    @ViewBuilder
    private func screen(_ tab: TabID) -> some View {
        switch tab {
        case .today: TodayScreen()
        case .tasks: TasksScreen()
        case .training: TrainingScreen()
        case .food: FoodScreen()
        case .supps: SupplementsScreen()
        case .progress: ProgressScreen()
        }
    }
}

/// Floating tab bar. Order and set of tabs come from the settings.
struct TabBar: View {
    @State private var router = Router.shared
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @Namespace private var space
    @State private var taps: [TabID: Int] = [:]

    /// Free space every screen leaves at the bottom, with running timers counted in.
    static var height: CGFloat {
        let timers = (RestTimer.shared.end == nil ? 0 : 1) + (FocusTimer.shared.state == nil ? 0 : 1) + (MindTimer.shared.end == nil ? 0 : 1)
        return (Prefs.shared.tabLabels ? 66 : 60) + CGFloat(timers) * 66
    }

    var body: some View {
        HStack(spacing: 2) { ForEach(router.visible) { item($0) } }
            .padding(5)
            // No blurred glass: what is behind it moves, so glass and shadow were drawn anew on every frame.
            .background { Capsule().fill(Color.card).shadow(color: .black.opacity(Theme.shared.light ? 0.12 : 0.35), radius: 14, y: 5) }
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))
            .padding(.horizontal, 12)
            .padding(.bottom, 2)
            .frame(maxWidth: 580)
    }

    private func item(_ tab: TabID) -> some View {
        let on = router.tab == tab
        return Button {
            Haptic.select()
            taps[tab, default: 0] += 1
            if on { NotificationCenter.default.post(name: .tabTapped, object: tab.rawValue) } else { router.go(tab) }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon).font(.system(size: 18, weight: .semibold)).symbolEffect(.bounce, options: .speed(1.4), value: Motion.full ? taps[tab, default: 0] : 0).frame(height: 23)
                    .overlay(alignment: .topTrailing) { if badge(tab) { Circle().fill(Color.bad).frame(width: 7, height: 7).offset(x: 6, y: -1) } }
                if prefs.tabLabels { Text(tab.title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .foregroundStyle(on ? Color.accent : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, prefs.tabLabels ? 7 : 10)
            .background { if on { Capsule().fill(Color.accent.opacity(0.16)).matchedGeometryEffect(id: "tab", in: space) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityLabel(tab.title)
        .accessibilityIdentifier("tab.\(tab.rawValue)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// A dot when something is overdue today.
    private func badge(_ tab: TabID) -> Bool {
        switch tab {
        case .tasks:
            let now = Clock.minutes(of: Date())
            return store.tasks(on: store.today).contains { t in t.kind == .manual && (t.time.map { $0 < now } ?? false) && !store.book.isDone(t, store.today) && !store.book.state(t.id, store.today).skip }
        default: return false
        }
    }
}

extension Notification.Name {
    /// The open tab was tapped again: screens go back to today.
    static let tabTapped = Notification.Name("projecta.tabTapped")
}

/// Gear in the corner of every tab.
struct SettingsButton: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { Router.shared.sheet = .settings } label: {
                Image(systemName: "gearshape.fill").overlay(alignment: .topTrailing) { if Sync.shared.waiting != nil { Circle().fill(Color.bad).frame(width: 8, height: 8).offset(x: 3, y: -2) } }
            }
            .accessibilityLabel(L("Настройки", "Settings"))
        }
    }
}
