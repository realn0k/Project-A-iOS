import SwiftUI

// Первое открытие: логотип, что умеет приложение, создание программы
struct OnboardingView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService
    @AppStorage(Pref.onboarded) private var onboarded = false
    @State private var page = 0
    @State private var showWizard = false
    @State private var showCatalog = false
    @State private var showSync = false
    @State private var newProgram: TrainingProgram? = nil
    @State private var afterReset = false

    var body: some View {
        ZStack {
            AppBackground()
            switch page {
            case 0:
                SplashPage { go(1) }
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 1.08))))
            case 1:
                FeaturesPage(female: store.sex == "f") { go(2) }
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .blurFade),
                                            removal: .move(edge: .leading).combined(with: .blurFade)))
            case 2:
                startPage
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .blurFade),
                                            removal: .blurFade))
            default:
                DonePage(name: store.userName, program: store.programName) { finish() }
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .onAppear {
            // после полного сброса — сразу к выбору, как собрать программу
            if UserDefaults.standard.bool(forKey: "onboard.afterReset") {
                UserDefaults.standard.removeObject(forKey: "onboard.afterReset")
                afterReset = true
                page = 2
            }
        }
        .sheet(item: $newProgram, onDismiss: {
            if !store.programsAreDefault { go(3) }
        }) { p in
            ProgramEditor(program: p, isNew: true)
                .environmentObject(store)
        }
        .sheet(isPresented: $showWizard) {
            WizardView(onFinish: {
                showWizard = false
                go(3)
            })
            .environmentObject(store)
        }
        .sheet(isPresented: $showCatalog, onDismiss: {
            if !store.programsAreDefault { go(3) }
        }) {
            ProgramsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showSync, onDismiss: {
            if store.everSynced { finish() }
        }) {
            NavigationStack {
                SyncView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") { showSync = false }.bold()
                        }
                    }
            }
            .environmentObject(store)
            .environmentObject(sync)
        }
    }

    private func go(_ p: Int) {
        Haptic.soft()
        Motion.run(Motion.slow) { page = p }
    }

    private func finish() {
        Haptic.success()
        Motion.run(Motion.smooth) { onboarded = true }
    }

    // MARK: старт

    private var startPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.bounce, value: page)
                Text(afterReset ? "Всё чисто. Соберём программу?" : "С чего начнём?")
                    .font(.system(size: 34, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Нужна помощь с программой тренировок? Выбери, как удобнее — потом всё можно поменять.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .appear()
            Spacer(minLength: 24)
            VStack(spacing: 12) {
                startButton("Да, помоги подобрать", "Пара вопросов: цель, опыт, в какие дни ходишь", "wand.and.stars", primary: true) {
                    showWizard = true
                }
                .appear(0.08)
                startButton("Выберу сам из каталога", String(store.catalog.count) + " готовых программ с оценкой", "books.vertical.fill", primary: false) {
                    showCatalog = true
                }
                .appear(0.14)
                startButton("Соберу сам", "Пустая программа: дни, упражнения и свои упражнения", "square.and.pencil", primary: false) {
                    newProgram = store.newEmptyProgram()
                }
                .appear(0.17)
                startButton("Данные уже на компьютере", "Загрузить всё с Project A для Windows", "desktopcomputer", primary: false) {
                    showSync = true
                }
                .appear(0.2)
            }
            Button {
                finish()
            } label: {
                Text("Пропустить")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.plain)
            .appear(0.26)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
    }

    private func startButton(_ title: String, _ sub: String, _ icon: String, primary: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(primary ? Color.white.opacity(0.2) : Color.accentColor.opacity(0.18)))
                    .foregroundStyle(primary ? Color.white : Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(sub)
                        .font(.footnote)
                        .foregroundStyle(primary ? Color.white.opacity(0.8) : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.6)
            }
            .padding(16)
            .foregroundStyle(primary ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(primary ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(Color.card))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(primary ? 0.18 : 0.07)))
                    .shadow(color: primary ? Color.accentColor.opacity(0.45) : Color.clear, radius: 16, y: 6)
            )
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Логотип

private struct SplashPage: View {
    var next: () -> Void
    @State private var shown = false
    @State private var rings = false
    @State private var title = false

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .strokeBorder(Color.accentColor.opacity(0.35 - Double(i) * 0.1), lineWidth: 1.5)
                        .frame(width: 130 + CGFloat(i) * 56, height: 130 + CGFloat(i) * 56)
                        .scaleEffect(rings ? 1 : 0.6)
                        .opacity(rings ? 1 : 0)
                        .animation(Motion.on ? Animation.spring(response: 0.9, dampingFraction: 0.7).delay(0.25 + Double(i) * 0.12) : nil, value: rings)
                }
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 120, height: 120)
                    .overlay(
                        Image(systemName: "dumbbell.fill")
                            .font(.system(size: 52, weight: .bold))
                            .foregroundStyle(.white)
                            .rotationEffect(.degrees(shown ? -20 : -110))
                    )
                    .shadow(color: Color.accentColor.opacity(0.6), radius: 30, y: 10)
                    .scaleEffect(shown ? 1 : 0.3)
                    .opacity(shown ? 1 : 0)
            }
            .frame(height: 260)
            VStack(spacing: 8) {
                Text("Project A")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text("Твои тренировки, питание и прогресс")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            .opacity(title ? 1 : 0)
            .offset(y: title ? 0 : 16)
            Spacer()
            Button(action: next) {
                Text("Начать")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(Capsule().fill(Color.accentColor))
            }
            .buttonStyle(PressStyle())
            .opacity(title ? 1 : 0)
            .padding(.horizontal, 22)
            .padding(.bottom, 12)
        }
        .onAppear {
            if Motion.on {
                withAnimation(.spring(response: 0.75, dampingFraction: 0.62)) { shown = true }
                rings = true
                withAnimation(.easeOut(duration: 0.6).delay(0.55)) { title = true }
            } else {
                shown = true
                rings = true
                title = true
            }
            Haptic.soft()
        }
    }
}

// MARK: - Что умеет

private struct FeaturesPage: View {
    let female: Bool
    var next: () -> Void
    @State private var ready = false

    private let items: [(String, String, String, Color)] = [
        ("calendar", "Программы и календарь", "Готовые и свои программы, весь год посещений как на ладони", Color(hex: 0x0A84FF)),
        ("figure.arms.open", "3D-модель мышц", "Видно, что именно работает в каждой тренировке", Color(hex: 0xFF453A)),
        ("fork.knife", "Питание и добавки", "Белок, калории, напоминания о креатине и витаминах", Color(hex: 0x30D158)),
        ("arrow.triangle.2.circlepath", "Синхронизация с компьютером", "Отметил на iPhone — сразу появилось на компьютере", Color(hex: 0xBF5AF2))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(RadialGradient(colors: [Color.accentColor.opacity(0.45), Color.accentColor.opacity(0)], center: .center, startRadius: 0, endRadius: 110))
                    .frame(width: 220, height: 40)
                if ready {
                    Body3DView(female: female,
                               primary: BodyMap.set(["Грудь", "Широчайшие", "Квадрицепсы", "Ягодицы"]),
                               secondary: BodyMap.set(["Плечи", "Руки", "Пресс"]),
                               rotate: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else {
                    ProgressView().frame(maxHeight: .infinity)
                }
            }
            .frame(height: 250)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            Text("Всё для зала\nв одном месте")
                .font(.system(size: 32, weight: .bold))
                .padding(.top, 8)
                .appear(0.05)
            VStack(spacing: 16) {
                ForEach(items.indices, id: \.self) { i in
                    let it = items[i]
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: it.0)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(it.3.gradient))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(it.1).font(.headline)
                            Text(it.2)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .appear(0.15 + Double(i) * 0.09)
                }
            }
            .padding(.top, 20)
            Spacer(minLength: 16)
            Button(action: next) {
                Text("Дальше")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(Capsule().fill(Color.accentColor))
            }
            .buttonStyle(PressStyle())
            .appear(0.5)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .task {
            if ready { return }
            let f = female
            await Task.detached(priority: .userInitiated) { _ = BodyMeshes.load(female: f) }.value
            Motion.run(Motion.slow) { ready = true }
        }
    }
}

// MARK: - Готово

private struct DonePage: View {
    let name: String
    let program: String
    var done: () -> Void
    @State private var check = false

    private var title: String { name.isEmpty ? "Всё готово" : "Всё готово, " + name }

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color.okGreen.opacity(0.18))
                    .frame(width: 150, height: 150)
                    .scaleEffect(check ? 1 : 0.4)
                Circle()
                    .trim(from: 0, to: check ? 1 : 0)
                    .stroke(Color.okGreen, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 118, height: 118)
                Image(systemName: "checkmark")
                    .font(.system(size: 50, weight: .bold))
                    .foregroundStyle(Color.okGreen)
                    .scaleEffect(check ? 1 : 0.2)
                    .opacity(check ? 1 : 0)
            }
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .multilineTextAlignment(.center)
                Text("Программа «" + program + "» уже на экране «Тренировка». Отмечай упражнения — прогресс и календарь заполнятся сами.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .opacity(check ? 1 : 0)
            .padding(.horizontal, 10)
            Spacer()
            Button(action: done) {
                Text("Поехали")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(Capsule().fill(Color.okGreen))
            }
            .buttonStyle(PressStyle())
            .opacity(check ? 1 : 0)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .onAppear {
            Haptic.success()
            if Motion.on {
                withAnimation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.1)) { check = true }
            } else {
                check = true
            }
        }
    }
}
