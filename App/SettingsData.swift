import SwiftUI
import UniformTypeIdentifiers

// MARK: Passcode

struct LockPage: View {
    @State private var lock = Lock.shared
    @State private var setup: Setup?

    private enum Setup: Int, Identifiable {
        case set, remove
        var id: Int { rawValue }
    }

    var body: some View {
        @Bindable var lock = lock
        List {
            Section {
                Toggle(isOn: Binding(get: { lock.enabled }, set: { setup = $0 ? .set : .remove })) { NavRow(title: L("Код-пароль при входе", "Ask for a passcode"), icon: "lock.fill", color: "#0A84FF") }
                if lock.enabled {
                    Button(L("Сменить код", "Change the passcode"), systemImage: "key.fill") { setup = .set }
                    Picker(L("Спрашивать", "Ask"), selection: $lock.after) {
                        Text(L("Сразу", "At once")).tag(0)
                        ForEach([1, 5, 15, 60], id: \.self) { Text(L("Через \(Fmt.duration(minutes: $0))", "After \(Fmt.duration(minutes: $0))")).tag($0) }
                    }
                    if !lock.bioName.isEmpty { Toggle(lock.bioName, isOn: $lock.biometrics) }
                }
            } footer: {
                Text(L("Четыре цифры. Код хранится только на этом iPhone. Если забудешь его, поможет лишь переустановка приложения, поэтому держи свежую копию данных.", "Four digits, kept on this iPhone only. If you forget them, only reinstalling helps, so keep a fresh backup."))
            }
            .rowBackground()
        }
        .page(SettingsPage.lock.title, inline: true)
        .animation(Motion.spring, value: lock.enabled)
        .onAppear { lock.lookForBiometrics() }
        .sheet(item: $setup) { PinSetup(remove: $0 == .remove) }
    }
}

// MARK: Computer

struct ComputerPage: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var sync = Sync.shared
    @State private var asking: Ask?
    @State private var share: ShareItem?
    @State private var picking = false
    /// Files that were copied with a cable.
    @State private var copied: [URL] = []

    private enum Ask: Int, Identifiable {
        case load, send
        var id: Int { rawValue }
    }

    var body: some View {
        @Bindable var prefs = prefs
        List {
            Section { state }.rowBackground()
            connection
            Section {
                Picker(L("Обмен данными", "Exchange"), selection: $prefs.syncMode) {
                    Text(L("Сразу", "Live")).tag("live")
                    Text(L("При открытии", "On opening")).tag("open")
                    Text(L("Вручную", "By hand")).tag("off")
                }
                .pickerStyle(.segmented)
                Toggle(L("Отправлять дневник", "Send the journal"), isOn: $prefs.shareJournal)
            } header: { Text(L("Автосинхронизация", "Automatic exchange")) } footer: { Text(explain) }
            .rowBackground()
            if sync.ready { manual }
            files
        }
        .page(SettingsPage.computer.title, inline: true)
        .keyboardDone()
        .onAppear {
            let all = (try? FileManager.default.contentsOfDirectory(at: Disk.documents, includingPropertiesForKeys: nil)) ?? []
            copied = all.filter { $0.pathExtension.lowercased() == "pab" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        }
        // Typing a code restarts the exchange only when the user stops.
        .task(id: "\(prefs.pcHost)|\(prefs.pcCode)|\(prefs.syncMode)") {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { sync.start() }
        }
        .confirmationDialog(asking == .send ? L("Отправить на компьютер?", "Send to the computer?") : L("Загрузить с компьютера?", "Load from the computer?"), isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { a in
            Button(a == .send ? L("Отправить", "Send") : L("Загрузить", "Load")) { Task { if a == .send { await sync.pushNow() } else { await sync.pullNow() } } }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: { a in
            Text(a == .send ? L("На компьютере обновятся данные, изменённые на iPhone. Копия старых сохранится на компьютере.", "Data changed on the iPhone will be updated on the computer, which keeps a copy of the old data.")
                : L("Данные на iPhone заменятся данными с компьютера, задачи объединятся. Копия сохранится в «Файлах».", "Data on the iPhone will be replaced and tasks merged. A copy is kept in Files."))
        }
        .sheet(item: $share) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { result in if let url = try? result.get() { Router.shared.open(url) } }
    }

    private var state: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill((sync.good ? Color.good : Color.secondary).opacity(0.16)).frame(width: 50, height: 50)
                if sync.busy || sync.scanning { ProgressView() } else {
                    Image(systemName: sync.good ? "checkmark.icloud.fill" : sync.ready ? "desktopcomputer.trianglebadge.exclamationmark" : "desktopcomputer").font(.title3).foregroundStyle(sync.good ? Color.good : .secondary).contentTransition(.symbolEffect(.replace))
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(sync.pc?.name.isEmpty == false ? sync.pc!.name : L("Project A для Windows", "Project A for Windows")).font(.headline)
                Text(sync.status.isEmpty ? L("Найди компьютер и введи код", "Find the computer and enter the code") : sync.status).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
        .animation(Motion.spring, value: sync.status)
    }

    private var connection: some View {
        @Bindable var prefs = prefs
        return Section {
            Button { Task { await sync.scan() } } label: {
                HStack {
                    Label(sync.scanning ? L("Ищу в сети…", "Searching…") : L("Найти компьютер", "Find the computer"), systemImage: "magnifyingglass")
                    Spacer()
                    if sync.scanning { ProgressView() }
                }
            }
            .disabled(sync.scanning)
            ForEach(sync.found) { f in
                Button { Haptic.select(); prefs.pcHost = f.host } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(f.name.isEmpty ? L("Компьютер", "Computer") : f.name)
                            Text(f.host).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if prefs.pcHost == f.host { Image(systemName: "checkmark").foregroundStyle(Color.accent) }
                    }
                }
                .foregroundStyle(.primary)
            }
            LabeledContent(L("Адрес", "Address")) { TextField("192.168.0.10", text: $prefs.pcHost).keyboardType(.numbersAndPunctuation).autocorrectionDisabled().textInputAutocapitalization(.never).multilineTextAlignment(.trailing) }
            LabeledContent(L("Код", "Code")) { TextField(L("6 цифр", "6 digits"), text: $prefs.pcCode).keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit() }
        } header: { Text(L("Подключение", "Connection")) } footer: {
            Text(L("На компьютере: Project A → Настройки → iPhone. Там адрес и код. Подойдёт общая сеть Wi-Fi или режим модема iPhone.", "On the computer: Project A → Settings → iPhone shows the address and the code. One Wi-Fi network or the iPhone hotspot will do."))
        }
        .rowBackground()
    }

    private var explain: String {
        switch prefs.syncMode {
        case "live": return L("Пока приложение открыто, изменения уходят на компьютер и приходят с него за несколько секунд. Без дневника на компьютер попадают только отметки о задачах.", "While the app is open, changes travel both ways within seconds. Without the journal only task marks reach the computer.")
        case "off": return L("Данные уходят и приходят только по кнопкам «Загрузить» и «Отправить».", "Data moves only with the Load and Send buttons.")
        default: return L("Обмен при открытии и сворачивании приложения. Меньше трафика и расхода батареи.", "Exchange when the app is opened and closed. Less traffic and battery use.")
        }
    }

    private var manual: some View {
        Section {
            Button(L("Загрузить с компьютера", "Load from the computer"), systemImage: "square.and.arrow.down") { asking = .load }.disabled(sync.busy)
            Button(L("Отправить на компьютер", "Send to the computer"), systemImage: "square.and.arrow.up") { asking = .send }.disabled(sync.busy)
        } header: { Text(L("Вручную", "By hand")) } footer: {
            let last = prefs.lastPull.isEmpty ? L("Ещё не загружали с компьютера.", "Nothing was loaded from the computer yet.") : L("Последняя загрузка: \(prefs.lastPull).", "Last load: \(prefs.lastPull).")
            Text(last + " " + (sync.pending ? L("Изменённых файлов на iPhone: \(store.changedFiles.count).", "Changed files on the iPhone: \(store.changedFiles.count).") : L("Новых изменений нет.", "No new changes.")))
        }
        .rowBackground()
    }

    private var files: some View {
        Section {
            Button(L("Создать файл для компьютера", "Make a file for the computer"), systemImage: "doc.badge.arrow.up") {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("ProjectA-iPhone-\(store.today.key).pab")
                if (try? Data(store.exchangeText(auto: false).utf8).write(to: url, options: .atomic)) != nil { share = ShareItem(url: url) }
            }
            Button(L("Открыть файл с компьютера", "Open a file from the computer"), systemImage: "arrow.down.doc") { picking = true }
            ForEach(copied, id: \.self) { url in Button(url.lastPathComponent, systemImage: "doc.text") { Router.shared.open(url) } }
        } header: { Text(L("Через файл", "With a file")) } footer: {
            Text(L("Запасной способ без сети: Telegram, почта, облако или кабель. На компьютере это кнопки «Файл с iPhone…» и «Файл для iPhone…». Файл, который ты положишь в Project A через «Устройства Apple» или iTunes, появится здесь.", "A way without a network: a messenger, mail, a cloud or a cable. On the computer use “File from iPhone…” and “File for iPhone…”. A file put into Project A with Apple Devices or iTunes shows up here."))
        }
        .rowBackground()
    }
}

// MARK: Updates

struct UpdatePage: View {
    @Environment(Prefs.self) private var prefs
    @State private var note = ""
    @State private var fresh: Sync.Update?
    @State private var busy = false
    @State private var share: ShareItem?
    @State private var local: [URL] = []

    var body: some View {
        @Bindable var prefs = prefs
        List {
            Section {
                LabeledContent(L("Установлена версия", "Installed version"), value: "\(AppInfo.version) (\(AppInfo.build))")
                if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary) }
                if busy { ProgressView() }
                if let fresh {
                    if let url = fresh.url { Button(L("Установить \(fresh.title)", "Install \(fresh.title)"), systemImage: "arrow.down.app.fill") { install(url) }.disabled(busy) }
                    Button(L("Скачать файл", "Download the file") + size(fresh), systemImage: "arrow.down.circle") { download(fresh) }.disabled(busy)
                }
            } footer: { Text(L("Новая версия ставится поверх старой, данные остаются.", "A new version installs over the old one and keeps the data.")) }
            .rowBackground()
            Section {
                LabeledContent(L("Репозиторий", "Repository")) { TextField(L("имя/репозиторий", "name/repository"), text: $prefs.githubRepo).autocorrectionDisabled().textInputAutocapitalization(.never).multilineTextAlignment(.trailing) }
                Button(L("Проверить на GitHub", "Check GitHub"), systemImage: "arrow.clockwise") { github() }.disabled(busy || prefs.githubRepo.isEmpty)
                Toggle(L("Проверять раз в день", "Check once a day"), isOn: $prefs.checkUpdates)
            } header: { Text("GitHub") } footer: { Text(L("Работает только с открытым репозиторием. Установка идёт через AltStore.", "Works with a public repository only. AltStore does the installation.")) }
            .rowBackground()
            Section(L("Компьютер", "Computer")) {
                Button(L("Проверить на компьютере", "Check the computer"), systemImage: "desktopcomputer") { computer() }.disabled(busy || !Sync.shared.ready)
            }
            .rowBackground()
            if !local.isEmpty {
                Section {
                    ForEach(local, id: \.self) { url in Button(url.lastPathComponent, systemImage: "shippingbox.fill") { share = ShareItem(url: url) } }
                        .onDelete { set in
                            for i in set { try? FileManager.default.removeItem(at: local[i]) }
                            look()
                        }
                } header: { Text(L("Файлы .ipa в Project A", ".ipa files in Project A")) } footer: { Text(L("Нажми на файл и выбери AltStore. AltServer на компьютере должен быть запущен.", "Tap a file and choose AltStore. AltServer has to run on the computer.")) }
                .rowBackground()
            }
        }
        .page(SettingsPage.updates.title, inline: true)
        .animation(Motion.spring, value: note)
        .sheet(item: $share) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .onAppear(perform: look)
    }

    /// Files copied with iTunes land in the documents folder.
    private func look() {
        // The folder is named in the language that was on at the time.
        var found: [URL] = []
        for name in ["", "Обновления", "Updates"] {
            let folder = name.isEmpty ? Disk.documents : Disk.documents.appendingPathComponent(name, isDirectory: true)
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            found += files.filter { $0.pathExtension.lowercased() == "ipa" }
        }
        local = found.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func size(_ u: Sync.Update) -> String {
        u.size > 0 ? " · " + ByteCountFormatter.string(fromByteCount: Int64(u.size), countStyle: .file) : ""
    }

    private func github() {
        busy = true
        note = L("Спрашиваю GitHub…", "Asking GitHub…")
        Task { @MainActor in
            switch await Sync.shared.checkGitHub() {
            case .success(let u): show(u)
            case .failure(let error):
                fresh = nil
                if case Sync.Failure.http(404, _) = error { note = L("На GitHub нет сборок, или репозиторий закрытый.", "No builds on GitHub, or the repository is private.") } else { note = error.localizedDescription }
            }
            busy = false
        }
    }

    private func computer() {
        busy = true
        note = L("Спрашиваю компьютер…", "Asking the computer…")
        Task { @MainActor in
            switch await Sync.shared.checkComputer() {
            case .success(let u):
                fresh = nil
                if let u { show(u) } else { note = L("На компьютере не выбрано обновление.", "No update is chosen on the computer.") }
            case .failure(let error): note = error.localizedDescription
            }
            busy = false
        }
    }

    private func show(_ u: Sync.Update) {
        fresh = u.isNewer ? u : nil
        note = u.isNewer ? L("Есть новая версия \(u.title).", "Version \(u.title) is available.") : L("Это последняя версия.", "This is the latest version.")
    }

    private func download(_ u: Sync.Update) {
        busy = true
        note = L("Скачиваю…", "Downloading…")
        Task { @MainActor in
            do {
                let url = try await Sync.shared.download(u)
                note = L("Файл лежит в «Файлах» → Project A. Выбери для него AltStore.", "The file is in Files → Project A. Choose AltStore for it.")
                look()
                share = ShareItem(url: url)
            } catch { note = error.localizedDescription }
            busy = false
        }
    }

    /// AltStore takes a link; without it the file opens in the browser.
    private func install(_ link: URL) {
        var c = URLComponents(string: "altstore://install")
        c?.queryItems = [URLQueryItem(name: "url", value: link.absoluteString)]
        guard let url = c?.url else { return }
        UIApplication.shared.open(url) { ok in if !ok { UIApplication.shared.open(link) } }
    }
}

// MARK: Backups

struct BackupPage: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var files: [File] = []
    @State private var share: ShareItem?
    @State private var picking = false
    @State private var saved = false

    private struct File: Identifiable {
        var url: URL
        var date: Date
        var size: Int
        var id: URL { url }

        var title: String {
            let name = url.deletingPathExtension().lastPathComponent
            if name.hasPrefix("auto-") { return L("Автоматическая", "Automatic") }
            if name.hasPrefix("before-load") { return L("Перед загрузкой данных", "Before loading data") }
            if name.hasPrefix("before-reset") { return L("Перед сбросом", "Before a reset") }
            if name.hasPrefix("ProjectA-20") { return L("Сделана вручную", "Made by hand") }
            return name
        }
    }

    var body: some View {
        @Bindable var prefs = prefs
        List {
            Section {
                Button {
                    if let url = store.saveBackup(name: "ProjectA") {
                        Haptic.success()
                        share = ShareItem(url: url)
                        look()
                    } else { Haptic.warning(); Snack.shared.show(L("Не удалось создать копию", "The backup failed"), icon: "exclamationmark.triangle.fill") }
                } label: { Label(L("Сделать копию и отправить", "Back up and share"), systemImage: "square.and.arrow.up") }
                Button(L("Восстановить из файла…", "Restore from a file…"), systemImage: "arrow.counterclockwise") { picking = true }
                Toggle(L("Копия каждый день", "A copy every day"), isOn: $prefs.autoBackup)
            } footer: {
                Text(L("Копия — один файл .pab со всеми данными, его понимает и Project A для Windows. Фотографии прогресса в него не входят. Файлы лежат в приложении «Файлы» → На iPhone → Project A → Backups. Удаление приложения сотрёт и их, поэтому храни копию ещё где-нибудь.", "A backup is one .pab file with all data; Project A for Windows reads it too. Progress photos are not inside. The files are in the Files app → On My iPhone → Project A → Backups. Deleting the app deletes them too, so keep a copy elsewhere."))
            }
            .rowBackground()
            Section(L("Копии на этом iPhone", "Backups on this iPhone")) {
                ForEach(files) { f in
                    Button { restore(f.url) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.title)
                                Text("\(Names.relative(Day(f.date), today: store.today)), \(Clock.text(Clock.minutes(of: f.date))) · \(ByteCountFormatter.string(fromByteCount: Int64(f.size), countStyle: .file))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.counterclockwise").font(.footnote).foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .swipeActions {
                        Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) { try? FileManager.default.removeItem(at: f.url); look() }
                        Button(L("Отправить", "Share"), systemImage: "square.and.arrow.up") { share = ShareItem(url: f.url) }.tint(.accent)
                    }
                }
                if files.isEmpty { Text(L("Пока нет", "None yet")).foregroundStyle(.secondary) }
            }
            .rowBackground()
        }
        .page(SettingsPage.backup.title, inline: true)
        .sheet(item: $share) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { result in if let url = try? result.get() { Router.shared.open(url) } }
        .onAppear(perform: look)
    }

    private func look() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        var out: [File] = []
        for folder in [Disk.backups, Disk.documents] {
            for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? [] where url.pathExtension.lowercased() == "pab" {
                let v = try? url.resourceValues(forKeys: Set(keys))
                out.append(File(url: url, date: v?.contentModificationDate ?? .distantPast, size: v?.fileSize ?? 0))
            }
        }
        files = out.sorted { $0.date > $1.date }
    }

    private func restore(_ url: URL) {
        guard let data = try? Data(contentsOf: url), let content = Backup.parse(String(decoding: data, as: UTF8.self)) else {
            Haptic.warning()
            Snack.shared.show(L("Файл не читается", "The file cannot be read"), icon: "exclamationmark.triangle.fill")
            return
        }
        Router.shared.offer(content)
    }
}

// MARK: Tables

struct ExportPage: View {
    @Environment(Store.self) private var store
    @State private var share: Files?

    private struct Files: Identifiable {
        let id = UUID()
        var urls: [URL]
    }

    var body: some View {
        List {
            Section {
                ForEach(ExportKind.allCases) { k in
                    Button { send([k]) } label: { HStack { NavRow(title: k.title, icon: k.icon, color: k.color); Spacer(); Image(systemName: "square.and.arrow.up").font(.footnote).foregroundStyle(.tertiary) } }
                        .foregroundStyle(.primary)
                }
            } footer: { Text(L("Файлы .csv открываются в Excel, Numbers и Google Таблицах.", ".csv files open in Excel, Numbers and Google Sheets.")) }
            .rowBackground()
            Section { Button(L("Все таблицы сразу", "All tables at once"), systemImage: "square.and.arrow.up.on.square") { send(ExportKind.allCases) } }.rowBackground()
        }
        .page(SettingsPage.export.title, inline: true)
        .sheet(item: $share) { ShareSheet(items: $0.urls).presentationDetents([.medium, .large]) }
    }

    private func send(_ kinds: [ExportKind]) {
        let urls = kinds.compactMap { store.exportFile($0) }
        if urls.isEmpty { Haptic.warning(); Snack.shared.show(L("Здесь пока нет записей", "Nothing to export yet"), icon: "tray") } else { Haptic.tap(); share = Files(urls: urls) }
    }
}

// MARK: Reset

struct ResetPage: View {
    @Environment(Store.self) private var store
    @State private var picked: Set<Store.Part> = []
    @State private var asking = false
    @State private var wiping = false
    @State private var sure = false
    @State private var finished = false

    var body: some View {
        List {
            Section {
                ForEach(Store.Part.allCases) { p in
                    Button {
                        Haptic.select()
                        if picked.remove(p) == nil { picked.insert(p) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: picked.contains(p) ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(picked.contains(p) ? Color.bad : .secondary).contentTransition(.symbolEffect(.replace))
                            Text(p.title)
                        }
                    }
                    .foregroundStyle(.primary)
                }
                Button(L("Сбросить выбранное", "Reset the selected"), role: .destructive) { asking = true }.disabled(picked.isEmpty).foregroundStyle(picked.isEmpty ? Color.secondary : .bad)
            } header: { Text(L("По частям", "By parts")) } footer: {
                Text(L("Перед сбросом копия сохранится в «Файлах». Если потом отправить данные на компьютер, сброс перейдёт и туда.", "A copy is saved in Files first. If you then send data to the computer, the reset goes there too."))
            }
            .rowBackground()
            Section {
                Button(L("Сбросить приложение полностью", "Reset the whole app"), role: .destructive) { wiping = true }.foregroundStyle(Color.bad)
            } footer: {
                Text(L("Удалит все данные, фото, настройки, код-пароль и связь с компьютером. Копии в «Файлах» останутся. Данные на компьютере не изменятся.", "Deletes all data, photos, settings, the passcode and the link to the computer. Backups in Files stay. Data on the computer does not change."))
            }
            .rowBackground()
        }
        .page(SettingsPage.reset.title, inline: true)
        .confirmationDialog(L("Сбросить выбранное?", "Reset the selected?"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("Сбросить", "Reset"), role: .destructive) {
                Motion.run { store.reset(picked) }
                picked = []
                Haptic.warning()
                Snack.shared.show(L("Готово. Копия в «Файлах».", "Done. A copy is in Files."))
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: { Text(Store.Part.allCases.filter(picked.contains).map(\.title).joined(separator: ", ")) }
        .confirmationDialog(L("Сбросить приложение полностью?", "Reset the whole app?"), isPresented: $wiping, titleVisibility: .visible) {
            Button(L("Да, удалить всё", "Yes, delete everything"), role: .destructive) { sure = true }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: { Text(L("Перед удалением сохраню копию данных в «Файлах». Фотографии прогресса вернуть будет нельзя.", "A copy of the data is saved in Files first. Progress photos cannot be brought back.")) }
        .alert(L("Точно удалить всё?", "Delete everything?"), isPresented: $sure) {
            Button(L("Удалить", "Delete"), role: .destructive) { Launch.wipe(); finished = true }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        }
        .alert(L("Готово", "Done"), isPresented: $finished) {
            // A clean start is the only way to forget the settings held in memory.
            Button(L("Закрыть приложение", "Close the app")) { exit(0) }
        } message: { Text(L("Открой Project A заново, и он будет как новый.", "Open Project A again to start fresh.")) }
    }
}
