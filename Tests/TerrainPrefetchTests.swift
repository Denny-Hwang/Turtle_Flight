import XCTest
import SceneKit
@testable import TurtleFlight

/// B4-2 (benchmark/PLAN.md): chunks beyond the visible window are built
/// ahead in the background; crossing a border only attaches them.
final class TerrainPrefetchTests: XCTestCase {

    private typealias Coord = TerrainGenerator.ChunkCoord
    private let size = Constants.Terrain.chunkSize

    private func point(_ cx: Int, _ cz: Int) -> SCNVector3 {
        SCNVector3((Float(cx) + 0.5) * size, 300, (Float(cz) + 0.5) * size)
    }

    func testRingAroundTheWindowIsBuiltAhead() {
        let terrain = TerrainGenerator(parentNode: SCNNode(), theme: .sky)
        terrain.updateChunks(playerPosition: point(0, 0))
        XCTAssertEqual(terrain.loadedChunkCoords, TerrainGenerator.square(around: Coord(x: 0, z: 0), half: 1))
        terrain.waitForPrefetch()
        let ring = TerrainGenerator.square(around: Coord(x: 0, z: 0), half: 2)
            .subtracting(TerrainGenerator.square(around: Coord(x: 0, z: 0), half: 1))
        XCTAssertEqual(terrain.readyChunkCoords, ring)
    }

    func testCrossingABorderAttachesReadyChunks() {
        let parent = SCNNode()
        let terrain = TerrainGenerator(parentNode: parent, theme: .sky)
        terrain.updateChunks(playerPosition: point(0, 0))
        terrain.waitForPrefetch()

        terrain.updateChunks(playerPosition: point(1, 1))   // diagonal: five new chunks
        let window = TerrainGenerator.square(around: Coord(x: 1, z: 1), half: 1)
        XCTAssertEqual(terrain.loadedChunkCoords, window)
        // All five came from the ready ring, and the far side was dropped.
        let ready = terrain.readyChunkCoords
        XCTAssertTrue(ready.isDisjoint(with: window))
        XCTAssertFalse(ready.contains(Coord(x: -2, z: 0)))
        XCTAssertEqual(parent.childNodes.filter { $0.name?.hasPrefix("chunk_") == true }.count, 9)
    }

    func testReadyChunkMatchesOneBuiltInPlace() throws {
        let inPlaceParent = SCNNode()
        let inPlace = TerrainGenerator(parentNode: inPlaceParent, theme: .city)
        inPlace.updateChunks(playerPosition: point(1, 0))

        let aheadParent = SCNNode()
        let ahead = TerrainGenerator(parentNode: aheadParent, theme: .city)
        ahead.updateChunks(playerPosition: point(0, 0))
        ahead.waitForPrefetch()
        XCTAssertTrue(ahead.readyChunkCoords.contains(Coord(x: 2, z: 0)))
        ahead.updateChunks(playerPosition: point(1, 0))

        let a = try XCTUnwrap(inPlaceParent.childNode(withName: "chunk_2_0", recursively: false))
        let b = try XCTUnwrap(aheadParent.childNode(withName: "chunk_2_0", recursively: false))
        XCTAssertEqual(a.geometry?.sources(for: .vertex).first?.vectorCount,
                       b.geometry?.sources(for: .vertex).first?.vectorCount)
        XCTAssertEqual(a.childNodes.compactMap(\.name).sorted(), b.childNodes.compactMap(\.name).sorted())
    }

    func testClearDropsBuildsInFlight() {
        let terrain = TerrainGenerator(parentNode: SCNNode(), theme: .sky)
        terrain.updateChunks(playerPosition: point(0, 0))
        terrain.clearAllChunks()
        terrain.waitForPrefetch()
        XCTAssertTrue(terrain.readyChunkCoords.isEmpty)
        XCTAssertTrue(terrain.loadedChunkCoords.isEmpty)
    }

    func testNextFarCentreLeadsTowardTheNearestBorder() {
        let snap = TerrainGenerator.farSnap
        let centre = SIMD2<Float>(0, 0)
        func next(_ x: Float, _ z: Float) -> SIMD2<Float> {
            TerrainGenerator.nextFarCentre(playerPosition: SCNVector3(x, 0, z), centre: centre)
        }
        XCTAssertEqual(next(50, -50), centre)
        XCTAssertEqual(next(150, 10), SIMD2(snap, 0))
        XCTAssertEqual(next(-150, 120), SIMD2(-snap, snap))
    }
}
