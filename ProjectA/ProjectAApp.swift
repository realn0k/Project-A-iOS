import SwiftUI

@main
struct ProjectAApp: App {
    @StateObject private var store = DataStore()
    @StateObject private var sync = SyncService()
    @StateObject private var rest = RestTimer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(sync)
                .environmentObject(rest)
                .preferredColorScheme(.dark)
                .tint(store.accent)
                .onOpenURL { url in
                    // открыли файл .pab из «Файлов», Telegram, почты
                    sync.pendingFile = url
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0
    private let poller = Timer.publish(every: 6, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $tab) {
            TodayView(openSync: { tab = 3 })
                .tabItem { Label("Тренировка", systemImage: "dumbbell.fill") }
                .tag(0)
            CalendarTab()
                .tabItem { Label("Календарь", systemImage: "calendar") }
                .tag(1)
            StatsView()
                .tabItem { Label("Прогресс", systemImage: "chart.bar.fill") }
                .tag(2)
            SyncView()
                .tabItem { Label("Синхр.", systemImage: "arrow.triangle.2.circlepath") }
                .tag(3)
        }
        .overlay(alignment: .bottom) {
            RestBanner()
                .padding(.bottom, 58)
        }
        .onAppear {
            RestTimer.askPermission()
            Task { await sync.poll() }
        }
        .onReceive(poller) { _ in
            if phase == .active { Task { await sync.poll() } }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { Task { await sync.poll() } }
        }
        .alert("Компьютер отправил данные", isPresented: $sync.pushOffered) {
            Button("Загрузить") { Task { await sync.pull(store) } }
            Button("Не сейчас", role: .cancel) { sync.declinePush() }
        } message: {
            Text("Данные на iPhone заменятся данными с компьютера.")
        }
        .alert("Загрузить данные из файла?", isPresented: pendingFileBinding) {
            Button("Загрузить", role: .destructive) {
                if let url = sync.pendingFile { sync.importFile(url, store) }
                sync.pendingFile = nil
                tab = 3
            }
            Button("Отмена", role: .cancel) { sync.pendingFile = nil }
        } message: {
            Text("Данные на iPhone заменятся данными из файла \(sync.pendingFile?.lastPathComponent ?? "").")
        }
    }

    private var pendingFileBinding: Binding<Bool> {
        Binding(get: { sync.pendingFile != nil }, set: { if !$0 { sync.pendingFile = nil } })
    }
}
