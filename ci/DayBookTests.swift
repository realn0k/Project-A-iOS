import Foundation

@main
enum DayBookTests {
    static func main() {
        let monday = Days.date("2026-12-21")!
        let tuesday = Days.add(monday,1)
        let wednesday = Days.add(monday,2)
        // Legacy seven-field task and a newer priority revision.
        let first = "T.a.2026-12-21\t100\t5|2026-12-23|09:45|23|7|0|VGFzaw=="
        var book = DayBook([first])
        var item = book.tasks(monday)[0]
        precondition(item.title == "Task" && !item.important)
        precondition(book.tasks(tuesday).isEmpty && book.tasks(wednesday).count == 1)
        precondition(book.tasks(Days.add(monday,7)).isEmpty)
        item.important = true
        item.title = "Чтение 📚"
        book.put("T.a.2026-12-21",item.value)
        book.put("D.2026-12-21.a","1")
        precondition(book.counts(monday).0 == 1 && book.counts(wednesday).0 == 0)
        let note = "История\n@@FILE profile.txt\n🎵"
        book.put("J.2026-12-21",Data(note.utf8).base64EncodedString())
        book.put("M.2026-12-21.123","75")
        let remote = ["T.a.2026-12-23\t105\t-",first]
        let merged = DayBook(remote+book.lines)
        precondition(merged.tasks(monday)[0].important)
        precondition(merged.tasks(wednesday).isEmpty)
        precondition(merged.note(monday) == note && merged.history == [monday])
        precondition(merged.sessions(monday) == [75])
        precondition(DayBook(book.lines+remote).lines == merged.lines)
        precondition(DayBook(merged.lines+merged.lines).lines == merged.lines)
        print("DayBook checks passed")
        let prefs = UserDefaults.standard
        prefs.set(false, forKey: "english")
        precondition(localizedContent("капс.") == "капс.")
        prefs.set(true, forKey: "english")
        defer { prefs.removeObject(forKey: "english") }
        precondition(localizedContent("капс.") == "caps")
        precondition(localizedContent("Мой текст") == "Мой текст")
        func rows(_ name: String) -> [[String]] {
            let data = try! String(contentsOfFile: "ProjectA/Resources/\(name).txt", encoding: .utf8)
            return data.split(whereSeparator: { $0.isNewline }).map { String($0).components(separatedBy: "\t") }
        }
        let exercises = rows("library")
        let programs = rows("catalog").filter { $0.first == "P" }
        precondition(exercises.count == 137 && programs.count == 41)
        func checkEnglish(_ raw: String) {
            let value = localizedContent(raw)
            precondition(!value.isEmpty && value.range(of: "[А-Яа-яЁё]", options: .regularExpression) == nil, "Missing English text: \(raw)")
        }
        for row in exercises {
            checkEnglish(row[10])
            row[11].components(separatedBy: "|").forEach(checkEnglish)
        }
        for row in programs { checkEnglish(row[3]) }
        print("English library and program descriptions passed")
    }
}
