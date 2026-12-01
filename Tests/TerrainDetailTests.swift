import XCTest
import SceneKit
@testable import TurtleFlight

/// B5 (benchmark/PLAN.md): ground detail textures.
final class TerrainDetailTests: XCTestCase {

    private let names = ["terrain_detail", "sand_ripples"]

    func testTexturesAreBundledSmallAndRGB() throws {
        var bytes = 0
        for name in names {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "png"), name)
            bytes += try Data(contentsOf: url).count
            let texture = try XCTUnwrap(TerrainDetail.texture(named: name))
            let cg = try XCTUnwrap(texture.image.cgImage)
            XCTAssertEqual(cg.width, 256)
            // SceneKit aborts on single-channel PNGs (Metal pixel format).
            XCTAssertGreaterThanOrEqual(cg.bitsPerPixel, 24, name)
            // Grain, not paint: kept under white, darkening on average by
            // well under a fifth.
            XCTAssertGreaterThan(texture.mean, 0.8, name)
            XCTAssertLessThan(texture.mean, 1, name)
        }
        XCTAssertLessThan(bytes, 1_000_000, "bundle budget")
    }

    /// Opposite edges match, so the tile repeats without a seam.
    func testTilesWrap() throws {
        for name in names {
            let cg = try XCTUnwrap(TerrainDetail.texture(named: name)?.image.cgImage)
            let gray = Self.gray(cg)
            let n = cg.width
            var worst = 0
            for i in 0..<n {
                worst = max(worst, abs(Int(gray[i * n]) - Int(gray[i * n + n - 1])))           // left vs right
                worst = max(worst, abs(Int(gray[i]) - Int(gray[(n - 1) * n + i])))             // top vs bottom
            }
            // Neighbouring texels of a smooth tile differ by a few levels.
            XCTAssertLessThan(worst, 24, "\(name) seam \(worst)")
        }
    }

    /// The same world point gets the same texel in two chunks: UVs differ
    /// only by whole tiles.
    func testUVsLineUpAcrossChunks() {
        let point = [SCNVector3(200, 0, 123.4)]
        for tile: Float in [32, 48] {
            let a = TerrainDetail.uvs(for: point, origin: SIMD2(0, 0), tileSize: tile)[0]
            let b = TerrainDetail.uvs(for: point, origin: SIMD2(200, 0), tileSize: tile)[0]
            let dx = a.x - b.x, dy = a.y - b.y
            XCTAssertEqual(dx, dx.rounded(), accuracy: 1e-4)
            XCTAssertEqual(dy, dy.rounded(), accuracy: 1e-4)
        }
        // Far from the origin the numbers stay small.
        let far = TerrainDetail.uvs(for: [SCNVector3(90_010, 0, -90_010)], origin: SIMD2(90_000, -90_200), tileSize: 32)[0]
        XCTAssertLessThan(abs(far.x) + abs(far.y), 20)
    }

    func testChunksCarryDetailAndKeepTheirAverageColour() throws {
        let parent = SCNNode()
        let terrain = TerrainGenerator(parentNode: parent, theme: .desert)
        terrain.updateChunks(playerPosition: SCNVector3(100, 300, 100))
        let chunk = try XCTUnwrap(parent.childNode(withName: "chunk_0_0", recursively: false))
        let geometry = try XCTUnwrap(chunk.geometry)
        XCTAssertFalse(geometry.sources(for: .texcoord).isEmpty)
        XCTAssertNotNil(geometry.firstMaterial?.multiply.contents as? UIImage)
        let far = try XCTUnwrap(parent.childNode(withName: "far_terrain", recursively: false))
        XCTAssertNil(far.geometry?.firstMaterial?.multiply.contents as? UIImage, "far ground stays plain")
        // Colours are lifted by 1 / mean so the textured ground averages out.
        let mean = try XCTUnwrap(TerrainDetail.texture(named: "sand_ripples")).mean
        XCTAssertEqual(TerrainDetail.colorScale(for: .desert), Float(1 / mean), accuracy: 1e-5)
    }

    /// Only the desert is textured (owner call 2026-11-30); the other
    /// worlds' chunks stay plain, with no UVs and no colour lift.
    func testOnlyTheDesertIsTextured() throws {
        for theme in MapTheme.allCases {
            let parent = SCNNode()
            let terrain = TerrainGenerator(parentNode: parent, theme: theme)
            terrain.updateChunks(playerPosition: SCNVector3(100, 300, 100))
            let geometry = try XCTUnwrap(parent.childNode(withName: "chunk_0_0", recursively: false)?.geometry)
            let textured = geometry.firstMaterial?.multiply.contents is UIImage
            XCTAssertEqual(textured, theme == .desert, "\(theme)")
            XCTAssertEqual(geometry.sources(for: .texcoord).isEmpty, theme != .desert, "\(theme)")
            if theme != .desert { XCTAssertEqual(TerrainDetail.colorScale(for: theme), 1, "\(theme)") }
        }
    }

    private static func gray(_ cg: CGImage) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: cg.width * cg.height)
        pixels.withUnsafeMutableBytes { buffer in
            let ctx = CGContext(data: buffer.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                bytesPerRow: cg.width, space: CGColorSpaceCreateDeviceGray(),
                                bitmapInfo: CGImageAlphaInfo.none.rawValue)
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return pixels
    }
}
