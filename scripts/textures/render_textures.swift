// Renders the bundled detail textures (benchmark/PLAN.md B5) as tiling
// grey PNGs (stored RGB, see `writePNG`). Everything is noise maths — no source images,
// no generated-by-model art — so it runs anywhere (CI, agents):
//
//   bash scripts/textures/build_textures.sh
//
// The terrain multiplies its vertex colour by these (and divides the
// colour by the texture's mean first, so the average brightness stays),
// so every texel is kept in a band under white (`low...1`): grain, not paint.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 256

/// Value noise on a lattice that wraps every `period` cells, so the
/// tile repeats with no seam.
struct TileNoise {
    let period: Int
    let seed: UInt64

    func hash(_ x: Int, _ y: Int) -> Double {
        let xi = ((x % period) + period) % period, yi = ((y % period) + period) % period
        var h = UInt64(truncatingIfNeeded: xi) &* 0x9E37_79B9_7F4A_7C15
            ^ UInt64(truncatingIfNeeded: yi) &* 0xC2B2_AE3D_27D4_EB4F ^ seed
        h ^= h >> 33; h &*= 0xFF51_AFD7_ED55_8CCD; h ^= h >> 33
        return Double(h % 10_000) / 10_000
    }

    /// `u`, `v` in [0, 1) across the tile.
    func sample(_ u: Double, _ v: Double) -> Double {
        let x = u * Double(period), y = v * Double(period)
        let x0 = Int(floor(x)), y0 = Int(floor(y))
        let fx = x - floor(x), fy = y - floor(y)
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
        let a = hash(x0, y0), b = hash(x0 + 1, y0), c = hash(x0, y0 + 1), d = hash(x0 + 1, y0 + 1)
        return (a + (b - a) * sx) * (1 - sy) + (c + (d - c) * sx) * sy
    }
}

/// Tiling fBm: each octave doubles the lattice period, so it still wraps.
func fbm(_ u: Double, _ v: Double, basePeriod: Int, octaves: Int, seed: UInt64) -> Double {
    var total = 0.0, amplitude = 1.0, norm = 0.0
    for i in 0..<octaves {
        total += TileNoise(period: basePeriod << i, seed: seed &+ UInt64(i)).sample(u, v) * amplitude
        norm += amplitude
        amplitude *= 0.5
    }
    return total / norm
}

/// Stretch `values` to fill [low, 1] (min → low, max → 1).
func normalise(_ values: [Double], low: Double) -> [UInt8] {
    let lo = values.min() ?? 0, hi = values.max() ?? 1
    return values.map { v in
        let t = hi > lo ? (v - lo) / (hi - lo) : 0
        return UInt8((low + (1 - low) * t) * 255 + 0.5)
    }
}

struct Texture {
    let name: String
    let note: String
    let low: Double
    let value: (_ u: Double, _ v: Double) -> Double
}

let textures: [Texture] = [
    // Mottled ground: broad patches plus a fine grain. Most worlds.
    Texture(name: "terrain_detail", note: "ground grain", low: 0.72) { u, v in
        0.65 * fbm(u, v, basePeriod: 4, octaves: 3, seed: 11) + 0.35 * fbm(u, v, basePeriod: 32, octaves: 2, seed: 23)
    },
    // Wind ripples across sand, bent by noise so they wander, plus grain.
    // 12 crests per tile; the warp is a whole number of tiles' worth of
    // phase at the edges because the noise itself tiles.
    Texture(name: "sand_ripples", note: "desert ripples", low: 0.84) { u, v in
        let warp = fbm(u, v, basePeriod: 3, octaves: 2, seed: 41) * 2.2
        let ripple = 0.5 + 0.5 * sin(2 * Double.pi * (12 * v + warp))
        return 0.75 * pow(ripple, 1.6) + 0.25 * fbm(u, v, basePeriod: 48, octaves: 1, seed: 47)
    }
]

/// Written as plain RGB (grey in all three channels): SceneKit's Metal
/// texture loader aborts on 8-bit single-channel PNGs ("invalid pixel
/// format", seen in the simulator on first draw).
func writePNG(_ pixels: [UInt8], to url: URL) throws {
    var rgbx = [UInt8](repeating: 255, count: pixels.count * 4)
    for (i, g) in pixels.enumerated() { rgbx[i * 4] = g; rgbx[i * 4 + 1] = g; rgbx[i * 4 + 2] = g }
    let provider = CGDataProvider(data: Data(rgbx) as CFData)!
    let image = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "render_textures", code: 1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw NSError(domain: "render_textures", code: 2) }
}

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "TurtleFlight/Textures")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for texture in textures {
    var values = [Double](repeating: 0, count: size * size)
    for y in 0..<size {
        for x in 0..<size {
            values[y * size + x] = texture.value(Double(x) / Double(size), Double(y) / Double(size))
        }
    }
    let url = outDir.appendingPathComponent("\(texture.name).png")
    try writePNG(normalise(values, low: texture.low), to: url)
    print("\(texture.name).png — \(texture.note)")
}
