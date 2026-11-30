#if DEBUG
import SceneKit
import SwiftUI

/// Every `EffectPreset` on one screen (B2-4, benchmark/PLAN.md), so the
/// owner can judge them on the phone and pick values to change. Debug
/// builds only. Open with `-TFScreenshot effects` (on a phone:
/// `scripts/device/verify.sh --effects`); `-TFEffect <name>` picks the
/// first one shown.
///
/// Bursts fire on the real in-flight character, seen from the chase
/// camera's distance; looping and world effects are framed to their own
/// size. The backdrop switch shows how the blend reads on a day, dusk or
/// night sky.
struct EffectGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var stage = EffectStage()

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    // Bursts first: they are the ones most likely to be tuned.
                    ForEach(EffectPreset.bursts + EffectPreset.all.filter { !EffectPreset.bursts.contains($0) },
                            id: \.name) { preset in
                        Button { stage.show(preset) } label: {
                            Text(preset.name)
                                .font(.caption.monospaced())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 8)
                                .background(stage.current == preset ? Color.white.opacity(0.25) : .clear,
                                            in: RoundedRectangle(cornerRadius: 6))
                        }
                        .accessibilityIdentifier("effect_\(preset.name)")
                    }
                }
                .padding(8)
            }
            .frame(width: 210)
            .background(Color.black.opacity(0.8).ignoresSafeArea())

            ZStack {
                EffectSceneView(scene: stage.scene, pointOfView: stage.camera)
                    .ignoresSafeArea()
                VStack {
                    HStack(spacing: 12) {
                        Picker("Sky", selection: $stage.backdrop) {
                            ForEach(EffectStage.Backdrop.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                        Button("Replay") { stage.replay() }
                        Spacer()
                        Button("Close") { dismiss() }
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(10)
                    Spacer()
                    Text(stage.summary)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// The scene behind the gallery. Main thread only (built and changed from
/// SwiftUI actions); SceneKit draws it on its own thread as usual.
@MainActor
final class EffectStage: ObservableObject {
    enum Backdrop: String, CaseIterable {
        case day, dusk, night

        var color: UIColor {
            switch self {
            case .day: return UIColor(red: 0.55, green: 0.78, blue: 0.95, alpha: 1)
            case .dusk: return UIColor(red: 0.96, green: 0.62, blue: 0.48, alpha: 1)
            case .night: return UIColor(red: 0.05, green: 0.07, blue: 0.18, alpha: 1)
            }
        }
    }

    let scene = SCNScene()
    let camera = SCNNode()
    @Published private(set) var current: EffectPreset
    @Published var backdrop: Backdrop = .day {
        didSet { scene.background.contents = backdrop.color }
    }
    private let content = SCNNode()

    init() {
        let requested = UserDefaults.standard.string(forKey: "TFEffect")
        current = EffectPreset.all.first { $0.name == requested } ?? EffectPreset.bursts[0]
        scene.background.contents = backdrop.color
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = CGFloat(Constants.Camera.fieldOfView)
        camera.camera?.zFar = 20_000
        scene.rootNode.addChildNode(camera)
        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .ambient
        light.light?.intensity = 900
        scene.rootNode.addChildNode(light)
        scene.rootNode.addChildNode(content)
        show(current)
    }

    var summary: String {
        let p = current
        let kind = p.burst > 0 ? String(format: "burst %.2fs (~%.0f particles)", p.burst, p.birthRate * p.burst)
                               : String(format: "loop %.0f/s", p.birthRate)
        let curves = [p.sizeOverLife.map { _ in "size" }, p.opacityOverLife.map { _ in "opacity" }]
            .compactMap { $0 }.joined(separator: "+")
        return "\(p.name) · \(kind) · life \(p.life)s · speed \(p.speed) · size \(p.size)"
            + " · \(p.additive ? "additive" : "alpha")\(p.followsEmitter ? " · on character" : "")"
            + (curves.isEmpty ? "" : " · curves \(curves)")
    }

    func show(_ preset: EffectPreset) {
        current = preset
        replay()
    }

    func replay() {
        content.childNodes.forEach { $0.removeAllActions(); $0.removeFromParentNode() }
        let preset = current
        let holder: SCNNode
        if preset.followsEmitter {
            // On the real character, at the chase camera's distance.
            holder = CharacterRegistry.shared.buildInflightBillboard(for: .turtle, vehicle: .shellJet)
            camera.position = SCNVector3(0, Constants.Camera.followHeight, Constants.Camera.followDistance)
            camera.look(at: SCNVector3Zero)
        } else {
            holder = SCNNode()
            let (target, distance) = Self.framing(preset)
            camera.position = SCNVector3(target.x, target.y + distance * 0.15, target.z + distance)
            camera.look(at: SCNVector3(target.x, target.y, target.z))
        }
        content.addChildNode(holder)
        if preset.burst > 0 {
            holder.runAction(Self.repeating(preset))
        } else {
            holder.addChildNode(preset.makeNode())
        }
    }

    /// One-shots repeat so there is always one to look at. Nonisolated:
    /// SceneKit runs the block on its render thread, so it must not be a
    /// main-actor closure.
    nonisolated static func repeating(_ preset: EffectPreset) -> SCNAction {
        let every = max(1.5, preset.lifetime + 0.4)
        return .repeatForever(.sequence([
            .run { node in
                let burst = preset.makeNode()
                node.addChildNode(burst)
                burst.runAction(.sequence([.wait(duration: preset.lifetime), .removeFromParentNode()]))
            },
            .wait(duration: every)
        ]))
    }

    /// Where to look and from how far for a world-space effect: big enough
    /// for its emitter and for how far its particles travel.
    static func framing(_ p: EffectPreset) -> (target: SIMD3<Float>, distance: Float) {
        let travel = Float(p.speed * (p.life + p.lifeVariation))
        let shape: Float
        switch p.emitter {
        case .point: shape = 0
        case let .box(w, h, l): shape = max(w, h, l)
        case let .cylinder(r, h): shape = max(2 * r, h)
        case let .torus(ring, pipe): shape = 2 * (ring + pipe)
        }
        let extent = max(shape, travel, Float(p.size) * 8, 12)
        // A jet (narrow spread) is framed halfway along its throw; a
        // burst in every direction around its centre.
        let reach = p.spread < 90 && simd_length(p.direction) > 0 ? simd_normalize(p.direction) * travel * 0.5 : .zero
        return (reach, extent * 1.2)
    }
}

/// Plain SceneKit view for the gallery.
private struct EffectSceneView: UIViewRepresentable {
    let scene: SCNScene
    let pointOfView: SCNNode

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.pointOfView = pointOfView
        view.isPlaying = true
        view.preferredFramesPerSecond = 60
        view.antialiasingMode = .multisampling2X
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}
}
#endif
