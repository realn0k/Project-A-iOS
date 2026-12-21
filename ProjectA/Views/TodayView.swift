import SwiftUI

struct SheetEx: Identifiable {
    let id = UUID()
    let ex: PlanExercise
    let date: Date
}

struct TodayView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var rest: RestTimer
    var openSync: () -> Void

    @State private var day = Days.dow(Date())
    @State private var dayDir: CGFloat = 1
    @State private var logSheet: SheetEx? = nil
    @State private var detail: SheetEx? = nil
    @State private var showProgress = false
    @State private var showSession = false
    @State private var showPrograms = false
    @State private var showWizard = false
    @State private var editDay: PlanDay? = nil
    @Namespace private var weekNS
    @AppStorage("welcome.hidden") private var welcomeHidden = false
    @AppStorage("askLog") private var askLog = true
    @AppStorage("rest.auto") private var restAuto = false
    @AppStorage(Pref.muscleSummary) private var showMuscles = true
    @AppStorage(Pref.targets) private var showTargets = true
    @AppStorage(Pref.lastResult) private var showLast = true
    @AppStorage(Pref.notes) private var showNotes = true
    @AppStorage(Pref.weekStrip) private var showWeek = true
    @AppStorage(Pref.celebrate) private var celebrateOn = true
    @State private var celebrate = false

    private var weekStart: Date { Days.weekStart(Date()) }
    private var date: Date { Days.add(weekStart, day) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header.appear()
                Button {
                    UserDefaults.standard.set(5, forKey:"openTab")
                    NotificationCenter.default.post(name:.openTab,object:nil)
                } label: { DaySummary(day:Days.today).padding(.horizontal,16).background(.thinMaterial,in:RoundedRectangle(cornerRadius:18)) }.buttonStyle(.plain)
                if store.programsAreDefault && !store.everSynced && !welcomeHidden {
                    welcomeCard.appear(0.05)
                }
                if showWeek {
                    weekStrip.appear(0.06)
                }
                Group {
                    dayHeader
                    dayContent
                }
                .id(day)
                .transition(.asymmetric(insertion: .move(edge: dayDir > 0 ? .trailing : .leading).combined(with: .blurFade),
                                        removal: .blurFade))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(AppBackground())
        .overlay {
            if celebrate {
                CelebrationView()
                    .allowsHitTesting(false)
                    .transition(.blurFade)
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 40)
                .onEnded { v in
                    guard abs(v.translation.width) > abs(v.translation.height) * 1.6, abs(v.translation.width) > 70 else { return }
                    select(v.translation.width < 0 ? min(6, day + 1) : max(0, day - 1))
                }
        )
        .sheet(item: $logSheet) { s in
            LogSheet(ex: s.ex, date: s.date)
                .presentationDetents([.medium])
                .environmentObject(store)
        }
        .sheet(item: $detail) { s in
            ExerciseSheet(ex: s.ex, date: s.date)
                .environmentObject(store)
        }
        .sheet(isPresented:$showProgress) { ProgressTab() }
        .sheet(isPresented: $showSession) {
            SessionSheet(date: date)
                .environmentObject(store)
        }
        .sheet(isPresented: $showPrograms) {
            ProgramsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showWizard) {
            WizardView()
                .environmentObject(store)
        }
        .sheet(item: $editDay) { d in
            QuickDayEditor(day: d, programId: store.activeProgram?.id ?? "")
                .environmentObject(store)
        }
    }

    private func select(_ i: Int) {
        guard i != day else { return }
        Haptic.tap()
        dayDir = i > day ? 1 : -1
        Motion.run(Motion.spring) { day = i }
    }

    // MARK: шапка

    private var header: some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Caption("\(Days.full[Days.dow(Date())]), \(Days.dateShort(Date()))")
                Text(store.programName)
                    .font(.system(size: 28, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            roundButton("chart.bar.fill",active:false) { showProgress = true }
                .accessibilityLabel(tr("Прогресс","Progress"))
            roundButton("square.stack.fill", active: false) {
                showPrograms = true
            }
            .accessibilityLabel(tr("Программы", "Programs"))
            roundButton(rest.running ? "timer.circle.fill" : "timer", active: rest.running) {
                rest.toggle()
            }
            .accessibilityLabel(tr("Таймер отдыха", "Rest timer"))
        }
    }

    private func roundButton(_ icon: String, active: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(active ? Color.accentColor : Color.primary)
                .symbolEffect(.bounce, value: active)
                .frame(width: 46, height: 46)
                .background(Circle().fill(Color.card).overlay(Circle().strokeBorder(Color.white.opacity(0.07))))
        }
        .buttonStyle(PressStyle(scale: 0.9))
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles")
                    .font(.system(size: 26))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.pulse, options: .repeating)
                Spacer()
                Button {
                    Motion.run(Motion.spring) { welcomeHidden = true }
                } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text(tr("Начнём", "Start")).font(.title3.bold())
            Text(tr("Сейчас стоит программа по умолчанию. Подбери свою под цель и дни, выбери из каталога — или загрузи всё с компьютера.", "Now you're going to have a default program. Choose your target and your days, pick your catalog, or download it from your computer."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                welcomeButton(tr("Подобрать", "Find a plan"), "wand.and.stars") { showWizard = true }
                welcomeButton(tr("Каталог", "Catalog"), "books.vertical.fill") { showPrograms = true }
                welcomeButton(tr("С компьютера", "Computer"), "desktopcomputer") { openSync() }
            }
            .padding(.top, 2)
        }
        .card(18)
    }

    private func welcomeButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.cardHigh))
        }
        .buttonStyle(PressStyle())
    }

    // MARK: неделя

    private var weekStrip: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let d = Days.add(weekStart, i)
                let list = store.sessionExercises(d)
                let done = store.doneCount(d, list)
                let allDone = done > 0 && done >= list.count
                let selected = i == day
                Button {
                    select(i)
                } label: {
                    VStack(spacing: 3) {
                        Circle()
                            .fill(selected ? Color.white : Color.accentColor)
                            .frame(width: 5, height: 5)
                            .opacity(d == Days.today ? 1 : 0)
                        Text(Days.short[i])
                            .font(.system(size: 15, weight: .semibold))
                        Text(verbatim: allDone ? "✓" : (list.isEmpty ? "–" : "•"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(selected ? Color.white.opacity(0.85) : (allDone ? Color.okGreen : (store.isMoved(d) ? Color.warnOrange : Color.secondary)))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background {
                        ZStack {
                            RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.card)
                            if selected {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(Color.accentColor)
                                    .shadow(color: Color.accentColor.opacity(0.45), radius: 10, y: 3)
                                    .matchedGeometryEffect(id: "weekPill", in: weekNS)
                            }
                        }
                    }
                    .foregroundStyle(selected ? Color.white : Color.primary)
                }
                .buttonStyle(PressStyle(scale: 0.92))
            }
        }
    }

    // MARK: день

    private var dayHeader: some View {
        let title = store.sessionTitle(date)
        let list = store.sessionExercises(date)
        let done = store.doneCount(date, list)
        let planned = store.planDay(day)
        return VStack(alignment: .leading, spacing: 6) {
            Caption(tr("День \(day + 1) · \(Days.full[day]) · ","Day \(day + 1) · \(Days.full[day]) · ") + (date == Days.today ? tr("сегодня", "Today") : Days.dateShort(date)))
            Text(title.focus)
                .font(.system(size: 26, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            if store.isMoved(date) {
                Text(tr("По плану было: ", "The plan was: ") + (planned.isRest ? tr("отдых", "Rest") : localizedContent(planned.focus).lowercased()) + tr(" · изменено", " Changed"))
                    .font(.footnote)
                    .foregroundStyle(Color.warnOrange)
            }
            HStack(spacing: 10) {
                Button {
                    Haptic.tap()
                    showSession = true
                } label: {
                    Label(date <= Days.today ? tr("Что было на самом деле", "What really happened?") : tr("Поменять тренировку", "Change training"), systemImage: "arrow.left.arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.cardHigh))
                }
                .buttonStyle(PressStyle())
                Button {
                    Haptic.tap()
                    editDay = store.planDay(day)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.cardHigh))
                }
                .buttonStyle(PressStyle(scale: 0.9))
                .accessibilityLabel(tr("Изменить день в программе", "Change day in program"))
                Spacer()
                if !list.isEmpty {
                    Text(progressText(done: done, total: list.count))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(done >= list.count && date <= Days.today ? Color.okGreen : Color.secondary)
                        .contentTransition(.numericText())
                        .animation(Motion.spring, value: done)
                }
            }
            .padding(.top, 2)
            if !list.isEmpty && date <= Days.today {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(done >= list.count ? Color.okGreen : Color.accentColor)
                            .frame(width: max(6, geo.size.width * CGFloat(done) / CGFloat(max(1, list.count))))
                            .animation(Motion.spring, value: done)
                    }
                }
                .frame(height: 5)
                .padding(.top, 4)
            }
        }
    }

    private func progressText(done: Int, total: Int) -> String {
        if date > Days.today { return tr("отметить можно в этот день", "It's a day to celebrate.") }
        if done >= total { return tr("✓ всё выполнено", "✓ All done") }
        return String(done) + tr(" из ", " of ") + String(total)
    }

    @ViewBuilder
    private var dayContent: some View {
        let list = store.sessionExercises(date)
        if list.isEmpty {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color(hex: 0xFFD60A))
                    .symbolEffect(.pulse, options: .repeating)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("День отдыха", "Rest day")).font(.title3.bold())
                    Text(tr("Мышцы растут во время восстановления: сон 7–9 часов, белок и вода. Тренировался всё же? Нажми «Что было на самом деле».", "Muscles grow during recovery: sleep 7-9 hours, protein and water. Did you train? Press \"What was really happening?\""))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .card(18)
            .appear(0.05)
        } else {
            VStack(spacing: 10) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, ex in
                    exerciseRow(ex, number: i + 1)
                        .appear(0.04 * Double(min(i, 8)))
                }
            }
            if showMuscles {
                MuscleSummaryCard(title: tr("Мышцы тренировки", "Muscles trained"), exercises: list.map { $0.id })
                    .appear(0.1)
            }
            let notes = store.planDay(store.actualDay(date) >= 0 ? store.actualDay(date) : day).notes
            if showNotes && !notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Caption(tr("Заметки", "Notes"))
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, n in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•").foregroundStyle(Color.accentColor)
                            Text(localizedContent(n)).font(.subheadline)
                        }
                    }
                }
                .card()
                .appear(0.12)
            }
        }
    }

    private func exerciseRow(_ ex: PlanExercise, number: Int) -> some View {
        let done = store.isDone(date, ex.id)
        let bw = store.exInfo(ex.id)?.bodyweight ?? false
        let target = date >= Days.today && showTargets ? store.target(ex) : ProgressTarget()
        let last = showLast ? store.lastWorking(ex.id) : nil
        return HStack(alignment: .center, spacing: 12) {
            CheckCircle(number: number, done: done, enabled: date <= Days.today) {
                toggle(ex)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    ExerciseIconView(e: store.exInfo(ex.id), size: 24)
                        .saturation(done ? 0.3 : 1)
                    Text(store.exName(ex.id))
                        .font(.system(size: 16.5, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .strikethrough(done, color: Color.white.opacity(0.35))
                        .opacity(done ? 0.6 : 1)
                }
                Text("\(ex.sets) × \(localizedContent(ex.reps))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if target.has {
                    Text(tr("Цель: \(target.text) · \(target.hint)","Goal: \(target.text) · \(target.hint)"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(target.weightUp ? Color.warnOrange : Color.accentColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            if let last = last {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.formatSet(last, bodyweight: bw))
                        .font(.footnote.weight(.semibold))
                    Text(tr("прошлый раз", "Last time"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(done ? Color.okGreen.opacity(0.10) : Color.card)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(done ? Color.okGreen.opacity(0.35) : Color.white.opacity(0.07), lineWidth: 1))
        )
        .animation(Motion.spring, value: done)
        .contentShape(Rectangle())
        .onTapGesture {
            detail = SheetEx(ex: ex, date: date)
        }
    }

    private func toggle(_ ex: PlanExercise) {
        guard date <= Days.today else {
            Haptic.error()
            return
        }
        let now = !store.isDone(date, ex.id)
        Motion.run(Motion.bouncy) { _ = store.setDone(date, ex, now) }
        if now { Haptic.success() } else { Haptic.tap() }
        if now && celebrateOn && date == Days.today {
            let list = store.sessionExercises(date)
            if !list.isEmpty && store.doneCount(date, list) >= list.count {
                Motion.run(Motion.smooth) { celebrate = true }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 2_600_000_000)
                    Motion.run(Motion.smooth) { celebrate = false }
                }
            }
        }
        if now {
            if restAuto && date == Days.today { rest.start(RestTimer.seconds) }
            if askLog && store.needsLog(ex) { logSheet = SheetEx(ex: ex, date: date) }
        }
    }
}

// MARK: - Праздник: все упражнения дня выполнены

struct CelebrationView: View {
    @State private var go = false
    private let symbols = ["star.fill", "flame.fill", "bolt.fill", "heart.fill", "sparkle", "trophy.fill"]
    private let colors: [Color] = [Color(hex: 0xFFD60A), Color(hex: 0xFF9F0A), Color(hex: 0x30D158), Color(hex: 0x0A84FF), Color(hex: 0xBF5AF2), Color(hex: 0xFF375F)]

    var body: some View {
        ZStack {
            Color.black.opacity(go ? 0.35 : 0).ignoresSafeArea()
            ForEach(0..<18, id: \.self) { i in
                let angle = Double(i) / 18.0 * 2 * Double.pi
                let dist: CGFloat = 120 + CGFloat((i * 37) % 70)
                Image(systemName: symbols[i % symbols.count])
                    .font(.system(size: CGFloat(14 + (i * 7) % 14), weight: .bold))
                    .foregroundStyle(colors[i % colors.count])
                    .offset(x: go ? CGFloat(cos(angle)) * dist : 0, y: go ? CGFloat(sin(angle)) * dist : 0)
                    .scaleEffect(go ? 1 : 0.1)
                    .opacity(go ? 1 : 0)
                    .rotationEffect(.degrees(go ? Double(i * 40) : 0))
            }
            VStack(spacing: 10) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFFD60A))
                    .symbolEffect(.bounce, value: go)
                Text(tr("Тренировка выполнена!", "The training's done!"))
                    .font(.title2.bold())
                Text(tr("Отличная работа — день отмечен в календаре", "Good work — The Day Is On the Calendar"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(26)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .scaleEffect(go ? 1 : 0.7)
            .opacity(go ? 1 : 0)
        }
        .onAppear {
            if Motion.on {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { go = true }
            } else {
                go = true
            }
        }
    }
}

// MARK: - Быстрая запись подхода после галочки

struct LogSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let ex: PlanExercise
    let date: Date

    @State private var weight = ""
    @State private var reps = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                let t = store.target(ex)
                if t.has {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("Цель: \(t.text)","Goal: \(t.text)"))
                                .font(.headline)
                                .foregroundStyle(t.weightUp ? Color.warnOrange : Color.accentColor)
                            Text(t.hint).font(.subheadline).foregroundStyle(.secondary)
                            if let last = store.lastWorking(ex.id) {
                                Text(tr("Прошлый раз: ", "Last time: ") + store.formatSet(last, bodyweight: bodyweight))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        Text(bodyweight ? tr("Доп. вес, кг", "Added weight, kg") : tr("Вес, кг", "Weight, kg"))
                        Spacer()
                        TextField(bodyweight ? "0" : tr("кг", "kg"), text: $weight)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text(tr("Повторений", "Repeat"))
                        Spacer()
                        TextField("0", text: $reps)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                            .focused($focused)
                    }
                } header: {
                    Text(tr("Лучший рабочий подход", "Best working set"))
                } footer: {
                    Text(tr("От него посчитаю цель на следующий раз: +1–2 повтора или +2,5–5 кг.", "I'll count the target next time: +1–2 repeat or +2.5–5 kg."))
                }
            }
            .navigationTitle(store.exName(ex.id))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Пропустить", "Skip")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Записать", "Log")) { save() }.bold()
                }
            }
            .onAppear(perform: prefill)
        }
    }

    private var bodyweight: Bool { store.exInfo(ex.id)?.bodyweight ?? false }

    private func prefill() {
        let t = store.target(ex)
        if t.has {
            weight = t.weight > 0 ? Fmt.show(t.weight) : ""
            reps = t.reps > 0 ? "\(t.reps)" : ""
        } else if let last = store.lastWorking(ex.id) {
            weight = last.weight > 0 ? Fmt.show(last.weight) : ""
        }
        if !reps.isEmpty { focused = false } else { focused = true }
    }

    private func save() {
        let w = weight.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : (Fmt.parse(weight) ?? -1)
        guard let r = Int(reps.trimmingCharacters(in: .whitespaces)), r >= 1, r <= 100,
              w >= 0, w <= 1000, (w > 0 || bodyweight) else {
            Haptic.error()
            return
        }
        store.addRecord(ex.id, isMax: false, weight: w, reps: r, date: date)
        Haptic.done()
        dismiss()
    }
}

// MARK: - «Что было на самом деле»

struct SessionSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let date: Date

    private struct Option: Identifiable {
        let id: Int
        let title: String
        let sub: String
    }

    private var options: [Option] {
        var list: [Option] = []
        let dow = Days.dow(date)
        for i in 0..<7 {
            let d = store.planDay(i)
            if d.isRest { continue }
            list.append(Option(id: i, title: "\(Days.short[i]) · \(localizedContent(d.short))", sub: localizedContent(d.focus) + (i == dow ? tr(" — по плану", " - as planned") : "")))
        }
        list.append(Option(id: -2, title: tr("Отдых", "Rest"), sub: tr("не тренировался", "No workout") + (store.planDay(dow).isRest ? tr(" — по плану", " - as planned") : "")))
        return list
    }

    private var selected: Int {
        let a = store.actualDay(date)
        if a < 0 { return -2 }
        return store.planDay(a).isRest ? -2 : a
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(options) { o in
                        Button {
                            Haptic.tap()
                            store.setSessionDay(date, o.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(o.title).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                    Text(o.sub).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if o.id == selected {
                                    Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                } header: {
                    Text(tr("Какую тренировку делал", "What training I was doing."))
                } footer: {
                    Text(tr("Например, по плану были ноги, а сделал верх. Цели и прогресс пересчитаются.", "For example, the plan was to have legs and to make the top of it, and the goals and progress will be counted."))
                }

                Section(tr("Упражнения в этот день", "Exercises on this day")) {
                    let list = store.sessionExercises(date)
                    ForEach(Array(list.enumerated()), id: \.offset) { _, ex in
                        HStack {
                            Text(store.exName(ex.id))
                            Spacer()
                            Text("\(ex.sets) × \(localizedContent(ex.reps))").foregroundStyle(.secondary).font(.subheadline)
                        }
                    }
                    .onDelete { offsets in
                        let current = store.sessionExercises(date)
                        for o in offsets where o < current.count { store.removeFromSession(date, current[o].id) }
                    }
                    NavigationLink {
                        ExercisePicker { id in store.addExtra(date, id) }
                    } label: {
                        Label(tr("Добавить упражнение", "Add exercise"), systemImage: "plus.circle.fill")
                    }
                }

                Section {
                    Button(tr("Вернуть как по плану", "Restore plan"), role: .destructive) {
                        store.resetSession(date)
                    }
                }
            }
            .navigationTitle(date == Days.today ? tr("Сегодня", "Today") : Days.full[Days.dow(date)] + ", " + Days.dateShort(date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Готово", "Done")) { dismiss() }.bold()
                }
            }
        }
    }
}
