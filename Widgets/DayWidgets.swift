import SwiftUI
import WidgetKit

struct Summary: TimelineEntry {
    var date: Date
    var done = 0
    var total = 0
    var seconds = 0
    var english = false
    var ready = false
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> Summary {
        Summary(date:Date(),done:3,total:5,seconds:315,ready:true)
    }
    func getSnapshot(in context: Context, completion: @escaping (Summary)->Void) {
        completion(context.isPreview ? placeholder(in:context) : current())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Summary>)->Void) {
        let entry = current()
        let next = Calendar.current.startOfDay(for:Calendar.current.date(byAdding:.day,value:1,to:entry.date)!)
        completion(Timeline(entries:[entry,Summary(date:next,english:entry.english)],policy:.after(next)))
    }
    private func current() -> Summary {
        var e = Summary(date:Date())
        guard let data = UserDefaults(suiteName:"group.com.alikhan.projecta")?.dictionary(forKey:"summary") as? [String:Int] else { return e }
        e.english = data["english"] == 1
        guard let day = data["day"], Calendar.current.isDateInToday(Date(timeIntervalSince1970:Double(day))) else { return e }
        e.done = data["done"] ?? 0
        e.total = data["total"] ?? 0
        e.seconds = data["seconds"] ?? 0
        e.ready = true
        return e
    }
}

struct DayWidgetView: View {
    let entry: Summary
    let mind: Bool
    var body: some View {
        let accent = mind ? Color.mint : Color.cyan
        VStack(alignment:.leading,spacing:8) {
            Label(mind ? (entry.english ? "Meditation":"Медитация") : (entry.english ? "Tasks":"Задачи"),systemImage:mind ? "leaf.fill":"checklist")
                .font(.subheadline.bold()).foregroundStyle(accent).minimumScaleFactor(0.65).lineLimit(1)
            Spacer()
            if entry.ready {
                Text(mind ? String(format:"%02d:%02d",entry.seconds/60,entry.seconds%60) : "\(entry.done) / \(entry.total)")
                    .font(.system(size:32,weight:.bold,design:.rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                if !mind { ProgressView(value:Double(entry.done),total:Double(max(1,entry.total))).tint(accent) }
            } else {
                Text(entry.english ? "Open Project A":"Откройте Project A").font(.caption)
            }
            Text("PROJECT A").font(.caption2.bold()).tracking(2).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading)
            .widgetURL(URL(string:"projectaday://today"))
            .containerBackground(for:.widget) { Color(red:0.06,green:0.09,blue:0.13) }
            .environment(\.colorScheme,.dark)
    }
}

struct DayWidget: Widget {
    let mind: Bool
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:mind ? "ProjectAMind":"ProjectATasks",provider:DayProvider()) { entry in
            DayWidgetView(entry:entry,mind:mind)
        }
        .configurationDisplayName(mind ? "Медитация / Meditation":"Задачи / Tasks")
        .supportedFamilies([.systemSmall,.systemMedium])
    }
}

@main
struct DayWidgets: WidgetBundle {
    var body: some Widget {
        DayWidget(mind:false)
        DayWidget(mind:true)
    }
}
