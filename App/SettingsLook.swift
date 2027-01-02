import PhotosUI
import SwiftUI

// MARK: Appearance

struct LookPage: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var theme = Theme.shared

    private let circles = [GridItem(.adaptive(minimum: 44), spacing: 10)]
    private let pages = [GridItem(.adaptive(minimum: 92), spacing: 10)]

    var body: some View {
        @Bindable var prefs = prefs
        List {
            LookSample().listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
            Section(L("Цвет", "Accent")) {
                LazyVGrid(columns: circles, spacing: 10) { ForEach(AccentChoice.all) { accent($0) } }.padding(.vertical, 6)
            }
            .rowBackground()
            Section {
                LazyVGrid(columns: pages, spacing: 12) { ForEach(BackgroundChoice.all) { background($0) } }.padding(.vertical, 6)
            } header: { Text(L("Фон", "Background")) } footer: {
                Text(L("Цвета и фоны, которых нет на компьютере, остаются только на iPhone.", "Colours and backgrounds the computer lacks stay on the iPhone only."))
            }
            .rowBackground()
            Section(L("Форма", "Shape")) {
                Picker(L("Шрифт", "Font"), selection: $prefs.font) {
                    Text(L("Обычный", "Plain")).tag("default")
                    Text(L("Круглый", "Rounded")).tag("rounded")
                    Text(L("Засечки", "Serif")).tag("serif")
                    Text(L("Моно", "Mono")).tag("mono")
                }
                .pickerStyle(.segmented)
                HStack(spacing: 14) {
                    Text(L("Скругление", "Corners"))
                    Slider(value: Binding(get: { Double(prefs.corners) }, set: { prefs.corners = Int($0) }), in: 8...30, step: 2)
                    Text("\(prefs.corners)").monospacedDigit().foregroundStyle(.secondary).frame(width: 28)
                }
                Toggle(L("Свечение фона", "Background glow"), isOn: $prefs.glow)
            }
            .rowBackground()
            Section {
                Picker(L("Анимации", "Animations"), selection: $prefs.motion) {
                    Text(L("Выключены", "Off")).tag(0)
                    Text(L("Спокойные", "Calm")).tag(1)
                    Text(L("Полные", "Full")).tag(2)
                }
                .pickerStyle(.segmented)
                Toggle(L("Размытие в движении", "Motion blur"), isOn: $prefs.blur).disabled(prefs.motion < 2)
                Toggle(L("Конфетти за успехи", "Confetti"), isOn: $prefs.celebrate).disabled(prefs.motion == 0)
            } header: { Text(L("Движение", "Motion")) } footer: {
                Text(UIAccessibility.isReduceMotionEnabled ? L("В iPhone включено «Уменьшение движения», поэтому полные анимации не показываются.", "Reduce Motion is on in iPhone settings, so full animations are not shown.")
                    : L("Спокойные — короткие переходы без пружин. Полные — пружины, искры, размытие и появление карточек по очереди.", "Calm means short fades. Full adds springs, sparks, blur and cards that appear one by one."))
            }
            .rowBackground()
            Section(L("Отклик", "Feedback")) {
                Toggle(L("Вибрация", "Haptics"), isOn: $prefs.haptics)
                Toggle(L("Звуки в приложении", "In-app sounds"), isOn: $prefs.sounds)
            }
            .rowBackground()
        }
        .page(SettingsPage.look.title, inline: true)
        .onChange(of: prefs.sounds) { _, on in if on { Sound.play("success") } }
        .onChange(of: prefs.haptics) { _, on in if on { Haptic.success() } }
    }

    private func accent(_ c: AccentChoice) -> some View {
        let on = theme.accentId == c.id
        return Button { choose(c) } label: {
            Circle().fill(Color(hex: c.hex).gradient).frame(width: 38, height: 38)
                .overlay { if on { Image(systemName: "checkmark").font(.subheadline.weight(.heavy)).foregroundStyle(.white).transition(Motion.pop) } }
                .padding(4)
                .overlay(Circle().strokeBorder(on ? Color(hex: c.hex) : .clear, lineWidth: 2.5))
        }
        .buttonStyle(.press)
        .accessibilityLabel(c.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func background(_ b: BackgroundChoice) -> some View {
        let on = theme.backgroundId == b.id
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button { choose(b) } label: {
            VStack(spacing: 6) {
                ZStack {
                    if b.id == "auto" {
                        LinearGradient(stops: [.init(color: Color(hex: "#F2F3F7"), location: 0.5), .init(color: Color(hex: "#0E0F13"), location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    } else {
                        Color(hex: b.page)
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 5).fill(Color(hex: b.card)).frame(height: 18)
                            RoundedRectangle(cornerRadius: 5).fill(Color(hex: b.raised)).frame(height: 11)
                        }
                        .padding(9)
                    }
                }
                .frame(height: 54)
                .clipShape(shape)
                .overlay(shape.strokeBorder(on ? Color.accent : .line, lineWidth: on ? 2.5 : 1))
                Text(b.title).font(.caption).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(on ? .primary : .secondary)
            }
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func choose(_ c: AccentChoice) {
        Haptic.select()
        Motion.run(Motion.soft) {
            prefs.ownAccent = c.shared ? "" : c.id
            if c.shared { store.setProfile("themeAccent", c.id) }
            Theme.shared.apply(profile: store.profile)
        }
        store.outside()
    }

    private func choose(_ b: BackgroundChoice) {
        Haptic.select()
        Motion.run(Motion.soft) {
            prefs.ownBackground = b.shared ? "" : b.id
            if b.shared { store.setProfile("themeBg", b.id) }
            Theme.shared.apply(profile: store.profile)
        }
    }
}

/// A few live elements to judge the look by.
private struct LookSample: View {
    @State private var done = false
    @State private var value = 0.35

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 13) {
                    Button {
                        Motion.run { done.toggle(); value = done ? 1 : 0.35 }
                        if done { Haptic.success(); Sound.play("tick") } else { Haptic.tap() }
                    } label: { CheckCircle(done: done, fraction: 0.35) }
                        .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Нажми на кружок", "Tap the circle")).font(.body.weight(.medium)).strikethrough(done, color: .secondary)
                        Text(L("Так выглядят задачи", "This is how tasks look")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ZStack {
                        Ring(value: value, width: 6)
                        Rolling(text: "\(Int(value * 100))", value: value).font(.caption.weight(.bold))
                    }
                    .frame(width: 48, height: 48)
                }
                Bar(value: value)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: App icon

struct AppIconChoice: Identifiable {
    /// Empty is the main icon.
    var id: String
    var ru: String
    var en: String
    var title: String { L(ru, en) }
    var preview: String { "Preview-" + (id.isEmpty ? "Main" : id) }
    /// Name in the asset catalog, the same as in version 1.
    var name: String? { id.isEmpty ? nil : AppIconChoice.prefix + id }
    static let prefix = "AppIcon-"

    static var current: String {
        let name = UIApplication.shared.alternateIconName ?? ""
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }

    static let all: [AppIconChoice] = [
        .init(id: "", ru: "Основная", en: "Main"), .init(id: "Midnight", ru: "Полночь", en: "Midnight"), .init(id: "Black", ru: "Чёрная", en: "Black"),
        .init(id: "Graphite", ru: "Графит", en: "Graphite"), .init(id: "Light", ru: "Светлая", en: "Light"), .init(id: "Green", ru: "Зелёная", en: "Green"),
        .init(id: "Orange", ru: "Оранжевая", en: "Orange"), .init(id: "Purple", ru: "Фиолетовая", en: "Purple"), .init(id: "Red", ru: "Красная", en: "Red"),
        .init(id: "Ocean", ru: "Океан", en: "Ocean"), .init(id: "Sunset", ru: "Закат", en: "Sunset"), .init(id: "Forest", ru: "Лес", en: "Forest"),
        .init(id: "Gold", ru: "Золото", en: "Gold"), .init(id: "Rose", ru: "Роза", en: "Rose"), .init(id: "Ice", ru: "Лёд", en: "Ice"),
        .init(id: "Neon", ru: "Неон", en: "Neon"), .init(id: "Check", ru: "Галочка", en: "Check"), .init(id: "Rings", ru: "Кольца", en: "Rings"),
    ]

    /// The user's own pictures, when the build was made with them.
    static var own: [AppIconChoice] {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let names = icons?["CFBundleAlternateIcons"] as? [String: Any]
        return (1...6).filter { names?[prefix + "Custom\($0)"] != nil }.map { AppIconChoice(id: "Custom\($0)", ru: "Своя \($0)", en: "Own \($0)") }
    }
}

struct AppIconPage: View {
    @State private var current = AppIconChoice.current
    @State private var problem = ""

    private let columns = [GridItem(.adaptive(minimum: 88), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(AppIconChoice.all + AppIconChoice.own) { icon in cell(icon) }
                }
                if !problem.isEmpty { Text(problem).font(.footnote).foregroundStyle(Color.warn) }
                Text(L("iPhone покажет короткое сообщение о смене иконки, это нормально.", "iPhone shows a short message when the icon changes, that is normal.")).font(.footnote).foregroundStyle(.secondary)
                NavigationLink { OwnIconPage() } label: {
                    Card { HStack { NavRow(title: L("Своя картинка на иконке", "Your own picture"), icon: "photo.fill", color: "#BF5AF2", note: L("Два способа: сразу и со следующей сборкой", "Two ways: now, or with the next build")); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) } }
                }
                .buttonStyle(.press)
            }
            .padding()
        }
        .page(SettingsPage.icon.title, inline: true)
    }

    private func cell(_ icon: AppIconChoice) -> some View {
        let on = current == icon.id
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return Button { set(icon) } label: {
            VStack(spacing: 7) {
                Image(icon.preview).resizable().aspectRatio(1, contentMode: .fit).frame(maxWidth: 84).background(Color.raised).clipShape(shape)
                    .overlay(shape.strokeBorder(on ? Color.accent : .line, lineWidth: on ? 3 : 1))
                    .overlay(alignment: .bottomTrailing) {
                        if on { Image(systemName: "checkmark.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, Color.accent).offset(x: 5, y: 5).transition(Motion.pop) }
                    }
                Text(icon.title).font(.caption).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(on ? .primary : .secondary)
            }
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func set(_ icon: AppIconChoice) {
        guard current != icon.id else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            problem = L("На этом устройстве иконку сменить нельзя.", "This device cannot change the icon.")
            return
        }
        Haptic.select()
        UIApplication.shared.setAlternateIconName(icon.name) { error in
            DispatchQueue.main.async {
                if let error { problem = error.localizedDescription } else { problem = ""; Motion.run(Motion.bouncy) { current = icon.id } }
            }
        }
    }
}

/// iOS does not let an app set any picture as its icon, so there are two ways around it.
struct OwnIconPage: View {
    @State private var photo: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var note = ""
    @State private var share: ShareItem?

    var body: some View {
        List {
            Section {
                VStack(spacing: 14) {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous)).transition(Motion.pop)
                    }
                    PhotosPicker(selection: $photo, matching: .images) { Label(image == nil ? L("Выбрать картинку", "Pick a picture") : L("Другая картинка", "Another picture"), systemImage: "photo") }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .rowBackground()
            Section {
                Text(L("1. Открой «Быстрые команды» и нажми «+».\n2. Добавь действие «Открыть приложение» и выбери Project A.\n3. «Поделиться» → «На экран „Домой“» → нажми на иконку и выбери фото.", "1. Open Shortcuts and tap +.\n2. Add “Open App” and choose Project A.\n3. Share → Add to Home Screen → tap the icon and pick a photo.")).font(.subheadline)
                Button(L("Открыть «Быстрые команды»", "Open Shortcuts"), systemImage: "arrow.up.forward.app") { if let url = URL(string: "shortcuts://create-shortcut") { UIApplication.shared.open(url) } }
            } header: { Text(L("Сразу", "Now")) } footer: { Text(L("Старую иконку можно убрать в библиотеку приложений.", "The old icon can be moved to the App Library.")) }
            .rowBackground()
            Section {
                Button(L("Отправить на компьютер", "Send to the computer"), systemImage: "desktopcomputer") { send() }.disabled(image == nil || !Sync.shared.ready)
                Button(L("Сохранить или отправить файл", "Save or share the file"), systemImage: "square.and.arrow.up") { if let url = file() { share = ShareItem(url: url) } }.disabled(image == nil)
                if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary) }
            } header: { Text(L("В новой сборке", "In a new build")) } footer: {
                Text(L("Загрузи картинку в папку CustomIcons своего репозитория на GitHub, до шести штук. Новая версия соберётся сама, и после обновления картинка появится в списке как «Своя».", "Upload the picture to the CustomIcons folder of your GitHub repository, up to six. A new version is built by itself, and after the update the picture appears in the list as “Own”."))
            }
            .rowBackground()
        }
        .page(L("Своя иконка", "Own icon"), inline: true)
        .sheet(item: $share) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .onChange(of: photo) { _, item in
            Task { @MainActor in
                if let data = try? await item?.loadTransferable(type: Data.self), let raw = UIImage(data: data) { Motion.run { image = OwnIconPage.square(raw) } }
            }
        }
    }

    /// Cuts the middle of a picture to 1024 × 1024 without transparency.
    static func square(_ image: UIImage) -> UIImage {
        let side = 1024.0, scale = max(side / image.size.width, side / image.size.height)
        let w = image.size.width * scale, h = image.size.height * scale
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }

    private func file() -> URL? {
        guard let data = image?.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.png")
        return (try? data.write(to: url, options: .atomic)) == nil ? nil : url
    }

    private func send() {
        guard let data = image?.pngData() else { return }
        note = L("Отправляю…", "Sending…")
        Task { @MainActor in note = await Sync.shared.sendIcon(data) }
    }
}

// MARK: Tabs

struct TabPage: View {
    @Environment(Prefs.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        let shown = prefs.tabs.compactMap(TabID.init(rawValue:))
        let hidden = TabID.allCases.filter { !shown.contains($0) }
        List {
            Section {
                ForEach(shown) { row($0, true, shown) }
                    .onMove { from, to in
                        var list = shown
                        list.move(fromOffsets: from, toOffset: to)
                        prefs.tabs = list.map(\.rawValue)
                    }
            } header: { Text(L("На панели", "On the bar")) } footer: { Text(L("Удерживай и тяни, чтобы поменять порядок. Скрытая вкладка сохраняет данные.", "Hold and drag to reorder. A hidden tab keeps its data.")) }
            .rowBackground()
            if !hidden.isEmpty { Section(L("Скрыты", "Hidden")) { ForEach(hidden) { row($0, false, shown) } }.rowBackground() }
            Section {
                Picker(L("Открывать при запуске", "Open at launch"), selection: $prefs.startTab) {
                    Text(L("Последнюю", "The last one")).tag("last")
                    ForEach(shown) { Text($0.title).tag($0.rawValue) }
                }
                Toggle(L("Подписи под значками", "Labels under icons"), isOn: $prefs.tabLabels)
                NavigationLink(L("Блоки экрана «Сегодня»", "Blocks of the Today screen")) { TodayArrange() }
            }
            .rowBackground()
        }
        .page(SettingsPage.tabs.title, inline: true)
        .animation(Motion.spring, value: prefs.tabs)
    }

    private func row(_ t: TabID, _ on: Bool, _ shown: [TabID]) -> some View {
        HStack(spacing: 13) {
            IconBadge(icon: "sf:" + t.icon, size: 34)
            Text(t.title)
            Spacer()
            Button {
                Haptic.select()
                Motion.run {
                    if on { prefs.tabs = shown.filter { $0 != t }.map(\.rawValue) } else { prefs.tabs = (shown + [t]).map(\.rawValue) }
                    if on && prefs.startTab == t.rawValue { prefs.startTab = "last" }
                    let r = Router.shared
                    if !r.visible.contains(r.tab), let first = r.visible.first { r.go(first) }
                }
            } label: { Image(systemName: on ? "minus.circle.fill" : "plus.circle.fill").font(.title3).foregroundStyle(on ? Color.bad : .good) }
                .buttonStyle(.plain)
                .disabled(on && shown.count == 1)
                .opacity(on && shown.count == 1 ? 0.3 : 1)
                .accessibilityLabel(on ? L("Скрыть", "Hide") : L("Показать", "Show"))
        }
    }
}

// MARK: Help

struct WidgetPage: View {
    private let widgets: [(String, String, String)] = [
        (L("Задачи", "Tasks"), "checklist", L("Список на день. Галочка ставится прямо на виджете.", "The day list. Tick tasks right on the widget.")),
        (L("Тренировка", "Workout"), "dumbbell.fill", L("Что сегодня по плану и сколько уже сделано.", "Today's plan and how much is done.")),
        (L("Питание и вода", "Food and water"), "fork.knife", L("Нормы дня и кнопка «+250 мл».", "Daily goals and a +250 ml button.")),
        (L("Год тренировок", "Training year"), "square.grid.3x3.fill", L("Календарь посещений и серия недель.", "Visit calendar and week streak.")),
        (L("Экран блокировки", "Lock screen"), "lock.iphone", L("Кольцо задач, ближайшее дело, вода.", "Task ring, next task, water.")),
    ]

    private let phrases = [
        "«Добавь задачу в Project A»", "«Отметь задачу в Project A»", "«Что сегодня в Project A»", "«Запиши воду в Project A»", "«Запиши вес в Project A»",
        "«Начни отдых в Project A»", "«Открой Задачи в Project A»",
    ]

    var body: some View {
        List {
            if AppGroup.folder == nil {
                Section {
                    Label(L("Виджеты не видят данные", "Widgets cannot see the data"), systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(Color.warn)
                    Text(L("Приложение подписано без общей папки (App Group). Переустанови его через AltStore: он создаёт её сам. Остальные функции работают.", "The app was signed without its App Group. Install it with AltStore, which creates the group. Everything else works.")).font(.subheadline)
                }
                .rowBackground()
            }
            Section {
                ForEach(widgets, id: \.0) { w in NavRow(title: w.0, icon: w.1, note: w.2) }
            } header: { Text(L("Виджеты", "Widgets")) } footer: {
                Text(L("Удерживай пустое место на экране «Домой» → «Изменить» → «Добавить виджет» → Project A. На экране блокировки: удерживай экран → «Настроить».", "Hold an empty spot on the Home Screen → Edit → Add Widget → Project A. On the lock screen: hold it → Customize."))
            }
            .rowBackground()
            Section {
                ForEach(phrases, id: \.self) { Label($0, systemImage: "waveform").font(.subheadline) }
                Button(L("Открыть «Быстрые команды»", "Open Shortcuts"), systemImage: "arrow.up.forward.app") { if let url = URL(string: "shortcuts://") { UIApplication.shared.open(url) } }
            } header: { Text(L("Siri и быстрые команды", "Siri and Shortcuts")) } footer: {
                Text(L("Команды можно повесить на кнопку «Действие», касание сзади (Универсальный доступ → Касание) или автоматизацию.", "Siri knows these phrases in Russian. Commands can also be set to the Action button, Back Tap (Accessibility → Touch) or an automation."))
            }
            .rowBackground()
            Section(L("Ещё быстрее", "Even faster")) {
                Text(L("Удерживай иконку Project A: новая задача, вода, фокус и тренировка открываются сразу.", "Hold the Project A icon: new task, water, focus and workout open at once.")).font(.subheadline)
                Text(L("Таймеры отдыха, фокуса и медитации видны на экране блокировки. Их можно продлить и остановить, не открывая приложение.", "Rest, focus and meditation timers show on the lock screen, where they can be extended or stopped.")).font(.subheadline)
            }
            .rowBackground()
        }
        .page(SettingsPage.widgets.title, inline: true)
    }
}

struct NewsPage: View {
    private struct Item: Identifiable {
        var icon: String
        var color: String
        var title: String
        var text: String
        var id: String { icon }
    }

    private var items: [Item] {
        [
            Item(icon: "checklist", color: "#0A84FF", title: L("Задачи стали сильнее", "Tasks grew up"), text: L("Пункты, списки, метки, важность, гибкий повтор, перенос несделанного, поиск, свайпы, перетаскивание. Пиши обычной фразой: «Купить хлеб завтра в 18».", "Steps, lists, tags, priority, flexible repeats, carry-over, search, swipes and dragging. Type plainly: “Buy bread tomorrow at 6pm”.")),
            Item(icon: "calendar", color: "#5E5CE6", title: L("План, неделя и статистика", "Plan, week and statistics"), text: L("Календарь месяца, ближайшие дела, серии привычек и карта года.", "Month calendar, upcoming tasks, habit streaks and a year map.")),
            Item(icon: "bell.badge.fill", color: "#FF453A", title: L("Новые уведомления", "New notifications"), text: L("Кнопки «Выполнено» и «Отложить», несколько напоминаний на задачу, утренний план, вечерние итоги, вода и взвешивание.", "Done and Snooze buttons, several reminders per task, morning plan, evening review, water and weigh-ins.")),
            Item(icon: "scope", color: "#BF5AF2", title: L("Фокус и таймеры", "Focus and timers"), text: L("Помодоро с перерывами. Таймер отдыха идёт на экране блокировки.", "Pomodoro with breaks. The rest timer runs on the lock screen.")),
            Item(icon: "dumbbell.fill", color: "#FF7A45", title: L("Подходы и суперсеты", "Sets and supersets"), text: L("Вес, повторы и усилие каждого подхода, разминка, калькулятор блинов, замена упражнения.", "Weight, reps and effort for each set, warm-ups, plate calculator, exercise swaps.")),
            Item(icon: "barcode.viewfinder", color: "#FF9F0A", title: L("Еда по штрихкоду", "Food by barcode"), text: L("Сканер, таблица из 227 продуктов, избранное и повтор вчерашнего дня.", "Scanner, a table of 227 foods, favourites and repeating yesterday.")),
            Item(icon: "ruler.fill", color: "#66D4CF", title: L("Замеры и фото прогресса", "Measurements and photos"), text: L("Обхваты с графиками, сравнение снимков до и после.", "Body measurements with charts and before-and-after photos.")),
            Item(icon: "face.smiling.fill", color: "#FFD60A", title: L("Больше значков", "More icons"), text: L("\(IconCatalog.count) значков с поиском, своя картинка, 18 иконок приложения.", "\(IconCatalog.count) icons with search, your own picture, 18 app icons.")),
            Item(icon: "rectangle.3.group.fill", color: "#30D158", title: L("Виджеты и Siri", "Widgets and Siri"), text: L("Галочки прямо на экране «Домой», команды для Siri и автоматизаций.", "Tick tasks on the Home Screen, use Siri and automations.")),
        ]
    }

    var body: some View {
        List {
            ForEach(items) { i in
                HStack(alignment: .top, spacing: 14) {
                    IconBadge(icon: "sf:" + i.icon, color: i.color, size: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(i.title).font(.headline)
                        Text(i.text).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 5)
            }
            .rowBackground()
        }
        .page(L("Что нового в 2.0", "What is new in 2.0"), inline: true)
    }
}

/// The same page as a sheet, shown once after the update from version 1.
struct NewsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            NewsPage()
                .safeAreaInset(edge: .bottom) { Button(L("Понятно", "Got it")) { dismiss() }.buttonStyle(MainButton()).padding().background(.ultraThinMaterial) }
        }
        .sheetStyle()
    }
}

struct AboutPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image("Preview-Main").resizable().frame(width: 92, height: 92).clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                    Text("Project A").font(.title2.weight(.bold))
                    Text(L("Версия \(AppInfo.version), сборка \(AppInfo.build)", "Version \(AppInfo.version), build \(AppInfo.build)")).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .rowBackground()
            Section(L("Внутри", "Inside")) {
                LabeledContent(L("Упражнений", "Exercises"), value: "\(store.libraryOrder.count)")
                LabeledContent(L("Готовых программ", "Programs"), value: "\(store.catalog.count)")
                LabeledContent(L("Продуктов", "Foods"), value: "\(store.foodTable.count)")
                LabeledContent(L("Значков", "Icons"), value: "\(IconCatalog.count)")
            }
            .rowBackground()
            Section(L("Приватность", "Privacy")) {
                Text(L("Данные хранятся на этом iPhone. По сети приложение обращается только к твоему компьютеру, к GitHub при проверке обновлений и к Open Food Facts, когда сканируешь штрихкод: туда уходит только его номер.", "Your data stays on this iPhone. The app connects only to your computer, to GitHub when checking for updates, and to Open Food Facts when you scan a barcode: only its number is sent.")).font(.subheadline)
            }
            .rowBackground()
            if let report = Safety.report {
                Section {
                    ShareLink(item: report) { Label(L("Отправить отчёт о сбое", "Share the crash report"), systemImage: "bandage.fill") }
                } footer: {
                    Text(L("Приложение закрывалось с ошибкой. В отчёте место в коде и модель iPhone, твоих данных в нём нет.", "The app was closed by an error. The report holds the place in the code and the iPhone model, none of your data."))
                }
                .rowBackground()
            }
            Section {
                Button(L("Показать приветствие ещё раз", "Show the welcome again"), systemImage: "hand.wave.fill") {
                    Router.shared.clear()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { Prefs.shared.welcomed = false }
                }
            }
            .rowBackground()
        }
        .page(SettingsPage.about.title, inline: true)
    }
}
