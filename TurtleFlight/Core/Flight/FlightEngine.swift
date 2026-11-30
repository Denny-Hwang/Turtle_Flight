import Foundation
import SceneKit

final class FlightEngine {
    // MARK: - Flight State
    struct FlightState {
        var position: SCNVector3 = SCNVector3(0, 500, 0)
        var rotation: SCNVector3 = .init(0, 0, 0) // euler angles
        var heading: Float = 0       // degrees, 0 = North
        var speed: Float = 200       // km/h
        var altitude: Float = 500    // meters
        var verticalSpeed: Float = 0 // m/s
        var isBoosting: Bool = false
        var boostTimeRemaining: Float = 0
        /// Boost gauge in [0, 1]. A boost needs a full gauge and drains it;
        /// stars refill it (`registerStarCollected`) and it trickles back
        /// on its own. Starts full so the first flight can boost at once.
        var boostCharge: Float = 1
        /// True while the energy model has the character stalled (Expert
        /// only): too slow to hold altitude, nose drops until speed returns.
        var isStalled: Bool = false
        var flightTime: TimeInterval = 0
    }

    // MARK: - Properties
    private(set) var state = FlightState()
    private var profile: SensitivityProfile
    /// Per-vehicle multipliers applied on top of the sensitivity profile
    /// each frame. Defaults to `.neutral` (all 1.0) for unit tests and
    /// pre-vehicle-selection state. FlightViewModel sets this in
    /// `startFlight(...)` to the current vehicle's handling.
    var vehicleHandling: VehicleHandling = .neutral

    /// Un-boosted cruise speed the energy model relaxes toward (km/h).
    /// Separate from `state.speed` so boost can be layered on top as an
    /// instantaneous multiplier without feeding back into the model.
    private var energySpeed: Float = Constants.Flight.defaultSpeed

    // MARK: - Init
    init(sensitivity: SensitivityLevel = .easy) {
        self.profile = SensitivityProfile.profile(for: sensitivity)
    }

    // MARK: - Public Methods

    func updateSensitivity(_ level: SensitivityLevel) {
        profile = SensitivityProfile.profile(for: level)
    }

    /// Extra climb (m/s) from the world, e.g. a set-piece updraft. Moves
    /// the altitude directly so it does not feed the energy model (an
    /// updraft should not slow the character down). Set by the
    /// sightseeing tick; 0 = none.
    var externalLift: Float = 0

    func reset() {
        externalLift = 0
        state = FlightState()
        energySpeed = Constants.Flight.defaultSpeed
    }

    /// Put the character at `position` facing `heading` (degrees), level
    /// and at cruise speed. Course starts (`FlightViewModel.placeAtCourseStart`).
    func place(at position: SCNVector3, heading: Float) {
        state.position = position
        state.altitude = position.y
        state.verticalSpeed = 0
        state.heading = heading
        state.rotation = SCNVector3(0, -heading * .pi / 180, 0)
    }

    /// Per-character boost behaviour (see `FlightSpecialty`).
    var specialty = FlightSpecialty.neutral

    /// Top up the gauge by a fraction (bullseye refund).
    func addBoostCharge(_ fraction: Float) {
        guard fraction > 0, !state.isBoosting else { return }
        state.boostCharge = min(1, state.boostCharge + fraction)
    }

    /// A collected star tops up the boost gauge.
    func registerStarCollected() {
        state.boostCharge = min(1, state.boostCharge + Constants.Flight.boostChargePerStar)
    }

    /// True when tapping Boost right now would start one.
    var canBoost: Bool {
        !state.isBoosting && state.boostCharge >= 1
    }

    /// Main update loop - call every frame
    func update(
        deltaTime: Float,
        rollInput: Double,
        pitchInput: Double,
        isBoosting: Bool,
        shouldAutoLevel: Bool
    ) {
        state.flightTime += Double(deltaTime)

        // Boost: needs a full gauge, drains it, then the gauge trickles
        // back (and jumps on every star) so the player has a reason to
        // chase stars and a rhythm to when they can punch it again.
        if isBoosting && state.boostTimeRemaining <= 0 && state.boostCharge >= 1 {
            state.isBoosting = true
            state.boostTimeRemaining = Float(Constants.Flight.boostDuration) * specialty.boostDuration
            state.boostCharge = 0
        }
        if state.boostTimeRemaining > 0 {
            state.boostTimeRemaining -= deltaTime
            if state.boostTimeRemaining <= 0 {
                state.isBoosting = false
            }
        } else {
            state.boostCharge = min(1, state.boostCharge
                                    + Constants.Flight.boostRechargePerSecond * specialty.recharge * deltaTime)
        }

        let speedMultiplier: Float = state.isBoosting ? Constants.Flight.boostMultiplier * specialty.boostSpeed : 1.0

        // Vertical speed from pitch input, with per-vehicle pitch multiplier
        // (e.g. balloon body has the highest lift at 1.15).
        let pitchRate = Float(profile.pitchSpeed) * vehicleHandling.pitch * Float(pitchInput)
        state.verticalSpeed = pitchRate + (state.isBoosting ? specialty.boostLift : 0)

        // Auto-level
        if shouldAutoLevel {
            state.verticalSpeed *= 0.95 // Gradually reduce
        }

        // Energy model: diving trades altitude for speed, climbing bleeds
        // it, and drag pulls the speed back toward cruise. Easy's slow
        // pitch rate keeps the swing gentle.
        if profile.energyModelEnabled {
            let base = Constants.Flight.defaultSpeed
            let energyGain = -state.verticalSpeed * Constants.Flight.energyExchangeRate
            let drag = (energySpeed - base) * Constants.Flight.energyDrag
            energySpeed += (energyGain - drag) * deltaTime
            energySpeed = energySpeed.clamped(to: Constants.Flight.minEnergySpeed...Constants.Flight.maxEnergySpeed)
        } else {
            energySpeed = Constants.Flight.defaultSpeed
        }

        // Stall (Expert): below the stall speed the nose drops regardless
        // of input and turning authority collapses until speed recovers.
        let stalled = profile.stallEnabled && energySpeed < Constants.Flight.stallSpeed
        state.isStalled = stalled
        if stalled {
            state.verticalSpeed = min(state.verticalSpeed, -Constants.Flight.stallSinkRate)
        }

        state.speed = energySpeed * speedMultiplier

        // Heading (yaw) from roll input, scaled by the current vehicle's
        // turn multiplier so e.g. the carrot jet (1.10) feels noticeably
        // sharper than the cushion balloon (0.85).
        let turnAuthority: Float = stalled ? 0.35 : 1.0
        let turnRate = Float(profile.turnSpeed) * vehicleHandling.turn * Float(rollInput) * deltaTime * turnAuthority
        state.heading += turnRate
        if state.heading >= 360 { state.heading -= 360 }
        if state.heading < 0 { state.heading += 360 }

        // Update altitude
        state.altitude += (state.verticalSpeed + externalLift) * deltaTime

        // Min altitude protection
        let minAlt = Float(profile.minAltitude)
        if state.altitude < minAlt {
            state.altitude = minAlt
            state.verticalSpeed = max(state.verticalSpeed, 0)
        }

        // Max altitude
        if state.altitude > Constants.Flight.maxAltitude {
            state.altitude = Constants.Flight.maxAltitude
            state.verticalSpeed = min(state.verticalSpeed, 0)
        }

        // Update position based on heading and speed
        let headingRad = state.heading.rad
        let speedMS = state.speed / 3.6 * deltaTime // km/h to m/s
        let dx = sin(headingRad) * speedMS
        let dz = -cos(headingRad) * speedMS

        state.position.x += dx
        state.position.y = state.altitude
        state.position.z += dz

        // Authoritative euler for the character node.
        // CharacterAnimator may layer additional per-vehicle motion on top
        // of these axes (additive on .x for bellyGlider, override on .z
        // for cloudSurf, etc.) but no longer recomputes the base bank/pitch.
        // Bank carries the per-vehicle bias so a carrot-jet hard turn reads
        // as committed and a cushion-balloon turn stays politely level.
        let bankAngle = -Float(rollInput) * Constants.Camera.bankingAngle * 2 * vehicleHandling.bank
        let pitchAngle = Float(pitchInput) * 0.2
        state.rotation = SCNVector3(pitchAngle, -headingRad, bankAngle)
    }

    /// Friendly bump off a solid landmark: move the character `depth`
    /// along `normal` (out of the shape) and, if it was heading into the
    /// surface, turn it away like a ball off a wall. Speed and boost are
    /// untouched — it is a nudge, not a crash.
    /// `at`: where along the frame's path contact began (a swept test);
    /// the character goes back there before the push.
    func resolveContact(normal: SIMD3<Float>, depth: Float, at point: SCNVector3? = nil) {
        guard depth > 0 else { return }
        if let point {
            state.position = point
        }
        state.position.x += normal.x * depth
        state.position.y += normal.y * depth
        state.position.z += normal.z * depth
        state.altitude = state.position.y
        if normal.y > 0.5 {
            // Landed on a roof: stop sinking into it.
            state.verticalSpeed = max(state.verticalSpeed, 0)
        }
        let flat = SIMD2<Float>(normal.x, normal.z)
        let len = simd_length(flat)
        guard len > 0.3 else { return }
        let n = flat / len
        let headingRad = state.heading.rad
        let dir = SIMD2<Float>(sin(headingRad), -cos(headingRad))
        let into = simd_dot(dir, n)
        guard into < 0 else { return }
        let out = dir - 2 * into * n
        var heading = atan2(out.x, -out.y) * 180 / .pi
        if heading < 0 { heading += 360 }
        state.heading = heading
    }

    /// Stall check
    var isStalling: Bool {
        guard profile.stallEnabled else { return false }
        return state.isStalled
    }

    #if DEBUG
    /// Screenshot autopilot only (`ScreenshotDirector`): place the
    /// character after the physics step. Compiled out of Release.
    func debugSetPose(position: SCNVector3, heading: Float) {
        state.position = position
        state.altitude = position.y
        state.verticalSpeed = 0
        state.heading = heading
    }
    #endif
}
