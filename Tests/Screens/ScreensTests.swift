import notify
import XCTest

/// Walks through the app in a simulator with sample data, keeps a picture of every screen and
/// checks the main actions. tools/screens.sh runs it; on GitHub its parts go at the same time.
final class ScreensTests: XCTestCase {
    private var app: XCUIApplication!
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var count = 0
    /// Whether the system asks before it opens a link. Found out with the first one.
    private var asks: Bool?

    override func setUp() { continueAfterFailure = true }

    private func launch(_ args: String...) {
        app = XCUIApplication()
        let english = args.contains("english")
        // The texts of iOS itself, such as "Back", follow these two.
        mark("launch")
        app.launchArguments = ["-demo", "-AppleLanguages", english ? "(en)" : "(ru)", "-AppleLocale", english ? "en_GB" : "ru_RU"] + args.map { "-" + $0 }
        app.launch()
        _ = app.buttons["tab.today"].waitForExistence(timeout: 20)
    }

    /// A line in the trace: tools/stalls.py tells with it what was going on when the app stood still.
    private func mark(_ text: String) {
        guard let file = fopen("/tmp/projecta-trace.txt", "a") else { return }
        fputs(String(format: "%.3f test %@\n", Date().timeIntervalSince1970, text), file)
        fclose(file)
    }

    private func shot(_ name: String, wait: UInt32 = 900_000) {
        usleep(wait)
        mark("picture " + name)
        count += 1
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = String(format: "%@-%02d-%@", self.name.contains("English") ? "en" : self.name.contains("Light") ? "li" : "ru", count, name)
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ id: String) {
        mark("tab " + id)
        app.buttons["tab." + id].tap()
    }

    private func segment(_ id: String) {
        mark("segment " + id)
        // Three tabs have a "day", and the ones behind may still be in the tree. Only the one of the tasks is used.
        let all = app.buttons.matching(identifier: "seg." + id)
        (id == "day" ? all.matching(NSPredicate(format: "label == %@", "День")) : all).firstMatch.tap()
    }

    /// Opens a link the way a widget does. The app keeps running.
    private func link(_ path: String) {
        mark("link " + path)
        XCUIDevice.shared.system.open(URL(string: "projectaday://" + path)!)
        guard asks != false else { return }
        let open = home.buttons["Open"].firstMatch
        asks = open.waitForExistence(timeout: asks == nil ? 4 : 2)
        if asks == true { open.tap() }
    }

    /// A sheet lies over the tab bar.
    private func covered(_ what: String) {
        let bar = app.buttons["tab.today"]
        XCTAssertTrue(until(8) { !(bar.exists && bar.isHittable) }, "nothing opened: \(what)")
    }

    private func button(_ part: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }
    private func text(_ part: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }

    private func scroll(_ times: Int = 1) {
        for _ in 0..<times {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            from.press(forDuration: 0.02, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0.05)
        }
    }

    private func until(_ seconds: Double, _ ready: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if ready() { return true }
            usleep(400_000)
        }
        return false
    }

    /// Scrolls until the element can be tapped. When it cannot, the whole tree is kept as a text file.
    private func reach(_ e: XCUIElement) -> Bool {
        _ = e.waitForExistence(timeout: 4)
        for _ in 0..<7 {
            if e.exists && e.isHittable { return true }
            scroll()
            usleep(400_000)
        }
        if e.exists && e.isHittable { return true }
        keepTree(app)
        return false
    }

    /// Everything that is on the screen, as a text file next to the pictures.
    private func keepTree(_ shown: XCUIApplication) {
        let tree = XCTAttachment(string: shown.debugDescription)
        tree.name = "tree-\(count)"
        tree.lifetime = .keepAlways
        add(tree)
    }

    // MARK: Pictures

    func testTour() {
        launch()
        shot("today", wait: 2_500_000)
        scroll()
        shot("today-2")
        tab("tasks")
        shot("tasks", wait: 1_500_000)
        scroll()
        shot("tasks-2")
        segment("plan")
        shot("tasks-plan")
        segment("lists")
        shot("tasks-lists")
        segment("stats")
        shot("tasks-stats")
        scroll()
        shot("tasks-stats-2")
        tab("training")
        shot("training", wait: 1_500_000)
        scroll()
        shot("training-2")
        for s in ["calendar", "programs", "library"] {
            segment(s)
            shot("training-" + s)
        }
        tab("food")
        shot("food", wait: 1_500_000)
        scroll()
        shot("food-2")
        tab("supps")
        shot("supps", wait: 1_500_000)
        segment("catalog")
        shot("supps-catalog")
        tab("progress")
        shot("progress", wait: 1_500_000)
        scroll()
        shot("progress-2")
        scroll()
        shot("progress-3")
    }

    func testSheets() {
        launch()
        for name in ["new", "templates", "journal", "meditation", "focus", "review", "eat", "weight", "measures", "awards", "settings"] {
            link(name)
            covered(name)
            shot(name, wait: 1_500_000)
            if ["new", "settings", "awards"].contains(name) {
                scroll()
                shot(name + "-2")
            }
        }
    }

    /// Every settings page once.
    func testSettings() {
        launch()
        link("settings")
        covered("settings")
        usleep(1_200_000)
        let list = app.collectionViews.firstMatch
        // The language switch is a button too, it must stay as it is.
        var seen: Set<String> = ["Русский", "English"]
        for _ in 0..<4 {
            for label in labels(in: list) where !seen.contains(label) {
                let row = list.buttons[label].firstMatch
                // A row at the very bottom is under the home bar, it comes after the next scroll.
                guard row.exists && row.isHittable && row.frame.maxY < app.frame.height - 50 else { continue }
                seen.insert(label)
                row.tap()
                shot("page", wait: 900_000)
                // Not every row opens a page.
                back(to: "Настройки")
            }
            scroll()
            usleep(500_000)
        }
        XCTAssertGreaterThan(seen.count, 14, "some settings pages did not open")
    }

    /// Bars behind a sheet and bars of other tabs have buttons too, so the one on top is looked for.
    private func back(to title: String) {
        let all = app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["Назад", title]))
        all.allElementsBoundByIndex.first { $0.isHittable }?.tap()
        usleep(500_000)
    }

    /// Names of all buttons at once: asking every button takes most of a second each.
    private func labels(in element: XCUIElement) -> [String] {
        guard let top = try? element.snapshot() else { return [] }
        var out: [String] = [], left: [XCUIElementSnapshot] = [top]
        while let next = left.popLast() {
            if next.elementType == .button && !next.label.isEmpty { out.append(next.label) }
            left += next.children.reversed()
        }
        return out
    }

    func testLight() {
        launch("light")
        shot("today", wait: 2_500_000)
        for t in ["tasks", "training", "progress"] {
            tab(t)
            shot(t, wait: 1_500_000)
        }
    }

    func testEnglish() {
        launch("english")
        shot("today", wait: 2_500_000)
        for t in ["tasks", "training", "food", "supps", "progress"] {
            tab(t)
            shot(t, wait: 1_500_000)
        }
    }

    func testWelcome() {
        launch("empty", "welcome")
        shot("welcome", wait: 2_500_000)
    }

    // MARK: Every day

    /// A while of ordinary use, then the app is closed and opened again with what it has saved.
    func testDaily() {
        launch()
        for round in 1...2 {
            tab("tasks")
            mark("still on tasks")
            shot("tasks-\(round)", wait: 5_000_000)
            scroll(2)
            app.swipeDown(velocity: .fast)
            app.swipeDown(velocity: .fast)
            mark("other weeks")
            if let from = dayButton("Суббота,") {
                from.press(forDuration: 0.03, thenDragTo: from.withOffset(CGVector(dx: -200, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
            } else {
                XCTFail("no days above the tasks")
            }
            usleep(900_000)
            dayButton("Вторник,")?.tap()
            shot("week-\(round)", wait: 2_500_000)
            for s in ["plan", "lists", "stats", "day"] { segment(s); usleep(900_000) }
            for t in ["training", "food", "supps", "progress", "today"] { tab(t); usleep(900_000) }
            tab("tasks")
            mark("still with all tabs open")
            usleep(5_000_000)
            XCUIDevice.shared.press(.home)
            usleep(1_500_000)
            app.activate()
            XCTAssertTrue(app.buttons["tab.today"].waitForExistence(timeout: 10), "the app did not come back")
        }
        XCTAssertEqual(app.state, .runningForeground, "the app is gone")
    }

    /// Opens the app again with what it has saved: as usual, on the tasks and with a code.
    func testAgain() {
        launch()
        usleep(1_500_000)
        XCUIDevice.shared.press(.home)
        usleep(1_500_000)
        for name in ["today", "tasks", "code"] {
            app.terminate()
            mark("open again: " + name)
            var args = ["-trace", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-startTab.v2", name == "today" ? "today" : "tasks"]
            // The code is 2580.
            if name == "code" { args += ["-pin.on", "1", "-pin.hash", "b140fa780e38ae14c756e2970be60b743239ae97604e4a9ff8b6a6ad48c38ee0"] }
            app.launchArguments = args
            app.launch()
            if name == "code" {
                XCTAssertTrue(app.buttons["2"].firstMatch.waitForExistence(timeout: 10), "no place for the code")
                usleep(1_000_000)
                for n in ["2", "5", "8", "0"] { app.buttons[n].firstMatch.tap(); usleep(250_000) }
            }
            let ask = home.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Don")).firstMatch
            if ask.exists { ask.tap() }
            XCTAssertTrue(app.buttons["tab.today"].waitForExistence(timeout: 20), "the app did not open: \(name)")
            shot("again-" + name, wait: 5_000_000)
            XCTAssertEqual(app.state, .runningForeground, "the app closed itself: \(name)")
        }
    }

    /// Opens the app that is locked with the code by Face ID, at the start and after a while outside.
    func testFace() {
        launch()
        usleep(1_500_000)
        XCUIDevice.shared.press(.home)
        usleep(1_000_000)
        face(enrolled: true)
        app.terminate()
        mark("open with a face")
        app.launchArguments = ["-trace", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-pin.on", "1", "-pin.hash", "b140fa780e38ae14c756e2970be60b743239ae97604e4a9ff8b6a6ad48c38ee0"]
        app.launch()
        // iOS asks once whether the app may use Face ID.
        let allow = home.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "OK"])).firstMatch
        if allow.waitForExistence(timeout: 8) { shot("ask"); allow.tap() }
        XCTAssertTrue(look(), "Face ID did not open the app")
        shot("open", wait: 3_000_000)
        XCUIDevice.shared.press(.home)
        usleep(2_000_000)
        mark("come back with a face")
        app.activate()
        XCTAssertTrue(look(), "Face ID did not open the app again")
        shot("back", wait: 3_000_000)
        XCTAssertEqual(app.state, .runningForeground, "the app closed itself")
        face(enrolled: false)
    }

    /// Shows the right face to the simulator until the lock is gone.
    private func look() -> Bool {
        for _ in 0..<8 {
            notify_post("com.apple.BiometricKit_Sim.pearl.match")
            let bar = app.buttons["tab.today"]
            if until(2.5, { bar.exists && bar.isHittable }) { return true }
        }
        keepTree(app)
        return false
    }

    private func face(enrolled: Bool) {
        var token: Int32 = 0
        notify_register_check("com.apple.BiometricKit.enrollmentChanged", &token)
        notify_set_state(token, enrolled ? 1 : 0)
        notify_post("com.apple.BiometricKit.enrollmentChanged")
        notify_cancel(token)
    }

    /// The first start after the update from version 1: its settings and tasks are read, its computer
    /// is switched off and the news are shown.
    func testUpdate() {
        launch("old")
        usleep(3_000_000)
        app.terminate()
        mark("first start after the update")
        app.launchArguments = ["-trace", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        let ok = app.buttons["Понятно"].firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 25), "no news after the update")
        shot("news", wait: 1_500_000)
        ok.tap()
        XCTAssertTrue(until(6) { !ok.exists }, "the news stay")
        // Version 1 opened the tasks first, and so does this one.
        shot("after", wait: 6_000_000)
        XCTAssertTrue(reach(text("Отправить отчёт")), "the tasks of version 1 are gone")
        shot("after-end")
        XCTAssertEqual(app.state, .runningForeground, "the app closed itself")
    }

    /// Old, damaged and unusual data: every screen has to open, also at the next start.
    func testWild() {
        launch("wild")
        for round in ["first", "again"] {
            if round == "again" {
                // What was changed above is saved when the app leaves the screen.
                XCUIDevice.shared.press(.home)
                usleep(1_500_000)
                app.terminate()
                mark("open again")
                app.launchArguments = ["-trace", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
                app.launch()
            }
            XCTAssertTrue(app.buttons["tab.today"].waitForExistence(timeout: 20), "the app did not open: \(round)")
            look("today")
            tab("tasks")
            look("tasks")
            for s in ["plan", "lists", "stats"] { segment(s); look("tasks-" + s) }
            tab("training")
            look("training")
            for s in ["calendar", "programs", "library"] { segment(s); look("training-" + s) }
            for t in ["food", "supps", "progress"] { tab(t); look(t) }
        }
        for name in ["new", "templates", "journal", "meditation", "focus", "review", "eat", "weight", "measures", "awards", "settings"] {
            link(name)
            covered(name)
            shot("sheet-" + name)
            XCTAssertEqual(app.state, .runningForeground, "the app closed itself: \(name)")
        }
        link("tasks")
        // In the order of the list, which stays where it was scrolled to.
        for title in ["Старая привычка", "Очень длинное", "Кружок", "Пункты"] {
            tab("tasks")
            segment("day")
            guard reach(text(title)) else { XCTFail("no task \(title)"); continue }
            text(title).tap()
            covered(title)
            shot("task", wait: 1_500_000)
            scroll(2)
            shot("task-2")
            link("tasks")
            XCTAssertEqual(app.state, .runningForeground, "the app closed itself: \(title)")
        }
    }

    /// A screen from its top to its end.
    private func look(_ name: String) {
        shot(name, wait: 1_500_000)
        scroll(3)
        shot(name + "-end")
        XCTAssertEqual(app.state, .runningForeground, "the app closed itself: \(name)")
    }

    /// The middle of a day in the week on the screen. Asking a day of another week whether it can be
    /// tapped stops the test.
    private func dayButton(_ start: String) -> XCUICoordinate? {
        guard let top = try? app.snapshot() else { return nil }
        var left: [XCUIElementSnapshot] = [top]
        while let next = left.popLast() {
            let f = next.frame
            if next.elementType == .button, next.label.hasPrefix(start), f.width > 20, f.minX >= 0, f.maxX <= top.frame.width, f.minY > 60 {
                return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY))
            }
            left += next.children
        }
        return nil
    }

    // MARK: Actions

    /// Adds tasks by a phrase, opens one and ticks it.
    func testTasks() {
        launch("empty")
        tab("tasks")
        shot("empty", wait: 1_500_000)
        let field = app.textFields["quick"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Купить молоко в 23:50 на 20 мин !!")
        shot("typing")
        field.typeText("\n")
        let task = app.staticTexts["Купить молоко"].firstMatch
        XCTAssertTrue(task.waitForExistence(timeout: 5), "the new task is not in the list")
        shot("added")
        field.typeText("Зарядка каждый день в 7:30\n")
        XCTAssertTrue(app.staticTexts["Зарядка"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(text("07:30").exists, "the time of the second task is wrong")
        app.swipeDown()
        shot("two")
        task.tap()
        covered("task")
        shot("detail", wait: 1_500_000)
        link("tasks")
        XCTAssertTrue(until(8) { task.exists && task.isHittable }, "the link did not close the task")
        // A swipe over the whole row ticks the task, a short one only shows the button.
        let corner = app.coordinate(withNormalizedOffset: .zero), y = task.frame.midY
        corner.withOffset(CGVector(dx: 70, dy: y)).press(forDuration: 0.02, thenDragTo: corner.withOffset(CGVector(dx: app.frame.width - 12, dy: y)), withVelocity: .fast, thenHoldForDuration: 0.1)
        shot("done", wait: 1_200_000)
        XCTAssertTrue(app.staticTexts["Сделано"].firstMatch.waitForExistence(timeout: 5), "the task was not ticked")
    }

    /// Starts a workout, ticks a set and ends it.
    func testWorkout() {
        launch("train")
        tab("training")
        // The first tab has the same button. It stays alive behind this one and must not be found.
        let starts = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Начать тренировку"))
        XCTAssertTrue(until(6) { starts.count == 1 }, "a tab behind the open one is still read aloud: \(starts.count)")
        let start = starts.allElementsBoundByIndex.first { $0.isHittable } ?? starts.firstMatch
        XCTAssertTrue(reach(start))
        start.tap()
        shot("started", wait: 1_200_000)
        scroll()
        // The first card may be under the title by now.
        let sets = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ × .*'"))
        XCTAssertTrue(until(6) { sets.allElementsBoundByIndex.contains { $0.isHittable } }, "no exercise to open")
        sets.allElementsBoundByIndex.first { $0.isHittable }?.tap()
        shot("sets", wait: 1_500_000)
        let tick = button("Отметить подход 1")
        XCTAssertTrue(reach(tick))
        mark("tick a set")
        tick.tap()
        let resting = app.buttons["+30"].firstMatch.waitForExistence(timeout: 6)
        if !resting { keepTree(app) }
        XCTAssertTrue(resting, "the rest timer did not start")
        shot("rest", wait: 300_000)
        let finish = button("Завершить тренировку")
        XCTAssertTrue(reach(finish))
        mark("finish the workout")
        finish.tap()
        covered("workout summary")
        shot("summary", wait: 2_500_000)
    }

    /// Timers go on outside the app. What the lock screen shows is up to iOS, so that is only a picture.
    func testTimers() {
        launch()
        link("focus")
        covered("focus")
        let start = app.buttons["Начать"].firstMatch
        XCTAssertTrue(reach(start))
        mark("start focus")
        start.tap()
        let allow = home.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        XCTAssertTrue(text("Раунд 1").waitForExistence(timeout: 6), "the focus timer did not start")
        shot("focus")
        app.buttons["Закрыть"].firstMatch.tap()
        let stop = app.buttons["Остановить"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "no bar with the running timer")
        shot("bar")
        let lock = NSSelectorFromString("pressLockButton")
        if XCUIDevice.shared.responds(to: lock) {
            XCUIDevice.shared.perform(lock)
            usleep(1_500_000)
            XCUIDevice.shared.perform(lock)
            shot("lock", wait: 3_000_000)
            XCUIDevice.shared.press(.home)
            usleep(1_200_000)
        }
        app.activate()
        XCTAssertTrue(stop.waitForExistence(timeout: 8), "the timer was lost outside the app")
        shot("back")
        stop.tap()
        XCTAssertTrue(until(5) { !stop.exists }, "the timer did not stop")
    }

    /// All widgets in the gallery of iOS, then the big one with tasks on the Home Screen: a tick
    /// there must reach the app.
    func testWidgets() {
        launch()
        usleep(3_000_000)
        XCUIDevice.shared.press(.home)
        usleep(1_500_000)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68)).press(forDuration: 2)
        guard tapHome("Edit"), tapHome("Add Widget") else { return }
        let search = home.searchFields.firstMatch
        guard search.waitForExistence(timeout: 8) else { keepTree(home); return XCTFail("no widget gallery") }
        search.tap()
        search.typeText("Project A")
        usleep(1_500_000)
        shot("gallery")
        let found = home.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType != %d", "Project A", XCUIElement.ElementType.icon.rawValue))
        guard let row = found.allElementsBoundByIndex.last(where: { $0.isHittable }) else { keepTree(home); return XCTFail("the widgets are not in the gallery") }
        row.tap()
        // Tasks in three sizes, then workout, food, calendar and meditation in two each.
        for n in 1...11 {
            shot("widget-\(n)", wait: n == 1 ? 3_000_000 : 1_300_000)
            if n < 11 { home.swipeLeft() }
        }
        for _ in 0..<8 { home.swipeRight(); usleep(500_000) }
        guard tapHome("Add Widget") else { return }
        usleep(1_500_000)
        _ = tapHome("Done")
        shot("home", wait: 2_500_000)
        keepTree(home)
        let title = "Планёрка"
        let tick = home.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType != %d", title, XCUIElement.ElementType.staticText.rawValue)).firstMatch
        guard tick.waitForExistence(timeout: 4) else { return XCTFail("no task to tick on the widget") }
        tick.tap()
        shot("home-ticked", wait: 3_000_000)
        app.activate()
        tab("tasks")
        XCTAssertTrue(app.staticTexts["2/7"].firstMatch.waitForExistence(timeout: 8), "the tick on the widget did not reach the app")
        shot("after")
    }

    private func tapHome(_ name: String) -> Bool {
        let all = home.buttons.matching(NSPredicate(format: "label CONTAINS %@", name))
        let there = until(6) { all.allElementsBoundByIndex.contains { $0.isHittable } }
        guard there, let b = all.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            shot("home-stuck")
            keepTree(home)
            XCTFail("no button \(name) on the Home Screen")
            return false
        }
        b.tap()
        return true
    }

    /// Swipes between days, history cards, the rating of a program and the program finder.
    func testCards() {
        launch()
        tab("food")
        XCTAssertTrue(text("Питание").waitForExistence(timeout: 5))
        usleep(1_200_000)
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)), right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        right.press(forDuration: 0.02, thenDragTo: left, withVelocity: .fast, thenHoldForDuration: 0.05)
        XCTAssertTrue(app.staticTexts["Завтра"].firstMatch.waitForExistence(timeout: 4), "a swipe did not open the next day")
        left.press(forDuration: 0.02, thenDragTo: right, withVelocity: .fast, thenHoldForDuration: 0.05)
        XCTAssertTrue(until(4) { !self.app.staticTexts["Завтра"].exists }, "a swipe did not open the previous day")
        let year = app.buttons["Год"].firstMatch
        XCTAssertTrue(reach(year))
        shot("food-week")
        year.tap()
        usleep(800_000)
        scroll()
        shot("food-year")

        tab("supps")
        usleep(1_000_000)
        XCTAssertTrue(reach(text("Яркий день")))
        shot("supps-year")

        tab("training")
        segment("programs")
        let program = button("Фулбади для новичка")
        XCTAssertTrue(reach(program))
        shot("catalog")
        program.tap()
        let score = button("Оценка программы")
        XCTAssertTrue(reach(score))
        score.tap()
        shot("score", wait: 1_200_000)
        scroll()
        shot("score-2")
        back(to: "Тренировка")
        let find = app.buttons["Подобрать мне"].firstMatch
        for _ in 0..<4 where !(find.exists && find.isHittable) { app.swipeDown(velocity: .fast) }
        find.tap()
        covered("finder")
        for name in ["Дальше", "Дальше", "Дальше", "Подобрать"] {
            let next = app.buttons[name].firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 4), "no button \(name)")
            next.tap()
            usleep(900_000)
        }
        shot("finder")
        let best = button("Советую")
        XCTAssertTrue(best.waitForExistence(timeout: 5), "nothing is recommended")
        best.tap()
        shot("finder-program", wait: 1_500_000)
    }

    /// Links of widgets in the running app and at a cold start.
    func testLinks() {
        launch()
        link("training")
        XCTAssertTrue(app.buttons["seg.calendar"].waitForExistence(timeout: 8), "a link did not open the tab")
        link("weight")
        covered("weight")
        app.terminate()
        link("eat")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertTrue(app.navigationBars["Добавить еду"].waitForExistence(timeout: 10), "a link did not work at a cold start")
        shot("cold", wait: 1_000_000)
    }

    /// Exchange with a stand-in for the Windows program: tools/screens.sh starts tools/fake_pc.py.
    func testSync() throws {
        guard computer("reset") != nil else { throw XCTSkip("tools/fake_pc.py is not running") }
        launch("empty", "pc")
        link("settings")
        covered("settings")
        let row = button("Компьютер")
        XCTAssertTrue(reach(row))
        row.tap()
        shot("computer", wait: 3_000_000)
        let load = button("Загрузить с компьютера")
        XCTAssertTrue(reach(load))
        load.tap()
        let yes = app.buttons["Загрузить"].firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 5))
        yes.tap()
        shot("loaded", wait: 4_000_000)

        // From the computer to the phone.
        link("tasks")
        XCTAssertTrue(app.staticTexts["Позвонить в банк"].firstMatch.waitForExistence(timeout: 10), "the task of the computer did not arrive")
        // From the phone to the computer.
        let field = app.textFields["quick"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Вынести мусор\n")
        let title = Data("Вынести мусор".utf8).base64EncodedString()
        XCTAssertTrue(until(20) { self.computer("last")?.contains(title) == true }, "the new task did not reach the computer")
        // And a later change on the computer.
        app.swipeDown()
        _ = computer("change")
        XCTAssertTrue(app.staticTexts["Обновить антивирус"].firstMatch.waitForExistence(timeout: 20), "a change on the computer did not arrive")
        XCTAssertTrue(app.staticTexts["Вынести мусор"].firstMatch.exists, "the task of the phone was lost")
        shot("both")
    }

    private func computer(_ path: String) -> String? {
        final class Box { var text: String? }
        let box = Box(), done = expectation(description: path)
        URLSession.shared.dataTask(with: URL(string: "http://localhost:47800/test/" + path)!) { data, reply, _ in
            if (reply as? HTTPURLResponse)?.statusCode == 200, let data { box.text = String(decoding: data, as: UTF8.self) }
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 15)
        return box.text
    }
}
