import SceneKit
import UIKit

/// A particle effect as data (B2 in benchmark/PLAN.md, after Effekseer's
/// split between authored effects and the code that plays them). Every
/// sightseeing emitter — set pieces, sky wonders, festival fireworks —
/// and the one-shot feedback bursts are listed in `EffectPreset+Catalog`
/// and built by `makeSystem()`. Vehicle trails keep their own table
/// (`CharacterRegistry.trailParameters`), which the boost code reads.
///
/// Defaults match a fresh `SCNParticleSystem` except `image` (soft dot)
/// and lighting (always off), so a preset only lists what differs.
/// A value type, so building runs on any thread (`prewarm` builds set
/// pieces in the background).
struct EffectPreset: Sendable, Equatable {
    enum Emitter: Sendable, Equatable {
        case point
        case box(width: Float, height: Float, length: Float)
        case cylinder(radius: Float, height: Float)
        case torus(ring: Float, pipe: Float)
    }

    /// Values at points over a particle's life (0…1), linear in between.
    struct Curve: Sendable, Equatable {
        var times: [Float]
        var values: [Float]
        init(_ keys: (Float, Float)...) {
            times = keys.map(\.0)
            values = keys.map(\.1)
        }
    }

    var name: String
    var birthRate: CGFloat
    /// 0 loops forever; otherwise emit for this long, once.
    var burst: CGFloat = 0
    var life: CGFloat
    var lifeVariation: CGFloat = 0
    var speed: CGFloat = 0
    var speedVariation: CGFloat = 0
    var direction = SIMD3<Float>(0, 1, 0)
    /// Degrees around `direction`.
    var spread: CGFloat = 0
    var emitter: Emitter = .point
    /// Born inside the emitter shape rather than on its surface.
    var fillsVolume = false
    var acceleration = SIMD3<Float>(0, 0, 0)
    var damping: CGFloat = 0
    var size: CGFloat
    var sizeVariation: CGFloat = 0
    var stretch: CGFloat = 0
    /// Linear RGBA, 0…1.
    var color: SIMD4<Float>
    /// Hue, saturation, brightness, alpha variation (SceneKit's meaning).
    var colorVariation = SIMD4<Float>(0, 0, 0, 0)
    /// Additive glow, or plain alpha blending.
    var additive = true
    /// Particles move with the emitter node (bursts that ride on the
    /// character) instead of staying where they were born.
    var followsEmitter = false
    var sizeOverLife: Curve?
    var opacityOverLife: Curve?

    func makeSystem() -> SCNParticleSystem {
        let ps = SCNParticleSystem()
        ps.particleImage = Self.dotImage
        ps.isLightingEnabled = false
        ps.birthRate = birthRate
        if burst > 0 {
            ps.loops = false
            ps.emissionDuration = burst
        }
        ps.particleLifeSpan = life
        ps.particleLifeSpanVariation = lifeVariation
        ps.particleVelocity = speed
        ps.particleVelocityVariation = speedVariation
        ps.emittingDirection = SCNVector3(direction.x, direction.y, direction.z)
        ps.spreadingAngle = spread
        switch emitter {
        case .point: break
        case let .box(w, h, l):
            ps.emitterShape = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(l), chamferRadius: 0)
        case let .cylinder(r, h):
            ps.emitterShape = SCNCylinder(radius: CGFloat(r), height: CGFloat(h))
        case let .torus(ring, pipe):
            ps.emitterShape = SCNTorus(ringRadius: CGFloat(ring), pipeRadius: CGFloat(pipe))
        }
        ps.birthLocation = fillsVolume ? .volume : .surface
        ps.acceleration = SCNVector3(acceleration.x, acceleration.y, acceleration.z)
        ps.dampingFactor = damping
        ps.particleSize = size
        ps.particleSizeVariation = sizeVariation
        ps.stretchFactor = stretch
        ps.particleColor = UIColor(red: CGFloat(color.x), green: CGFloat(color.y),
                                   blue: CGFloat(color.z), alpha: CGFloat(color.w))
        ps.particleColorVariation = SCNVector4(colorVariation.x, colorVariation.y, colorVariation.z, colorVariation.w)
        ps.blendMode = additive ? .additive : .alpha
        ps.isLocal = followsEmitter
        var controllers: [SCNParticleSystem.ParticleProperty: SCNParticlePropertyController] = [:]
        if let sizeOverLife { controllers[.size] = Self.controller(sizeOverLife) }
        if let opacityOverLife { controllers[.opacity] = Self.controller(opacityOverLife) }
        if !controllers.isEmpty { ps.propertyControllers = controllers }
        return ps
    }

    /// A node carrying this effect, at `position` in its parent.
    func makeNode(at position: SCNVector3 = SCNVector3Zero) -> SCNNode {
        let node = SCNNode()
        node.name = "effect_\(name)"
        node.position = position
        node.addParticleSystem(makeSystem())
        return node
    }

    /// The same preset in another colour (festival fireworks pick a hue).
    func tinted(_ colour: UIColor) -> EffectPreset {
        var copy = self
        copy.color = Self.rgba(colour)
        return copy
    }

    /// How long a one-shot burst needs before its node can go.
    var lifetime: TimeInterval {
        TimeInterval(burst + life + lifeVariation)
    }

    static func rgba(_ colour: UIColor) -> SIMD4<Float> {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        colour.getRed(&r, green: &g, blue: &b, alpha: &a)
        return SIMD4(Float(r), Float(g), Float(b), Float(a))
    }

    private static func controller(_ curve: Curve) -> SCNParticlePropertyController {
        let animation = CAKeyframeAnimation()
        animation.values = curve.values.map { NSNumber(value: $0) }
        animation.keyTimes = curve.times.map { NSNumber(value: $0) }
        // Input is the particle's normalised life (0…1) by default.
        return SCNParticlePropertyController(animation: animation)
    }

    /// Soft round dot, shared by every preset (tinted by `color`).
    /// `UIGraphicsImageRenderer` is thread-safe; a lazy `static let` runs once.
    static let dotImage: UIImage = {
        let size = CGSize(width: 32, height: 32)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                             endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        }
    }()
}
