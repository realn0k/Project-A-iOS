import SwiftUI
import UserNotifications

struct DaySummary: View {
    @EnvironmentObject var store: DataStore
    var day: Date
    var body: some View {
        let counts = store.book.counts(day)
        let fraction = counts.1 == 0 ? 0.0 : Double(counts.0) / Double(counts.1)
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(.white.opacity(0.12),lineWidth: 7)
                Circle().trim(from: 0,to: CGFloat(fraction)).stroke(.mint,style: StrokeStyle(lineWidth: 7,lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int(fraction*100))%").font(.subheadline.bold().monospacedDigit()).contentTransition(.numericText())
            }.frame(width: 66,height: 66)
            VStack(alignment: .leading,spacing: 6) {
                Text(tr("Задачи","Tasks")+"   \(counts.0) / \(counts.1)").font(.headline)
                Label(DayBook.clock(store.book.sessions(day).reduce(0,+)),systemImage:"leaf.fill").foregroundStyle(.mint)
            }
            Spacer()
            Image(systemName:store.book.note(day).isEmpty ? "book" : "book.closed.fill").foregroundStyle(.secondary)
        }.padding(.vertical,8).contentShape(Rectangle())
            .animation(Motion.spring,value:fraction)
    }
}

struct DailyView: View {
    @EnvironmentObject var store: DataStore
    @State private var day = Days.today
    @State private var editing: DailyItem?
    @State private var writing = false
    @State private var archive = false
    @State private var lastToday = Days.today
    private var key: String { Days.key(day) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button { day = Days.add(day,-1) } label: { Image(systemName:"chevron.left") }
                        DatePicker("",selection:$day,displayedComponents:.date).labelsHidden().frame(maxWidth:.infinity)
                        Button { day = Days.add(day,1) } label: { Image(systemName:"chevron.right") }
                    }.buttonStyle(.borderless)
                    DaySummary(day:day)
                    HStack(spacing:3) {
                        ForEach(0..<7,id:\.self) { i in
                            let d = Days.add(Days.weekStart(day),i)
                            let n = store.book.counts(d)
                            Button { day = d } label: {
                                VStack(spacing:5) {
                                    Text(Days.short[i]).font(.caption2)
                                    Text(String(Days.cal.component(.day,from:d))).font(.callout.bold())
                                    Text("\(n.0)/\(n.1)").font(.caption2.monospacedDigit())
                                }.frame(maxWidth:.infinity).padding(.vertical,7)
                                    .background(d == day ? Color.accentColor : Color.secondary.opacity(0.1),in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Section {
                    ForEach(store.book.orderedTasks(day)) { item in
                        let done = store.book.done(item,day)
                        HStack {
                            Button {
                                if done { Haptic.tap() } else { Haptic.done() }
                                Motion.run(Motion.spring) { store.putDay("D."+key+"."+item.id,done ? "0":"1") }
                            } label: {
                                Image(systemName:done ? "checkmark.circle.fill":"circle").font(.title2)
                                    .contentTransition(.symbolEffect(.replace))
                            }.disabled(item.kind != 0 || day > Days.today).buttonStyle(.borderless)
                            Button { editing = item } label: {
                                HStack {
                                    Text(itemIcon(item)).font(.title2).foregroundStyle(Color(hex:DailyItem.colors[item.color]))
                                    VStack(alignment:.leading) {
                                        Text((item.important ? "★  " : "") + item.title).strikethrough(done).foregroundStyle(.primary)
                                        Text(detail(item)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName:"ellipsis")
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                    Button { editing = DailyItem() } label: { Label(tr("Добавить задачу","Add task"),systemImage:"plus.circle.fill") }
                }
                Section(tr("Медитация","Meditation")) {
                    if day == Days.today { MindTimer() }
                    ForEach(Array(store.book.sessions(day).enumerated()),id:\.offset) { _,n in
                        Label(DayBook.clock(n),systemImage:"checkmark.circle").foregroundStyle(.mint)
                    }
                }
                Section(tr("Дневник","Journal")) {
                    Text(tr("Записи входят в резервную копию .pab","Journal entries are included in .pab backups")).font(.caption).foregroundStyle(.secondary)
                    if !store.book.note(day).isEmpty { Text(store.book.note(day)).textSelection(.enabled) }
                    Button { writing = true } label: { Label(tr("Запись за день","Daily entry"),systemImage:"square.and.pencil") }
                    Button { archive = true } label: { Label(tr("Все записи","All entries"),systemImage:"books.vertical") }
                }
            }
            .animation(Motion.smooth,value:day)
            .navigationTitle(tr("Мой день","My day"))
            .toolbar { Button(tr("Сегодня","Today")) { day = Days.today } }
            .sheet(item:$editing) { item in DailyEditor(item:item,day:day) }
            .sheet(isPresented:$writing) { JournalEditor(day:day,text:store.book.note(day)) }
            .sheet(isPresented:$archive) {
                NavigationStack {
                    List(store.book.history,id:\.self) { d in
                        Button { day = d; archive = false } label: {
                            VStack(alignment:.leading) {
                                Text(Days.key(d)).font(.headline)
                                Text(store.book.note(d)).lineLimit(3).foregroundStyle(.secondary)
                            }
                        }
                    }.navigationTitle(tr("Дневник","Journal"))
                    .toolbar { Button(tr("Закрыть","Close")) { archive = false } }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:.openTab)) { _ in
                if UserDefaults.standard.integer(forKey:"openTab") == 5 { day = Days.today }
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.didBecomeActiveNotification)) { _ in
                if day == lastToday { day = Days.today }
                lastToday = Days.today
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)) { _ in
                if day == lastToday { day = Days.today }
                lastToday = Days.today
            }
        }
    }
    private func itemIcon(_ item: DailyItem) -> String { DailyItem.icons[item.icon] }
    private func detail(_ item: DailyItem) -> String {
        var fields = [String]()
        if item.kind != 0 { fields.append(item.kind == 1 ? tr("Дневник · авто","Journal · auto") : tr("Медитация · авто","Meditation · auto")) }
        if item.time != "-" { fields.append(item.time) }
        if item.until != "-" { fields.append(tr("по ","through ")+item.until) }
        else { fields.append(tr("Без срока","No end date")) }
        return fields.joined(separator:" · ")
    }
}

private struct JournalEditor: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) var dismiss
    let day: Date
    @State var text: String
    var body: some View {
        NavigationStack {
            TextEditor(text:$text).padding().navigationTitle(Days.key(day))
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button(tr("Отмена","Cancel")) { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button(tr("Сохранить","Save")) {
                            let value = text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "-" : Data(text.utf8).base64EncodedString()
                            store.putDay("J."+Days.key(day),value)
                            if store.writeFailure == nil { dismiss() }
                        }
                    }
                }
        }.interactiveDismissDisabled()
    }
}

private struct DailyEditor: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) var dismiss
    @State var item: DailyItem
    let day: Date
    @State private var repeats = false
    @State private var limited = false
    @State private var end = Date()
    @State private var remind = false
    @State private var time = Date()
    @State private var started = false
    @State private var existing = false
    private var key: String { "T."+item.id+"."+Days.key(day) }
    var body: some View {
        NavigationStack {
            Form {
                Section(Days.key(day)) {
                    TextField(tr("Название","Title"),text:$item.title)
                    Picker(tr("Выполнение","Completion"),selection:$item.kind) {
                        Text(tr("Вручную","Manual")).tag(0)
                        Text(tr("Запись в дневнике","Journal entry")).tag(1)
                        Text(tr("Сеанс медитации","Meditation session")).tag(2)
                    }
                    Toggle(tr("Повторять","Repeat"),isOn:$repeats)
                    if repeats {
                        HStack(spacing:2) {
                            ForEach(0..<7,id:\.self) { i in
                                let on = item.mask & (1 << i) != 0
                                Button { item.mask ^= (1 << i) } label: {
                                    Text(tr("Пн Вт Ср Чт Пт Сб Вс","Mo Tu We Th Fr Sa Su").components(separatedBy:" ")[i])
                                        .font(.caption.bold()).frame(maxWidth:.infinity,minHeight:36)
                                        .background(on ? Color.accentColor:Color.secondary.opacity(0.14),in:Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                        Toggle(tr("Ограничить срок","Set end date"),isOn:$limited)
                        if limited { DatePicker(tr("Включительно","Through"),selection:$end,in:day...,displayedComponents:.date) }
                    }
                    Toggle(isOn:$item.important) {
                        Label(tr("Важная задача","Important task"),systemImage:"star.fill").foregroundStyle(.orange)
                    }
                    if item.important && remind {
                        Text(tr("Если не выполнено, повторю через 30 минут в этот же день вне тихих часов.","If incomplete, remind again in 30 minutes on the same day outside quiet hours.")).font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle(tr("Напоминание","Reminder"),isOn:$remind)
                    if remind { DatePicker(tr("Время","Time"),selection:$time,displayedComponents:.hourAndMinute) }
                }
                Section(tr("Значок и цвет","Icon and color")) {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:6)) {
                        ForEach(DailyItem.icons.indices,id:\.self) { i in
                            Button { item.icon = i } label: {
                                Text(DailyItem.icons[i]).font(.title2).frame(width:38,height:38)
                                    .background(item.icon == i ? Color.white.opacity(0.2):Color.clear,in:Circle())
                            }.foregroundStyle(Color(hex:DailyItem.colors[item.color])).buttonStyle(.plain)
                        }
                    }
                    HStack {
                        ForEach(DailyItem.colors.indices,id:\.self) { i in
                            Button { item.color = i } label: {
                                Circle().fill(Color(hex:DailyItem.colors[i])).overlay { if i == item.color { Image(systemName:"checkmark").foregroundStyle(.black) } }
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if existing {
                    Button(tr("Прекратить с этой даты","End from this date"),role:.destructive) { store.putDay(key,"-"); dismiss() }
                }
            }
            .animation(Motion.smooth,value:repeats)
            .animation(Motion.smooth,value:remind)
            .navigationTitle(tr("Задача","Task")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(tr("Отмена","Cancel")) { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(tr("Сохранить","Save")) { save() }
                        .disabled(item.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (repeats && item.mask == 0))
                }
            }
            .onAppear {
                guard !started else { return }
                started = true
                existing = !item.title.isEmpty
                repeats = existing && item.until != Days.key(day)
                limited = repeats && item.until != "-"
                end = max(day,Days.date(item.until) ?? day)
                remind = item.time != "-"
                time = Days.at(day,remind ? item.time:"09:00") ?? Date()
            }
        }
    }
    private func save() {
        item.until = repeats ? (limited ? Days.key(end):"-") : Days.key(day)
        if !repeats { item.mask = 127 }
        item.time = remind ? String(format:"%02d:%02d",Days.cal.component(.hour,from:time),Days.cal.component(.minute,from:time)):"-"
        store.putDay(key,item.value)
        if store.writeFailure == nil { dismiss() }
    }
}

private struct MindTimer: View {
    @EnvironmentObject var store: DataStore
    @AppStorage("mind.end") private var end = 0.0
    @AppStorage("mind.duration") private var duration = 300
    @State private var minutes = "5"
    @State private var seconds = "00"
    @State private var suggestion: Int?
    private var length: Int {
        guard let m = Int(minutes),let s = Int(seconds),(0...1440).contains(m),(0..<60).contains(s) else { return 0 }
        return m*60+s
    }
    var body: some View {
        if end > 0 {
            Text(Date(timeIntervalSince1970:end),style:.timer).font(.largeTitle.monospacedDigit())
            Button(tr("Остановить без записи","Stop without saving"),role:.destructive) {
                end = 0
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["projecta.mind"])
            }
        } else {
            if let n = suggestion {
                Button(tr("Сегодня на 15 секунд дольше? ","Add 15 seconds today? ")+DayBook.clock(n)) { setTime(n) }
            }
            HStack {
                TextField("min",text:$minutes).keyboardType(.numberPad)
                Text(tr("мин","min"))
                TextField("sec",text:$seconds).keyboardType(.numberPad)
                Text(tr("сек","sec"))
            }.textFieldStyle(.roundedBorder)
            Button(tr("Начать","Start")) { start() }.disabled(!(1...86400).contains(length))
                .onAppear {
                    let today = store.book.sessions(Days.today)
                    if today.isEmpty, let last = store.book.sessions(Days.add(Days.today,-1)).last,last <= 86385 {
                        suggestion = last+15
                        setTime(last)
                    } else { suggestion = nil; setTime(today.last ?? duration) }
                }
        }
    }
    private func setTime(_ n: Int) { minutes = String(n/60); seconds = String(format:"%02d",n%60) }
    private func start() {
        duration = length
        end = Date().timeIntervalSince1970 + Double(length)
        let c = UNMutableNotificationContent()
        c.title = tr("Медитация завершена","Meditation complete")
        c.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval:Double(length),repeats:false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:"projecta.mind",content:c,trigger:trigger))
    }
}
