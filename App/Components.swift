import SwiftUI

/// Draws `sf:<symbol>`, an emoji, or a picture of the user: `img:<file>`, or `img:<base64>` in own exercises.
struct IconView: View {
    var icon: String
    var size: CGFloat = 18
    var color: Color?

    var body: some View {
        if icon.hasPrefix("img:"), let image = IconFiles.image(String(icon.dropFirst(4))) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: size * 1.7, height: size * 1.7).clipShape(RoundedRectangle(cornerRadius: size * 0.4, style: .continuous))
        } else if let symbol = IconView.symbol(icon) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(color ?? .accent)
        } else {
            Text(icon).font(.system(size: size * 1.12))
        }
    }

    /// Symbol name, or nil for an emoji.
    static func symbol(_ icon: String) -> String? {
        if icon.hasPrefix("sf:") { return String(icon.dropFirst(3)) }
        if icon.hasPrefix("img:") { return "photo" }
        return icon.unicodeScalars.first.map { $0.isASCII && $0.properties.isAlphabetic } ?? false ? icon : nil
    }
}

enum IconFiles {
    private static var cache: [String: UIImage] = [:]
    private static var folder: URL { Store.shared.disk.folder("Icons") }

    static func image(_ name: String) -> UIImage? {
        if let c = cache[name] { return c }
        let found: UIImage?
        if name.contains(".") {
            found = name.contains("/") ? nil : UIImage(contentsOfFile: folder.appendingPathComponent(name).path)
        } else {
            found = Data(base64Encoded: name).flatMap(UIImage.init(data:))
        }
        if let found { cache[name] = found }
        return found
    }

    private static func square(_ image: UIImage, _ side: Double) -> UIImage {
        let scale = max(side / image.size.width, side / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
    }

    /// Saves a square picture and returns its icon id.
    static func save(_ image: UIImage) -> String? {
        let name = Ids.new() + ".jpg"
        guard let data = square(image, 180).jpegData(compressionQuality: 0.86), (try? data.write(to: folder.appendingPathComponent(name), options: .atomic)) != nil else { return nil }
        return "img:" + name
    }

    /// The picture itself instead of a file name, for data that goes to the computer.
    static func embedded(_ icon: String) -> String? {
        let name = String(icon.dropFirst(4))
        guard name.contains(".") else { return icon }
        return image(name).flatMap { square($0, 160).pngData() }.map { "img:" + $0.base64EncodedString() }
    }
}

/// Icon on a tinted rounded square.
struct IconBadge: View {
    var icon: String
    var color: String = ""
    var size: CGFloat = 40

    var body: some View {
        let tint = color.isEmpty ? Color.accent : Color(hex: color)
        IconView(icon: icon, size: size * 0.44, color: tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct SectionTitle<Trailing: View>: View {
    var text: String
    var icon: String?
    @ViewBuilder var trailing: Trailing

    init(_ text: String, icon: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.text = text
        self.icon = icon
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 7) {
            if let icon { Image(systemName: icon).font(.footnote.weight(.bold)).foregroundStyle(.secondary) }
            Text(text).font(.headline)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 4)
        .accessibilityAddTraits(.isHeader)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ text: String, icon: String? = nil) { self.init(text, icon: icon) { EmptyView() } }
}

struct Chip: View {
    var text: String
    var icon: String?
    var on = false
    var color: Color = .accent
    var action: () -> Void

    var body: some View {
        Button {
            Haptic.select()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon { IconView(icon: icon, size: 13, color: on ? .white : color) }
                if !text.isEmpty { Text(text).font(.subheadline.weight(.medium)).lineLimit(1) }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(on ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Color.raised), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .animation(Motion.snappy, value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Lays chips out in lines.
struct Flow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, width: proposal.width ?? 320).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = place(subviews, width: bounds.width)
        for (i, point) in result.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .init(result.sizes[i]))
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, points: [CGPoint], sizes: [CGSize]) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        var points: [CGPoint] = [], sizes: [CGSize] = []
        for v in subviews {
            var s = v.sizeThatFits(.unspecified)
            s.width = min(s.width, width)
            if x > 0 && x + s.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            sizes.append(s)
            x += s.width + spacing
            row = max(row, s.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + row), points, sizes)
    }
}

struct EmptyState: View {
    var icon: String
    var title: String
    var text: String = ""
    var button: String?
    var action: () -> Void = {}
    @State private var float = false

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(Color.accent.gradient)
                .offset(y: float ? -5 : 3)
                .onAppear {
                    guard Motion.full else { return }
                    withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { float = true }
                }
            Text(title).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            if !text.isEmpty { Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            if let button { Button(button, action: action).buttonStyle(MainButton()).frame(maxWidth: 260).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
    }
}

/// Small tile with a number.
struct StatTile: View {
    var title: String
    var value: String
    var icon: String
    var color: Color = .accent
    var note: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(color)
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
            if !note.isEmpty { Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(13)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }
}

/// A row of tiles of the same height.
struct Tiles<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { HStack(spacing: 10) { content }.fixedSize(horizontal: false, vertical: true) }
}

/// Number with minus and plus, typed by hand when tapped.
struct NumberField: View {
    var title: String = ""
    @Binding var value: Double
    var step: Double = 1
    var range: ClosedRange<Double> = 0...100000
    var unit: String = ""
    var digits = 2
    var compact = false
    @State private var text = ""
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: compact ? 4 : 10) {
            if !title.isEmpty { Text(title); Spacer(minLength: 4) }
            if !compact { stepButton("minus", -step) }
            HStack(spacing: 3) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .focused($editing)
                    .font(.body.weight(.semibold).monospacedDigit())
                    .frame(minWidth: 34, maxWidth: compact ? .infinity : 76)
                if !unit.isEmpty { Text(unit).font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 8)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(editing ? Color.accent : .clear, lineWidth: 1.5))
            if !compact { stepButton("plus", step) }
        }
        .onAppear { show() }
        .onChange(of: value) { _, _ in if !editing { show() } }
        .onChange(of: text) { _, new in
            guard editing else { return }
            if new.isEmpty { value = max(range.lowerBound, 0) } else if let v = Fmt.double(new) { value = min(range.upperBound, max(range.lowerBound, v)) }
        }
        .onChange(of: editing) { _, on in if on { if value == 0 { text = "" } } else { show() } }
        .animation(Motion.snappy, value: editing)
    }

    private func show() { text = value == 0 && compact ? "" : Fmt.num(value, digits) }

    private func stepButton(_ icon: String, _ delta: Double) -> some View {
        Button {
            let p = pow(10, Double(digits))
            value = min(range.upperBound, max(range.lowerBound, ((value + delta) * p).rounded() / p))
            text = Fmt.num(value, digits)
            Haptic.select()
        } label: {
            Image(systemName: icon).font(.subheadline.weight(.bold)).frame(width: 34, height: 34).background(Color.raised, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.press)
        .buttonRepeatBehavior(.enabled)
    }
}

/// Time of day stored as minutes.
struct TimeField: View {
    var title: String
    @Binding var minutes: Int

    var body: some View {
        DatePicker(title, selection: Binding(get: { Day.today.at(minutes: minutes) }, set: { minutes = Clock.minutes(of: $0) }), displayedComponents: .hourAndMinute)
    }
}

extension Binding where Value == Day {
    /// For date pickers.
    var date: Binding<Date> { Binding<Date>(get: { wrappedValue.at(minutes: 12 * 60) }, set: { wrappedValue = Day($0) }) }
}

/// A week of days with progress rings. A sideways swipe opens the next or the previous week.
///
/// Only the week on the screen exists. A scroll view with all of them, tied to the chosen day, kept
/// moving itself and the day in turns on iOS 18 and made the whole tab slow.
struct WeekStrip: View {
    @Binding var day: Day
    var color: Color = .accent
    var progress: (Day) -> Double?
    var marked: (Day) -> Bool = { _ in false }
    @State private var later = true
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        let today = Store.shared.today, start = day.weekStart
        ZStack {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in cell(start + i, today) }
            }
            .id(start)
            .transition(Motion.full ? .push(from: later ? .trailing : .leading) : .opacity)
        }
        .offset(x: drag)
        .frame(height: 74)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .updating($drag) { v, now, _ in if sideways(v) { now = v.translation.width * 0.35 } }
                .onEnded { v in
                    guard sideways(v), abs(v.translation.width) > 50 || abs(v.predictedEndTranslation.width) > 160 else { return }
                    turn(v.translation.width < 0 ? 1 : -1)
                }
        )
        .animation(Motion.snappy, value: drag == 0)
    }

    private func sideways(_ v: DragGesture.Value) -> Bool { abs(v.translation.width) > abs(v.translation.height) * 1.4 }

    /// Goes to another week and keeps the weekday.
    private func turn(_ weeks: Int) {
        later = weeks > 0
        Haptic.select()
        // The old week has to know its direction before it leaves.
        DispatchQueue.main.async { Motion.run(Motion.snappy) { day = day + weeks * 7 } }
    }

    private func cell(_ d: Day, _ today: Day) -> some View {
        let on = d == day
        let value = progress(d)
        return Button {
            Haptic.select()
            Motion.run(Motion.snappy) { day = d }
        } label: {
            VStack(spacing: 5) {
                Text(Names.weekdaysShort[d.weekday]).font(.caption2.weight(.medium)).foregroundStyle(d == today ? color : .secondary)
                ZStack {
                    Circle().fill(on ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Color.clear))
                    if let value {
                        Circle().stroke(color.opacity(on ? 0 : 0.16), lineWidth: 2.5)
                        Circle().trim(from: 0, to: min(1, value)).stroke(on ? Color.white.opacity(0.85) : color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)).padding(on ? 3 : 0)
                    }
                    Text("\(d.dayOfMonth)").font(.subheadline.weight(d == today || on ? .bold : .medium)).monospacedDigit().foregroundStyle(on ? Color.white : .primary)
                }
                .frame(width: 36, height: 36)
                Circle().fill(marked(d) ? color : .clear).frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("\(Names.weekdays[d.weekday]), \(Names.dayMonth(d))")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A sideways swipe goes to the next or the previous day.
private struct DaySwipe: ViewModifier {
    @Binding var day: Day
    var on: Bool

    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { v in
            let x = v.translation.width
            guard on, abs(x) > 70, abs(x) > abs(v.translation.height) * 1.6 else { return }
            Haptic.select()
            Motion.run { day = day + (x < 0 ? 1 : -1) }
        })
    }
}

extension View {
    func swipeDays(_ day: Binding<Day>, on: Bool = true) -> some View { modifier(DaySwipe(day: day, on: on)) }
}

/// Squares of a year, one column a week.
struct HeatMap: View {
    var from: Day
    var to: Day
    var color: Color = .accent
    var cell: CGFloat = 12
    /// 0…1, nil is an empty day.
    var value: (Day) -> Double?
    var tap: ((Day) -> Void)?

    var body: some View {
        let start = from.weekStart
        let weeks = (to.weekStart - start) / 7 + 1
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    Canvas { ctx, _ in
                        let step = cell + 3
                        for w in 0..<weeks {
                            let first = start + w * 7
                            if first.dayOfMonth <= 7 {
                                ctx.draw(Text(Names.monthsShort[first.month - 1]).font(.system(size: 9)).foregroundStyle(.secondary), at: CGPoint(x: Double(w) * step, y: 5), anchor: .leading)
                            }
                            for d in 0..<7 {
                                let day = first + d
                                guard day >= from && day <= to else { continue }
                                let rect = CGRect(x: Double(w) * step, y: 14 + Double(d) * step, width: cell, height: cell)
                                let v = value(day)
                                let shade: Color = v.map { $0 <= 0 ? Color.primary.opacity(0.07) : color.opacity(0.25 + 0.75 * min(1, $0)) } ?? Color.primary.opacity(0.045)
                                ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.28), with: .color(shade))
                                if day == Store.shared.today { ctx.stroke(Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: cell * 0.28), with: .color(.primary.opacity(0.6)), lineWidth: 1) }
                            }
                        }
                    }
                    .frame(width: Double(weeks) * (cell + 3), height: 14 + 7 * (cell + 3))
                    .contentShape(Rectangle())
                    .onTapGesture { point in
                        let step = cell + 3
                        let w = Int(point.x / step), d = Int((point.y - 14) / step)
                        let day = start + w * 7 + d
                        if (0..<7).contains(d) && day >= from && day <= to { tap?(day) }
                    }
                    .id("map")
                }
            }
            .defaultScrollAnchor(.trailing)
            .onAppear { proxy.scrollTo("map", anchor: .trailing) }
        }
        // The oldest visible weeks fade out instead of being cut.
        .mask { HStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 26); Color.black } }
        .accessibilityHidden(true)
    }
}

struct SearchField: View {
    @Binding var text: String
    var prompt: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $text).focused($focused).autocorrectionDisabled().submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).transition(.scale.combined(with: .opacity))
            }
        }
        .padding(11)
        .background(Color.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .animation(Motion.snappy, value: text.isEmpty)
    }
}

/// Message at the bottom with "Undo".
struct SnackView: View {
    var body: some View {
        if let item = Snack.shared.item {
            HStack(spacing: 10) {
                Image(systemName: item.icon).foregroundStyle(.accent).symbolEffect(.bounce, value: item.id)
                Text(item.text).font(.subheadline.weight(.medium)).lineLimit(2)
                if Snack.shared.undo != nil {
                    Spacer(minLength: 6)
                    Button(L("Отменить", "Undo")) { Snack.shared.takeBack() }.font(.subheadline.weight(.bold)).foregroundStyle(.accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.25), radius: 14, y: 5)
            .padding(.horizontal, 18)
            .transition(Motion.up)
            .id(item.id)
            .onTapGesture { Snack.shared.hide() }
        }
    }
}

/// Close button for sheets.
struct CloseButton: ToolbarContent {
    @Environment(\.dismiss) private var dismiss

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(L("Закрыть", "Close"), systemImage: "xmark") { dismiss() }
        }
    }
}

/// Keyboard with a "Done" button above it.
extension View {
    func keyboardDone() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L("Готово", "Done")) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }.fontWeight(.semibold)
            }
        }
    }

    @ViewBuilder
    func `if`<T: View>(_ condition: Bool, _ change: (Self) -> T) -> some View {
        if condition { change(self) } else { self }
    }
}

/// System share sheet for files.
struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}

struct ShareItem: Identifiable {
    let id = UUID()
    var url: URL
}

/// Row that opens a screen.
struct NavRow: View {
    var title: String
    var icon: String
    var color: String = "#0A84FF"
    var note: String = ""

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).frame(width: 30, height: 30)
                .background(Color(hex: color).gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
        }
        .padding(.vertical, 2)
    }
}
