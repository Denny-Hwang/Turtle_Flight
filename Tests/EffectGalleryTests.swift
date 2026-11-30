import XCTest
import SceneKit
@testable import TurtleFlight

/// B2-4: the debug effect gallery can show every preset.
@MainActor
final class EffectGalleryTests: XCTestCase {

    func testEveryPresetCanBeShown() {
        let stage = EffectStage()
        for preset in EffectPreset.all {
            stage.show(preset)
            XCTAssertEqual(stage.current, preset)
            XCTAssertFalse(stage.summary.isEmpty)
            let particles = stage.scene.rootNode.childNodes { node, _ in node.particleSystems?.isEmpty == false }
            let repeating = stage.scene.rootNode.childNodes { node, _ in node.hasActions }
            XCTAssertTrue(!particles.isEmpty || !repeating.isEmpty, "\(preset.name) shows nothing")
        }
    }

    func testFramingFitsEachEffect() {
        for preset in EffectPreset.all where !preset.followsEmitter {
            let (target, distance) = EffectStage.framing(preset)
            XCTAssertTrue(distance.isFinite && distance >= 12, preset.name)
            XCTAssertTrue(target.x.isFinite && target.y.isFinite && target.z.isFinite, preset.name)
        }
        // A firework bursts around its centre; a thermal column is framed up its throw.
        XCTAssertEqual(EffectStage.framing(.festivalFirework).target, .zero)
        XCTAssertGreaterThan(EffectStage.framing(.thermalUpdraft).target.y, 100)
    }

    func testGalleryIsADebugScene() {
        XCTAssertEqual(ScreenshotScene(rawValue: "effects"), .effects)
    }
}
