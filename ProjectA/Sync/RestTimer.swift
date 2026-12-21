import Foundation
import SwiftUI
import UIKit
import UserNotifications
import AudioToolbox

// Таймер отдыха между подходами: работает и когда приложение свёрнуто (уведомление)
@MainActor
final class RestTimer: ObservableObject {
    @Published private(set) var end: Date? = nil
    @Published private(set) var total: Double = 90
    @Published private(set) var finished = false

    private var finishToken = 0

    var running: Bool { end != nil }

    static var seconds: Int {
        let v = UserDefaults.standard.integer(forKey: "rest.seconds")
        return v > 0 ? v : 90
    }

    func remaining(_ now: Date) -> Double {
        guard let e = end else { return 0 }
        return max(0, e.timeIntervalSince(now))
    }

    func toggle() {
        if running { stop() } else { start(RestTimer.seconds) }
    }

    func start(_ seconds: Int) {
        total = Double(seconds)
        end = Date().addingTimeInterval(Double(seconds))
        finished = false
        finishToken += 1
        schedule()
    }

    func add(_ seconds: Int) {
        guard let e = end else {
            start(seconds)
            return
        }
        end = e.addingTimeInterval(Double(seconds))
        total += Double(seconds)
        schedule()
    }

    func stop() {
        end = nil
        finished = false
        finishToken += 1
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["projecta.rest"])
    }

    // вызывается раз в долю секунды из плашки
    func tick(_ now: Date) {
        guard let e = end, now >= e else { return }
        end = nil
        finished = true
        AudioServicesPlaySystemSound(1005)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        finishToken += 1
        let token = finishToken
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self = self, self.finishToken == token else { return }
            self.finished = false
        }
    }

    private func schedule() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["projecta.rest"])
        guard let e = end else { return }
        let interval = max(1, e.timeIntervalSinceNow)
        let content = UNMutableNotificationContent()
        content.title = tr("Отдых окончен", "Rest is over.")
        content.body = tr("Пора на следующий подход", "Time for the next set")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: "projecta.rest", content: content, trigger: trigger))
    }

    static func askPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
}
