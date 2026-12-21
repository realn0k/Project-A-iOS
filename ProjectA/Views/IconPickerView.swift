import SwiftUI
import PhotosUI
import UIKit

// Иконки приложения: готовые варианты и свои (свои добавляются в приложение при сборке)
enum AppIcons {
    struct Choice: Identifiable {
        let key: String?          // nil — основная иконка
        let title: String
        var id: String { key ?? "AppIcon" }
        var preview: String { "Preview-" + (key ?? "AppIcon") }
    }

    static let presets: [Choice] = [
        Choice(key: nil, title: tr("Синяя", "Blue")),
        Choice(key: "AppIcon-Midnight", title: tr("Полночь", "Midnight")),
        Choice(key: "AppIcon-Graphite", title: tr("Графит A", "Graphite A")),
        Choice(key: "AppIcon-Black", title: tr("Чёрная", "Black")),
        Choice(key: "AppIcon-Green", title: tr("Зелёная", "Green")),
        Choice(key: "AppIcon-Orange", title: tr("Огонь", "Fire")),
        Choice(key: "AppIcon-Purple", title: tr("Фиолетовая", "Purple")),
        Choice(key: "AppIcon-Red", title: tr("Красная", "Red")),
        Choice(key: "AppIcon-Light", title: tr("Светлая", "Light"))
    ]

    // альтернативные иконки, которые реально есть в этой сборке
    static var available: Set<String> {
        guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
              let alt = icons["CFBundleAlternateIcons"] as? [String: Any] else { return [] }
        return Set(alt.keys)
    }

    static var custom: [Choice] {
        available.filter { $0.hasPrefix("AppIcon-Custom") }.sorted().enumerated().map { i, key in
            Choice(key: key, title: tr("Своя \(i + 1)","Custom \(i + 1)"))
        }
    }

    static func image(_ name: String) -> UIImage {
        UIImage(named: name) ?? UIImage(systemName: "app.dashed") ?? UIImage()
    }
}

struct IconPickerView: View {
    @EnvironmentObject var sync: SyncService
    @State private var current: String? = UIApplication.shared.alternateIconName
    @State private var message = ""
    @State private var messageError = false
    @State private var photo: PhotosPickerItem? = nil
    @State private var customImage: UIImage? = nil
    @State private var customFile: URL? = nil
    @State private var sending = false

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 14)]

    var body: some View {
        let available = AppIcons.available
        Form {
            Section {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(AppIcons.presets + AppIcons.custom) { c in
                        let enabled = c.key == nil || available.contains(c.key ?? "")
                        Button {
                            choose(c)
                        } label: {
                            VStack(spacing: 6) {
                                Image(uiImage: AppIcons.image(c.preview))
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 64, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                                            .strokeBorder(current == c.key ? Color.accentColor : Color.white.opacity(0.1), lineWidth: current == c.key ? 3 : 1)
                                    )
                                Text(c.title)
                                    .font(.caption)
                                    .foregroundStyle(current == c.key ? Color.accentColor : Color.primary)
                            }
                            .opacity(enabled ? 1 : 0.35)
                        }
                        .buttonStyle(.plain)
                        .disabled(!enabled)
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text(tr("Готовые", "Ready"))
            } footer: {
                if !UIApplication.shared.supportsAlternateIcons || available.isEmpty {
                    Text(tr("В этой сборке смена иконки недоступна — обнови приложение.", "In this assembly, the icon change is not available; it is a new application."))
                } else {
                    Text(tr("iOS покажет короткое сообщение о смене иконки — это нормально.", "iOS will show a short message about changing icons, which is normal."))
                }
            }

            if !message.isEmpty {
                Section {
                    Label(message, systemImage: messageError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(messageError ? Color.warnOrange : Color.okGreen)
                        .font(.subheadline)
                }
            }

            Section {
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(tr("Выбрать картинку", "Select image"), systemImage: "photo.on.rectangle")
                }
                if let img = customImage {
                    HStack(spacing: 14) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        Text(tr("Так будет выглядеть иконка (обрезана по центру в квадрат).", "It's going to look like a icon (scalved in a square)."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        Task { @MainActor in await send() }
                    } label: {
                        HStack {
                            Label(tr("Отправить на компьютер", "Send to Computer"), systemImage: "desktopcomputer")
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(!sync.paired || sending)
                    if let f = customFile {
                        ShareLink(item: f) {
                            Label(tr("Сохранить или отправить файл", "Save or Send File"), systemImage: "square.and.arrow.up")
                        }
                    }
                }
            } header: {
                Text(tr("Своя иконка", "My own icon"))
            } footer: {
                Text(tr("iOS не даёт поставить любую картинку на иконку прямо из приложения: своя иконка встраивается в сборку. Отправь картинку на компьютер — она ляжет в папку «Project A iOS/CustomIcons». Опубликуй изменения в GitHub Desktop, установи новую сборку — и она появится в «Готовых» как «Своя».", "iOS requires custom icons to be bundled with the app. Send your image to the computer to save it in Project A iOS/CustomIcons. Push the changes in GitHub Desktop and install the new build. Look for Custom in the icon list."))
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Своя иконка сразу, без сборки", "My own icon at once, no assembly.")).font(.subheadline.weight(.semibold))
                    Text(tr("Быстрые команды → «+» → «Открыть приложение» → Project A → значок «Поделиться» → «На экран Домой» → нажми на иконку и выбери фото. Старую иконку можно убрать в библиотеку приложений.", "Quick commands ♪+ ♪ Open app ♪ ♪ A ♪ ♪ Share ♪ On the screen of the house ♪ press the icon and pick a photo. The old icon can be removed from the application library."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .themedList()
        .navigationTitle(tr("Иконка приложения", "App icon"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photo) { _, item in
            guard let item = item else { return }
            Task { @MainActor in await load(item) }
        }
    }

    private func choose(_ c: AppIcons.Choice) {
        guard !UserDefaults.standard.bool(forKey:"lcMode"), UIApplication.shared.supportsAlternateIcons else {
            say(tr("Смена иконки на этом устройстве недоступна", "The change of icon on this device is not available"), error: true)
            return
        }
        UIApplication.shared.setAlternateIconName(c.key) { error in
            Task { @MainActor in
                if let error = error {
                    say(tr("Не получилось: ", "It didn't work out: ") + error.localizedDescription, error: true)
                } else {
                    current = c.key
                    Haptic.done()
                    say(tr("Иконка «\(c.title)» установлена","Icon “\(c.title)” applied"), error: false)
                }
            }
        }
    }

    private func say(_ text: String, error: Bool) {
        message = text
        messageError = error
    }

    private func load(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), let src = UIImage(data: data) else {
            say(tr("Не удалось открыть картинку", "Could not open image"), error: true)
            return
        }
        let side = min(src.size.width, src.size.height)
        let crop = CGRect(x: (src.size.width - side) / 2, y: (src.size.height - side) / 2, width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1024), format: format)
        let out = renderer.image { _ in
            let scale = 1024 / side
            src.draw(in: CGRect(x: -crop.origin.x * scale, y: -crop.origin.y * scale,
                                width: src.size.width * scale, height: src.size.height * scale))
        }
        customImage = out
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent(tr("Иконки", "Iconki"), isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("project-a-icon.png")
        if let png = out.pngData() {
            try? png.write(to: url, options: .atomic)
            customFile = url
        }
        say(tr("Картинка готова", "The picture is ready."), error: false)
    }

    private func send() async {
        guard let img = customImage, let png = img.pngData() else { return }
        sending = true
        do {
            let text = try await PCClient.sendIcon(host: sync.host, code: sync.code, png: png)
            say(text, error: false)
        } catch {
            say(error.localizedDescription, error: true)
        }
        sending = false
    }
}
