import Charts
import ImageIO
import PhotosUI
import SwiftUI

// MARK: Weight

struct WeightCard: View {
    var points: [ProgressData.Point]
    var trend: Double?
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var span = 90
    @State private var picked: Date?

    var body: some View {
        let shown = points.filter { span == 0 || store.today - $0.day <= span }
        let list = shown.count > 1 ? shown : Array(points.suffix(12))
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(L("Вес тела", "Body weight"), icon: "scalemass.fill") {
                    Button { Router.shared.sheet = .weight } label: { Label(L("Записать", "Log"), systemImage: "plus").labelStyle(TightLabel()).font(.caption.weight(.semibold)).padding(.horizontal, 11).padding(.vertical, 7).background(Color.accent.opacity(0.15), in: Capsule()) }
                }
                if let last = points.last {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Rolling(text: "\(Fmt.num(last.value)) \(L("кг", "kg"))", value: last.value).font(.system(size: 32, weight: .bold, design: .rounded))
                        if let first = list.first, list.count > 1 {
                            let d = last.value - first.value
                            Text("\(Fmt.signed(d)) \(L("за период", "in the period"))").font(.subheadline).foregroundStyle(tint(d))
                        }
                    }
                    facts(last)
                    if list.count > 1 {
                        chart(list).frame(height: 170)
                        Picker("", selection: $span.animation(Motion.spring)) {
                            Text(L("Месяц", "Month")).tag(30)
                            Text(L("3 мес.", "3 mo")).tag(90)
                            Text(L("Год", "Year")).tag(365)
                            Text(L("Всё", "All")).tag(0)
                        }
                        .pickerStyle(.segmented)
                    }
                } else {
                    Text(L("Записывай вес хотя бы раз в неделю утром — увидишь настоящую тенденцию.", "Log your weight at least once a week in the morning to see the real trend.")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Green when the weight moves towards the goal.
    private func tint(_ d: Double) -> Color {
        guard abs(d) >= 0.1 else { return .secondary }
        switch store.norms.diet {
        case "cut": return d < 0 ? .good : .warn
        case "bulk": return d > 0 ? .good : .warn
        default: return .secondary
        }
    }

    private func facts(_ last: ProgressData.Point) -> some View {
        Flow(spacing: 7) {
            if let trend { fact("chart.line.uptrend.xyaxis", L("\(Fmt.signed(trend, 2)) кг в неделю", "\(Fmt.signed(trend, 2)) kg a week")) }
            if let v = BodyStats.bmi(weight: last.value, height: store.norms.number("height")) { fact("figure.stand", L("ИМТ \(Fmt.num(v)) — \(BodyStats.bmiTitle(v))", "BMI \(Fmt.num(v)), \(BodyStats.bmiTitle(v))")) }
            if prefs.goalWeight > 0 { fact("flag.fill", L("до цели \(Fmt.signed(prefs.goalWeight - last.value)) кг", "\(Fmt.signed(prefs.goalWeight - last.value)) kg to goal")) }
            if let w = weeksLeft(last.value) { fact("calendar", L("примерно \(countText(w, "неделя", "недели", "недель", "week", "weeks"))", "about \(countText(w, "неделя", "недели", "недель", "week", "weeks"))")) }
        }
    }

    private func weeksLeft(_ now: Double) -> Int? {
        guard prefs.goalWeight > 0, let trend, abs(trend) > 0.03 else { return nil }
        let left = (prefs.goalWeight - now) / trend
        return left > 0 && left < 200 ? Int(left.rounded(.up)) : nil
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon).labelStyle(TightLabel()).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.vertical, 6).background(Color.raised.opacity(0.8), in: Capsule())
    }

    private func chart(_ list: [ProgressData.Point]) -> some View {
        let values = list.map(\.value)
        let low = (values.min() ?? 0) - 1, high = (values.max() ?? 1) + 1
        let near = picked.flatMap { d in list.min { abs($0.day.date.timeIntervalSince(d)) < abs($1.day.date.timeIntervalSince(d)) } }
        let goal = prefs.goalWeight
        return Chart {
            ForEach(list) { p in
                AreaMark(x: .value("d", p.day.date), yStart: .value("min", low), yEnd: .value("v", p.value)).interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [Color.accent.opacity(0.28), Color.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("d", p.day.date), y: .value("v", p.value)).interpolationMethod(.monotone).foregroundStyle(Color.accent).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            if goal > low && goal < high { RuleMark(y: .value("goal", goal)).foregroundStyle(Color.good.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])) }
            if let near {
                RuleMark(x: .value("d", near.day.date)).foregroundStyle(Color.secondary.opacity(0.4))
                PointMark(x: .value("d", near.day.date), y: .value("v", near.value)).foregroundStyle(Color.accent).symbolSize(70)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        Text("\(Fmt.num(near.value)) \(L("кг", "kg")) · \(Names.short(near.day))").font(.caption2.weight(.semibold)).padding(6).background(Color.raised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartYScale(domain: low...high)
        .chartXSelection(value: $picked)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) }
    }
}

struct WeightSheet: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @Environment(\.dismiss) private var dismiss
    @State private var value = 70.0
    @State private var day = Day.today

    var body: some View {
        @Bindable var prefs = prefs
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 14) {
                        Rolling(text: Fmt.num(value), value: value).font(.system(size: 58, weight: .bold, design: .rounded)).foregroundStyle(.accent)
                        NumberField(value: $value, step: 0.1, range: 20...400, unit: L("кг", "kg"), digits: 1)
                        HStack(spacing: 8) { ForEach([-1.0, -0.5, 0.5, 1.0], id: \.self) { d in Chip(text: Fmt.signed(d)) { value = max(20, ((value + d) * 10).rounded() / 10) } } }
                        DatePicker(L("День", "Day"), selection: $day.date, in: ...Date(), displayedComponents: .date)
                    }
                    .padding(.vertical, 6)
                }
                .rowBackground()
                Section(L("Цель", "Goal")) {
                    NumberField(title: L("Хочу весить", "Target weight"), value: $prefs.goalWeight, step: 0.5, range: 0...400, unit: L("кг", "kg"), digits: 1)
                }
                .rowBackground()
                let days = store.weights.keys.sorted(by: >)
                if !days.isEmpty {
                    Section(L("Записи", "Entries")) {
                        ForEach(days.prefix(60)) { d in
                            HStack {
                                Text(Names.dayMonth(d, today: store.today))
                                Spacer()
                                Text("\(Fmt.num(store.weights[d] ?? 0)) \(L("кг", "kg"))").fontWeight(.semibold).monospacedDigit()
                            }
                        }
                        .onDelete { set in for i in set { store.setWeight(nil, on: days[i]) } }
                    }
                    .rowBackground()
                }
            }
            .page(L("Вес тела", "Body weight"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить", "Save")) {
                        store.setWeight(value, on: day)
                        Haptic.success()
                        dismiss()
                    }
                }
            }
            .keyboardDone()
        }
        .sheetStyle([.medium, .large])
        .onAppear { value = store.weights[day] ?? store.bodyWeight ?? 70 }
        .onChange(of: day) { _, new in if let v = store.weights[new] { value = v } }
    }
}

// MARK: Measurements

struct MeasuresView: View {
    @Environment(Store.self) private var store
    @State private var writing = false
    @State private var part: BodyPart?

    var body: some View {
        ScrollView {
            VStack(spacing: 13) {
                Button { writing = true } label: { Label(L("Записать замеры", "Log measurements"), systemImage: "plus") }.buttonStyle(MainButton())
                if let f = fat { fatCard(f) }
                ForEach(Array(BodyPart.allCases.enumerated()), id: \.element) { i, p in
                    let history = store.history(p)
                    if let last = history.last {
                        Button { part = p } label: { row(p, last, history) }.buttonStyle(.press).staggered(i)
                    }
                }
                if store.measures.isEmpty {
                    EmptyState(icon: "ruler.fill", title: L("Замеров пока нет", "No measurements yet"), text: L("Талия, бёдра, бицепс и остальное раз в две недели покажут прогресс лучше весов.", "Waist, hips, arms and the rest every two weeks show progress better than the scales."))
                }
                Color.clear.frame(height: TabBar.height + 20)
            }
            .padding()
        }
        .page(L("Замеры", "Measurements"), inline: true)
        .sheet(isPresented: $writing) { MeasureEditor() }
        .sheet(item: $part) { MeasureHistory(part: $0) }
    }

    /// Estimate from the latest tape measurements.
    private var fat: Double? {
        func last(_ p: BodyPart) -> Double { store.history(p).last?.1 ?? 0 }
        let n = store.norms
        return BodyStats.fat(sex: n.sex, height: n.number("height"), waist: last(.waist), neck: last(.neck), hips: last(.hips))
    }

    private func fatCard(_ f: Double) -> some View {
        Card {
            HStack(spacing: 14) {
                ZStack {
                    Ring(value: f / 50, color: .warn, width: 7)
                    Text("\(Fmt.num(f))%").font(.subheadline.weight(.bold)).monospacedDigit()
                }
                .frame(width: 66, height: 66)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Процент жира, оценка", "Body fat, estimate")).font(.headline)
                    Text(L("По талии, шее и росту. Точность ±3–4%.", "From waist, neck and height. Accurate to ±3–4%.")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func row(_ p: BodyPart, _ last: (Day, Double), _ history: [(Day, Double)]) -> some View {
        let old = history.count > 1 ? history[history.count - 2].1 : last.1
        let d = last.1 - old
        let good = p.lessIsBetter ? d < 0 : d > 0
        return Card(padding: 13) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.subheadline.weight(.semibold))
                    Text(Names.dayMonth(last.0, today: store.today)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if history.count > 1 { Sparkline(values: history.suffix(12).map(\.1), color: .accent).frame(width: 60, height: 24) }
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(Fmt.num(last.1)) \(p.unit)").font(.headline).monospacedDigit()
                    if abs(d) >= 0.05 { Text(Fmt.signed(d)).font(.caption.weight(.semibold)).foregroundStyle(good ? Color.good : .warn) }
                }
            }
        }
    }
}

struct MeasureEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var day = Day.today
    @State private var values: [String: Double] = [:]

    var body: some View {
        NavigationStack {
            Form {
                Section { DatePicker(L("День", "Day"), selection: $day.date, in: ...Date(), displayedComponents: .date) }.rowBackground()
                Section {
                    ForEach(BodyPart.allCases) { p in
                        NumberField(title: p.title, value: Binding(get: { values[p.rawValue] ?? 0 }, set: { values[p.rawValue] = $0 }), step: 0.5, range: 0...300, unit: p.unit, digits: 1)
                    }
                } footer: { Text(L("Заполни только то, что измерил. Меряй утром, лента прилегает, но не давит.", "Fill in only what you measured. Measure in the morning, the tape close but not tight.")) }
                .rowBackground()
            }
            .page(L("Новые замеры", "New measurements"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить", "Save")) {
                        for p in BodyPart.allCases {
                            let v = values[p.rawValue] ?? 0, old = store.measures[day]?[p.rawValue]
                            if v > 0 && v != old { store.setMeasure(p, v, day) } else if v == 0 && old != nil { store.setMeasure(p, nil, day) }
                        }
                        Haptic.success()
                        dismiss()
                    }
                }
            }
            .keyboardDone()
        }
        .sheetStyle()
        .onAppear { values = store.measures[day] ?? [:] }
        .onChange(of: day) { _, new in values = store.measures[new] ?? [:] }
    }
}

struct MeasureHistory: View {
    var part: BodyPart
    @Environment(Store.self) private var store

    var body: some View {
        let list = store.history(part)
        NavigationStack {
            List {
                if list.count > 1 {
                    let low = (list.map(\.1).min() ?? 0) - 1, high = (list.map(\.1).max() ?? 1) + 1
                    Chart(list, id: \.0) { p in
                        LineMark(x: .value("d", p.0.date), y: .value("v", p.1)).foregroundStyle(Color.accent).interpolationMethod(.monotone)
                        PointMark(x: .value("d", p.0.date), y: .value("v", p.1)).foregroundStyle(Color.accent)
                    }
                    .chartYScale(domain: low...high)
                    .frame(height: 180)
                    .padding(.vertical, 8)
                    .rowBackground()
                }
                Section {
                    ForEach(Array(list.reversed()), id: \.0) { p in
                        HStack {
                            Text(Names.dayMonth(p.0, today: store.today))
                            Spacer()
                            Text("\(Fmt.num(p.1)) \(part.unit)").fontWeight(.semibold).monospacedDigit()
                        }
                        .swipeActions { Button(L("Удалить", "Delete"), role: .destructive) { store.setMeasure(part, nil, p.0) } }
                    }
                }
                .rowBackground()
            }
            .page(part.title, inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle([.medium, .large])
    }
}

// MARK: Photos

/// Progress photos. They stay in the app folder and are never sent anywhere.
@Observable
final class PhotoBook {
    static let shared = PhotoBook()

    struct Shot: Identifiable, Hashable {
        var url: URL
        var day: Day
        var pose: String
        var id: String { url.lastPathComponent }
    }

    static let poses = ["f", "s", "b"]
    static func poseTitle(_ p: String) -> String {
        switch p {
        case "s": return L("Сбоку", "Side")
        case "b": return L("Сзади", "Back")
        default: return L("Спереди", "Front")
        }
    }

    private(set) var shots: [Shot] = []
    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()
    private var folder: URL { Store.shared.disk.folder("Photos") }

    func load() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        shots = files.compactMap { url in
            let name = url.deletingPathExtension().lastPathComponent
            guard name.count > 12, let day = Day(key: String(name.prefix(10))) else { return nil }
            return Shot(url: url, day: day, pose: String(name.dropFirst(11).prefix(1)))
        }
        .sorted { ($0.day, $0.id) < ($1.day, $1.id) }
    }

    func add(_ image: UIImage, _ day: Day, _ pose: String) {
        let side = max(image.size.width, image.size.height), scale = min(1, 1600 / max(1, side))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = small.jpegData(compressionQuality: 0.85) else { return }
        let url = folder.appendingPathComponent("\(day.key)-\(pose)-\(Ids.new()).jpg")
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            Motion.run { load() }
            Haptic.success()
        } catch {
            Snack.shared.show(L("Не удалось сохранить фото", "The photo could not be saved"), icon: "exclamationmark.triangle.fill")
        }
    }

    func delete(_ s: Shot) {
        try? FileManager.default.removeItem(at: s.url)
        Motion.run { shots.removeAll { $0.id == s.id } }
    }

    func image(_ s: Shot, side: Int) -> UIImage? {
        let key = "\(s.id)-\(side)" as NSString
        if let c = cache.object(forKey: key) { return c }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side]
        guard let source = CGImageSourceCreateWithURL(s.url as CFURL, nil), let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let i = UIImage(cgImage: cg)
        cache.setObject(i, forKey: key)
        return i
    }
}

struct PhotosView: View {
    @Environment(Store.self) private var store
    @State private var book = PhotoBook.shared
    @State private var pose = "f"
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var library = false
    @State private var choosing = false
    @State private var open: PhotoBook.Shot?
    @State private var comparing = false

    var body: some View {
        let list = book.shots.filter { $0.pose == pose }
        ScrollView {
            VStack(spacing: 14) {
                Picker("", selection: $pose.animation(Motion.spring)) { ForEach(PhotoBook.poses, id: \.self) { Text(PhotoBook.poseTitle($0)).tag($0) } }.pickerStyle(.segmented)
                HStack(spacing: 10) {
                    Button { if UIImagePickerController.isSourceTypeAvailable(.camera) { choosing = true } else { library = true } } label: { Label(L("Добавить фото", "Add a photo"), systemImage: "camera.fill") }.buttonStyle(MainButton())
                    if list.count > 1 { Button { comparing = true } label: { Label(L("Сравнить", "Compare"), systemImage: "rectangle.split.2x1.fill") }.buttonStyle(MainButton(filled: false)) }
                }
                if list.isEmpty {
                    EmptyState(icon: "photo.on.rectangle.angled", title: L("Фото пока нет", "No photos yet"), text: L("Снимай раз в две недели в одном месте и при одном свете. Фото хранятся только в приложении.", "Take one every two weeks in the same place and light. Photos stay in the app only."))
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 9)], spacing: 9) {
                    ForEach(Array(list.reversed())) { s in
                        Button { open = s } label: { thumb(s) }.buttonStyle(.press).transition(Motion.pop)
                    }
                }
                Color.clear.frame(height: TabBar.height + 20)
            }
            .padding()
        }
        .page(L("Фото прогресса", "Progress photos"), inline: true)
        .onAppear { book.load() }
        .confirmationDialog(PhotoBook.poseTitle(pose), isPresented: $choosing, titleVisibility: .visible) {
            Button(L("Снять камерой", "Take a photo")) { camera = true }
            Button(L("Выбрать из галереи", "Choose from the library")) { library = true }
        }
        .photosPicker(isPresented: $library, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { book.add(image, store.today, pose) }
                picked = nil
            }
        }
        .fullScreenCover(isPresented: $camera) { CameraView { book.add($0, store.today, pose) }.ignoresSafeArea() }
        .sheet(item: $open) { s in PhotoDetail(shot: s) }
        .sheet(isPresented: $comparing) { PhotoCompare(list: list) }
    }

    private func thumb(_ s: PhotoBook.Shot) -> some View {
        Color.raised.aspectRatio(3 / 4, contentMode: .fit)
            .overlay { if let i = book.image(s, side: 420) { Image(uiImage: i).resizable().scaledToFill() } }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .bottom) {
                Text(Names.short(s.day)).font(.caption2.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 4).background(.black.opacity(0.5), in: Capsule()).padding(6)
            }
            .contentShape(Rectangle())
    }
}

struct PhotoDetail: View {
    var shot: PhotoBook.Shot
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var removing = false

    var body: some View {
        NavigationStack {
            VStack {
                if let i = PhotoBook.shared.image(shot, side: 1600) { Image(uiImage: i).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)) }
                if let w = store.weights[shot.day] { Text("\(Fmt.num(w)) \(L("кг", "kg"))").font(.headline) }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .page(Names.dayMonth(shot.day, today: store.today), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .topBarTrailing) { ShareLink(item: shot.url) }
                ToolbarItem(placement: .topBarTrailing) { Button(role: .destructive) { removing = true } label: { Image(systemName: "trash") }.accessibilityLabel(L("Удалить", "Delete")) }
            }
            .confirmationDialog(L("Удалить фото? Вернуть его не получится.", "Delete the photo? It cannot be restored."), isPresented: $removing, titleVisibility: .visible) {
                Button(L("Удалить", "Delete"), role: .destructive) { PhotoBook.shared.delete(shot); dismiss() }
            }
        }
        .sheetStyle()
    }
}

/// Two photos under one slider.
struct PhotoCompare: View {
    var list: [PhotoBook.Shot]
    @State private var before = 0
    @State private var after = 0
    @State private var split = 0.5

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                GeometryReader { geo in
                    let w = geo.size.width
                    ZStack(alignment: .leading) {
                        photo(list[after], geo.size)
                        photo(list[before], geo.size).mask(alignment: .leading) { Rectangle().frame(width: w * split) }
                        Rectangle().fill(.white).frame(width: 2).offset(x: w * split - 1)
                        Image(systemName: "arrow.left.and.right").font(.footnote.weight(.bold)).foregroundStyle(.black).frame(width: 36, height: 36).background(.white, in: Circle()).shadow(radius: 4).offset(x: w * split - 18)
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in split = Double(min(w, max(0, v.location.x)) / max(1, w)) })
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                HStack {
                    choice(L("До", "Before"), $before)
                    Spacer()
                    choice(L("После", "After"), $after)
                }
                Text(countText(list[after].day - list[before].day, "день", "дня", "дней", "day", "days") + L(" между фото", " between the photos")).font(.caption).foregroundStyle(.secondary)
            }
            .padding()
            .page(L("Сравнение", "Compare"), inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle()
        .onAppear { after = list.count - 1 }
    }

    private func photo(_ s: PhotoBook.Shot, _ size: CGSize) -> some View {
        Group {
            if let i = PhotoBook.shared.image(s, side: 1600) { Image(uiImage: i).resizable().scaledToFill() } else { Color.raised }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func choice(_ title: String, _ index: Binding<Int>) -> some View {
        Menu {
            Picker(title, selection: index) { ForEach(list.indices, id: \.self) { i in Text(Names.dayMonth(list[i].day)).tag(i) } }
        } label: {
            VStack(spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(Names.short(list[index.wrappedValue].day)).font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

struct CameraView: UIViewControllerRepresentable {
    var done: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let i = info[.originalImage] as? UIImage { parent.done(i) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
