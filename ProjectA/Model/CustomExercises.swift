import Foundation
import SwiftUI
import UIKit

// Свои упражнения: файл custom_exercises.txt (тот же формат, что на компьютере)
// id \t название \t группа \t основные|… \t помогают|… \t свой вес \t тип \t инвентарь \t для чего \t техника|… \t иконка \t уровень
extension DataStore {
    static let exerciseGroups = ["Грудь", "Спина", "Плечи", "Руки", "Ноги", "Пресс", "Шея", "Кардио"]

    nonisolated static func parseCustom(_ lines: [String]) -> [LibraryExercise] {
        var list: [LibraryExercise] = []
        for line in lines {
            let f = line.components(separatedBy: "\t")
            if f.count < 6 || !f[0].hasPrefix("my_") || f[1].trimmingCharacters(in: .whitespaces).isEmpty { continue }
            func parts(_ s: String) -> [String] {
                s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
            list.append(LibraryExercise(
                id: f[0], name: f[1], group: f[2].isEmpty ? "Руки" : f[2],
                primary: parts(f[3]), secondary: parts(f[4]),
                bodyweight: f[5] == "1",
                kind: f.count > 6 && !f[6].isEmpty ? f[6] : "base",
                equip: f.count > 7 ? f[7] : "",
                pattern: "custom",
                level: f.count > 11 ? max(1, min(3, Int(f[11]) ?? 1)) : 1,
                purpose: f.count > 8 ? f[8] : "",
                tips: f.count > 9 ? parts(f[9]) : [],
                icon: f.count > 10 ? f[10] : ""))
        }
        return list
    }

    var customExercises: [LibraryExercise] {
        libraryOrder.compactMap { library[$0] }.filter { $0.isCustom }
    }

    private func saveCustomFile(_ list: [LibraryExercise]) {
        func part(_ a: [String]) -> String { a.map { Fmt.clean($0).replacingOccurrences(of: "|", with: "/") }.joined(separator: "|") }
        write("custom_exercises.txt", list.map { e in
            [e.id, Fmt.clean(e.name), e.group, part(e.primary), part(e.secondary), e.bodyweight ? "1" : "0",
             e.kind, Fmt.clean(e.equip), Fmt.clean(e.purpose), part(e.tips), e.icon, String(e.level)].joined(separator: "\t")
        })
    }

    static func newCustomId() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyMMddHHmmssSSS"
        return "my_" + f.string(from: Date())
    }

    func saveCustom(_ e: LibraryExercise) {
        var list = customExercises
        if let i = list.firstIndex(where: { $0.id == e.id }) { list[i] = e } else { list.append(e) }
        if library[e.id] == nil { libraryOrder.append(e.id) }
        library[e.id] = e
        saveCustomFile(list)
    }

    func customUsage(_ id: String) -> Int {
        programs.reduce(0) { n, p in n + p.days.reduce(0) { $0 + $1.exercises.filter { $0.id == id }.count } }
    }

    func deleteCustom(_ id: String) {
        let used = customUsage(id) > 0
        if used {
            for pi in programs.indices {
                for di in programs[pi].days.indices {
                    programs[pi].days[di].exercises.removeAll { $0.id == id }
                }
            }
        }
        library[id] = nil
        libraryOrder.removeAll { $0 == id }
        saveCustomFile(customExercises)
        if used { savePrograms() }
    }

    // все мышцы из встроенного справочника — для выбора в своём упражнении
    func muscleNames() -> [String] {
        var list: [String] = []
        for id in libraryOrder {
            guard let e = library[id], !e.isCustom else { continue }
            for m in e.primary + e.secondary where !list.contains(m) { list.append(m) }
        }
        return list
    }
}

// Значки упражнений: ключ → SF Symbol
enum ExIcons {
    static let keys = ["dumbbell", "strength", "arm", "leg", "run", "bike", "swim", "yoga",
                       "core", "box", "climb", "heart", "flame", "bolt", "target", "star"]
    static let symbols = ["dumbbell.fill", "figure.strengthtraining.traditional", "figure.arms.open", "figure.step.training",
                          "figure.run", "figure.outdoor.cycle", "figure.pool.swim", "figure.yoga",
                          "figure.core.training", "figure.boxing", "figure.climbing", "heart.fill",
                          "flame.fill", "bolt.fill", "target", "star.fill"]
    static let colors = ["#0A84FF", "#5E5CE6", "#BF5AF2", "#FF375F", "#FF453A", "#FF9F0A", "#30D158", "#64D2FF"]
    private static var imageCache: [String: UIImage] = [:]

    static func sym(_ key: String, _ color: String) -> String { "sym:" + key + ":" + color }

    static func parse(_ spec: String) -> (key: String, color: String)? {
        guard spec.hasPrefix("sym:") else { return nil }
        let p = spec.components(separatedBy: ":")
        let key = p.count > 1 && keys.contains(p[1]) ? p[1] : "dumbbell"
        let color = p.count > 2 && p[2].hasPrefix("#") ? p[2] : colors[0]
        return (key, color)
    }

    static func symbol(_ key: String) -> String {
        if let i = keys.firstIndex(of: key) { return symbols[i] }
        return symbols[0]
    }

    static func image(_ spec: String) -> UIImage? {
        guard spec.hasPrefix("img:") else { return nil }
        if let c = imageCache[spec] { return c }
        guard let data = Data(base64Encoded: String(spec.dropFirst(4))), let img = UIImage(data: data) else { return nil }
        imageCache[spec] = img
        return img
    }

    static func defaultKey(_ group: String) -> String {
        switch group {
        case "Кардио": return "heart"
        case "Пресс": return "core"
        case "Ноги": return "leg"
        case "Руки": return "arm"
        default: return "dumbbell"
        }
    }

    // квадрат 160×160 PNG из любой картинки
    static func encode(_ image: UIImage) -> String? {
        let size = CGSize(width: 160, height: 160)
        let r = UIGraphicsImageRenderer(size: size)
        let out = r.image { _ in
            let s = image.size
            let scale = max(size.width / max(1, s.width), size.height / max(1, s.height))
            let w = s.width * scale, h = s.height * scale
            image.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        guard let png = out.pngData() else { return nil }
        return "img:" + png.base64EncodedString()
    }
}

// цвет мышцы — как на компьютере
enum MuscleTint {
    static func color(_ name: String) -> Color {
        let n = name.lowercased()
        func has(_ s: String) -> Bool { n.contains(s) }
        if has("вынослив") || has("серд") { return Color(hex: 0xFF453A) }
        if has("бедр") || has("квадр") || has("ягод") || has("икр") || has("приводящ") || has("камбал") || n == "ноги" { return Color(hex: 0x30D158) }
        if has("шея") || has("шеи") { return Color(hex: 0x64D2FF) }
        if has("дельт") || n == "плечи" || has("ротатор") { return Color(hex: 0xFF9F0A) }
        if has("груд") { return Color(hex: 0xFF375F) }
        if has("широч") || has("спин") || has("ромб") || has("трапец") || has("кругл") { return Color(hex: 0x0A84FF) }
        if has("пресс") || has("живот") || n == "кор" || has("косые") { return Color(hex: 0xFFD60A) }
        if has("бицепс") || has("трицепс") || has("плеч") || has("предплеч") || n == "руки" { return Color(hex: 0xBF5AF2) }
        return Color(hex: 0x8E8E93)
    }
}

// Значок упражнения: своя картинка, значок с цветом или значок группы
struct ExerciseIconView: View {
    let e: LibraryExercise?
    var size: CGFloat = 40
    var spec: String? = nil

    var body: some View {
        let s = spec ?? e?.icon ?? ""
        let radius = size * 0.28
        Group {
            if let img = ExIcons.image(s) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            } else {
                let parsed = ExIcons.parse(s)
                let key = parsed?.key ?? ExIcons.defaultKey(e?.group ?? "")
                let color = parsed.map { Color(hexString: $0.color) } ?? MuscleTint.color(e?.primary.first ?? e?.group ?? "")
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: ExIcons.symbol(key))
                            .font(.system(size: size * 0.46, weight: .semibold))
                            .foregroundStyle(.white)
                    )
            }
        }
    }
}
