import SceneKit
import UIKit

/// Fine grain on the near ground (B5 in benchmark/PLAN.md). The detailed
/// chunks are flat vertex colour on a 3 m grid; a small tiling texture
/// (rendered by `scripts/textures/build_textures.sh`, kept in a band
/// under white) is multiplied over them with world-space UVs, so it lines
/// up across chunks. Their vertex colours are divided by the texture's
/// mean first, so on average the ground keeps the colour it had (and
/// meets the plain far terrain without a step).
///
/// Only the desert carries it (owner call, 2026-11-30): the ripples are the
/// one place it reads clearly, and on the iPhone XS soak the other worlds
/// dropped a few more single frames with it on. `terrain_detail` stays in
/// the bundle so another world is a one-line change in `textureName(for:)`.
enum TerrainDetail {
    /// World metres one tile covers, per texture.
    static func tileSize(for name: String) -> Float {
        name == "sand_ripples" ? 48 : 32
    }

    /// Debug comparison: `-TFNoDetail YES` draws the plain ground.
    static var isEnabled: Bool {
        #if DEBUG
        return !UserDefaults.standard.bool(forKey: "TFNoDetail")
        #else
        return true
        #endif
    }

    /// The world's tile, or nil for plain ground.
    static func textureName(for theme: MapTheme) -> String? {
        theme == .desert ? "sand_ripples" : nil
    }

    /// Tile size for the world's detail, or nil when it has none (or the
    /// debug switch is off) — chunks then get no UVs and no lift.
    static func tile(for theme: MapTheme) -> Float? {
        guard isEnabled, let name = textureName(for: theme), texture(named: name) != nil else { return nil }
        return tileSize(for: name)
    }

    /// A loaded texture and its mean brightness (0…1).
    struct Texture: @unchecked Sendable {   // UIImage is immutable once loaded
        let image: UIImage
        let mean: CGFloat
    }

    /// `NSCache` is documented thread-safe.
    nonisolated(unsafe) private static let cache = NSCache<NSString, Box>()
    private final class Box: @unchecked Sendable {   // immutable
        let texture: Texture?
        init(_ texture: Texture?) { self.texture = texture }
    }

    /// Nil when the file is missing (the ground then stays plain).
    /// `NSCache` is thread-safe; the first load is ~1 ms.
    static func texture(named name: String) -> Texture? {
        if let box = cache.object(forKey: name as NSString) { return box.texture }
        let texture = Bundle.main.url(forResource: name, withExtension: "png")
            .flatMap { UIImage(contentsOfFile: $0.path) }
            .map { Texture(image: $0, mean: meanBrightness($0)) }
        cache.setObject(Box(texture), forKey: name as NSString)
        return texture
    }

    /// Material for the detailed chunks: the shared lambert, with the
    /// tile multiplied in.
    static func chunkMaterial(for theme: MapTheme) -> SCNMaterial {
        let material = TerrainGenerator.terrainMaterial()
        guard isEnabled, let name = textureName(for: theme), let texture = texture(named: name) else { return material }
        material.multiply.contents = texture.image
        material.multiply.wrapS = .repeat
        material.multiply.wrapT = .repeat
        material.multiply.mipFilter = .linear
        material.multiply.minificationFilter = .linear
        material.multiply.magnificationFilter = .linear
        return material
    }

    /// What the detailed chunks' vertex colours are divided by (the tile's
    /// mean brightness), or 1 with no detail.
    static func colorScale(for theme: MapTheme) -> Float {
        guard isEnabled, let name = textureName(for: theme), let texture = texture(named: name),
              texture.mean > 0.1 else { return 1 }
        return Float(1 / texture.mean)
    }

    /// World-space UVs for a mesh, shifted by whole tiles near the mesh's
    /// own origin so the numbers stay small (whole-tile shifts are
    /// invisible on a repeating texture).
    static func uvs(for positions: [SCNVector3], origin: SIMD2<Float>, tileSize: Float) -> [CGPoint] {
        let shiftX = (origin.x / tileSize).rounded(.down), shiftZ = (origin.y / tileSize).rounded(.down)
        return positions.map { p in
            CGPoint(x: CGFloat(p.x / tileSize - shiftX), y: CGFloat(p.z / tileSize - shiftZ))
        }
    }

    static func meanBrightness(_ image: UIImage) -> CGFloat {
        guard let cg = image.cgImage else { return 1 }
        // Drawn into a grey context, whatever the file's own format.
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn, !pixels.isEmpty else { return 1 }
        return CGFloat(pixels.reduce(0) { $0 + Int($1) }) / CGFloat(pixels.count * 255)
    }
}
