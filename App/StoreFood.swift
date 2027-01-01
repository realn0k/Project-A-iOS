import SwiftUI

extension Store {
    // MARK: Food

    /// Values the user follows, in their order.
    var tracked: [Metric] {
        profile["track"].map(Metric.list) ?? [.protein, .kcal, .carbs, .fat]
    }

    func setTracked(_ list: [Metric]) { setProfile("track", list.isEmpty ? "-" : list.map(\.key).joined(separator: ",")) }

    func foodTotals(_ day: Day) -> [Double] {
        var sum = Array(repeating: 0.0, count: 7)
        for e in food[day] ?? [] { for m in Metric.allCases { sum[m.rawValue] += e.value(m) } }
        return sum
    }

    /// What taken supplements added.
    func suppTotals(_ day: Day) -> [Double] {
        var sum = Array(repeating: 0.0, count: 7)
        guard let taken = suppTaken[day] else { return sum }
        for s in supplements where s.hasNutrition {
            let n = Double(taken[s.id]?.count ?? 0)
            if n > 0 { for i in 0..<7 { sum[i] += s.nutr[i] * n } }
        }
        return sum
    }

    func totals(_ day: Day) -> [Double] { zip(foodTotals(day), suppTotals(day)).map(+) }

    func addFood(_ e: FoodEntry, _ day: Day) {
        food[day, default: []].append(e)
        food[day]?.sort { ($0.time, $0.id) < ($1.time, $1.id) }
        touch("food.txt")
        Haptic.success()
    }

    func updateFood(_ e: FoodEntry, _ day: Day) {
        guard let i = food[day]?.firstIndex(where: { $0.id == e.id }) else { return addFood(e, day) }
        food[day]?[i] = e
        food[day]?.sort { ($0.time, $0.id) < ($1.time, $1.id) }
        touch("food.txt")
    }

    func deleteFood(_ e: FoodEntry, _ day: Day) {
        food[day]?.removeAll { $0.id == e.id }
        if food[day]?.isEmpty ?? false { food[day] = nil }
        touch("food.txt")
        Haptic.tap()
        Snack.shared.show(L("Запись удалена", "Entry deleted"), icon: "trash.fill") { [weak self] in self?.addFood(e, day) }
    }

    /// One value without a name, for the quick buttons, widgets and shortcuts.
    func addQuick(_ m: Metric, _ amount: Double, _ day: Day) {
        var v = Array(repeating: 0.0, count: 7)
        v[m.rawValue] = amount
        // The time now says nothing about another day.
        addFood(FoodEntry(time: day == today ? Clock.text(Clock.minutes(of: Date())) : "—", name: "", values: v), day)
    }

    func addFood(_ item: FoodItem, grams: Double, _ day: Day, time: String? = nil) {
        var name = item.title
        if grams > 0 { name += " \(Fmt.num(grams)) " + (item.isDrink ? L("мл", "ml") : L("г", "g")) }
        addFood(FoodEntry(time: time ?? Clock.text(Clock.minutes(of: Date())), name: name, values: item.portion(grams)), day)
        remember(item)
    }

    /// Counts uses, so often eaten foods come first.
    private func remember(_ item: FoodItem) {
        if let i = foods.firstIndex(where: { $0.id == item.id }) { foods[i].used += 1 } else {
            var n = item
            n.used = 1
            foods.append(n)
        }
        touch("foods.txt", quiet: true)
    }

    func saveFoodItem(_ item: FoodItem) {
        if let i = foods.firstIndex(where: { $0.id == item.id }) { foods[i] = item } else { foods.append(item) }
        touch("foods.txt", quiet: true)
    }

    func deleteFoodItem(_ id: String) {
        foods.removeAll { $0.id == id }
        touch("foods.txt", quiet: true)
    }

    func toggleFavorite(_ item: FoodItem) {
        var n = foods.first { $0.id == item.id } ?? item
        n.favorite.toggle()
        saveFoodItem(n)
        Haptic.tap()
    }

    /// Own and used foods first, then the built-in table.
    func findFoods(_ text: String) -> [FoodItem] {
        let words = text.lowercased().replacingOccurrences(of: "ё", with: "е").split(separator: " ").map(String.init)
        let known = Set(foods.map(\.id))
        let all = foods.map(localized) + foodTable.filter { !known.contains($0.id) }
        if words.isEmpty { return all.sorted { ($0.favorite ? 1 : 0, $0.used) > ($1.favorite ? 1 : 0, $1.used) } }
        return all.filter { f in
            let hay = (f.name + " " + f.english).lowercased().replacingOccurrences(of: "ё", with: "е")
            return words.allSatisfy { hay.contains($0) }
        }.sorted { a, b in
            let sa = a.title.lowercased().hasPrefix(words[0]) ? 1 : 0, sb = b.title.lowercased().hasPrefix(words[0]) ? 1 : 0
            return (sa, a.used, -a.title.count) > (sb, b.used, -b.title.count)
        }
    }

    /// Saved copies of built-in foods do not keep the English texts.
    private func localized(_ f: FoodItem) -> FoodItem {
        guard f.id.hasPrefix("b_"), let t = foodTable.first(where: { $0.id == f.id }) else { return f }
        var n = f
        n.english = t.english
        n.servingEnglish = t.servingEnglish
        return n
    }

    /// Last different named entries, for repeating a meal.
    func recentFood(limit: Int = 12) -> [FoodEntry] {
        var seen = Set<String>(), out: [FoodEntry] = []
        for day in food.keys.sorted(by: >).prefix(30) {
            for e in (food[day] ?? []).reversed() where !e.name.isEmpty && seen.insert(e.name.lowercased()).inserted {
                out.append(e)
                if out.count == limit { return out }
            }
        }
        return out
    }

    func copyFood(from: Day, to: Day) {
        for e in food[from] ?? [] { food[to, default: []].append(FoodEntry(time: e.time, name: e.name, values: e.values)) }
        touch("food.txt")
        Haptic.success()
    }

    func clearFood(_ day: Day) {
        guard let old = food[day], !old.isEmpty else { return }
        food[day] = nil
        touch("food.txt")
        Haptic.tap()
        Snack.shared.show(L("Записи за день удалены", "Entries of the day deleted"), icon: "trash.fill") { [weak self] in
            guard let self else { return }
            food[day] = old + (food[day] ?? [])
            touch("food.txt")
        }
    }

    /// Goal of a value on a day; training days can get more calories.
    func goal(_ m: Metric) -> Double { norms.goal(m) }

    /// Days in a row when a goal was reached, today counted when done.
    func goalStreak(_ m: Metric) -> Int {
        let g = goal(m)
        guard g > 0 else { return 0 }
        var n = 0, day = today
        while n < 1000 {
            let v = totals(day)[m.rawValue]
            let ok = m.isLimit ? v > 0 && v <= g : v >= g
            if ok { n += 1 } else if day < today { break }
            day = day - 1
        }
        return n
    }

    // MARK: Supplements

    func plan(_ s: Supplement, _ day: Day) -> SuppPlan { SuppPlan.make(s, on: day, isTraining: isTraining(day)) }
    func taken(_ s: Supplement, _ day: Day) -> Set<Int> { suppTaken[day]?[s.id] ?? [] }

    func suppProgress(_ day: Day) -> (done: Int, total: Int) {
        var done = 0, total = 0
        for s in supplements where s.active || !taken(s, day).isEmpty {
            let p = plan(s, day)
            guard p.scheduled else { continue }
            let n = p.times.count
            total += n
            done += min(n, taken(s, day).count)
        }
        return (done, total)
    }

    func toggleIntake(_ s: Supplement, _ index: Int, _ day: Day) {
        let was = taken(s, day).contains(index)
        if !was && day > today {
            Haptic.warning()
            Snack.shared.show(L("Этот день ещё не наступил", "This day has not come yet"), icon: "calendar.badge.clock")
            return
        }
        setIntake(s.id, index, day, !was)
        was ? Haptic.tap() : Haptic.success()
        if !was {
            Sound.play("tick")
            let p = suppProgress(day)
            if p.total > 1 && p.done == p.total && day == today { Snack.shared.show(L("Все добавки на сегодня приняты", "All supplements taken for today"), icon: "checkmark.seal.fill") }
        }
    }

    func setIntake(_ id: String, _ index: Int, _ day: Day, _ on: Bool) {
        var set = suppTaken[day]?[id] ?? []
        guard set.contains(index) != on else { return }
        if on { set.insert(index) } else { set.remove(index) }
        suppTaken[day, default: [:]][id] = set.isEmpty ? nil : set
        if suppTaken[day]?.isEmpty ?? false { suppTaken[day] = nil }
        if let left = stock[id] {
            let dose = supplements.first { $0.id == id }.map { plan($0, day).dose } ?? 1
            stock[id] = max(0, left + (on ? -dose : dose))
            touch("supp_stock.txt", quiet: true)
        }
        touch("supp_log.txt")
    }

    func takeAll(_ day: Day) {
        for s in supplements {
            let p = plan(s, day)
            if p.scheduled { for i in p.times.indices { setIntake(s.id, i, day, true) } }
        }
        Haptic.success()
        Sound.play("tick")
    }

    func saveSupplement(_ s: Supplement) {
        if let i = supplements.firstIndex(where: { $0.id == s.id }) { supplements[i] = s } else { supplements.append(s) }
        touch("supplements.txt")
    }

    func deleteSupplement(_ id: String) {
        supplements.removeAll { $0.id == id }
        stock[id] = nil
        touch("supplements.txt", "supp_stock.txt")
    }

    func moveSupplements(from: IndexSet, to: Int) {
        supplements.move(fromOffsets: from, toOffset: to)
        touch("supplements.txt")
    }

    func setStock(_ id: String, _ left: Double?) {
        stock[id] = left
        touch("supp_stock.txt", quiet: true)
    }

    /// How many days the pack will last at the current plan.
    func daysLeft(_ s: Supplement) -> Int? {
        guard let left = stock[s.id], s.dose > 0 else { return nil }
        var rest = left, days = 0
        while days < 365 {
            let p = plan(s, today + days)
            if p.scheduled {
                rest -= p.dose * Double(p.times.count)
                if rest < 0 { return days }
            }
            days += 1
        }
        return days
    }

    // MARK: Body

    func setMeasure(_ part: BodyPart, _ value: Double?, _ day: Day) {
        measures[day, default: [:]][part.rawValue] = value
        if measures[day]?.isEmpty ?? false { measures[day] = nil }
        touch("measures.txt", quiet: true)
    }

    func history(_ part: BodyPart) -> [(Day, Double)] {
        measures.keys.sorted().compactMap { d in measures[d]?[part.rawValue].map { (d, $0) } }
    }
}
