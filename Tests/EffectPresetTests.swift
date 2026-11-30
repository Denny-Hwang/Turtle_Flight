import XCTest
import SceneKit
@testable import TurtleFlight

/// B2 (benchmark/PLAN.md): effects as data.
final class EffectPresetTests: XCTestCase {

    func testNamesAreUnique() {
        let names = EffectPreset.all.map(\.name)
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testSystemCarriesThePresetValues() {
        let preset = EffectPreset.kiteWind
        let ps = preset.makeSystem()
        XCTAssertEqual(ps.birthRate, 20)
        XCTAssertTrue(ps.loops)
        XCTAssertEqual(ps.particleLifeSpan, 1.6, accuracy: 1e-6)
        XCTAssertEqual(ps.emittingDirection.z, 1)
        XCTAssertEqual(ps.birthLocation, .volume)
        XCTAssertEqual((ps.emitterShape as? SCNTorus)?.ringRadius, 44)
        XCTAssertEqual(ps.stretchFactor, 0.25, accuracy: 1e-6)
        XCTAssertEqual(ps.blendMode, .additive)
        XCTAssertFalse(ps.isLightingEnabled)
        XCTAssertTrue(ps.particleImage as? UIImage === EffectPreset.dotImage)
        XCTAssertNil(ps.propertyControllers)
    }

    func testBurstsAreOneShotCurvedAndRideOnTheCharacter() {
        for preset in EffectPreset.bursts {
            let ps = preset.makeSystem()
            XCTAssertFalse(ps.loops, preset.name)
            XCTAssertEqual(ps.emissionDuration, preset.burst, preset.name)
            XCTAssertTrue(ps.isLocal, preset.name)
            XCTAssertNotNil(ps.propertyControllers?[.opacity], preset.name)
            // Gone within a second so it never hides the way ahead.
            XCTAssertLessThanOrEqual(preset.lifetime, 1.1, preset.name)
            // A handful of particles, not a screenful.
            XCTAssertLessThanOrEqual(preset.birthRate * preset.burst, 40, preset.name)
        }
    }

    func testCurveKeysReachTheController() throws {
        let ps = EffectPreset.bullseyeBurst.makeSystem()
        let anim = try XCTUnwrap(ps.propertyControllers?[.size]?.animation as? CAKeyframeAnimation)
        XCTAssertEqual(anim.keyTimes?.map(\.floatValue), [0, 0.15, 1])
        XCTAssertEqual((anim.values as? [NSNumber])?.map(\.floatValue), [0.6, 1.2, 0.3])
    }

    func testTintKeepsEverythingButColour() {
        let red = EffectPreset.festivalFirework.tinted(.red)
        XCTAssertEqual(red.color, SIMD4(1, 0, 0, 1))
        var back = red
        back.color = EffectPreset.festivalFirework.color
        XCTAssertEqual(back, EffectPreset.festivalFirework)
    }

    func testBurstRidesOnTheCharacterAndCleansUp() throws {
        let vm = FlightViewModel()
        vm.startFlight(scene: SCNScene(), character: .turtle, vehicle: .shellJet)
        defer { vm.stopFlight() }
        let character = try XCTUnwrap(vm.characterNode)
        vm.playBurst(.starPickup)
        let burst = try XCTUnwrap(character.childNode(withName: "effect_starPickup", recursively: false))
        XCTAssertTrue(burst.hasActions, "removes itself after its lifetime")
        XCTAssertEqual(burst.particleSystems?.count, 1)
    }
}
