import XCTest
import SceneKit
@testable import TurtleFlight

/// B3 (benchmark/PLAN.md): a fast frame must not carry the character
/// through a thin landmark part.
///
/// Fly straight at the middle of every collider of every landmark along
/// ±x / ±z at top speed, with the game's per-frame push-out, over several
/// frame times and sampling phases. A run fails when the first contact
/// pushes the character on along its way (it was past the part's middle).
/// Being pushed back, sideways or onto a roof is a fair bump.
final class LandmarkTunnelingTests: XCTestCase {

    /// Fastest the character moves: energy cap × boost × the penguin's
    /// dash, km/h → m/s (≈ 253 m/s: 4.2 m a frame at 60 fps, 12.7 m at
    /// the 0.05 s frame cap).
    static let topSpeed: Float = Constants.Flight.maxEnergySpeed * Constants.Flight.boostMultiplier * 1.2 / 3.6

    enum Check { case endPoint, sweep }

    struct Miss: CustomStringConvertible {
        let kind: LandmarkKind, shape: Int, direction: SIMD3<Float>, dt: Float
        var description: String { "\(kind.rawValue)#\(shape) dir \(direction) dt \(dt)" }
    }

    static func misses(check: Check, dt: Float) -> [Miss] {
        var out: [Miss] = []
        let step = topSpeed * dt
        let dirs: [SIMD3<Float>] = [SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 0, -1)]
        for kind in LandmarkKind.allCases {
            let placement = LandmarkField.Placement(kind: kind, cell: SIMD2(1, 1), position: SCNVector3(0, 0, 0))
            for (index, shape) in kind.colliders.enumerated() {
                let target = middle(of: shape)
                for dir in dirs {
                    for phase in 0..<6 where tunnels(from: target - dir * (400 + step * Float(phase) / 6), dir: dir,
                                                     step: step, target: target, check: check, placement: placement) {
                        out.append(Miss(kind: kind, shape: index, direction: dir, dt: dt))
                        break
                    }
                }
            }
        }
        return out
    }

    private static func tunnels(from start: SIMD3<Float>, dir: SIMD3<Float>, step: Float, target: SIMD3<Float>,
                                check: Check, placement: LandmarkField.Placement) -> Bool {
        var p = start
        while simd_dot(p - target, dir) < 60 {
            let next = p + dir * step
            let normal: SIMD3<Float>?
            switch check {
            case .endPoint:
                normal = LandmarkField.contact(at: SCNVector3(next.x, next.y, next.z), placements: [placement])?.normal
            case .sweep:
                normal = LandmarkField.sweep(from: SCNVector3(p.x, p.y, p.z), to: SCNVector3(next.x, next.y, next.z),
                                             placements: [placement])?.normal
            }
            if let normal { return simd_dot(normal, dir) > 0.3 }
            p = next
        }
        return true   // never touched it
    }

    private static func middle(of shape: LandmarkShape) -> SIMD3<Float> {
        switch shape {
        case let .sphere(c, _): return c
        case let .box(c, _): return c
        case let .cone(base, _, _, h): return base + SIMD3(0, h / 2, 0)
        }
    }

    /// B3-1: the old end-point test is fine at 60 and 30 fps but lets a
    /// capped frame (0.05 s) through thin parts — bridge towers and
    /// portals, the obelisk tip, the sky wheel's stand, the pine on the
    /// canyon arch. Kept as the record of why the sweep exists.
    func testEndPointCheckTunnelsOnlyAtTheFrameCap() {
        XCTAssertEqual(Self.misses(check: .endPoint, dt: 1.0 / 60).count, 0)
        XCTAssertEqual(Self.misses(check: .endPoint, dt: 1.0 / 30).count, 0)
        let capped = Self.misses(check: .endPoint, dt: 0.05)
        XCTAssertGreaterThan(capped.count, 0)
        XCTAssertTrue(capped.contains { $0.kind == .riverBridge })
    }

    /// B3-2: sweeping the frame's path stops every run, even at twice
    /// the frame cap.
    func testSweepNeverTunnels() {
        for dt: Float in [1.0 / 60, 1.0 / 30, 0.05, 0.1] {
            let misses = Self.misses(check: .sweep, dt: dt)
            XCTAssertEqual(misses.count, 0, "dt \(dt): \(misses.prefix(5))")
        }
    }

    func testSweepOfAShortStepIsThePointTest() {
        let placement = LandmarkField.Placement(kind: .skyWheel, cell: SIMD2(1, 1), position: SCNVector3(0, 0, 0))
        let p = SCNVector3(-26 + 8, 60, 0)   // just inside the left stand's pad
        let point = LandmarkField.contact(at: p, placements: [placement])
        let swept = LandmarkField.sweep(from: p, to: p, placements: [placement])
        XCTAssertNotNil(point)
        XCTAssertEqual(swept?.normal, point?.normal)
        XCTAssertEqual(swept?.depth, point?.depth)
    }

    /// Normal flight pays little for the sweep: a top-speed frame is
    /// three steps over a full 3×3 field of landmarks.
    func testSweepIsCheap() {
        let placements = (0..<9).map { i in
            LandmarkField.Placement(kind: LandmarkKind.allCases[i % LandmarkKind.allCases.count],
                                    cell: SIMD2(Int32(i % 3), Int32(i / 3)),
                                    position: SCNVector3(Float(i % 3) * 1200, 0, Float(i / 3) * 1200))
        }
        let step = Self.topSpeed / 60
        let start = CACurrentMediaTime()
        for i in 0..<1000 {
            let x = Float(i) * step
            _ = LandmarkField.sweep(from: SCNVector3(x, 150, 600), to: SCNVector3(x + step, 150, 600), placements: placements)
        }
        let perFrameMs = (CACurrentMediaTime() - start)
        print("SWEEP cost per frame: \(perFrameMs) ms")   // 1000 frames, seconds → ms
        XCTAssertLessThan(perFrameMs, 0.1 * 4, "budget 0.1 ms per frame on device; the simulator gets 4×")
    }
}
