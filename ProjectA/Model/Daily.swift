import Foundation
import WidgetKit

extension DataStore {
    func putDay(_ key: String, _ value: String) {
        var next = book
        next.put(key,value)
        write(DayBook.file,next.lines)
    }
    func saveSessionIfDue() {
        let u = UserDefaults.standard
        let end = u.double(forKey: "mind.end")
        guard end > 0, Date().timeIntervalSince1970 >= end else { return }
        let date = Date(timeIntervalSince1970: end)
        let key = "M."+Days.key(date)+"."+String(Int64(end*1000))
        putDay(key,String(u.integer(forKey:"mind.duration")))
        if writeFailure == nil { u.removeObject(forKey:"mind.end") }
    }
    func publishDay() {
        #if WIDGET_BUILD
        guard !UserDefaults.standard.bool(forKey:"lcMode"),
              FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:"group.com.alikhan.projecta") != nil,
              let u = UserDefaults(suiteName:"group.com.alikhan.projecta") else { return }
        let today = Days.today
        let count = book.counts(today)
        let snapshot: [String:Int] = ["day":Int(today.timeIntervalSince1970),"done":count.0,"total":count.1,
                                     "seconds":book.sessions(today).reduce(0,+),"english":UserDefaults.standard.bool(forKey:"english") ? 1 : 0]
        if (u.dictionary(forKey:"summary") as? [String:Int]) != snapshot {
            u.set(snapshot,forKey:"summary")
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }
}
