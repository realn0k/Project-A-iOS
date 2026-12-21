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
                    LabeledContent(tr("Версия", "Version"), value: AppInfo.label)
                    LabeledContent(tr("Компьютер", "Computer"), value: computerVersion)
                } header: {
                    Text(tr("О приложении", "About"))
                } footer: {
                    Text(tr("Данные хранятся на iPhone и синхронизируются с компьютером автоматически или по кнопке. Изменения с iPhone (тренировки, питание, добавки, программы, профиль) уходят на компьютер.", "The data are stored on iPhone and synchronised with the computer automatically or by button. Changes from iPhone (training, power, supplements, programs, profile) are sent to the computer."))
                }
            }
            .navigationTitle(tr("Компьютер", "Computer"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: refreshFiles)
            .refreshable {
                refreshFiles()
                await sync.poll()
            }
            .confirmationDialog(tr("Загрузить с компьютера?", "- You want me to download it from the computer?"), isPresented: $confirmPull, titleVisibility: .visible) {
                Button(tr("Загрузить и заменить", "Load and replace")) { Task { await sync.pull(store) } }
                Button(tr("Отмена", "Cancel"), role: .cancel) {}
            } message: {
                Text(tr("Данные на iPhone заменятся данными с компьютера.", "Data on this iPhone will be replaced with data from the computer.") + (store.changedFiles.isEmpty ? "" : tr(" Неотправленные изменения с iPhone пропадут.", " Unsent changes to iPhone will go missing.")))
            }
            .confirmationDialog(tr("Отправить на компьютер?", "Send it to a computer?"), isPresented: $confirmPush, titleVisibility: .visible) {
                Button(tr("Отправить", "Send")) { Task { await sync.push(store) } }
                Button(tr("Отмена", "Cancel"), role: .cancel) {}
            } message: {
                Text(tr("На компьютере обновятся тренировки, отметки и записи, сделанные на iPhone. Копия старых данных сохранится на компьютере.", "The computer will update the training, marks and recordings made on iPhone, and the old data will be stored on the computer."))
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [SyncView.dataType, .data, .plainText]) { result in
                if case .success(let url) = result { fileToLoad = url }
            }
            .alert(tr("Загрузить данные из файла?", "Load data from file?"), isPresented: fileBinding) {
                Button(tr("Загрузить", "Download"), role: .destructive) {
                    if let u = fileToLoad { sync.importFile(u, store) }
                    fileToLoad = nil
                }
                Button(tr("Отмена", "Cancel"), role: .cancel) { fileToLoad = nil }
            } message: {
                Text(tr("Данные на iPhone заменятся данными из «\(fileToLoad?.lastPathComponent ?? "")».","Replace iPhone data with “\(fileToLoad?.lastPathComponent ?? "")”."))
            }
            .themedList()
    }

    private var statusText: String {
        if sync.online {
            if let changed = sync.pc?.changed, !changed.isEmpty { return tr("на связи · данные от ", "data from ") + changed }
            return tr("на связи", "Communications")
        }
        return sync.host.isEmpty ? tr("не выбран", "not selected") : tr("не отвечает", "does not reply")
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
                Text(tr("Адрес", "Address"))
                TextField("192.168.1.10", text: $sync.host)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            HStack {
                Text(tr("Код", "Code"))
                TextField(tr("6 цифр", "6 digits"), text: $sync.code)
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
                    Label(tr("Найти компьютер", "Find Computer"), systemImage: "magnifyingglass")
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
            Text(tr("Компьютер", "Computer"))
        } footer: {
            Text(tr("На компьютере: Project A → Настройки → iPhone. Там адрес и код. Подойдёт общая Wi-Fi сеть или режим модема iPhone — компьютер подключается к нему по USB-кабелю, Bluetooth или Wi-Fi.", "On your computer, open Project A → Settings → iPhone for the address and code. Use the same Wi-Fi network or connect via Personal Hotspot over USB, Bluetooth or Wi-Fi."))
        }
    }

    // MARK: автосинхронизация

    private var autoSection: some View {
        Section {
            Picker(tr("Режим", "Mode"), selection: $sync.mode) {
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
                        Button(tr("Сейчас", "Now")) {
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
            Text(tr("Автосинхронизация", "Autosynchronization"))
        } footer: {
            Text(SyncModeHelp.text(sync.mode))
        }
    }

    private var autoLine: String {
        if !sync.paired { return tr("Сначала найди компьютер и введи код", "First, find the computer and enter the code") }
        if !sync.syncedOnce { return tr("Один раз загрузи или отправь данные кнопкой ниже — дальше всё пойдёт само", "Once you download or send the data down with a button, it'll go on itself.") }
        if sync.autoBusy { return tr("Синхронизирую…", "I'm synchronizing...") }
        if !sync.autoStatus.isEmpty { return sync.autoStatus.prefix(1).uppercased() + String(sync.autoStatus.dropFirst()) }
        return tr("Включено", "Enabled")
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
                syncButton(tr("Загрузить с компьютера", "Load from computer"), tr("Компьютер → iPhone", "Computer       iPhone"), "arrow.down.circle.fill")
            }
            .disabled(sync.busy || !sync.paired)
            Button {
                confirmPush = true
            } label: {
                syncButton(tr("Отправить на компьютер", "Send to Computer"), pushSubtitle, "arrow.up.circle.fill")
            }
            .disabled(sync.busy || !sync.paired)
            if sync.busy {
                HStack {
                    ProgressView()
                    Text(tr("Синхронизирую…", "I'm synchronizing...")).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(tr("Данные", "Data"))
        } footer: {
            Text(store.lastPull.isEmpty ? tr("Ещё не загружали с компьютера.", "They haven't downloaded it from the computer yet.") : tr("Последняя загрузка с компьютера: \(store.lastPull).","Last download from computer: \(store.lastPull)."))
        }
    }

    private var pushSubtitle: String {
        store.changedFiles.isEmpty ? tr("iPhone → компьютер · изменений нет", "iPhone ♪ computer · no change") : tr("iPhone → компьютер · изменено файлов: ", "iPhon ♪ computer · file changed: ") + String(store.changedFiles.count)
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
                Label(tr("Создать файл для компьютера", "Create a file for a computer"), systemImage: "doc.badge.plus")
            }
            if let u = exportURL {
                ShareLink(item: u) {
                    Label(tr("Отправить «\(u.lastPathComponent)»","Share “\(u.lastPathComponent)”"), systemImage: "square.and.arrow.up")
                }
            }
            Button {
                importing = true
            } label: {
                Label(tr("Загрузить файл с компьютера…", "Load file from computer..."), systemImage: "doc.badge.arrow.up")
            }
            ForEach(localFiles, id: \.self) { u in
                Button {
                    fileToLoad = u
                } label: {
                    Label(u.lastPathComponent, systemImage: "doc.text")
                }
            }
        } header: {
            Text(tr("Через файл (USB, iTunes, Telegram)", "Through file (USB, iTuII, 5f)"))
        } footer: {
            Text(tr("USB: на компьютере «Файл для iPhone…», затем в «Устройства Apple» или iTunes → iPhone → Файлы → Project A перетащи файл. Он появится здесь. Обратно — «Создать файл» и «Отправить», а на компьютере «Файл с iPhone…». Без iTunes подойдут Telegram, почта или облако.", "For USB transfer, choose File for iPhone on your PC. Drag the file to iPhone → Files → Project A in Apple Devices or iTunes. To send it back, choose Create file and Share, then File from iPhone on your PC. You can also use Telegram, email or cloud storage."))
        }
    }

    // MARK: обновления

    private var updateSection: some View {
        Section {
            LabeledContent(tr("Установлена", "Installed"), value: AppInfo.label)
            Button {
                Task { await sync.checkUpdates(fromGitHub: false) }
            } label: {
                Label(tr("Проверить на компьютере", "Check on computer"), systemImage: "desktopcomputer")
            }
            .disabled(sync.checkingUpdate || !sync.paired)
            HStack {
                Text("GitHub")
                TextField(tr("имя/репозиторий", "Name/repository"), text: $sync.repo)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            Button {
                Task { await sync.checkUpdates(fromGitHub: true) }
            } label: {
                Label(tr("Проверить на GitHub", "Check GitHub"), systemImage: "icloud.and.arrow.down")
            }
            .disabled(sync.checkingUpdate || sync.repo.isEmpty)
            if sync.checkingUpdate {
                HStack {
                    ProgressView()
                    Text(tr("Подожди…", "Wait...")).foregroundStyle(.secondary)
                }
            }
            if let up = sync.update {
                Button {
                    Task {
                        await sync.downloadUpdate()
                        refreshFiles()
                    }
                } label: {
                    Label(tr("Скачать версию \(up.version)","Download version \(up.version)") + (up.size > 0 ? tr(" · \(up.size / 1_048_576) МБ"," · \(up.size / 1_048_576) MB") : ""), systemImage: "arrow.down.app.fill")
                        .font(.headline)
                }
                .disabled(sync.checkingUpdate)
            }
            if let file = sync.downloaded {
                ShareLink(item: file) {
                    Label(tr("Установить — выбери AltStore", "Set - Choose At St."), systemImage: "square.and.arrow.up.on.square.fill")
                        .font(.headline)
                }
            }
            ForEach(localIPAs, id: \.self) { u in
                ShareLink(item: u) {
                    Label(u.lastPathComponent, systemImage: "app.badge")
                }
            }
        } header: {
            Text(tr("Обновления приложения", "Update of the Annex"))
        } footer: {
            Text(tr("Обновление ставится поверх, данные сохраняются. «Установить» → AltStore (или в AltStore: Мои приложения → + → Файлы → Project A → Обновления). AltServer на компьютере должен быть запущен. .ipa, скопированные через iTunes в «Файлы» Project A, тоже появятся здесь.", "Install the update over the existing app to keep your data. Choose Install → AltStore or open AltStore → My Apps → + → Files → Project A → Updates. Keep AltServer running on your computer. IPA files copied to Project A via iTunes also appear here."))
        }
    }

    private func refreshFiles() {
        localIPAs = PCClient.localIPAs()
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let items = (try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        localFiles = items.filter { $0.pathExtension.lowercased() == "pab" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
