import SwiftUI
import WidgetKit

@main
struct ProjectAWidgets: WidgetBundle {
    var body: some Widget {
        TasksWidget()
        WorkoutWidget()
        NutritionWidget()
        YearWidget()
        MindWidget()
        AddTaskWidget()
        TimerActivity()
    }
}

extension Color {
    init(hex: String) {
        let c = TaskPalette.rgb(hex) ?? (10, 132, 255)
        self.init(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255)
    }
}

// MARK: Data

struct DayEntry: TimelineEntry {
    var date: Date
    /// nil when the app has not saved anything the widget can read.
    var data: Snapshot?
    var day: Day { Day(date) }
    var minute: Int { Clock.minutes(of: date) }
}

struct Provider: TimelineProvider {
    private func load() -> Snapshot? {
        let s = Snapshot.load()
        Lang.english = s?.english ?? false
        return s
    }

    func placeholder(in context: Context) -> DayEntry { DayEntry(date: Date(), data: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(DayEntry(date: Date(), data: context.isPreview ? load() ?? .sample : load()))
    }

    /// The picture changes when a task becomes overdue and at midnight.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let data = load(), now = Date()
        var dates = [now]
        for plan in data?.days.prefix(2) ?? [] {
            let day = Day(ordinal: plan.day)
            dates.append(day.date)
            for t in plan.tasks { if let time = t.time, !t.done { dates.append(day.at(minutes: time)) } }
        }
        let later = Set(dates.filter { $0 > now }).sorted().prefix(20)
        let next = (Day(now) + 1).at(minutes: 1)
        completion(Timeline(entries: ([now] + later).map { DayEntry(date: $0, data: data) }, policy: .after(next)))
    }
}

// MARK: Frame

/// Theme of the app around a widget, or a hint when there is nothing to show.
struct WidgetFrame<Content: View>: View {
    var entry: DayEntry
    @ViewBuilder var content: (Snapshot, Snapshot.DayPlan) -> Content
    @Environment(\.colorScheme) private var system
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.data
        let scheme: ColorScheme = s?.light.map { $0 ? .light : .dark } ?? system
        Group {
            if let s, let plan = s.plan(entry.day) { content(s, plan).tint(Color(hex: s.accent)) } else { hint }
        }
        .environment(\.colorScheme, scheme)
        .containerBackground(for: .widget) { background(s, scheme) }
    }

    @ViewBuilder
    private func background(_ s: Snapshot?, _ scheme: ColorScheme) -> some View {
        let page = s?.page.map { Color(hex: $0) } ?? (scheme == .light ? Color.white : Color(hex: "#0E0F13"))
        ZStack {
            page
            LinearGradient(colors: [Color(hex: s?.accent ?? "#0A84FF").opacity(scheme == .light ? 0.12 : 0.2), .clear], startPoint: .topLeading, endPoint: .center)
        }
    }

    @ViewBuilder
    private var hint: some View {
        switch family {
        case .accessoryInline: Text("Project A")
        case .accessoryCircular: Image(systemName: "arrow.clockwise").font(.title3)
        default:
            VStack(spacing: 6) {
                Image(systemName: "arrow.clockwise.circle.fill").font(.title2).foregroundStyle(.tint)
                Text(L("Открой Project A, чтобы обновить", "Open Project A to refresh")).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
        }
    }
}

/// Symbol, emoji or own picture of a task.
struct WidgetIcon: View {
    var icon: String
    var color: Color
    var size: CGFloat = 13

    var body: some View {
        if icon.hasPrefix("img:") {
            if let folder = AppGroup.folder, let image = UIImage(contentsOfFile: folder.appendingPathComponent("Icons").appendingPathComponent(String(icon.dropFirst(4))).path) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: size * 1.4, height: size * 1.4).clipShape(RoundedRectangle(cornerRadius: size * 0.35))
            } else {
                Image(systemName: "photo").font(.system(size: size, weight: .semibold)).foregroundStyle(color)
            }
        } else if icon.hasPrefix("sf:") {
            Image(systemName: String(icon.dropFirst(3))).font(.system(size: size, weight: .semibold)).foregroundStyle(color)
        } else {
            Text(icon).font(.system(size: size))
        }
    }
}

struct WidgetRing: View {
    var value: Double
    var color: Color
    var width: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: width)
            Circle().trim(from: 0, to: min(1, max(0, value))).stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90)).widgetAccentable()
        }
        .padding(width / 2)
    }
}

// MARK: Widgets

/// The names of this widget and of the meditation one are from version 1.2: with them the widgets
/// that are already on a Home Screen stay there after the update.
struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ProjectATasks", provider: Provider()) { entry in
            WidgetFrame(entry: entry) { TasksView(data: $0, plan: $1, minute: entry.minute) }
        }
        .configurationDisplayName("Задачи")
        .description("Список на день. Галочка ставится прямо на виджете.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "workout", provider: Provider()) { entry in
            WidgetFrame(entry: entry) { WorkoutView(data: $0, plan: $1) }
        }
        .configurationDisplayName("Тренировка")
        .description("Что сегодня по программе и сколько уже сделано.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct NutritionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "nutrition", provider: Provider()) { entry in
            WidgetFrame(entry: entry) { NutritionView(data: $0, plan: $1) }
        }
        .configurationDisplayName("Питание и вода")
        .description("Нормы дня и кнопка «+250 мл».")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct YearWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "year", provider: Provider()) { entry in
            WidgetFrame(entry: entry) { data, _ in YearView(data: data, today: entry.day) }
        }
        .configurationDisplayName("Календарь тренировок")
        .description("Полгода посещений и серия недель.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct MindWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ProjectAMind", provider: Provider()) { entry in
            WidgetFrame(entry: entry) { data, _ in MindView(data: data, today: entry.day) }
        }
        .configurationDisplayName("Медитация")
        .description("Сколько минут сегодня и последние две недели.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

/// A button for the lock screen that opens a new task.
struct AddTaskWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "add", provider: Provider()) { _ in
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "plus").font(.title2.weight(.bold)).widgetAccentable()
            }
            .widgetURL(URL(string: "projectaday://new"))
            .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Новая задача")
        .description("Открывает создание задачи с экрана блокировки.")
        .supportedFamilies([.accessoryCircular])
    }
}
