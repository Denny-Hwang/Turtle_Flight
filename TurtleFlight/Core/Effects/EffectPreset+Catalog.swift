import SceneKit

/// Every particle effect outside the vehicle trails. The looping ones
/// were inline `SCNParticleSystem` set-ups in `SetPieceFactory`,
/// `WonderFactory` and `FestivalLayer` and keep exactly their old values;
/// the bursts at the end are new feedback (B2-2).
extension EffectPreset {

    // MARK: Set pieces (looping, world space)

    static let cloudTunnelSparkles = EffectPreset(
        name: "cloudTunnelSparkles", birthRate: 12, life: 3, speed: 6, spread: 180,
        emitter: .box(width: 80, height: 80, length: 100), fillsVolume: true,
        size: 2.5, color: SIMD4(1, 0.97, 0.8, 0.8))

    static let thermalUpdraft = EffectPreset(
        name: "thermalUpdraft", birthRate: 30, life: 5, speed: 90, spread: 6,
        emitter: .cylinder(radius: 34, height: 4), fillsVolume: true,
        size: 3, color: SIMD4(1, 1, 0.92, 0.7))

    static let sandWind = EffectPreset(
        name: "sandWind", birthRate: 45, life: 1.6, speed: 12, spread: 180,
        emitter: .torus(ring: 60, pipe: 6),
        size: 2.4, color: SIMD4(0.92, 0.76, 0.50, 0.8), additive: false)

    static let oasisShimmer = EffectPreset(
        name: "oasisShimmer", birthRate: 10, life: 2.5, speed: 10,
        emitter: .cylinder(radius: 26, height: 1),
        size: 2, color: SIMD4(0.75, 0.95, 1, 0.8))

    static let bubbleFountain = EffectPreset(
        name: "bubbleFountain", birthRate: 25, life: 3, speed: 22, spread: 25,
        size: 3, color: SIMD4(0.85, 0.95, 1, 0.8))

    static let kiteWind = EffectPreset(
        name: "kiteWind", birthRate: 20, life: 1.6, speed: 40, direction: SIMD3(0, 0, 1), spread: 10,
        emitter: .torus(ring: 44, pipe: 10), fillsVolume: true,
        size: 2, stretch: 0.25, color: SIMD4(1, 1, 1, 0.7))

    static let waterfallSpray = EffectPreset(
        name: "waterfallSpray", birthRate: 40, life: 1.8, speed: 60, direction: SIMD3(0, -1, 0), spread: 4,
        emitter: .box(width: 10, height: 1, length: 2), fillsVolume: true,
        size: 3, color: SIMD4(0.85, 0.95, 1, 0.85))

    static let cometTail = EffectPreset(
        name: "cometTail", birthRate: 80, life: 2.4, speed: 70, speedVariation: 20,
        direction: SIMD3(1, 0.25, 0.3), spread: 9,
        size: 5, sizeVariation: 2, color: SIMD4(0.65, 0.85, 1, 0.8), colorVariation: SIMD4(0.1, 0.1, 0, 0))

    static let bubbleColumn = EffectPreset(
        name: "bubbleColumn", birthRate: 45, life: 5, speed: 95, spread: 5,
        emitter: .cylinder(radius: 30, height: 2), fillsVolume: true,
        size: 4, sizeVariation: 2, color: SIMD4(0.90, 0.97, 1, 0.7), additive: false)

    // MARK: Sky wonders (looping, world space)

    static let meteorStreaks = EffectPreset(
        name: "meteorStreaks", birthRate: 14, life: 2.2, lifeVariation: 0.6, speed: 420, speedVariation: 120,
        direction: SIMD3(-0.6, -0.55, 0.2), spread: 6,
        emitter: .box(width: 1600, height: 20, length: 900), fillsVolume: true,
        size: 5, stretch: 0.12, color: SIMD4(0.85, 0.95, 1, 1), colorVariation: SIMD4(0.08, 0.2, 0, 0))

    static let wishingStarSparkle = EffectPreset(
        name: "wishingStarSparkle", birthRate: 60, life: 1.4, speed: 14, spread: 180,
        size: 4, color: SIMD4(1, 0.88, 0.45, 1))

    static let rainbowMist = EffectPreset(
        name: "rainbowMist", birthRate: 30, life: 3, speed: 4,
        emitter: .torus(ring: 130, pipe: 10),
        size: 6, color: SIMD4(1, 1, 1, 0.5))

    static let whaleSpout = EffectPreset(
        name: "whaleSpout", birthRate: 25, life: 1.4, speed: 40, spread: 18,
        acceleration: SIMD3(0, -18, 0), size: 6, color: SIMD4(0.85, 0.95, 1, 0.9))

    // MARK: Festival (one-shot, world space)

    /// Firework over the festival; `FestivalLayer` tints each one.
    static let festivalFirework = EffectPreset(
        name: "festivalFirework", birthRate: 900, burst: 0.08, life: 1.6, lifeVariation: 0.4,
        speed: 110, speedVariation: 30, spread: 180,
        acceleration: SIMD3(0, -30, 0), damping: 1.2,
        size: 4, color: SIMD4(1, 1, 1, 1), colorVariation: SIMD4(0.06, 0.2, 0, 0),
        opacityOverLife: Curve((0, 1), (0.6, 1), (1, 0)))

    // MARK: Feedback bursts (one-shot, ride on the character) — B2-2
    //
    // Sized for the 5-unit in-flight billboard: small sparks fly out to
    // just past its edges (speed / damping ≈ 8 units) and are gone in
    // under a second, so they never hide the character or the way ahead.
    // Alpha-blended: additive sparks wash out to white against a day sky.

    /// BULLSEYE gate: gold sparks that pop out, then shrink and fade.
    static let bullseyeBurst = EffectPreset(
        name: "bullseyeBurst", birthRate: 300, burst: 0.06, life: 0.6, lifeVariation: 0.15,
        speed: 20, speedVariation: 6, spread: 180, damping: 2.5,
        size: 0.38, sizeVariation: 0.12, color: SIMD4(1, 0.78, 0.2, 1), colorVariation: SIMD4(0.03, 0.15, 0, 0),
        additive: false, followsEmitter: true,
        sizeOverLife: Curve((0, 0.6), (0.15, 1.2), (1, 0.3)),
        opacityOverLife: Curve((0, 1), (0.5, 1), (1, 0)))

    /// Star picked up: a few pale-gold sparks hop up and fall back.
    static let starPickup = EffectPreset(
        name: "starPickup", birthRate: 300, burst: 0.05, life: 0.7,
        speed: 12, speedVariation: 4, spread: 60, acceleration: SIMD3(0, -18, 0), damping: 1,
        size: 0.35, sizeVariation: 0.1, color: SIMD4(1, 0.9, 0.45, 1),
        additive: false, followsEmitter: true,
        sizeOverLife: Curve((0, 1), (1, 0.4)),
        opacityOverLife: Curve((0, 1), (0.6, 1), (1, 0)))

    /// Flying through a set piece (pass-through, boost, star bundle).
    static let setPiecePass = EffectPreset(
        name: "setPiecePass", birthRate: 350, burst: 0.06, life: 0.8, lifeVariation: 0.2,
        speed: 20, speedVariation: 6, spread: 180, damping: 2.5,
        size: 0.34, sizeVariation: 0.12, color: SIMD4(0.35, 0.9, 0.75, 1), colorVariation: SIMD4(0.06, 0.2, 0, 0),
        additive: false, followsEmitter: true,
        sizeOverLife: Curve((0, 0.6), (0.2, 1.2), (1, 0.3)),
        opacityOverLife: Curve((0, 1), (0.6, 1), (1, 0)))

    static let bursts: [EffectPreset] = [.bullseyeBurst, .starPickup, .setPiecePass]

    static let all: [EffectPreset] = [
        .cloudTunnelSparkles, .thermalUpdraft, .sandWind, .oasisShimmer, .bubbleFountain, .kiteWind,
        .waterfallSpray, .cometTail, .bubbleColumn,
        .meteorStreaks, .wishingStarSparkle, .rainbowMist, .whaleSpout,
        .festivalFirework
    ] + bursts
}
