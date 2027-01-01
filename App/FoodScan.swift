import AVFoundation
import SwiftUI

/// Looks a barcode up: first among saved foods, then in the open database Open Food Facts.
/// Only the number of the barcode leaves the phone.
enum FoodFacts {
    static func find(_ code: String) async -> FoodItem? {
        guard code.allSatisfy(\.isNumber), let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,product_name_ru,brands,nutriments,serving_quantity") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("ProjectA/2 (iOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let product = json["product"] as? [String: Any] else { return nil }
        return parse(product, code: code)
    }

    static func parse(_ p: [String: Any], code: String) -> FoodItem? {
        func number(_ v: Any?) -> Double {
            if let n = v as? NSNumber { return n.doubleValue }
            return (v as? String).flatMap(Fmt.double) ?? 0
        }
        let n = p["nutriments"] as? [String: Any] ?? [:]
        let ru = (p["product_name_ru"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let plain = (p["product_name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        var name = plain.isEmpty || !ru.isEmpty && !Lang.english ? ru : plain
        if let brand = (p["brands"] as? String)?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces), !brand.isEmpty, !name.lowercased().contains(brand.lowercased()) { name += ", \(brand)" }
        guard !name.isEmpty else { return nil }
        let keys = ["proteins_100g", "energy-kcal_100g", "carbohydrates_100g", "fat_100g", "fiber_100g", "sugars_100g"]
        var item = FoodItem(name: name, values: keys.map { min(1000, max(0, number(n[$0]))) } + [0], custom: true)
        let serving = number(p["serving_quantity"])
        if serving > 0 && serving < 2000 { item.serving = serving; item.servingName = L("порция", "serving") }
        item.barcode = code
        return item
    }
}

struct ScanSheet: View {
    var found: (FoodItem) -> Void
    var create: (FoodItem) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var missing: String?
    @State private var allowed = AVCaptureDevice.authorizationStatus(for: .video) != .denied
    @State private var typed = ""

    init(found: @escaping (FoodItem) -> Void, create: @escaping (FoodItem) -> Void) {
        self.found = found
        self.create = create
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    if allowed { ScannerView(running: !busy && missing == nil, found: look).overlay { target } } else {
                        EmptyState(icon: "camera.fill", title: L("Нет доступа к камере", "No camera access"), text: L("Разреши камеру в Настройках iPhone или введи код вручную.", "Allow the camera in iPhone Settings or type the code."), button: L("Открыть Настройки", "Open Settings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                    if busy { ProgressView().controlSize(.large).padding(24).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
                }
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                if let code = missing {
                    VStack(spacing: 10) {
                        Text(L("Продукт \(code) не найден. Создай его один раз — потом он будет находиться сам.", "Product \(code) was not found. Create it once and it will be found next time.")).font(.subheadline).multilineTextAlignment(.center)
                        HStack(spacing: 10) {
                            Button(L("Ещё раз", "Scan again")) { missing = nil }.buttonStyle(MainButton(filled: false))
                            Button(L("Создать", "Create")) {
                                var f = FoodItem(name: "", values: [], custom: true)
                                f.barcode = code
                                close { create(f) }
                            }
                            .buttonStyle(MainButton())
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        TextField(L("Или введи код цифрами", "Or type the digits"), text: $typed).keyboardType(.numberPad).padding(12).background(Color.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Button(L("Найти", "Find")) { look(typed) }.buttonStyle(MainButton()).frame(width: 110).disabled(typed.count < 6)
                    }
                    Text(L("Ищу в твоих продуктах и в открытой базе Open Food Facts. Отправляется только код.", "Searches your foods and the open database Open Food Facts. Only the code is sent.")).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding()
            .page(L("Штрихкод", "Barcode"), inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle()
        .task {
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined { allowed = await AVCaptureDevice.requestAccess(for: .video) }
        }
    }

    private var target: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 3).frame(width: 260, height: 150)
            .phaseAnimator([1.0, 1.04]) { v, s in v.scaleEffect(Motion.full ? s : 1) } animation: { _ in .easeInOut(duration: 1.1) }
    }

    private func close(_ then: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: then)
    }

    private func look(_ code: String) {
        guard !busy, missing == nil else { return }
        Haptic.success()
        if let own = store.foods.first(where: { $0.barcode == code }) { return close { found(own) } }
        busy = true
        Task { @MainActor in
            let item = await FoodFacts.find(code)
            busy = false
            if let item {
                store.saveFoodItem(item)
                close { found(item) }
            } else {
                Haptic.warning()
                Motion.run { missing = code }
            }
        }
    }
}

/// Camera that reads product barcodes.
struct ScannerView: UIViewRepresentable {
    var running: Bool
    var found: (String) -> Void

    func makeUIView(context: Context) -> CameraBox { CameraBox(found: found) }

    func updateUIView(_ view: CameraBox, context: Context) {
        view.found = found
        view.set(running: running)
    }

    static func dismantleUIView(_ view: CameraBox, coordinator: ()) { view.set(running: false) }

    final class CameraBox: UIView, AVCaptureMetadataOutputObjectsDelegate {
        var found: (String) -> Void
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "projecta.camera")
        private var active = false

        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        init(found: @escaping (String) -> Void) {
            self.found = found
            super.init(frame: .zero)
            backgroundColor = .black
            (layer as? AVCaptureVideoPreviewLayer)?.session = session
            (layer as? AVCaptureVideoPreviewLayer)?.videoGravity = .resizeAspectFill
            guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128]
            output.metadataObjectTypes = wanted.filter { output.availableMetadataObjectTypes.contains($0) }
        }

        required init?(coder: NSCoder) { return nil }

        func set(running: Bool) {
            guard running != active else { return }
            active = running
            let session = self.session
            queue.async { if running { session.startRunning() } else { session.stopRunning() } }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard active, let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue, code.allSatisfy(\.isNumber) else { return }
            found(code)
        }
    }
}
