import SwiftUI
import SceneKit
import UIKit

// Какие части 3D-модели соответствуют названию мышцы (как BodyMap на компьютере)
enum BodyMap {
    static func keys(_ muscle: String) -> [String] {
        let n = muscle.lowercased().trimmingCharacters(in: .whitespaces)
        if n.isEmpty { return [] }
        if n.contains("верх груди") { return ["chest_upper"] }
        if n.contains("груд") { return ["chest_upper", "chest"] }
        if n.contains("передн") && n.contains("дельт") { return ["front_delt"] }
        if n.contains("средн") && n.contains("дельт") { return ["side_delt"] }
        if n.contains("задн") && n.contains("дельт") { return ["rear_delt"] }
        if n == "плечи" || n.contains("дельт") { return ["front_delt", "side_delt", "rear_delt"] }
        if n.contains("ротатор") { return ["rotator"] }
        if n.contains("трапец") { return ["traps"] }
        if n.contains("широч") { return ["lats"] }
        if n.contains("кругл") { return ["teres"] }
        if n.contains("ромб") || n.contains("середина спины") { return ["mid_back"] }
        if n.contains("разгибатели спины") { return ["lower_back"] }
        if n == "спина" { return ["lats", "mid_back", "teres", "lower_back", "rotator"] }
        if n.contains("бицепс бедра") { return ["hamstrings"] }
        if n.contains("бицепс") { return ["biceps"] }
        if n.contains("трицепс") { return ["triceps"] }
        if n.contains("плечелуч") { return ["brachioradialis"] }
        if n.contains("плечевая") { return ["brachialis"] }
        if n.contains("сгибатели предплеч") { return ["forearm_flex"] }
        if n.contains("разгибатели предплеч") { return ["forearm_ext"] }
        if n.contains("предплеч") { return ["forearm_flex", "forearm_ext", "brachioradialis"] }
        if n.contains("квадр") { return ["quads"] }
        if n.contains("ягод") { return ["glutes"] }
        if n.contains("приводящ") { return ["adductors"] }
        if n.contains("камбал") { return ["soleus"] }
        if n.contains("икр") { return ["calves"] }
        if n.contains("косые") { return ["obliques"] }
        if n.contains("пресс") || n.contains("живот") { return ["abs"] }
        if n == "кор" { return ["abs", "obliques", "lower_back"] }
        if n == "ноги" { return ["quads", "hamstrings", "glutes", "calves", "adductors"] }
        if n == "руки" { return ["biceps", "triceps", "forearm_flex", "forearm_ext"] }
        if n.contains("шея") || n.contains("шеи") { return ["neck"] }
        return []
    }

    static func set(_ muscles: [String]) -> Set<String> {
        var s: Set<String> = []
        for m in muscles { for k in keys(m) { s.insert(k) } }
        return s
    }
}

// Готовые сетки тела (построены из той же таблицы, что на компьютере)
final class BodyMeshes {
    struct Part {
        let key: String
        let geometry: SCNGeometry
    }

    private static var cache: [Bool: [Part]] = [:]
    private static let lock = NSLock()

    static func load(female: Bool) -> [Part] {
        lock.lock()
        if let c = cache[female] {
            lock.unlock()
            return c
        }
        lock.unlock()
        let parts = read(female ? "body_f" : "body_m")
        lock.lock()
        cache[female] = parts
        lock.unlock()
        return parts
    }

    private static func read(_ name: String) -> [Part] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "bin"),
              let data = try? Data(contentsOf: url), data.count > 8 else { return [] }
        var parts: [Part] = []
        var o = 8
        func u32() -> Int {
            let v = data.subdata(in: o..<(o + 4)).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            o += 4
            return Int(UInt32(littleEndian: v))
        }
        let count = data.subdata(in: 4..<8).withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        for _ in 0..<count {
            let kl = u32()
            let key = String(data: data.subdata(in: o..<(o + kl)), encoding: .utf8) ?? ""
            o += kl
            let nv = u32()
            let ni = u32()
            let pos = data.subdata(in: o..<(o + nv * 12))
            o += nv * 12
            let nor = data.subdata(in: o..<(o + nv * 12))
            o += nv * 12
            let idx = data.subdata(in: o..<(o + ni * 4))
            o += ni * 4
            let vs = SCNGeometrySource(data: pos, semantic: .vertex, vectorCount: nv, usesFloatComponents: true,
                                       componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
            let ns = SCNGeometrySource(data: nor, semantic: .normal, vectorCount: nv, usesFloatComponents: true,
                                       componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
            let el = SCNGeometryElement(data: idx, primitiveType: .triangles, primitiveCount: ni / 3, bytesPerIndex: 4)
            parts.append(Part(key: key, geometry: SCNGeometry(sources: [vs, ns], elements: [el])))
        }
        return parts
    }
}

// Вращающаяся фигура человека с подсветкой мышц
struct Body3DView: UIViewRepresentable {
    var female: Bool
    var primary: Set<String>
    var secondary: Set<String>
    var rotate: Bool = true

    static let skin = UIColor(red: 0x4B / 255.0, green: 0x50 / 255.0, blue: 0x5E / 255.0, alpha: 1)
    static let hair = UIColor(red: 0x22 / 255.0, green: 0x25 / 255.0, blue: 0x2C / 255.0, alpha: 1)
    static let eye = UIColor(red: 0x1A / 255.0, green: 0x1C / 255.0, blue: 0x22 / 255.0, alpha: 1)
    static let lips = UIColor(red: 0x5C / 255.0, green: 0x4C / 255.0, blue: 0x58 / 255.0, alpha: 1)
    static let idle = UIColor(red: 0x5C / 255.0, green: 0x62 / 255.0, blue: 0x73 / 255.0, alpha: 1)
    static let primaryColor = UIColor(red: 1, green: 0x3B / 255.0, blue: 0x30 / 255.0, alpha: 1)
    static let secondaryColor = UIColor(red: 1, green: 0x9F / 255.0, blue: 0x0A / 255.0, alpha: 1)

    final class Coordinator: NSObject {
        var body = SCNNode()
        var materials: [String: [SCNMaterial]] = [:]
        var builtFemale: Bool? = nil
        var rotating = true
        weak var view: SCNView? = nil
        var resume: DispatchWorkItem? = nil
        var shownPrimary: Set<String>? = nil
        var shownSecondary: Set<String>? = nil

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let v = view else { return }
            let t = g.translation(in: v)
            g.setTranslation(.zero, in: v)
            body.removeAction(forKey: "spin")
            body.eulerAngles.y += Float(t.x) * 0.012
            if g.state == .ended || g.state == .cancelled {
                resume?.cancel()
                let item = DispatchWorkItem { [weak self] in self?.spin() }
                resume = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: item)
            }
        }

        func spin() {
            guard rotating, body.action(forKey: "spin") == nil else { return }
            body.runAction(SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 16)), forKey: "spin")
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false
        let scene = SCNScene()
        v.scene = scene

        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.zNear = 0.05
        camera.zFar = 20
        let camNode = SCNNode()
        camNode.camera = camera
        camNode.position = SCNVector3(0, 1.0, 4.4)
        camNode.look(at: SCNVector3(0, 0.88, 0))
        scene.rootNode.addChildNode(camNode)

        func light(_ type: SCNLight.LightType, _ color: UIColor, _ dir: SCNVector3?) {
            let l = SCNLight()
            l.type = type
            l.color = color
            let n = SCNNode()
            n.light = l
            if let d = dir { n.look(at: SCNVector3(d.x, d.y, d.z)) }
            scene.rootNode.addChildNode(n)
        }
        light(.ambient, UIColor(red: 0x3E / 255.0, green: 0x42 / 255.0, blue: 0x50 / 255.0, alpha: 1), nil)
        light(.directional, UIColor(red: 0.94, green: 0.93, blue: 0.92, alpha: 1), SCNVector3(-0.4, -0.5, -1))
        light(.directional, UIColor(red: 0x3F / 255.0, green: 0x6F / 255.0, blue: 0xD0 / 255.0, alpha: 1), SCNVector3(0.9, 0, 0.6))
        light(.directional, UIColor(red: 0x2D / 255.0, green: 0x4C / 255.0, blue: 0x99 / 255.0, alpha: 1), SCNVector3(-0.9, 0.1, 0.7))
        light(.directional, UIColor(red: 0x34 / 255.0, green: 0x34 / 255.0, blue: 0x3E / 255.0, alpha: 1), SCNVector3(0.6, -0.4, -0.7))

        let c = context.coordinator
        c.view = v
        c.body.eulerAngles.y = -0.42
        scene.rootNode.addChildNode(c.body)
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        v.addGestureRecognizer(pan)
        build(c)
        apply(c, animated: false)
        c.rotating = rotate
        if rotate { c.spin() }
        v.isPlaying = true
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        var rebuilt = false
        if c.builtFemale != female {
            build(c)
            rebuilt = true
        }
        if rebuilt || c.shownPrimary != primary || c.shownSecondary != secondary { apply(c, animated: !rebuilt) }
        c.rotating = rotate
        if rotate { c.spin() } else { c.body.removeAction(forKey: "spin") }
    }

    private func build(_ c: Coordinator) {
        c.body.childNodes.forEach { $0.removeFromParentNode() }
        c.materials = [:]
        c.builtFemale = female
        for part in BodyMeshes.load(female: female) {
            let geo = part.geometry.copy() as? SCNGeometry ?? part.geometry
            let m = SCNMaterial()
            m.lightingModel = .blinn
            m.diffuse.contents = restColor(part.key)
            m.specular.contents = UIColor(white: 1, alpha: part.key == "eye" ? 0.7 : 0.28)
            m.shininess = part.key == "eye" ? 0.9 : 0.45
            m.emission.contents = UIColor.black
            m.isDoubleSided = false
            geo.materials = [m]
            let node = SCNNode(geometry: geo)
            c.body.addChildNode(node)
            c.materials[part.key, default: []].append(m)
        }
    }

    private func restColor(_ key: String) -> UIColor {
        switch key {
        case "skin": return Body3DView.skin
        case "hair", "brow": return Body3DView.hair
        case "eye": return Body3DView.eye
        case "lips": return Body3DView.lips
        default: return Body3DView.idle
        }
    }

    private func apply(_ c: Coordinator, animated: Bool) {
        c.shownPrimary = primary
        c.shownSecondary = secondary
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated && Motion.on ? 0.6 : 0
        for (key, mats) in c.materials {
            if ["skin", "hair", "brow", "eye", "lips"].contains(key) { continue }
            let state = primary.contains(key) ? 2 : (secondary.contains(key) ? 1 : 0)
            for m in mats {
                m.diffuse.contents = state == 2 ? Body3DView.primaryColor : (state == 1 ? Body3DView.secondaryColor : Body3DView.idle)
                m.emission.removeAllAnimations()
                if state == 2 {
                    m.emission.contents = UIColor(red: 0.82, green: 0.14, blue: 0.09, alpha: 1)
                    m.emission.intensity = 0.15
                    if Motion.on {
                        let pulse = CABasicAnimation(keyPath: "intensity")
                        pulse.fromValue = 0.1
                        pulse.toValue = 0.55
                        pulse.duration = 0.8
                        pulse.autoreverses = true
                        pulse.repeatCount = .infinity
                        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                        m.emission.addAnimation(pulse, forKey: "pulse")
                    }
                } else if state == 1 {
                    m.emission.contents = UIColor(red: 0.23, green: 0.13, blue: 0, alpha: 1)
                    m.emission.intensity = 1
                } else {
                    m.emission.contents = UIColor.black
                    m.emission.intensity = 1
                }
            }
        }
        SCNTransaction.commit()
    }
}

// Карточка «Мышцы» с моделью, легендой и списком
struct MuscleBodyCard: View {
    @EnvironmentObject var store: DataStore
    let title: String
    let exercises: [String]
    var height: CGFloat = 300
    var directPrimary: [String]? = nil
    var directSecondary: [String] = []
    @AppStorage(Pref.bodyRotate) private var rotate = true
    @State private var ready = false

    var body: some View {
        let groups = muscles
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Caption(title)
                Spacer()
                HStack(spacing: 10) {
                    legend(Color(uiColor: Body3DView.primaryColor), "основные")
                    legend(Color(uiColor: Body3DView.secondaryColor), "помогают")
                }
            }
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(RadialGradient(colors: [Color.accentColor.opacity(0.38), Color.accentColor.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: 90))
                    .frame(width: 190, height: 34)
                    .offset(y: -4)
                if ready {
                    Body3DView(female: store.sex == "f", primary: BodyMap.set(groups.primary),
                               secondary: BodyMap.set(groups.secondary), rotate: rotate)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    ProgressView().frame(maxHeight: .infinity)
                }
            }
            .frame(height: height)
            .frame(maxWidth: .infinity)
            if !groups.primary.isEmpty {
                Text(groups.primary.joined(separator: " · "))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .task {
            if ready { return }
            let female = store.sex == "f"
            await Task.detached(priority: .userInitiated) { _ = BodyMeshes.load(female: female) }.value
            withAnimation(Motion.smooth) { ready = true }
        }
    }

    private var muscles: (primary: [String], secondary: [String]) {
        if let d = directPrimary { return (d, directSecondary.filter { !d.contains($0) }) }
        var prim: [String] = []
        var sec: [String] = []
        for id in exercises {
            guard let e = store.library[id] else { continue }
            for m in e.primary where !prim.contains(m) { prim.append(m) }
        }
        for id in exercises {
            guard let e = store.library[id] else { continue }
            for m in e.secondary where !prim.contains(m) && !sec.contains(m) { sec.append(m) }
        }
        return (prim, sec)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption2).foregroundStyle(.secondary)
        }
    }
}
