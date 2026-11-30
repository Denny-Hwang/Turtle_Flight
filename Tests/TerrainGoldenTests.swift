import XCTest
import SceneKit
@testable import TurtleFlight

/// B1-1 (benchmark/PLAN.md): the seven shipped worlds keep their ground
/// exactly. Courses, ghosts, landmark placement and screenshots all sit
/// on these heights, so any change to the noise code (B1 recipes, hash
/// fixes, batching) must leave them within 1e-4 m.
///
/// Values recorded 2026-11-29 from main `2a46421`, seed 42.
final class TerrainGoldenTests: XCTestCase {

    private static let points: [(x: Float, z: Float)] = [
        (1624.5361, 993.92725), (5312.2676, -5985.09), (-5052.3594, -3972.662), (2984.5889, 1440.792),
        (1543.731, -4151.1816), (-262.16064, -2549.8674), (5659.573, -381.47656), (-5619.348, -3112.0083),
        (5512.6797, -4232.7773), (4067.3623, -5551.025), (-611.9551, -1439.0225), (-1622.7856, 1406.6821),
        (1916.8677, 2154.0308), (5598.8213, -5978.0474), (4458.127, 690.19824), (5381.6426, -5042.4385),
        (0, 0), (199.9, 200.1), (-0.5, 1200), (12345.6, -9876.5)
    ]

    /// Sky, space and ocean share one shape (the 1.0 worlds).
    private static let rolling: [Float] = [
        162.56876, 212.86981, 164.57376, 81.23682, 227.24992, 131.17656, 192.83606, 145.36774, 177.20509, 157.13188,
        135.53297, 108.43231, 190.75740, 77.63142, 139.02100, 88.90937, 151.36401, 222.26404, 163.63676, 155.57861
    ]

    private static let golden: [MapTheme: [Float]] = [
        .sky: rolling,
        .space: rolling,
        .ocean: rolling,
        .desert: [85.34460, 48.98165, 61.40616, 65.42796, 54.47957, 85.38663, 72.63998, 42.13114, 74.75947, 57.48834,
                  83.56934, 57.45431, 64.20281, 48.83310, 51.42385, 34.11414, 69.59107, 94.06670, 98.09785, 80.87954],
        .city: [8.45811, 12.04273, 13.48520, 15.14073, 2.53942, 3.25409, 18.54315, 1.02643, 12.49761, 4.86354,
                17.58634, 17.90461, 14.94433, 14.65247, 10.45423, -11.22705, 13.40920, 17.42525, 8.97647, 6.31376],
        .seoul: [28.87507, 7.05757, 57.29343, 4.53909, 66.66640, 14.80315, -4.43326, 29.42135, 85.90417, 8.68215,
                 19.52376, 13.64390, 16.06757, 37.55006, 59.70963, 25.76060, 29.90934, 67.27757, 67.84079, 59.96689],
        .wild: [123.80563, 6.32533, 46.46606, 59.45956, 24.08786, 123.94144, 82.75992, -15.80709, 89.60751, 33.80849,
                118.07019, 33.69853, 55.50139, 5.84538, 14.21552, -41.70816, 72.90962, 151.98474, 165.00842, 109.38005]
    ]

    func testEveryShippedWorldIsPinned() {
        XCTAssertEqual(Set(Self.golden.keys), Set(MapTheme.allCases), "a new world needs its own golden row")
    }

    func testShippedWorldsKeepTheirGround() throws {
        for theme in MapTheme.allCases {
            let expected = try XCTUnwrap(Self.golden[theme])
            let terrain = TerrainGenerator(parentNode: SCNNode(), seed: 42, theme: theme)
            for (i, p) in Self.points.enumerated() {
                XCTAssertEqual(terrain.heightAt(x: p.x, z: p.z), expected[i], accuracy: 1e-4,
                               "\(theme.rawValue) point \(i)")
            }
        }
    }
}
