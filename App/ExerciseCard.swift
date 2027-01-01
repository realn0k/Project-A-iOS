import SwiftUI

enum CardAction {
    case detail, replace, remove, note, linkNext, unlink, plates(Double)
}

/// Exercise of the day. Opens to the list of sets.
struct ExerciseCard: View {
    var e: PlanExercise
    var day: Day
    var open: Bool
    var canLink = true
    var toggle: () -> Void
    var act: (CardAction) -> Void
    /// Called after a set was ticked.
    var checked: (SetEntry) -> Void
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs

    var body: some View {
        let ex = store.library[e.exId]
        let done = store.isComplete(e, day)
        let tint = Color(hex: ex?.iconColor ?? "#0A84FF")
        let shape = RoundedRectangle(cornerRadius: CGFloat(prefs.corners), style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            header(ex, done, tint)
            if open { sets(ex, tint).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top))) }
        }
        .padding(14)
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(done ? Color.good.opacity(0.4) : (open ? tint.opacity(0.55) : Color.line), lineWidth: open || done ? 1.5 : 1))
    }

    // MARK: Header

    private func header(_ ex: LibraryExercise?, _ done: Bool, _ tint: Color) -> some View {
        let count = store.doneSets(e.exId, day)
        return HStack(spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(icon: ex?.iconId ?? "sf:dumbbell.fill", color: ex?.iconColor ?? "", size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ex?.title ?? e.exId).font(.subheadline.weight(.semibold)).strikethrough(done && !open, color: .secondary).foregroundStyle(done && !open ? .secondary : .primary)
                    HStack(spacing: 6) {
                        Text("\(e.sets) × \(repsText)").font(.caption.weight(.semibold)).foregroundStyle(tint)
                        Text(ex?.muscleText ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if !done { hints }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { Haptic.select(); toggle() }
            .contextMenu { menu(ex) }
            Button {
                Motion.run { store.setComplete(e, day, !done) }
                if !done { checked(SetEntry(done: true)) }
            } label: {
                ZStack {
                    CheckCircle(done: done, fraction: Double(count) / Double(max(1, e.sets)), color: done ? .good : tint, size: 34)
                    if count > 0 && !done { Text("\(count)").font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(tint) }
                }
                .padding(5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(done ? L("Снять отметку", "Mark as not done") : L("Упражнение выполнено", "Exercise done"))
        }
    }

    private var repsText: String { Lang.english ? e.reps.replacingOccurrences(of: "мин", with: "min").replacingOccurrences(of: " с", with: " s") : e.reps }

    @ViewBuilder
    private var hints: some View {
        if prefs.targets, let t = store.target(e, day) {
            HStack(spacing: 4) {
                Image(systemName: icon(t.mood)).font(.caption2.weight(.bold))
                Text(t.mood == .start ? t.text : L("Цель: \(t.text) · \(t.hint)", "Target: \(t.text) · \(t.hint)")).font(.caption)
            }
            .foregroundStyle(t.mood == .up ? Color.good : t.mood == .down ? Color.warn : Color.secondary)
            .lineLimit(2)
        }
        if prefs.lastResult && !open { last }
        if let note = sessionNote { Label(note, systemImage: "note.text").labelStyle(TightLabel()).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
        if !e.note.isEmpty { Text(e.note).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
    }

    private var sessionNote: String? { store.sessions[day]?.notes[e.exId].flatMap { $0.isEmpty ? nil : $0 } }

    @ViewBuilder
    private var last: some View {
        let list = store.lastEntries(e.exId, before: day)
        if !list.isEmpty {
            Text(L("Прошлый раз: ", "Last time: ") + list.prefix(5).map(short).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        } else if let r = store.lastRecord(e.exId, before: day) {
            Text(L("Прошлый раз: ", "Last time: ") + (r.weight > 0 ? "\(Fmt.num(r.weight))×\(r.reps)" : "\(r.reps)")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func short(_ s: SetEntry) -> String { s.weight > 0 ? "\(Fmt.num(s.weight))×\(s.reps)" : "\(s.reps)" }

    private func icon(_ m: Strength.Target.Mood) -> String {
        switch m {
        case .start: return "pencil.line"
        case .up: return "arrow.up.circle.fill"
        case .reps: return "plus.circle.fill"
        case .down: return "arrow.down.circle.fill"
        }
    }

    // MARK: Sets

    @ViewBuilder
    private func sets(_ ex: LibraryExercise?, _ tint: Color) -> some View {
        let list = store.entries(e, day)
        let before = store.lastEntries(e.exId, before: day)
        let time = Strength.time(e.reps)
        VStack(spacing: 7) {
            columns(time)
            ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                row(i, s, list, previous(i, list, before), time, tint).transition(Motion.pop)
            }
            tools(ex, list, time)
        }
    }

    private func row(_ i: Int, _ s: SetEntry, _ list: [SetEntry], _ last: SetEntry?, _ time: (value: Int, minutes: Bool)?, _ tint: Color) -> some View {
        let weight = Binding<Double>(get: { s.weight }, set: { setWeight(i, $0) })
        let reps = Binding<Double>(get: { Double(s.reps) }, set: { v in change(i) { $0.reps = Int(v) } })
        let rpe = Binding<Double>(get: { s.rpe }, set: { v in change(i) { $0.rpe = v } })
        let kind = Binding<SetKind>(get: { s.kind }, set: { v in Motion.run { change(i) { $0.kind = v } } })
        var delete: (() -> Void)?
        if list.count > 1 { delete = { remove(i) } }
        return SetRow(entry: s, number: number(i, list), time: time, effort: prefs.askEffort, tint: tint, before: last, weight: weight, reps: reps, rpe: rpe, kind: kind, check: { check(i) }, remove: delete)
    }

    private func columns(_ time: (value: Int, minutes: Bool)?) -> some View {
        HStack(spacing: 8) {
            Text("#").frame(width: 30)
            Text(L("было", "last")).frame(maxWidth: .infinity)
            Text(L("кг", "kg")).frame(width: 72)
            Text(time.map { $0.minutes ? L("мин", "min") : L("сек", "sec") } ?? L("повт.", "reps")).frame(width: 60)
            if prefs.askEffort { Text("RPE").frame(width: 46) }
            Color.clear.frame(width: 36, height: 1)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(.secondary)
    }

    /// Working sets are counted without the warm-up.
    private func number(_ i: Int, _ list: [SetEntry]) -> Int { list.prefix(i + 1).filter { $0.kind != .warm }.count }

    private func previous(_ i: Int, _ list: [SetEntry], _ before: [SetEntry]) -> SetEntry? {
        guard list[i].kind != .warm else { return nil }
        let n = number(i, list) - 1
        return before.indices.contains(n) ? before[n] : nil
    }

    private func tools(_ ex: LibraryExercise?, _ list: [SetEntry], _ time: (value: Int, minutes: Bool)?) -> some View {
        let work = list.first { $0.kind != .warm }?.weight ?? 0
        let bar = ex?.equipment.contains("Штанга") ?? false
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                tool(L("Подход", "Set"), "plus") { add() }
                tool(Fmt.timer(store.rest(after: e)), "timer") { RestTimer.shared.run(store.rest(after: e), label: ex?.title ?? "") }
                if time == nil && work > prefs.barWeight && !list.contains(where: { $0.kind == .warm }) { tool(L("Разминка", "Warm-up"), "flame") { warmUp(work, bar) } }
                if bar && work > 0 { tool(L("Блины", "Plates"), "circle.circle") { act(.plates(work)) } }
                tool(L("Заметка", "Note"), "note.text") { act(.note) }
                Menu { menu(ex) } label: { Label(L("Ещё", "More"), systemImage: "ellipsis").labelStyle(TightLabel()).font(.caption.weight(.semibold)).padding(.horizontal, 11).padding(.vertical, 8).background(Color.raised, in: Capsule()) }.foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
        }
        .padding(.horizontal, -14)
        .padding(.top, 3)
    }

    private func tool(_ text: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: {
            Label(text, systemImage: icon).labelStyle(TightLabel()).font(.caption.weight(.semibold)).padding(.horizontal, 11).padding(.vertical, 8).background(Color.raised, in: Capsule())
        }
        .buttonStyle(.press)
    }

    // MARK: Changes

    private func change(_ i: Int, _ edit: (inout SetEntry) -> Void) {
        var list = store.entries(e, day)
        guard list.indices.contains(i) else { return }
        let old = list[i]
        edit(&list[i])
        if list[i] != old { store.logSets(e, day, list) }
    }

    private func setWeight(_ i: Int, _ new: Double) {
        var list = store.entries(e, day)
        guard list.indices.contains(i), list[i].weight != new else { return }
        let old = list[i].weight
        list[i].weight = new
        // Sets still ahead follow, unless they were set to something else.
        for j in list.indices where j > i && !list[j].done && list[j].kind == list[i].kind && list[j].weight == old { list[j].weight = new }
        store.logSets(e, day, list)
    }

    private func check(_ i: Int) {
        var list = store.entries(e, day)
        guard list.indices.contains(i) else { return }
        let on = !list[i].done
        list[i].done = on
        list[i].at = on && day == store.today ? Date().timeIntervalSince1970 : nil
        Motion.run(Motion.snappy) { store.logSets(e, day, list) }
        if on { Haptic.firm(); Sound.play("tick"); checked(list[i]) } else { Haptic.tap() }
    }

    private func add() {
        var list = store.entries(e, day)
        var s = SetEntry()
        if let last = list.last { s.weight = last.weight; s.reps = last.reps }
        list.append(s)
        Motion.run { store.logSets(e, day, list) }
    }

    private func remove(_ i: Int) {
        var list = store.entries(e, day)
        guard list.indices.contains(i), list.count > 1 else { return }
        list.remove(at: i)
        Haptic.tap()
        Motion.run { store.logSets(e, day, list) }
    }

    private func warmUp(_ weight: Double, _ bar: Bool) {
        let steps = Strength.warmup(to: weight, bar: bar ? prefs.barWeight : max(2.5, (weight * 0.4 / 2.5).rounded() * 2.5))
        guard !steps.isEmpty else { return }
        let extra = steps.map { SetEntry(kind: .warm, weight: $0.weight, reps: $0.reps) }
        Motion.run { store.logSets(e, day, extra + store.entries(e, day)) }
    }

    @ViewBuilder
    private func menu(_ ex: LibraryExercise?) -> some View {
        Button(L("Техника и история", "Technique and history"), systemImage: "info.circle") { act(.detail) }
        Button(L("Заметка на сегодня", "Note for today"), systemImage: "note.text") { act(.note) }
        Button(L("Заменить другим", "Replace"), systemImage: "arrow.triangle.2.circlepath") { act(.replace) }
        if store.superset(of: e.exId, day) != nil {
            Button(L("Убрать из суперсета", "Leave the superset"), systemImage: "link.badge.plus") { act(.unlink) }
        } else if canLink {
            Button(L("Суперсет со следующим", "Superset with the next one"), systemImage: "link") { act(.linkNext) }
        }
        Divider()
        Button(L("Убрать из этого дня", "Remove from this day"), systemImage: "trash", role: .destructive) { act(.remove) }
    }
}

/// Weight, reps and the tick of one set.
struct SetRow: View {
    var entry: SetEntry
    var number: Int
    var time: (value: Int, minutes: Bool)?
    var effort: Bool
    var tint: Color
    var before: SetEntry?
    @Binding var weight: Double
    @Binding var reps: Double
    @Binding var rpe: Double
    @Binding var kind: SetKind
    var check: () -> Void
    var remove: (() -> Void)?

    private static let efforts: [Double] = [6, 7, 7.5, 8, 8.5, 9, 9.5, 10]

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("", selection: $kind) { ForEach(SetKind.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.inline)
                if let remove { Button(L("Удалить подход", "Delete set"), systemImage: "trash", role: .destructive, action: remove) }
            } label: {
                Text(entry.kind.badge.isEmpty ? "\(number)" : entry.kind.badge).font(.footnote.weight(.bold)).monospacedDigit()
                    .foregroundStyle(entry.kind == .work ? Color.primary : badgeColor).frame(width: 30, height: 32)
                    .background((entry.kind == .work ? Color.raised : badgeColor.opacity(0.18)), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .accessibilityLabel(L("Вид подхода: \(entry.kind.title)", "Set type: \(entry.kind.title)"))
            Text(before.map { $0.weight > 0 ? "\(Fmt.num($0.weight))×\($0.reps)" : "\($0.reps)" } ?? "—").font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            NumberField(value: $weight, step: 2.5, range: 0...1000, compact: true).frame(width: 72)
            NumberField(value: $reps, step: 1, range: 0...999, digits: 0, compact: true).frame(width: 60)
            if effort {
                Menu {
                    Picker("RPE", selection: $rpe) {
                        Text("—").tag(0.0)
                        ForEach(SetRow.efforts, id: \.self) { Text(Fmt.num($0)).tag($0) }
                    }
                } label: { Text(entry.rpe > 0 ? Fmt.num(entry.rpe) : "—").font(.footnote.weight(.semibold)).monospacedDigit().frame(width: 46, height: 34).background(Color.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous)) }
                    .foregroundStyle(.primary)
            }
            Button(action: check) { CheckCircle(done: entry.done, color: entry.kind == .warm ? .warn : .good, size: 30).frame(width: 36, height: 36).contentShape(Rectangle()) }
                .buttonStyle(.press)
                .accessibilityLabel(entry.done ? L("Подход \(number) сделан", "Set \(number) done") : L("Отметить подход \(number)", "Tick set \(number)"))
        }
        .padding(.vertical, 2)
        .background { if entry.done { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.good.opacity(0.09)).padding(.horizontal, -6) } }
        .animation(Motion.snappy, value: entry.done)
    }

    private var badgeColor: Color {
        switch entry.kind {
        case .work: return .primary
        case .warm: return .warn
        case .drop: return Color(hex: "#BF5AF2")
        case .fail: return .bad
        }
    }
}

// MARK: Calculators

/// Which plates go on each side of the bar.
struct PlateCalculator: View {
    @State var total: Double
    @Environment(Prefs.self) private var prefs
    @AppStorage("plates.own") private var own = "25,20,15,10,5,2.5,1.25"

    private static let all: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25, 0.5]
    private var available: [Double] { own.components(separatedBy: ",").compactMap(Double.init) }

    var body: some View {
        @Bindable var prefs = prefs
        let r = Strength.plates(total: total, bar: prefs.barWeight, available: available)
        VStack(spacing: 16) {
            NumberField(title: L("Вес на штанге", "Total weight"), value: $total, step: 2.5, range: 0...600, unit: L("кг", "kg"))
            HStack {
                Text(L("Гриф", "Bar"))
                Spacer()
                ForEach([10.0, 15.0, 20.0], id: \.self) { b in Chip(text: Fmt.num(b), on: prefs.barWeight == b) { prefs.barWeight = b } }
            }
            drawing(r.plates).frame(height: 118).animation(Motion.spring, value: r.plates)
            Group {
                if total < prefs.barWeight {
                    Text(L("Это легче самого грифа.", "That is lighter than the bar."))
                } else if r.plates.isEmpty {
                    Text(L("Только гриф.", "Just the bar."))
                } else {
                    Text(L("На каждую сторону: ", "Each side: ") + text(r.plates))
                }
                if r.missing > 0 && total >= prefs.barWeight { Text(L("Не набирается \(Fmt.num(r.missing, 2)) кг: нет таких блинов.", "\(Fmt.num(r.missing, 2)) kg cannot be loaded with these plates.")).foregroundStyle(Color.warn) }
            }
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Какие блины есть в зале", "Plates in your gym")).font(.caption).foregroundStyle(.secondary)
                Flow(spacing: 7) {
                    ForEach(PlateCalculator.all, id: \.self) { p in
                        let on = available.contains(p)
                        Chip(text: Fmt.num(p, 2), on: on, color: PlateCalculator.color(p)) {
                            let list = on ? available.filter { $0 != p } : available + [p]
                            own = list.sorted(by: >).map { Fmt.file($0) }.joined(separator: ",")
                        }
                    }
                }
            }
        }
    }

    private func text(_ plates: [Double]) -> String {
        var out: [String] = []
        for p in PlateCalculator.all {
            let n = plates.filter { $0 == p }.count
            if n > 0 { out.append(n > 1 ? "\(Fmt.num(p, 2)) × \(n)" : Fmt.num(p, 2)) }
        }
        return out.joined(separator: " + ")
    }

    static func color(_ p: Double) -> Color {
        switch p {
        case 25: return Color(hex: "#FF453A")
        case 20: return Color(hex: "#0A84FF")
        case 15: return Color(hex: "#FFD60A")
        case 10: return Color(hex: "#30D158")
        case 5: return Color(hex: "#AEB2BB")
        case 2.5: return Color(hex: "#FF375F")
        default: return Color(hex: "#7D818B")
        }
    }

    private func drawing(_ plates: [Double]) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 3).fill(Color.secondary.gradient).frame(width: 46, height: 11)
            RoundedRectangle(cornerRadius: 2).fill(Color.secondary).frame(width: 7, height: 26)
            ForEach(Array(plates.prefix(9).enumerated()), id: \.offset) { _, p in
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(PlateCalculator.color(p).gradient)
                    .frame(width: p >= 10 ? 19 : 12, height: 38 + CGFloat(min(25, p)) * 3)
                    .overlay { if p >= 10 { Text(Fmt.num(p)).font(.system(size: 10, weight: .bold)).foregroundStyle(p == 15 ? .black : .white) } }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
            RoundedRectangle(cornerRadius: 3).fill(Color.secondary.gradient).frame(width: 34, height: 11)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Estimated one-rep max and weights for other rep counts.
struct MaxCalculator: View {
    @State private var weight = 60.0
    @State private var reps = 8.0

    var body: some View {
        let top = Strength.oneRepMax(weight: weight, reps: Int(reps))
        VStack(spacing: 14) {
            NumberField(title: L("Вес", "Weight"), value: $weight, step: 2.5, range: 0...600, unit: L("кг", "kg"))
            NumberField(title: L("Повторения", "Reps"), value: $reps, step: 1, range: 1...30, digits: 0)
            VStack(spacing: 2) {
                Rolling(text: "\(Fmt.num(top)) \(L("кг", "kg"))", value: top).font(.system(size: 38, weight: .bold, design: .rounded)).foregroundStyle(.accent)
                Text(L("расчётный максимум на один раз", "estimated one-rep max")).font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach([2, 3, 5, 6, 8, 10, 12, 15, 20], id: \.self) { n in
                    let w = Strength.weight(max: top, reps: n)
                    VStack(spacing: 2) {
                        Text("\(Fmt.num((w / 2.5).rounded() * 2.5)) \(L("кг", "kg"))").font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                        Text(L("× \(n) · \(top > 0 ? Int(w / top * 100) : 0)%", "× \(n) · \(top > 0 ? Int(w / top * 100) : 0)%")).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .animation(Motion.snappy, value: top)
    }
}
