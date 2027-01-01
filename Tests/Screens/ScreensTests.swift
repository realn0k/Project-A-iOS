import XCTest

/// Walks through the app in a simulator with sample data, keeps a picture of every screen and
/// checks the main task actions. Run it with the «Screens» scheme.
final class ScreensTests: XCTestCase {
    private var app: XCUIApplication!
    private var count = 0

    override func setUp() { continueAfterFailure = true }

    private func launch(_ args: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-demo"] + args.map { "-" + $0 }
        app.launch()
        _ = app.buttons["tab.today"].waitForExistence(timeout: 20)
    }

    private func shot(_ name: String, wait: UInt32 = 900_000) {
        usleep(wait)
        count += 1
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = String(format: "%@-%02d-%@", self.name.contains("English") ? "en" : self.name.contains("Light") ? "li" : "ru", count, name)
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ id: String) { app.buttons["tab." + id].tap() }
    private func segment(_ id: String) { app.buttons["seg." + id].firstMatch.tap() }
    private func link(_ path: String) { app.open(URL(string: "projectaday://" + path)!) }

    private func scroll(_ times: Int = 1) {
        for _ in 0..<times {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            from.press(forDuration: 0.02, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0.05)
        }
    }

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
        link("new")
        shot("editor", wait: 2_000_000)
        scroll()
        shot("editor-2")
        for name in ["templates", "journal", "meditation", "focus", "review", "eat", "weight", "measures", "awards", "settings"] {
            link(name)
            shot(name, wait: 2_000_000)
        }
        scroll()
        shot("settings-2")
        // Every settings page once.
        link("settings")
        usleep(1_500_000)
        var seen = Set<String>()
        for _ in 0..<4 {
            for row in app.collectionViews.firstMatch.buttons.allElementsBoundByIndex {
                let title = row.label
                guard !title.isEmpty, !seen.contains(title), row.isHittable else { continue }
                seen.insert(title)
                row.tap()
                let back = app.navigationBars.buttons.firstMatch
                shot("set-\(seen.count)", wait: 900_000)
                if back.exists && back.isHittable { back.tap() }
                usleep(500_000)
            }
            scroll()
            usleep(500_000)
        }
    }

    /// Adds a task by a phrase, ticks it, opens it and removes it.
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
        app.swipeDown()
        shot("two")
        task.tap()
        shot("detail", wait: 1_500_000)
        link("tasks")
        usleep(1_200_000)
        task.swipeRight(velocity: .fast)
        shot("done", wait: 1_200_000)
        XCTAssertTrue(app.staticTexts["Сделано"].firstMatch.waitForExistence(timeout: 5), "the task was not ticked")
    }

    /// Exchange with a stand-in for the Windows program: tools/screens.sh starts tools/fake_pc.py.
    func testSync() throws {
        guard computer("reset") != nil else { throw XCTSkip("tools/fake_pc.py is not running") }
        launch("empty", "pc")
        link("settings")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Компьютер'")).firstMatch
        XCTAssertTrue(reach(row))
        row.tap()
        shot("computer", wait: 3_000_000)
        let load = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Загрузить с компьютера'")).firstMatch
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

    private func until(_ seconds: Double, _ ready: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if ready() { return true }
            usleep(700_000)
        }
        return false
    }

    /// Scrolls until the element can be tapped.
    private func reach(_ e: XCUIElement) -> Bool {
        _ = e.waitForExistence(timeout: 4)
        for _ in 0..<5 {
            if e.exists && e.isHittable { return true }
            scroll()
            usleep(400_000)
        }
        return e.exists && e.isHittable
    }

    func testLight() {
        launch("light")
        shot("today", wait: 2_500_000)
        tab("tasks")
        shot("tasks", wait: 1_500_000)
        tab("training")
        shot("training", wait: 1_500_000)
        tab("progress")
        shot("progress", wait: 1_500_000)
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
}
