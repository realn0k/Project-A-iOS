import SwiftUI

// цвет оценки 0–10
func scoreColor(_ v: Double) -> Color {
    if v >= 7.5 { return .okGreen }
    if v >= 5 { return Color(hex: 0xFFD60A) }
    return .badRed
}

// маленькая плашка «8,4»
struct ScoreBadge: View {
    let score: Double

    var body: some View {
        Text(Fmt.show(score))
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .monospacedDigit()
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(scoreColor(score).opacity(0.2)))
            .foregroundStyle(scoreColor(score))
    }
}

// Подробная оценка программы: итог, части, советы, подходы по мышцам
struct RatingView: View {
    @EnvironmentObject var store: DataStore
    let program: TrainingProgram

    var body: some View {
        let s = Rater.rate(program, store: store)
        List {
            Section {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.1), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: CGFloat(s.total / 10))
                            .stroke(scoreColor(s.total), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(Fmt.show(s.total))
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                    }
                    .frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.verdict).font(.title3.bold())
                        Text(tr("Цель: ", "Goal: ") + Names.goal(s.goal) + " · " + Names.level(s.level))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("\(s.days) " + Fmt.plural(s.days, tr("день", "day"), tr("дня", "days"), tr("дней", "days")) + tr(" · \(s.totalSets) подходов в неделю"," · \(s.totalSets) sets per week"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }

            if !s.parts.isEmpty {
                Section(tr("Из чего складывается", "What's going on?")) {
                    ForEach(s.parts) { part in
                        HStack(spacing: 12) {
                            Text(part.name).frame(width: 82, alignment: .leading)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.08))
                                    Capsule().fill(scoreColor(part.value))
                                        .frame(width: max(6, geo.size.width * CGFloat(part.value / 10)))
                                }
                            }
                            .frame(height: 8)
                            Text(Fmt.show(part.value))
                                .font(.subheadline.monospacedDigit())
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                    if s.penalty > 0 {
                        Text(tr("Минус ", "Less ") + Fmt.show(s.penalty) + tr(" за проблемы и замечания ниже", " for issues and observations below"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !s.items.isEmpty {
                Section(tr("Что улучшить и что хорошо", "What to Improve and What to Make")) {
                    ForEach(s.items) { it in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: it.level < 0 ? "exclamationmark.triangle.fill" : (it.level == 0 ? "lightbulb.fill" : "checkmark.circle.fill"))
                                .foregroundStyle(it.level < 0 ? Color.badRed : (it.level == 0 ? Color(hex: 0xFFD60A) : Color.okGreen))
                                .frame(width: 22)
                            Text(it.text).font(.subheadline)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if s.days > 0 {
                Section {
                    ForEach(0..<Rater.groupCount, id: \.self) { g in
                        let v = s.sets[g]
                        let ok = v >= s.lo[g] && v <= s.hi[g]
                        HStack {
                            Text(Rater.groups[g])
                            Spacer()
                            Text(Rater.setsNum(v))
                                .monospacedDigit()
                                .foregroundStyle(ok ? Color.okGreen : (v < s.lo[g] ? Color.warnOrange : Color.badRed))
                            Text("/ " + Rater.setsNum(s.lo[g]) + "–" + Rater.setsNum(s.hi[g]))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(width: 66, alignment: .trailing)
                            Text("\(s.freq[g])×")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(width: 26, alignment: .trailing)
                        }
                    }
                } header: {
                    Text(tr("Подходы на мышцы в неделю", "Muscle sets per week"))
                } footer: {
                    Text(tr("Справа — норма под цель и уровень и сколько раз в неделю мышца получает нагрузку. Вторичные мышцы считаются за половину подхода.", "On the right is the standard for the target and level and how many times a week a muscle receives the load, and the secondary muscles are considered half the set."))
                }
            }
        }
        .themedList()
        .navigationTitle(tr("Оценка программы", "Programme evaluation"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
