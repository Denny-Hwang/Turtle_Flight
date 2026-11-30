import simd

/// Terrain noise shapes beyond plain fBm, for new worlds (B1 in
/// benchmark/PLAN.md, after FastNoise2's node graph: Fractal FBm /
/// Ridged, DomainWarp, Cellular-style masks). Every recipe takes and
/// returns values in [0, 1], built on `MathHelpers.valueNoise2D`.
///
/// The seven shipped worlds never come through here: they keep
/// `MathHelpers.fractalNoise` exactly (TerrainGoldenTests).
enum NoiseRecipe: Sendable, Equatable {
    /// Plain fractal Brownian motion (what the shipped worlds use).
    case fbm(octaves: Int)
    /// Ridged multifractal: sharp crests, smooth valleys — mountain
    /// spines, canyon rims.
    case ridged(octaves: Int)
    /// Billow: round, puffy hills.
    case billow(octaves: Int)
    /// Ridges bent by a domain warp into winding valleys — a canyon
    /// world. `amplitude` in noise cells (1 = one base cell).
    case canyon(amplitude: Float)
    /// Islands on a jittered grid of `cell` noise units, each `radius`
    /// across with a `falloff` shore, hills on top, sea in between.
    case archipelago(cell: Float, radius: Float, falloff: Float)

    /// Value in [0, 1] at noise-space (x, y).
    func sample(x: Float, y: Float, seed: Int) -> Float {
        switch self {
        case .fbm(let octaves):
            return NoiseRecipes.fbm(x: x, y: y, octaves: octaves, seed: seed)
        case .ridged(let octaves):
            return NoiseRecipes.ridged(x: x, y: y, octaves: octaves, seed: seed)
        case .billow(let octaves):
            return NoiseRecipes.billow(x: x, y: y, octaves: octaves, seed: seed)
        case .canyon(let amplitude):
            return NoiseRecipes.warped(x: x, y: y, amplitude: amplitude, seed: seed) { wx, wy in
                NoiseRecipes.ridged(x: wx, y: wy, octaves: 5, seed: seed)
            }
        case let .archipelago(cell, radius, falloff):
            let mask = NoiseRecipes.islands(x: x, y: y, cell: cell, radius: radius, falloff: falloff, seed: seed)
            // Hills on the islands; the sea floor stays at 0.
            return mask * (0.35 + 0.65 * NoiseRecipes.fbm(x: x, y: y, octaves: 4, seed: seed &+ 17))
        }
    }
}

/// The building blocks. Pure functions of (x, y, seed).
enum NoiseRecipes {
    static func base(_ x: Float, _ y: Float, _ seed: Int) -> Float {
        MathHelpers.valueNoise2D(x: x, y: y, seed: seed)
    }

    /// Same maths as `MathHelpers.fractalNoise` (gain 0.5, lacunarity 2).
    static func fbm(x: Float, y: Float, octaves: Int = 4, seed: Int) -> Float {
        var total: Float = 0, amplitude: Float = 1, frequency: Float = 1, norm: Float = 0
        for i in 0..<octaves {
            total += base(x * frequency, y * frequency, seed + i) * amplitude
            norm += amplitude
            amplitude *= 0.5
            frequency *= 2
        }
        return total / norm
    }

    /// Ridged multifractal (Musgrave). Each octave is weighted by the
    /// previous one, so crests get detail and valleys stay smooth.
    static func ridged(x: Float, y: Float, octaves: Int = 5, seed: Int) -> Float {
        var total: Float = 0, amplitude: Float = 1, frequency: Float = 1, norm: Float = 0
        var weight: Float = 1
        for i in 0..<octaves {
            var signal = 1 - abs(base(x * frequency, y * frequency, seed + i) * 2 - 1)
            signal *= signal * weight
            weight = simd_clamp(signal * 2, 0, 1)
            total += signal * amplitude
            norm += amplitude
            amplitude *= 0.5
            frequency *= 2
        }
        return total / norm
    }

    /// Folded noise: |2n − 1| per octave.
    static func billow(x: Float, y: Float, octaves: Int = 4, seed: Int) -> Float {
        var total: Float = 0, amplitude: Float = 1, frequency: Float = 1, norm: Float = 0
        for i in 0..<octaves {
            total += abs(base(x * frequency, y * frequency, seed + i) * 2 - 1) * amplitude
            norm += amplitude
            amplitude *= 0.5
            frequency *= 2
        }
        return total / norm
    }

    /// Move the sample point by two decorrelated fBm offsets, then shape.
    static func warped(x: Float, y: Float, amplitude: Float, seed: Int,
                       shape: (Float, Float) -> Float) -> Float {
        let qx = fbm(x: x, y: y, octaves: 3, seed: seed &+ 101)
        let qy = fbm(x: x + 5.2, y: y + 1.3, octaves: 3, seed: seed &+ 202)
        return shape(x + amplitude * (qx * 2 - 1), y + amplitude * (qy * 2 - 1))
    }

    /// 1 inside `radius`, easing to 0 across `falloff`.
    static func islandMask(distance d: Float, radius: Float, falloff: Float) -> Float {
        let t = simd_clamp((d - radius) / falloff, 0, 1)
        return 1 - t * t * (3 - 2 * t)
    }

    /// Island coverage in [0, 1] (Cellular idea): one candidate island
    /// per grid cell, jittered anywhere in its cell, a quarter of cells
    /// left as open sea, each island its own size, and the shore pushed
    /// in and out by noise so no two coastlines are circles.
    static func islands(x: Float, y: Float, cell: Float, radius: Float, falloff: Float, seed: Int) -> Float {
        let cx = Int(floor(x / cell)), cy = Int(floor(y / cell))
        // Ragged shore: up to ±40% of the radius.
        let shore = (fbm(x: x * 1.7, y: y * 1.7, octaves: 3, seed: seed &+ 303) - 0.5) * 0.8 * radius
        var coverage: Float = 0
        for dx in -1...1 {
            for dy in -1...1 {
                // Integer lattice points: value noise returns the raw hash
                // there (its centre would average four towards 0.5).
                let gx = Float(cx + dx), gy = Float(cy + dy)
                guard base(gx, gy, seed &+ 304) > 0.25 else { continue }   // open sea
                let px = (gx + 0.1 + base(gx, gy, seed &+ 301) * 0.8) * cell
                let py = (gy + 0.1 + base(gx, gy, seed &+ 302) * 0.8) * cell
                let size = radius * (0.55 + base(gx, gy, seed &+ 305) * 0.9)
                let d = simd_distance(SIMD2(x, y), SIMD2(px, py)) + shore
                coverage = max(coverage, islandMask(distance: d, radius: size, falloff: falloff))
            }
        }
        return coverage
    }
}
