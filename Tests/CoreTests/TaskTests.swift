import XCTest
@testable import ProjectACore

private func d(_ key: String) -> Day { Day(key: key)! }

/// The same numbers on every run.
private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

final class DayTests: XCTestCase {
    func testKeysAndWeekdays() {
        XCTAssertEqual(d("1970-01-01").ordinal, 0)
        XCTAssertEqual(d("2026-12-29").weekday, 1)
        XCTAssertEqual(d("2024-02-29").key, "2024-02-29")
        XCTAssertNil(Day(key: "2023-02-29"))
        XCTAssertNil(Day(key: "2023-2-9"))
        XCTAssertEqual(d("2026-12-29").weekStart, d("2026-12-28"))
        XCTAssertEqual(d("2026-01-31").addingMonths(1), d("2026-02-28"))
        XCTAssertEqual(d("2026-01-15").addingMonths(-1), d("2025-12-15"))
        for n in stride(from: -40000, to: 60000, by: 397) {
            let day = Day(ordinal: n)
            XCTAssertEqual(Day(key: day.key), day)
        }
    }

    func testMinutesCrossMidnight() {
        let day = d("2026-06-10")
        XCTAssertEqual(Day(day.at(minutes: -30)), day - 1)
        XCTAssertEqual(Clock.minutes(of: day.at(minutes: -30)), 23 * 60 + 30)
        XCTAssertEqual(Day(day.at(minutes: 1500)), day + 1)
        XCTAssertTrue(Clock.inside(30, from: 23 * 60, to: 7 * 60))
        XCTAssertFalse(Clock.inside(12 * 60, from: 23 * 60, to: 7 * 60))
    }

    func testClockReadsWhatTheComputerReads() {
        for (text, value) in ["7:05": 425, " 18.30 ": 1110, "9-15": 555, "18": 1080, "00:00": 0, "23:59": 1439] { XCTAssertEqual(Clock.parse(text), value, text) }
        for text in ["-", "—", "", "24:00", "12:60", "1:2:3", "123:4", "abc", ":30", "12:"] { XCTAssertNil(Clock.parse(text), text) }
    }
}

final class RuleTests: XCTestCase {
    func testRules() {
        let start = d("2026-01-31")
        let monthly = RepeatRule(.month)
        XCTAssertTrue(monthly.falls(on: d("2026-02-28"), anchor: start))
        XCTAssertFalse(monthly.falls(on: d("2026-03-28"), anchor: start))
        XCTAssertTrue(monthly.falls(on: d("2026-03-31"), anchor: start))
        let third = RepeatRule(.days, n: 3)
        XCTAssertTrue(third.falls(on: start + 6, anchor: start))
        XCTAssertFalse(third.falls(on: start + 7, anchor: start))
        XCTAssertFalse(third.falls(on: start - 3, anchor: start))
        let fortnight = RepeatRule(.week, n: 2, mask: 1)
        let monday = d("2026-01-05")
        XCTAssertTrue(fortnight.falls(on: monday, anchor: monday))
        XCTAssertFalse(fortnight.falls(on: monday + 7, anchor: monday))
        XCTAssertTrue(fortnight.falls(on: monday + 14, anchor: monday))
        XCTAssertTrue(RepeatRule(.year).falls(on: d("2027-02-28"), anchor: d("2024-02-29")))
    }
}

final class TaskBookTests: XCTestCase {
    let today = d("2026-05-13") // Wednesday

    private func habit(_ title: String, from: Day, mask: Int = 127) -> TaskItem {
        TaskItem(title: title, on: from, rule: RepeatRule(.week, mask: mask))
    }

    func testReadsOldRows() {
        let title = Data("Зарядка".utf8).base64EncodedString()
        let book = TaskBook(base: [
            "T.abc.2026-05-01\t100\t31|-|07:30|2|6|0|\(title)|1",
            "D.2026-05-12.abc\t200\t1",
            "J.2026-05-12\t300\t\(Data("текст".utf8).base64EncodedString())",
            "M.2026-05-12.1778500000000\t300\t600",
        ])
        let items = book.tasks(on: today)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].title, "Зарядка")
        XCTAssertEqual(items[0].time, 450)
        XCTAssertEqual(items[0].priority, .high)
        XCTAssertEqual(items[0].icon, "sf:heart.fill")
        XCTAssertTrue(book.isDone(items[0], today - 1))
        XCTAssertEqual(book.note(today - 1), "текст")
        XCTAssertEqual(book.sessions[today - 1], [600])
        XCTAssertTrue(book.tasks(on: d("2026-05-16")).isEmpty)
    }

    func testRoundTripKeepsEverything() {
        var book = TaskBook()
        var t = habit("Отчёт", from: today)
        t.note = "Строка\nвторая"
        t.icon = "sf:laptopcomputer"
        t.color = "#FFD60A"
        t.priority = .medium
        t.rule = RepeatRule(.days, n: 3)
        t.subtasks = [Subtask(title: "Раз"), Subtask(title: "Два")]
        t.alerts = [0, 30]
        t.goal = 4
        t.unit = "стр"
        t.tags = ["дом"]
        t.length = 45
        book.save(t, replacing: nil, today: today)
        let again = TaskBook(base: book.base.lines(), plus: book.plus.lines())
        XCTAssertEqual(again.version(t.id, on: today), t)
        XCTAssertEqual(book.version(t.id, on: today), t)
        XCTAssertEqual(again.tasks(on: today + 3).count, 1)
        XCTAssertTrue(again.tasks(on: today + 1).isEmpty)
    }

    func testComputerEditWins() {
        var book = TaskBook()
        var t = habit("Чтение", from: today)
        t.color = "#FFD60A"
        t.icon = "sf:book.fill"
        book.save(t, replacing: nil, today: today)
        // The computer renames the task, picks another colour and only weekdays.
        let other = (TaskPalette.legacy(color: t.color) + 1) % 6
        let title = Data("Чтение книги".utf8).base64EncodedString()
        let stamp = StampedRows.now() + 5000
        book.merge(base: ["T.\(t.id).\(today.key)\t\(stamp)\t31|-|-|0|\(other)|0|\(title)|0"])
        let merged = book.version(t.id, on: today)!
        XCTAssertEqual(merged.title, "Чтение книги")
        XCTAssertEqual(merged.color, TaskPalette.colors[other])
        XCTAssertEqual(merged.icon, "sf:book.fill")
        XCTAssertEqual(merged.rule.mask, 31)
    }

    func testEditKeepsHistory() {
        var book = TaskBook()
        let t = habit("Бег", from: today - 10)
        book.save(t, replacing: nil, today: today - 10)
        for i in 1...10 { book.setDone(t.id, today - i, true) }
        XCTAssertEqual(book.streak(t.id, today: today).current, 10)
        var edited = t
        edited.title = "Бег 5 км"
        edited.from = today
        edited.rule = RepeatRule(.week, mask: 1 << today.weekday)
        book.save(edited, replacing: t, today: today)
        XCTAssertEqual(book.version(t.id, on: today - 1)?.title, "Бег")
        XCTAssertEqual(book.version(t.id, on: today)?.title, "Бег 5 км")
        XCTAssertEqual(book.streak(t.id, today: today).current, 10)
        XCTAssertTrue(book.tasks(on: today + 1).isEmpty)
        let totals = book.totals(t.id, from: today - 30, to: today, today: today)
        XCTAssertEqual(totals.done, 10)
        XCTAssertEqual(totals.due, 10)
    }

    func testStreakBreaksAndSkips() {
        var book = TaskBook()
        let t = habit("Йога", from: today - 9)
        book.save(t, replacing: nil, today: today - 9)
        for i in [9, 8, 7, 5, 4, 2, 1] { book.setDone(t.id, today - i, true) }
        book.setSkip(t.id, today - 3, true)
        let s = book.streak(t.id, today: today)
        XCTAssertEqual(s.current, 4)
        XCTAssertEqual(s.best, 4)
        book.setDone(t.id, today, true)
        XCTAssertEqual(book.streak(t.id, today: today).current, 5)
    }

    func testQuotaCountsWeeks() {
        var book = TaskBook()
        var t = habit("Плавание", from: today.weekStart - 14)
        t.rule = RepeatRule(.quota, n: 2)
        book.save(t, replacing: nil, today: t.from)
        for day in [t.from, t.from + 2, t.from + 7, t.from + 9, t.from + 14] { book.setDone(t.id, day, true) }
        XCTAssertEqual(book.streak(t.id, today: today).current, 2)
        XCTAssertEqual(book.tasks(on: today).count, 1)
        book.setDone(t.id, today - 1, true)
        XCTAssertTrue(book.tasks(on: today).isEmpty)
    }

    func testCarryOverAndMove() {
        var book = TaskBook()
        let one = TaskItem(title: "Купить билеты", on: today - 2)
        var stay = TaskItem(title: "Не переносить", on: today - 1)
        stay.carry = false
        book.save(one, replacing: nil, today: today - 2)
        book.save(stay, replacing: nil, today: today - 1)
        XCTAssertEqual(book.carryOver(today: today), 1)
        let now = book.tasks(on: today)
        XCTAssertEqual(now.map(\.title), ["Купить билеты"])
        XCTAssertEqual(now[0].carried, 2)
        XCTAssertEqual(book.overdue(today: today).map(\.title), ["Не переносить"])
        XCTAssertTrue(book.tasks(on: today - 2).isEmpty)
        XCTAssertEqual(book.carryOver(today: today), 0)
        XCTAssertEqual(book.carryOver(today: today + 1), 1)
        XCTAssertEqual(book.tasks(on: today + 1)[0].carried, 3)

        let daily = habit("Вода", from: today)
        book.save(daily, replacing: nil, today: today)
        let copy = book.move(daily, from: today, to: today + 1, today: today)
        XCTAssertNotEqual(copy.id, daily.id)
        XCTAssertEqual(book.status(daily.id, today), .skipped)
        XCTAssertEqual(book.tasks(on: today + 1).filter { $0.title == "Вода" }.count, 2)
    }

    func testCountersSubtasksAndDelete() {
        var book = TaskBook()
        var t = habit("Отжимания", from: today)
        t.goal = 3
        book.save(t, replacing: nil, today: today)
        book.add(1, to: t, today)
        XCTAssertEqual(book.status(t.id, today), .partial(1.0 / 3))
        book.add(2, to: t, today)
        XCTAssertTrue(book.isDone(t, today))
        book.add(-1, to: t, today)
        XCTAssertFalse(book.isDone(t, today))

        var s = TaskItem(title: "Сборы", on: today)
        s.subtasks = [Subtask(title: "A"), Subtask(title: "B")]
        book.save(s, replacing: nil, today: today)
        book.toggle(subtask: s.subtasks[0].id, of: s, today)
        XCTAssertFalse(book.isDone(s, today))
        book.toggle(subtask: s.subtasks[1].id, of: s, today)
        XCTAssertTrue(book.isDone(s, today))
        book.toggle(s, today)
        XCTAssertEqual(book.state(s.id, today).subs, [])
        book.delete(s.id)
        XCTAssertFalse(book.tasks(on: today).contains { $0.id == s.id })
        book.end(t.id, from: today + 1)
        XCTAssertEqual(book.tasks(on: today).count, 1)
        XCTAssertTrue(book.tasks(on: today + 1).isEmpty)
        XCTAssertTrue(book.isEnded(t.id, today: today + 1))
        book.restore(t.id, on: today + 5)
        XCTAssertEqual(book.tasks(on: today + 5).count, 1)
        XCTAssertTrue(book.tasks(on: today + 2).isEmpty)
    }

    func testReschedulingOneOff() {
        var book = TaskBook()
        let t = TaskItem(title: "Врач", on: today)
        book.save(t, replacing: nil, today: today)
        var later = t
        later.from = today + 4
        book.save(later, replacing: t, today: today)
        XCTAssertTrue(book.tasks(on: today).isEmpty)
        XCTAssertEqual(book.tasks(on: today + 4).count, 1)
        var earlier = later
        earlier.from = today + 1
        book.save(earlier, replacing: later, today: today)
        XCTAssertEqual(book.tasks(on: today + 1).count, 1)
        XCTAssertTrue(book.tasks(on: today + 4).isEmpty)
    }

    func testEditReplacesLaterRows() {
        var book = TaskBook()
        let t = habit("Бег", from: today - 10)
        book.save(t, replacing: nil, today: today - 10)
        // The computer planned another version for next week.
        let title = Data("Плавание".utf8).base64EncodedString()
        book.merge(base: ["T.\(t.id).\((today + 5).key)\t5\t127|-|-|0|0|0|\(title)|0"])
        XCTAssertEqual(book.version(t.id, on: today + 5)?.title, "Плавание")
        var edited = t
        edited.title = "Бег 5 км"
        edited.from = today
        let before = book
        book.save(edited, replacing: t, today: today)
        XCTAssertEqual(book.version(t.id, on: today - 1)?.title, "Бег")
        XCTAssertEqual(book.version(t.id, on: today + 5)?.title, "Бег 5 км")
        book.revert(to: before)
        XCTAssertEqual(book.version(t.id, on: today)?.title, "Бег")
        XCTAssertEqual(book.version(t.id, on: today + 5)?.title, "Плавание")
        // What the computer sees after the undo is the same.
        let other = TaskBook(base: book.base.lines())
        XCTAssertEqual(other.version(t.id, on: today)?.title, "Бег")
        XCTAssertEqual(other.version(t.id, on: today + 5)?.title, "Плавание")
    }

    func testOneOffMovedBackAndForth() {
        var book = TaskBook()
        let t = TaskItem(title: "Забрать посылку", on: today + 3)
        book.save(t, replacing: nil, today: today)
        var sooner = t
        sooner.from = today - 1
        book.save(sooner, replacing: t, today: today - 1)
        XCTAssertEqual(book.carryOver(today: today), 1)
        XCTAssertEqual(book.tasks(on: today).map(\.title), ["Забрать посылку"])
        for day in [today - 1, today + 1, today + 3] { XCTAssertTrue(book.tasks(on: day).isEmpty, day.key) }
        let other = TaskBook(base: book.base.lines())
        XCTAssertEqual(other.tasks(on: today).count, 1)
        XCTAssertTrue(other.tasks(on: today + 3).isEmpty)
    }

    func testEndAndRestore() {
        var book = TaskBook()
        let t = habit("Дыхание", from: today - 20)
        book.save(t, replacing: nil, today: today - 20)
        book.setDone(t.id, today - 1, true)
        book.end(t.id, from: today)
        XCTAssertTrue(book.tasks(on: today).isEmpty)
        XCTAssertEqual(book.tasks(on: today - 1).count, 1)
        book.restore(t.id, on: today + 2)
        for (day, count) in [(today - 1, 1), (today, 0), (today + 1, 0), (today + 2, 1), (today + 30, 1)] { XCTAssertEqual(book.tasks(on: day).count, count, day.key) }
        XCTAssertFalse(book.isEnded(t.id, today: today + 3))
        XCTAssertTrue(book.isDone(t, today - 1))
    }

    /// The quick ways to find the tasks of a day and a streak give the same as going through everything.
    func testShortcutsAgreeWithFullSearch() {
        var dice = Dice(state: 7)
        let rules: [RepeatRule] = [.once, .once, .once, .daily, RepeatRule(.week, mask: 31), RepeatRule(.days, n: 3), RepeatRule(.quota, n: 3), RepeatRule(.month)]
        var book = TaskBook(), saved: [TaskBook] = []
        for step in 0..<500 {
            let day = today - Int.random(in: 0..<60, using: &dice)
            let known = book.overview().sorted { $0.id < $1.id }.randomElement(using: &dice)
            switch Int.random(in: 0..<10, using: &dice) {
            case 0..<5: book.save(TaskItem(title: "t\(step)", on: day, rule: rules.randomElement(using: &dice)!), replacing: nil, today: day)
            case 5:
                if let old = known {
                    var new = old
                    new.rule = rules.randomElement(using: &dice)!
                    new.from = max(day, old.from)
                    new.anchor = new.from
                    new.until = nil
                    book.save(new, replacing: old, today: day)
                }
            case 6: if let t = known { book.move(t, from: t.repeats ? day : t.from, to: day + 3, today: day) }
            case 7: if let t = known { if step % 3 == 0 { book.delete(t.id) } else { book.end(t.id, from: day) } }
            case 8:
                saved.append(book)
                if saved.count > 3 { book.revert(to: saved.removeFirst()) }
            default: book.carryOver(today: day)
            }
            for t in book.tasks(on: day) where Bool.random(using: &dice) { book.setDone(t.id, day, true) }
        }
        XCTAssertGreaterThan(book.series.count, 100)
        // A book read from disk again has to agree as well.
        for book in [book, TaskBook(base: book.base.lines(), plus: book.plus.lines())] {
            for back in -10..<70 {
                let day = today - back
                let slow = book.series.keys.filter { id in
                    guard let t = book.version(id, on: day), t.falls(on: day) else { return false }
                    return t.rule.kind != .quota || book.isDone(t, day) || book.doneInWeek(t, before: day) < t.rule.n
                }
                let quick = book.tasks(on: day)
                XCTAssertEqual(quick.map(\.id).sorted(), slow.sorted(), day.key)
                XCTAssertEqual(book.progress(day).done, quick.filter { book.isDone($0, day) }.count)
            }
            for id in book.series.keys {
                for back in [0, 1, 9, 30] { XCTAssertEqual(book.currentStreak(id, today: today - back), book.streak(id, today: today - back).current, id) }
            }
        }
    }

    /// Two years of tasks: a day is found without looking through all of them.
    func testLongHistoryIsQuick() {
        let name = Data("Дело".utf8).base64EncodedString()
        var rows: [String] = []
        for h in 0..<12 {
            rows.append("T.h\(h).\((today - 730).key)\t1\t127|-|-|0|0|0|\(name)|0")
            for back in 1...730 where back != 40 + h { rows.append("D.\((today - back).key).h\(h)\t1\t1") }
        }
        for n in 0..<3000 {
            let day = (today - n % 730).key
            rows.append("T.o\(n).\(day)\t1\t127|\(day)|-|0|0|0|\(name)|0")
            rows.append("D.\(day).o\(n)\t1\t1")
        }
        let book = TaskBook(base: rows), clock = ContinuousClock()
        let days = (0..<42).map { today - $0 }
        var quick = 0, slow = 0, run = 0, full = 0
        let month = clock.measure { for day in days { quick += book.progress(day).total } }
        let oldMonth = clock.measure {
            for day in days { slow += book.series.keys.filter { book.version($0, on: day)?.falls(on: day) ?? false }.count }
        }
        let streaks = clock.measure { for h in 0..<12 { run += book.currentStreak("h\(h)", today: today) } }
        let oldStreaks = clock.measure { for h in 0..<12 { full += book.streak("h\(h)", today: today).current } }
        print("Speed: six weeks in \(month) instead of \(oldMonth), streaks in \(streaks) instead of \(oldStreaks)")
        XCTAssertEqual(quick, slow)
        XCTAssertEqual(run, full)
        XCTAssertEqual(book.currentStreak("h0", today: today), 39)
        XCTAssertLessThan(month * 3, oldMonth)
        XCTAssertLessThan(streaks * 3, oldStreaks)
    }

    func testMergeKeepsNewest() {
        var a = StampedRows(lines: ["k\t10\ta"])
        XCTAssertTrue(a.merge(["k\t9\tb"]).isEmpty)
        XCTAssertEqual(a.merge(["k\t11\tc", "bad", "x\t0\ty"]), ["k", "x"])
        XCTAssertEqual(a["k"], "c")
        a.put("k", "d", now: 5)
        XCTAssertEqual(a.rows["k"]?.stamp, 12)
    }

    func testIcons() {
        for (title, icon) in ["Зарядка": "figure.arms.open", "Купить молоко": "cart.fill", "Зарядить телефон": "battery.100.bolt", "Записаться к врачу": "stethoscope",
                              "Позвонить маме": "phone.fill", "Вынести мусор": "trash.fill", "Почитать 20 страниц": "book.fill", "Gym with Bob": "dumbbell.fill", "Полить цветы": "leaf.fill",
                              "Помыть посуду": "bubbles.and.sparkles.fill", "День рождения Лены": "birthday.cake.fill", "Бег 5 км": "figure.run"] { XCTAssertEqual(TaskIcons.guess(title).first, icon, title) }
        XCTAssertTrue(TaskIcons.guess("Абракадабра").isEmpty)
        XCTAssertTrue(TaskIcons.guess("").isEmpty)
    }
}

final class QuickAddTests: XCTestCase {
    let today = d("2026-05-13") // Wednesday

    private func parse(_ text: String) -> QuickAdd { QuickAdd.parse(text, today: today, now: 600) }

    func testRussian() {
        var q = parse("Купить молоко завтра в 18:30 !! #дом")
        XCTAssertEqual(q.title, "Купить молоко")
        XCTAssertEqual(q.day, today + 1)
        XCTAssertEqual(q.time, 18 * 60 + 30)
        XCTAssertEqual(q.priority, .medium)
        XCTAssertEqual(q.tags, ["дом"])

        q = parse("зарядка каждый день в 7:15")
        XCTAssertEqual(q.title, "Зарядка")
        XCTAssertEqual(q.rule, .daily)
        XCTAssertEqual(q.time, 435)

        q = parse("Зал по пн, ср и пт в 7 вечера")
        XCTAssertEqual(q.rule, RepeatRule(.week, mask: 0b10101))
        XCTAssertEqual(q.time, 19 * 60)
        XCTAssertEqual(q.title, "Зал")

        q = parse("Полить цветы каждые 3 дня")
        XCTAssertEqual(q.rule, RepeatRule(.days, n: 3))
        q = parse("Плавание 3 раза в неделю")
        XCTAssertEqual(q.rule, RepeatRule(.quota, n: 3))
        XCTAssertEqual(q.goal, 1)
        q = parse("Стакан воды 8 раз в день")
        XCTAssertEqual(q.goal, 8)
        q = parse("Позвонить маме через 2 часа")
        XCTAssertEqual(q.time, 720)
        XCTAssertEqual(q.day, today)
        q = parse("Стоматолог 15 января в 10:00")
        XCTAssertEqual(q.day, d("2027-01-15"))
        q = parse("Встреча в пятницу на 30 минут")
        XCTAssertEqual(q.day, d("2026-05-15"))
        XCTAssertEqual(q.length, 30)
        XCTAssertEqual(q.title, "Встреча")
        q = parse("Оплатить счёт 20.05")
        XCTAssertEqual(q.day, d("2026-05-20"))
        q = parse("Заплатить налоги каждый год")
        XCTAssertEqual(q.rule, RepeatRule(.year))
    }

    func testEnglish() {
        var q = parse("Gym every mon and thu at 7pm")
        XCTAssertEqual(q.rule, RepeatRule(.week, mask: 0b1001))
        XCTAssertEqual(q.time, 19 * 60)
        XCTAssertEqual(q.title, "Gym")
        q = parse("Call Bob tomorrow at 9:05 for 15 min")
        XCTAssertEqual(q.day, today + 1)
        XCTAssertEqual(q.time, 545)
        XCTAssertEqual(q.length, 15)
        XCTAssertEqual(q.title, "Call Bob")
    }

    func testPlainTextStays() {
        for text in ["Прочитать «Войну и мир»", "Обсудить план с Сашей", "Buy milk", "Купить 5 яблок", "Фильм «12 стульев»"] {
            let q = parse(text)
            XCTAssertTrue(q.isPlain, text)
            XCTAssertEqual(q.title, text)
        }
    }
}
