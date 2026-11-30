import XCTest
import SceneKit
@testable import TurtleFlight

/// B1-2 / B1-3 (benchmark/PLAN.md): terrain recipes for new worlds.
final class NoiseRecipeTests: XCTestCase {

    private let recipes: [NoiseRecipe] = [
        .fbm(octaves: 4), .ridged(octaves: 5), .billow(octaves: 4),
        .canyon(amplitude: 1.0), .archipelago(cell: 4, radius: 0.9, falloff: 0.7)
    ]

    private func grid(_ n: Int = 120, span: Float = 37) -> [(Float, Float)] {
        (0..<n).flatMap { i in (0..<n).map { j in
            (Float(i) / Float(n) * span - span / 2 + 0.013, Float(j) / Float(n) * span - span / 2 + 0.029)
        } }
    }

    func testValuesStayInUnitRange() {
        for recipe in recipes {
            var lo: Float = 1, hi: Float = 0
            for (x, y) in grid() {
                let v = recipe.sample(x: x, y: y, seed: 42)
                lo = min(lo, v); hi = max(hi, v)
            }
            XCTAssertGreaterThanOrEqual(lo, 0, "\(recipe)")
            XCTAssertLessThanOrEqual(hi, 1, "\(recipe)")
            XCTAssertGreaterThan(hi - lo, 0.3, "\(recipe) is nearly flat")
        }
    }

    func testSameSeedSameValueOtherSeedOtherValue() {
        for recipe in recipes {
            let points = grid(12)
            let a = points.map { recipe.sample(x: $0.0, y: $0.1, seed: 42) }
            XCTAssertEqual(a, points.map { recipe.sample(x: $0.0, y: $0.1, seed: 42) }, "\(recipe)")
            let b = points.map { recipe.sample(x: $0.0, y: $0.1, seed: 4242) }
            XCTAssertTrue(zip(a, b).contains { abs($0 - $1) > 1e-3 }, "\(recipe) ignores the seed")
        }
    }

    /// No steps where the base lattice or island cells change.
    func testNoSeamsAcrossCellEdges() {
        let eps: Float = 1e-4
        for recipe in recipes {
            for k in -8...8 {
                for y: Float in [-3.1, 0.37, 5.9] {
                    // Lattice lines of the base noise and of the island grid (cell 4).
                    for edge in [Float(k), Float(k) * 4] {
                        let a = recipe.sample(x: edge - eps, y: y, seed: 42)
                        let b = recipe.sample(x: edge + eps, y: y, seed: 42)
                        XCTAssertLessThan(abs(a - b), 0.01, "\(recipe) jumps at x = \(edge)")
                    }
                }
            }
        }
    }

    func testFbmRecipeMatchesTheShippedNoise() {
        for (x, y) in grid(40) {
            XCTAssertEqual(NoiseRecipe.fbm(octaves: 4).sample(x: x, y: y, seed: 42),
                           MathHelpers.fractalNoise(x: x, y: y, octaves: 4, seed: 42), accuracy: 1e-6)
        }
    }

    // MARK: Trial worlds

    private func heights(_ profile: WorldProfile, span: Float = 8000, n: Int = 100) -> [Float] {
        let terrain = TerrainGenerator(parentNode: SCNNode(), seed: 42, theme: .wild, profile: profile)
        return (0..<n).flatMap { i in (0..<n).map { j in
            terrain.heightAt(x: Float(i) / Float(n) * span - span / 2, z: Float(j) / Float(n) * span - span / 2)
        } }
    }

    func testArchipelagoIsMostlySeaWithIslands() {
        let h = heights(.archipelagoTrial)
        let sea = Float(h.filter { $0 < 0 }.count) / Float(h.count)
        XCTAssertGreaterThan(sea, 0.5, "islands, not a continent")
        XCTAssertLessThan(sea, 0.9, "there should be land")
        XCTAssertGreaterThan(h.max() ?? 0, 60, "islands have hills")
    }

    func testCanyonHasRidgesValleysAndSomeLakes() {
        let h = heights(.canyonTrial)
        XCTAssertGreaterThan(h.max() ?? 0, 150, "ridges")
        let low = Float(h.filter { $0 < 40 }.count) / Float(h.count)
        XCTAssertGreaterThan(low, 0.2, "wide valley floors")
        XCTAssertGreaterThan(h.filter { $0 < 0 }.count, 0, "lakes in the deepest valleys")
    }

    private func steepest(_ rings: [SCNVector3]) -> Float {
        zip(rings, rings.dropFirst()).map { q, r in
            let flat = ((r.x - q.x) * (r.x - q.x) + (r.z - q.z) * (r.z - q.z)).squareRoot()
            return abs(r.y - q.y) / max(flat, 1)
        }.max() ?? 0
    }

    private var allCourses: [StageDefinition] {
        StageDefinition.allStages + RouteID.allCases.flatMap { RouteCatalog.courses(in: $0) }
    }

    /// Rings are lifted over the ground at stage start (MissionEngine).
    /// Over the trial worlds a plain lift made a 0.54 wall in the canyon;
    /// `CourseGenerator.lift` raises the neighbours instead.
    func testLiftedCoursesStayFlyableOverTrialWorlds() {
        for profile in [WorldProfile.canyonTrial, .archipelagoTrial] {
            let terrain = TerrainGenerator(parentNode: SCNNode(), seed: 42, theme: .wild, profile: profile)
            for stage in allCourses {
                let floor: (SCNVector3) -> Float = { terrain.heightAt(x: $0.x, z: $0.z) + stage.ringRadius + 20 }
                let lifted = CourseGenerator.lift(stage.generateRings(), floor: floor)
                XCTAssertLessThanOrEqual(steepest(lifted), CourseGenerator.maxClimbSlope + 0.001, "course \(stage.index)")
                for r in lifted { XCTAssertGreaterThanOrEqual(r.y, floor(r) - 1e-3, "clearance, course \(stage.index)") }
            }
        }
    }

    /// On the shipped worlds the new lift is exactly the old clamp, so
    /// no existing course moves.
    func testLiftLeavesShippedCoursesWhereTheyWere() {
        for theme in MapTheme.allCases {
            let terrain = TerrainGenerator(parentNode: SCNNode(), seed: 42, theme: theme)
            for stage in allCourses {
                let rings = stage.generateRings()
                let floor: (SCNVector3) -> Float = { terrain.heightAt(x: $0.x, z: $0.z) + stage.ringRadius + 20 }
                let old = rings.map { SCNVector3($0.x, max($0.y, floor($0)), $0.z) }
                XCTAssertEqual(CourseGenerator.lift(rings, floor: floor).map(\.y), old.map(\.y),
                               "\(theme.rawValue) course \(stage.index)")
            }
        }
    }
}
