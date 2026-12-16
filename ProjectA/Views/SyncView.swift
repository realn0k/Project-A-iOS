import SwiftUI
import UniformTypeIdentifiers

struct SyncView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService

    @State private var confirmPull = false
    @State private var confirmPush = false
    @State private var exportURL: URL? = nil
    @State private var importing = false
    @State private var localIPAs: [URL] = []
    @State private var localFiles: [URL] = []
    @State private var fileToLoad: URL? = nil

    private static let dataType = UTType(exportedAs: "com.alikhan.projecta.data")

    var body: some View {
            Form {
                computerSection
                autoSection
                dataSection
                if !sync.message.isEmpty {
                    Section {
                        Label(sync.message, systemImage: sync.messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(sync.messageIsError ? Color.warnOrange : Color.okGreen)
                            .font(.subheadline)
                    }
                }
                fileSection
                updateSection
                Section {
                    LabeledContent("Версия", value: AppInfo.label)
                    LabeledContent("Компьютер", value: computerVersion)
                } header: {
                    Text("О приложении")
                } footer: {
                    Text("Данные хранятся на iPhone и синхронизируются с компьютером автоматически или по кнопке. Изменения с iPhone (тренировки, питание, добавки, программы, профиль) уходят на компьютер.")
                }
            }
            .navigationTitle("Компьютер")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: refreshFiles)
            .refreshable {
                refreshFiles()
                await sync.poll()
            }
            .confirmationDialog("Загрузить с компьютера?", isPresented: $confirmPull, titleVisibility: .visible) {
                Button("Загрузить и заменить") { Task { await sync.pull(store) } }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Данные на iPhone заменятся данными с компьютера." + (store.changedFiles.isEmpty ? "" : " Неотправленные изменения с iPhone пропадут."))
            }
            .confirmationDialog("Отправить на компьютер?", isPresented: $confirmPush, titleVisibility: .visible) {
                Button("Отправить") { Task { await sync.push(store) } }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("На компьютере обновятся тренировки, отметки и записи, сделанные на iPhone. Копия старых данных сохранится на компьютере.")
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [SyncView.dataType, .data, .plainText]) { result in
                if case .success(let url) = result { fileToLoad = url }
            }
            .alert("Загрузить данные из файла?", isPresented: fileBinding) {
                Button("Загрузить", role: .destructive) {
                    if let u = fileToLoad { sync.importFile(u, store) }
                    fileToLoad = nil
                }
                Button("Отмена", role: .cancel) { fileToLoad = nil }
            } message: {
                Text("Данные на iPhone заменятся данными из «\(fileToLoad?.lastPathComponent ?? "")».")
            }
            .themedList()
    }

    private var statusText: String {
        if sync.online {
            if let changed = sync.pc?.changed, !changed.isEmpty { return "на связи · данные от " + changed }
            return "на связи"
        }
        return sync.host.isEmpty ? "не выбран" : "не отвечает"
    }

    private var computerVersion: String {
        if let app = sync.pc?.app, !app.isEmpty { return "Project A " + app }
        return "—"
    }

    private var fileBinding: Binding<Bool> {
        Binding(get: { fileToLoad != nil }, set: { if !$0 { fileToLoad = nil } })
    }

    // MARK: компьютер

    private var computerSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 26))
                    .foregroundStyle(sync.online ? Color.accentColor : Color.secondary)
                    .frame(width: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sync.pcTitle).font(.headline)
                    HStack(spacing: 6) {
                        Circle().fill(sync.online ? Color.okGreen : Color.secondary).frame(width: 8, height: 8)
                        Text(statusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)

            HStack {
                Text("Адрес")
                TextField("192.168.1.10", text: $sync.host)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            HStack {
                Text("Код")
                TextField("6 цифр", text: $sync.code)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .onChange(of: sync.code) { _, v in
                        let digits = String(v.filter { $0.isNumber }.prefix(6))
                        if digits != v { sync.code = digits }
                    }
            }
            Button {
                Task { await sync.scan() }
            } label: {
                HStack {
                    Label("Найти компьютер", systemImage: "magnifyingglass")
                    Spacer()
                    if sync.scanning { ProgressView() }
                }
            }
            .disabled(sync.scanning)
            if sync.found.count > 1 {
                ForEach(sync.found, id: \.host) { pc in
                    Button {
                        sync.choose(pc)
                    } label: {
                        HStack {
                            Text(pc.name).foregroundStyle(Color.primary)
                            Spacer()
                            Text(pc.host).foregroundStyle(.secondary).font(.footnote)
                            if pc.host == sync.host { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                    }
                }
            }
        } header: {
            Text("Компьютер")
        } footer: {
            Text("На компьютере: Project A → Настройки → iPhone. Там адрес и код. Подойдёт общая Wi-Fi сеть или режим модема iPhone — компьютер подключается к нему по USB-кабелю, Bluetooth или Wi-Fi.")
        }
    }

    // MARK: автосинхронизация

    private var autoSection: some View {
        Section {
            Picker("Режим", selection: $sync.mode) {
                ForEach(SyncService.modes, id: \.self) { m in
                    Text(SyncService.modeTitle(m)).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            if sync.mode != "off" {
                HStack(spacing: 10) {
                    Image(systemName: autoIcon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(autoColor)
                        .symbolEffect(.pulse, isActive: sync.autoBusy)
                        .frame(width: 26)
                    Text(autoLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if sync.autoOn {
                        Button("Сейчас") {
                            Haptic.tap()
                            Task { await sync.autoSync(store) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .disabled(sync.autoBusy)
                    }
                }
                .animation(Motion.smooth, value: sync.autoBusy)
            }
        } header: {
            Text("Автосинхронизация")
        } footer: {
            Text(SyncModeHelp.text(sync.mode))
        }
    }

    private var autoLine: String {
        if !sync.paired { return "Сначала найди компьютер и введи код" }
        if !sync.syncedOnce { return "Один раз загрузи или отправь данные кнопкой ниже — дальше всё пойдёт само" }
        if sync.autoBusy { return "Синхронизирую…" }
        if !sync.autoStatus.isEmpty { return sync.autoStatus.prefix(1).uppercased() + String(sync.autoStatus.dropFirst()) }
        return "Включено"
    }

    private var autoIcon: String {
        if !sync.autoOn { return "pause.circle.fill" }
        if sync.autoBusy { return "arrow.triangle.2.circlepath" }
        if sync.autoStatus.hasPrefix("синхронизировано") { return "checkmark.circle.fill" }
        if sync.autoStatus.isEmpty { return "bolt.circle.fill" }
        return "exclamationmark.circle.fill"
    }

    private var autoColor: Color {
        if !sync.autoOn { return Color.secondary }
        if sync.autoStatus.hasPrefix("синхронизировано") || sync.autoStatus.isEmpty || sync.autoBusy { return Color.okGreen }
        return Color.warnOrange
    }

    // MARK: данные

    private var dataSection: some View {
        Section {
            Button {
                confirmPull = true
            } label: {
                syncButton("Загрузить с компьютера", "Компьютер → iPhone", "arrow.down.circle.fill")
            }
            .disabled(sync.busy || !sync.paired)
            Button {
                confirmPush = true
            } label: {
                syncButton("Отправить на компьютер", pushSubtitle, "arrow.up.circle.fill")
            }
            .disabled(sync.busy || !sync.paired)
            if sync.busy {
                HStack {
                    ProgressView()
                    Text("Синхронизирую…").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Данные")
        } footer: {
            Text(store.lastPull.isEmpty ? "Ещё не загружали с компьютера." : "Последняя загрузка с компьютера: \(store.lastPull).")
        }
    }

    private var pushSubtitle: String {
        store.changedFiles.isEmpty ? "iPhone → компьютер · изменений нет" : "iPhone → компьютер · изменено файлов: " + String(store.changedFiles.count)
    }

    private func syncButton(_ title: String, _ sub: String, _ icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Color.primary)
                Text(sub).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: файл

    private var fileSection: some View {
        Section {
            Button {
                exportURL = sync.exportFile(store)
            } label: {
                Label("Создать файл для компьютера", systemImage: "doc.badge.plus")
            }
            if let u = exportURL {
                ShareLink(item: u) {
                    Label("Отправить «\(u.lastPathComponent)»", systemImage: "square.and.arrow.up")
                }
            }
            Button {
                importing = true
            } label: {
                Label("Загрузить файл с компьютера…", systemImage: "doc.badge.arrow.up")
            }
            ForEach(localFiles, id: \.self) { u in
                Button {
                    fileToLoad = u
                } label: {
                    Label(u.lastPathComponent, systemImage: "doc.text")
                }
            }
        } header: {
            Text("Через файл (USB, iTunes, Telegram)")
        } footer: {
            Text("USB: на компьютере «Файл для iPhone…», затем в «Устройства Apple» или iTunes → iPhone → Файлы → Project A перетащи файл. Он появится здесь. Обратно — «Создать файл» и «Отправить», а на компьютере «Файл с iPhone…». Без iTunes подойдут Telegram, почта или облако.")
        }
    }

    // MARK: обновления

    private var updateSection: some View {
        Section {
            LabeledContent("Установлена", value: AppInfo.label)
            Button {
                Task { await sync.checkUpdates(fromGitHub: false) }
            } label: {
                Label("Проверить на компьютере", systemImage: "desktopcomputer")
            }
            .disabled(sync.checkingUpdate || !sync.paired)
            HStack {
                Text("GitHub")
                TextField("имя/репозиторий", text: $sync.repo)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            Button {
                Task { await sync.checkUpdates(fromGitHub: true) }
            } label: {
                Label("Проверить на GitHub", systemImage: "icloud.and.arrow.down")
            }
            .disabled(sync.checkingUpdate || sync.repo.isEmpty)
            if sync.checkingUpdate {
                HStack {
                    ProgressView()
                    Text("Подожди…").foregroundStyle(.secondary)
                }
            }
            if let up = sync.update {
                Button {
                    Task {
                        await sync.downloadUpdate()
                        refreshFiles()
                    }
                } label: {
                    Label("Скачать версию \(up.version)" + (up.size > 0 ? " · \(up.size / 1_048_576) МБ" : ""), systemImage: "arrow.down.app.fill")
                        .font(.headline)
                }
                .disabled(sync.checkingUpdate)
            }
            if let file = sync.downloaded {
                ShareLink(item: file) {
                    Label("Установить — выбери AltStore", systemImage: "square.and.arrow.up.on.square.fill")
                        .font(.headline)
                }
            }
            ForEach(localIPAs, id: \.self) { u in
                ShareLink(item: u) {
                    Label(u.lastPathComponent, systemImage: "app.badge")
                }
            }
        } header: {
            Text("Обновления приложения")
        } footer: {
            Text("Обновление ставится поверх, данные сохраняются. «Установить» → AltStore (или в AltStore: Мои приложения → + → Файлы → Project A → Обновления). AltServer на компьютере должен быть запущен. .ipa, скопированные через iTunes в «Файлы» Project A, тоже появятся здесь.")
        }
    }

    private func refreshFiles() {
        localIPAs = PCClient.localIPAs()
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let items = (try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        localFiles = items.filter { $0.pathExtension.lowercased() == "pab" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
