// Adapted from zyfzsi/NinebotDash v1.6.0, commit 4ed3b90.
// Original source: https://github.com/zyfzsi/NinebotDash
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

// MARK: - Reactive Theme Core (Cross-Platform Single Source of Truth)
//
// Provides:
//   1) `DashScaleMetrics`: Optical & human-factor auto-scaling across arbitrary screen resolutions & PPI.
//   2) `DashReactiveSignals`: Deterministic capability/data availability detection per frame.
//   3) `ReactiveThemeState`: Shared dt-decoupled motion & component-presence state bus (zero per-theme boilerplate).
//   4) `DashThemePalette` & `DashThemeContext`: Semantic styling tokens & unified widget context.

struct DashScaleMetrics: Equatable, Sendable {
    let widthScale: Double
    let heightScale: Double
    let geomScale: Double
    let fontScale: Double
    let isCompactScreen: Bool
    let isWideScreen: Bool
}

func computeScaleMetrics(screen: DashScreenProfile) -> DashScaleMetrics {
    let ws = dMax(0.25, screen.width / 848.0)
    let hs = dMax(0.25, screen.height / 480.0)
    let gs = dMin(ws, hs)
    let compact = screen.height < 340.0 || screen.physicalInches <= 4.5
    let wide = (screen.width / dMax(1.0, screen.height)) > 1.82
    let fs: Double
    if gs >= 1.0 {
        fs = 1.0 + (gs - 1.0) * 0.92
    } else {
        // Human-factor legibility compensation for compact displays (e.g. 4.3" 480x272)
        fs = dMax(0.56, gs * 1.12)
    }
    return DashScaleMetrics(
        widthScale: ws,
        heightScale: hs,
        geomScale: gs,
        fontScale: fs,
        isCompactScreen: compact,
        isWideScreen: wide
    )
}

/// Scales a reference 848x480 geometric dimension proportionally without aspect distortion.
func mPx(_ m: DashScaleMetrics, _ v: Double) -> Double {
    return v * m.geomScale
}

/// Scales a horizontal span proportionally to screen width.
func mWx(_ m: DashScaleMetrics, _ v: Double) -> Double {
    return v * m.widthScale
}

/// Scales a vertical span proportionally to screen height.
func mHy(_ m: DashScaleMetrics, _ v: Double) -> Double {
    return v * m.heightScale
}

/// Scales font size with small-screen human-factor legibility floor.
func mSp(_ m: DashScaleMetrics, _ pt: Double) -> Double {
    let floorPt = m.isCompactScreen ? 8.5 : 11.0
    return dMax(floorPt, pt * m.fontScale)
}

/// Scales stroke width while enforcing >= 1.4px floor so H.264/JPEG 4:2:0 never crushes lines.
func mLine(_ m: DashScaleMetrics, _ w: Double) -> Double {
    return dMax(1.4, w * m.geomScale)
}

struct DashReactiveSignals: Equatable, Sendable {
    let isNavActive: Bool
    let hasPower: Bool
    let hasBLEMode: Bool
    let hasVehicleBattery: Bool
    let hasRange: Bool
    let hasVoltage: Bool
}

func evaluateReactiveSignals(
    s: NinebotThemeTelemetry,
    bat: BatteryPresentation
) -> DashReactiveSignals {
    let hasPower = s.vehiclePowerWatts != nil
    let hasBLE = s.bleConnected || (s.isSimulated && hasPower)
    return DashReactiveSignals(
        isNavActive: s.showsNavigation,
        hasPower: hasPower,
        hasBLEMode: hasBLE,
        hasVehicleBattery: bat.hasData,
        hasRange: s.vehicleRangeKm != nil,
        hasVoltage: bat.voltageText != nil
    )
}

/// Shared per-renderer stateful animation bus. Automatically snaps on first frame, long gaps,
/// theme switches, or screen profile switches so new themes need zero custom `*FXState` classes.
final class ReactiveThemeState {
    var activeThemeKey: String = ""
    var activeScreenId: String = ""
    var lastStamp: Double = -1.0
    var lastInput: NinebotThemeTelemetry?
    var dt: Double = 0.0
    var didSnap: Bool = true

    // Smooth component presence channels [0.0 ... 1.0]
    var navMix: Double = 0.0
    var powerMix: Double = 1.0
    var bleMix: Double = 0.0
    var batteryMix: Double = 0.0
    var batteryPercentMix: Double = 0.0
    var tireMix: Double = 0.0

    // Normalized continuous telemetry channels [0.0 ... 1.0]
    var speedFrac: Double = 0.0
    var loadOutFrac: Double = 0.0
    var loadRegenFrac: Double = 0.0
    var loadHoldFrac: Double = 0.0
    var scaleKW: Double = 0.5
    var redlineGlow: Double = 0.0
    var batFrac: Double = 0.0
    var deltaSpeedFrac: Double = 0.0
    var headingSmooth: Double = 0.0
    var gPeak: Double = 0.0
    var gPeakStamp: Double = 0.0
    var ambientPhase: Double = 0.0

    // Continuous 3D shuttle / starfield channels shared across dynamic themes
    var warpPhase: Double = 0.0
    var starPhase: Double = 0.0
    var railPulsePhase: Double = 0.0
    var lastHeading: Double = -1.0
    var rollOffset: Double = 0.0
    var warpSurge: Double = 0.0

    // Keep the previous power reading while fading to the G-force view.
    var lastValidPowerWatts: Double = 0.0
    var lastBatteryWithPercent: BatteryPresentation?
    var lastTirePressure: StockTires?

    private var powerDialWattsSmooth = 0.0
    private var powerDialShiftReset = false
    private var powerDialGearHoldSec = 99.0
    private(set) var powerDialGSmooth = 0.0
    private(set) var powerDialNeedleFrac = 0.0
    private(set) var powerDialRegenActive = false
    private(set) var virtualPowerGear = 1

    private var characterPeakHold = 0.0
    private(set) var characterTier = 1
    private(set) var characterWeights: [Double] = [1.0, 0.0, 0.0]
    private(set) var characterSliderPos = 0.0

    private(set) var vectorGearPresence = 0.0
    private(set) var vectorGearTransitionElapsed = Double.infinity
    private(set) var vectorPreviousGearRaw: Int?
    private(set) var vectorActiveGearRaw: Int?
    private var starportConnectedAt = -1.0
    private(set) var starportStartupAge = -1.0
    private(set) var domStartupAge = -1.0
    private(set) var starportDriveMix = 0.0
    private(set) var starportBoostMix = 0.0
    let domMotion = DOMThemeMotion()
    var fireflyFX = FireflyFXState()

    func advancePowerDial(watts: Double?, longitudinalG: Double) {
        var liveWatts = watts
        if let candidate = watts {
            if !candidate.isFinite {
                liveWatts = nil
            }
        }
        if didSnap {
            let driveWatts = dMax(0.0, liveWatts ?? 0.0)
            powerDialWattsSmooth = liveWatts ?? 0.0
            powerDialGSmooth = longitudinalG
            powerDialShiftReset = false
            powerDialGearHoldSec = 99.0
            powerDialRegenActive = (liveWatts ?? 0.0) < -60
            virtualPowerGear = floorInt(driveWatts / 1000) + 1
            powerDialNeedleFrac = liveWatts != nil
                ? dRem(driveWatts, 1000.0) / 1000
                : dMin(1.0, dAbs(longitudinalG))
            return
        }

        powerDialGSmooth = reactiveExpEase(powerDialGSmooth, longitudinalG, dt, 0.22)
        powerDialGearHoldSec = dMin(99.0, powerDialGearHoldSec + dt)
        guard let wattsNow = liveWatts else {
            advancePowerDialWithG()
            return
        }
        if powerMix < 0.05 {
            powerDialWattsSmooth = wattsNow
            powerDialShiftReset = false
            powerDialGearHoldSec = 99.0
            powerDialRegenActive = wattsNow < -60
            virtualPowerGear = floorInt(dMax(0.0, wattsNow) / 1000) + 1
            return
        }

        let tau = wattsNow >= powerDialWattsSmooth ? 0.22 : 0.26
        powerDialWattsSmooth = reactiveExpEase(powerDialWattsSmooth, wattsNow, dt, tau)
        if powerDialRegenActive {
            powerDialRegenActive = wattsNow <= -20 || powerDialWattsSmooth <= -20
        } else {
            powerDialRegenActive = wattsNow < -60 && powerDialWattsSmooth < -45
        }
        if wattsNow <= 25 || powerDialWattsSmooth <= 15 {
            // Closing the throttle returns the needle without simulating a downshift.
            powerDialShiftReset = false
            let coastingDrop = powerDialNeedleFrac * (1 - dExp(-dt / 0.16))
            powerDialNeedleFrac = dMax(0.0, powerDialNeedleFrac - dMin(0.20, dMax(1.8 * dt, coastingDrop)))
            if powerDialNeedleFrac <= 0.05 {
                virtualPowerGear = 1
                powerDialGearHoldSec = 99.0
            }
            return
        }

        let driveWatts = dMax(0.0, powerDialWattsSmooth)
        let targetGear = floorInt(driveWatts / 1000) + 1
        if !powerDialShiftReset {
            let launch = powerDialNeedleFrac <= 0.04 && virtualPowerGear == 1 && targetGear > 1 && powerDialGearHoldSec >= 0.45
            let upshift = targetGear > virtualPowerGear && driveWatts >= toDouble(virtualPowerGear) * 1000 + 65
                && powerDialGearHoldSec >= 0.50 && (powerDialNeedleFrac >= 0.74 || powerDialGearHoldSec >= 0.90)
            let downshift = targetGear < virtualPowerGear && driveWatts < toDouble(virtualPowerGear - 1) * 1000 - 65
                && powerDialGearHoldSec >= 0.55
            if launch || upshift || downshift {
                virtualPowerGear = targetGear
                powerDialGearHoldSec = 0.0
                powerDialShiftReset = !launch && powerDialNeedleFrac > 0.06
            }
        }
        if powerDialShiftReset {
            let springDrop = powerDialNeedleFrac * (1 - dExp(-dt / 0.042))
            powerDialNeedleFrac = dMax(0.0, powerDialNeedleFrac - dMin(0.22, dMax(5.2 * dt, springDrop)))
            if powerDialNeedleFrac <= 0.025 {
                powerDialNeedleFrac = 0.0
                powerDialShiftReset = false
            }
            return
        }
        let targetNeedle = dClamp((driveWatts - toDouble(virtualPowerGear - 1) * 1000) / 1000, 0.0, 1.0)
        if targetNeedle < powerDialNeedleFrac {
            let fall = (powerDialNeedleFrac - targetNeedle) * (1 - dExp(-dt / 0.26))
            powerDialNeedleFrac -= dMin(0.09, dMin(2.0 * dt, fall))
        } else if targetGear > virtualPowerGear {
            let pull = (1 - powerDialNeedleFrac) * (1 - dExp(-dt / 0.16))
            powerDialNeedleFrac += dMin(0.11, dMin(2.6 * dt, dMax(0.9 * dt, pull)))
        } else {
            let rise = (targetNeedle - powerDialNeedleFrac) * (1 - dExp(-dt / 0.36))
            powerDialNeedleFrac += dMin(0.065, dMin(1.4 * dt, rise))
        }
        powerDialNeedleFrac = dClamp(powerDialNeedleFrac, 0.0, 1.0)
    }

    private func advancePowerDialWithG() {
        powerDialShiftReset = false
        powerDialRegenActive = false
        let target = dMin(1.0, dAbs(powerDialGSmooth))
        let rising = target >= powerDialNeedleFrac
        let tau = rising ? 0.28 : 0.22
        let delta = dAbs(target - powerDialNeedleFrac) * (1 - dExp(-dt / tau))
        let step = dMin(rising ? 0.07 : 0.09, dMin((rising ? 1.6 : 2.2) * dt, delta))
        powerDialNeedleFrac = dClamp(powerDialNeedleFrac + (rising ? step : -step), 0.0, 1.0)
    }

    func advanceCharacter(speed: Double, peak: Bool, output: Double) {
        if didSnap {
            characterPeakHold = peak ? 0.65 : 0.0
            characterTier = speed >= 50 || peak ? 3 : (speed >= 25 ? 2 : 1)
        } else {
            characterPeakHold = peak ? dMin(1.6, characterPeakHold + dt) : dMax(0.0, characterPeakHold - dt * 1.15)
            if characterPeakHold >= 0.55 || speed >= 50 {
                characterTier = 3
            } else if characterTier == 3 {
                if speed < 47.8 && characterPeakHold <= 0.10 {
                    characterTier = speed >= 23.2 ? 2 : 1
                }
            } else if characterTier == 2 {
                if speed < 23.2 {
                    characterTier = 1
                }
            } else if speed >= 25 {
                characterTier = 2
            }
        }
        for index in characterWeights.indices {
            let target = index + 1 == characterTier ? 1.0 : 0.0
            characterWeights[index] = didSnap ? target : reactiveExpEase(characterWeights[index], target, dt, 0.28)
        }
        let speedPosition = dClamp(speed / 75, 0.0, 1.0)
        let target = characterTier == 3 && speed < 50 ? dMax(speedPosition, 0.70 + 0.30 * output) : speedPosition
        characterSliderPos = didSnap ? target : reactiveExpEase(characterSliderPos, target, dt, 0.14)
    }

    func advanceVectorGear(_ gear: Int?) {
        let target = gear == nil ? 0.0 : 1.0
        vectorGearPresence = didSnap ? target : reactiveExpEase(vectorGearPresence, target, dt, 0.18)
        if didSnap {
            vectorActiveGearRaw = gear
            vectorPreviousGearRaw = gear
            vectorGearTransitionElapsed = Double.infinity
        } else if gear != nil && gear != vectorActiveGearRaw {
            vectorPreviousGearRaw = vectorActiveGearRaw
            vectorActiveGearRaw = gear
            vectorGearTransitionElapsed = vectorPreviousGearRaw != nil ? 0.0 : Double.infinity
        } else if gear == nil && vectorGearPresence <= 0.01 {
            vectorActiveGearRaw = nil
            vectorPreviousGearRaw = nil
            vectorGearTransitionElapsed = Double.infinity
        } else {
            vectorGearTransitionElapsed += dt
        }
    }

    func trackStarportConnection(connected: Bool, now: Double) {
        if !connected {
            starportConnectedAt = -1.0
            starportStartupAge = -1.0
            domStartupAge = -1.0
        } else if starportConnectedAt < 0.0 {
            starportConnectedAt = now
            starportStartupAge = 0.0
            domStartupAge = 0.0
        } else {
            let age = now - starportConnectedAt
            starportStartupAge = dMax(starportStartupAge, dClamp(age, 0.0, 2.85))
            // Keep advancing through the complete DOM startup.
            domStartupAge = dMax(domStartupAge, dClamp(age, 0.0, 8.0))
        }
    }

    func advanceStarportMotion(releasingNOS: Bool) {
        let drive = dClamp(speedFrac * 0.52 + loadOutFrac * 0.64 - loadRegenFrac * 0.32, 0.0, 1.0)
        let boost = releasingNOS ? 1.0 : 0.0
        starportDriveMix = didSnap ? drive : reactiveExpEase(starportDriveMix, drive, dt, 0.14)
        let boostTau = releasingNOS ? 0.075 : 0.22
        starportBoostMix = didSnap ? boost : reactiveExpEase(starportBoostMix, boost, dt, boostTau)
    }
}

struct DashThemePalette: Equatable, Sendable {
    let isDark: Bool
    let bgPrimary: DashColor
    let surfaceFill: DashColor
    let surfaceStroke: DashColor
    let trackFill: DashColor
    let textPrimary: DashColor
    let textSecondary: DashColor
    let textMuted: DashColor
    let accentPrimary: DashColor
    let accentSecondary: DashColor
    let accentWarn: DashColor
    let accentDanger: DashColor
    let accentRegen: DashColor
}

struct DashThemeContext {
    let screen: DashScreenProfile
    let metrics: DashScaleMetrics
    let s: NinebotThemeTelemetry
    let signals: DashReactiveSignals
    let power: PowerReading
    let battery: BatteryPresentation
    let fx: ReactiveThemeState
    let now: Double
}

func reactiveExpEase(_ cur: Double, _ target: Double, _ dt: Double, _ tau: Double) -> Double {
    let safeTau = dMax(0.008, tau)
    let a = 1.0 - dExp(-dt / safeTau)
    return cur + (target - cur) * a
}

/// Evaluates signals, advances `ReactiveThemeState` with dt-independent smoothing, and returns a unified `DashThemeContext`.
func beginReactiveThemeFrame(
    themeKey: String,
    canvas: NinebotThemeCanvas,
    state: ReactiveThemeState,
    powerFX: PowerFXState,
    s: NinebotThemeTelemetry
) -> DashThemeContext {
    let screen = canvas.screen
    let metrics = computeScaleMetrics(screen: screen)
    let power = computePowerReading(state: powerFX, s: s)
    let bat = resolveBatteryPresentation(s: s)
    let sig = evaluateReactiveSignals(s: s, bat: bat)
    let now = snapshotClockSec(s)

    // Preview and projection can consume the same frame at different times.
    if state.lastInput == s && state.activeThemeKey == themeKey && state.activeScreenId == screen.id {
        return DashThemeContext(screen: screen, metrics: metrics, s: s, signals: sig,
                                power: power, battery: bat, fx: state, now: now)
    }
    state.lastInput = s

    let contextSwitched = (state.activeThemeKey != themeKey) || (state.activeScreenId != screen.id)
    let rawDt = (state.lastStamp > 0.0 && now > state.lastStamp) ? (now - state.lastStamp) : -1.0
    let snap = contextSwitched || rawDt <= 0.0 || rawDt > 2.0
    let dt = snap ? 0.0 : rawDt

    state.activeThemeKey = themeKey
    state.activeScreenId = screen.id
    state.lastStamp = now
    state.dt = dt
    state.didSnap = snap
    state.trackStarportConnection(connected: s.dashboardConnected, now: now)
    state.domMotion.trackNOS(releasing: s.nosReleasing, now: now)

    if let liveW = s.vehiclePowerWatts {
        state.lastValidPowerWatts = liveW
    }

    let targetNav = sig.isNavActive ? 1.0 : 0.0
    let targetPower = sig.hasPower ? 1.0 : 0.0
    let targetBLE = sig.hasBLEMode ? 1.0 : 0.0
    let targetBatMix = sig.hasVehicleBattery ? 1.0 : 0.0
    let targetBatteryPercentMix = bat.percent != nil ? 1.0 : 0.0
    let targetTireMix = s.tires.hasSamples ? 1.0 : 0.0
    state.batteryPercentMix = snap ? targetBatteryPercentMix : reactiveExpEase(state.batteryPercentMix, targetBatteryPercentMix, dt, 0.22)
    state.tireMix = snap ? targetTireMix : reactiveExpEase(state.tireMix, targetTireMix, dt, 0.20)
    if bat.percent != nil {
        state.lastBatteryWithPercent = bat
    } else if state.batteryPercentMix <= 0.02 {
        state.lastBatteryWithPercent = nil
    }
    if s.tires.hasSamples {
        state.lastTirePressure = s.tires
    } else if state.tireMix <= 0.02 {
        state.lastTirePressure = nil
    }

    let maxScale = dMax(s.minimumReactiveSpeedScale, s.maxScaleKmh)
    let speed = dMax(0.0, s.speedKmh)
    let targetSpeed = dClamp(speed / maxScale, 0.0, 1.0)
    let targetScaleKW = dMax(0.5, power.outputScale / 1000.0)
    let targetDelta = dClamp((speed - s.avgSpeedKmh) / 28.0, -1.0, 1.0)
    let headingNorm = dRem(dRem(s.headingDegrees, 360.0) + 360.0, 360.0)

    let gDead = 0.03
    let gSpan = 0.55
    let gRaw = s.longitudinalG
    let gPos = gRaw > gDead ? dClamp((gRaw - gDead) / gSpan, 0.0, 1.0) : 0.0
    let gNeg = gRaw < -gDead ? dClamp((-gRaw - gDead) / gSpan, 0.0, 1.0) : 0.0
    let absG = dAbs(gRaw)
    if snap || absG >= state.gPeak {
        state.gPeak = absG > gDead ? absG : 0.0
        state.gPeakStamp = now
    } else if s.speedKmh < 0.5 && s.tripDistanceKm < 0.01 {
        state.gPeak = 0.0
    } else if now - state.gPeakStamp > 0.9 {
        state.gPeak = dMax(absG > gDead ? absG : 0.0, state.gPeak - 0.34 * dt)
    }
    let gPeakFrac = state.gPeak > gDead ? dClamp((state.gPeak - gDead) / gSpan, 0.0, 1.0) : 0.0

    let targetOut = sig.hasPower ? power.outputFrac : gPos
    let targetReg = sig.hasPower ? power.regenFrac : gNeg
    let targetHold = sig.hasPower ? power.holdFrac : gPeakFrac
    let hasSpeedRedline = s.minimumReactiveSpeedScale == 25 || themeKey == "cyber" || themeKey == "kinetik" || themeKey == "cockpit"
        || themeKey == "navhud" || themeKey == "warp"
    let speedRedline = hasSpeedRedline ? (targetSpeed - 0.78) / 0.22 : 0.0
    let targetRedline = dClamp(dMax(speedRedline, (targetOut - 0.74) / 0.26), 0.0, 1.0)
    let targetSurge = dClamp(targetSpeed * 0.72 + targetOut * 0.42 - targetReg * 0.22, 0.0, 1.0)

    let targetBatFrac: Double
    if let pct = bat.percent {
        targetBatFrac = dClamp(toDouble(pct) / 100.0, 0.0, 1.0)
    } else {
        if let volt = bat.voltageVolts {
            let nom = toDouble(s.batteryNominalVoltage ?? 72)
            let lo = nom * 0.88
            let hi = nom * 1.14
            targetBatFrac = dClamp((volt - lo) / dMax(1.0, hi - lo), 0.0, 1.0)
        } else if s.batteryLevel >= 0.0 {
            targetBatFrac = dClamp(s.batteryLevel, 0.0, 1.0)
        } else {
            targetBatFrac = 0.0
        }
    }

    if snap {
        state.navMix = targetNav
        state.powerMix = targetPower
        state.bleMix = targetBLE
        state.batteryMix = targetBatMix
        state.speedFrac = targetSpeed
        state.loadOutFrac = targetOut
        state.loadRegenFrac = targetReg
        state.loadHoldFrac = targetHold
        state.scaleKW = targetScaleKW
        state.redlineGlow = targetRedline
        state.batFrac = targetBatFrac
        state.deltaSpeedFrac = targetDelta
        state.headingSmooth = headingNorm
        state.ambientPhase = 0.0
        let seed = dAbs(s.tripDistanceKm * 3.17 + speed * 0.037 + dAbs(now) * 0.07)
        state.warpPhase = dRem(seed, 1.0)
        state.starPhase = dRem(seed * 1.43 + 0.27, 1.0)
        state.railPulsePhase = dRem(seed * 1.85 + 0.51, 1.0)
        state.rollOffset = 0.0
        state.lastHeading = headingNorm
        state.warpSurge = targetSurge
    } else {
        state.navMix = reactiveExpEase(state.navMix, targetNav, dt, 0.20)
        state.powerMix = reactiveExpEase(state.powerMix, targetPower, dt, 0.18)
        state.bleMix = reactiveExpEase(state.bleMix, targetBLE, dt, 0.20)
        state.batteryMix = reactiveExpEase(state.batteryMix, targetBatMix, dt, 0.22)
        state.speedFrac = reactiveExpEase(state.speedFrac, targetSpeed, dt, targetSpeed >= state.speedFrac ? 0.055 : 0.14)
        state.loadOutFrac = reactiveExpEase(state.loadOutFrac, targetOut, dt, targetOut >= state.loadOutFrac ? 0.045 : 0.15)
        state.loadRegenFrac = reactiveExpEase(state.loadRegenFrac, targetReg, dt, targetReg >= state.loadRegenFrac ? 0.050 : 0.16)
        state.loadHoldFrac = reactiveExpEase(state.loadHoldFrac, targetHold, dt, targetHold >= state.loadHoldFrac ? 0.035 : 0.18)
        state.scaleKW = reactiveExpEase(state.scaleKW, targetScaleKW, dt, 0.26)
        state.redlineGlow = reactiveExpEase(state.redlineGlow, targetRedline, dt, targetRedline >= state.redlineGlow ? 0.09 : 0.22)
        state.batFrac = reactiveExpEase(state.batFrac, targetBatFrac, dt, 0.25)
        state.deltaSpeedFrac = reactiveExpEase(state.deltaSpeedFrac, targetDelta, dt, 0.14)
        state.warpSurge = reactiveExpEase(state.warpSurge, targetSurge, dt, targetSurge >= state.warpSurge ? 0.07 : 0.18)

        var dHeadSmooth = headingNorm - state.headingSmooth
        if dHeadSmooth > 180.0 {
            dHeadSmooth -= 360.0
        }
        if dHeadSmooth < -180.0 {
            dHeadSmooth += 360.0
        }
        let aHead = 1.0 - dExp(-dt / 0.16)
        state.headingSmooth = dRem(dRem(state.headingSmooth + dHeadSmooth * aHead, 360.0) + 360.0, 360.0)

        let speedCurve = state.speedFrac * (0.45 + 0.55 * state.speedFrac)
        let gateRate = dMax(0.12, 0.20 + 1.95 * speedCurve + 1.00 * state.loadOutFrac - 0.10 * state.loadRegenFrac)
        state.warpPhase = dRem(state.warpPhase + gateRate * dt, 1.0)
        state.starPhase = dRem(state.starPhase + gateRate * 1.55 * dt, 1.0)
        state.railPulsePhase = dRem(state.railPulsePhase + gateRate * 1.30 * dt, 1.0)

        if state.lastHeading >= 0.0 && dt > 0.005 {
            var dTurn = headingNorm - state.lastHeading
            if dTurn > 180.0 {
                dTurn -= 360.0
            }
            if dTurn < -180.0 {
                dTurn += 360.0
            }
            let turnRate = dTurn / dt
            let speedWeight = dClamp(speed / 25.0, 0.0, 1.0)
            let targetRoll = dClamp(-turnRate * 0.28 * speedWeight, -14.0, 14.0)
            state.rollOffset = reactiveExpEase(state.rollOffset, targetRoll, dt, 0.24)
        }
        state.lastHeading = headingNorm
        state.ambientPhase = dRem(state.ambientPhase + dt * (0.65 + targetOut * 1.85), 1.0)
    }

    if themeKey == "studio4580012345" || themeKey == "papaya720" {
        state.advancePowerDial(watts: s.vehiclePowerWatts, longitudinalG: gRaw)
    } else if themeKey == "bigfish" || themeKey == "hajimiao" || themeKey == "claudenoble" {
        let liveWatts = s.vehiclePowerWatts ?? state.lastValidPowerWatts
        let peak = sig.hasPower ? targetOut >= 0.84 || liveWatts >= 2200 : gPos >= 0.78
        let hasSpeed = s.isSimulated || s.telemetrySource == NinebotThemeSpeedSource.demo
            || (s.telemetrySource == NinebotThemeSpeedSource.gpsIMU ? s.hasGPSFix : s.bleConnected)
        state.advanceCharacter(speed: hasSpeed ? speed : 0.0, peak: peak, output: targetOut)
    }
    if themeKey == "gearshift" || themeKey == "motosport" || themeKey == "papaya720" || themeKey == "dom" {
        let simulatedGear = speed >= 58 ? 5 : (speed >= 32 ? 3 : 2)
        state.advanceVectorGear(s.gearRaw ?? (s.isSimulated && s.vehiclePowerWatts != nil ? simulatedGear : nil))
    }
    if themeKey == "starport-sentinel" {
        state.advanceStarportMotion(releasingNOS: s.nosReleasing)
    } else if themeKey == "dom" {
        state.domMotion.advance(fx: state, watts: s.vehiclePowerWatts, longitudinalG: gRaw)
    }

    return DashThemeContext(
        screen: screen,
        metrics: metrics,
        s: s,
        signals: sig,
        power: power,
        battery: bat,
        fx: state,
        now: now
    )
}
