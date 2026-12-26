// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

import Foundation

// Algorithm adapted from zyfzsi/NinebotDash v1.7.0 NitroBoostEngine.
enum NitroTriggerMode: String {
    case auto, factory, algorithm
}

enum NitroEffectStyle: String {
    case redGlow, purpleWarp
}

enum NitroSensitivity: String, CaseIterable {
    case mild, standard, aggressive, realtime

    var title: String {
        switch self {
        case .mild: "轻度"
        case .standard: "标准"
        case .aggressive: "激进"
        case .realtime: "实时"
        }
    }

}

struct NitroSimulation {
    private let unlockThreshold = 60.0
    private var tank = 100.0
    private var onset: TimeInterval?
    private var triggerHold = 0.0
    private var dropGrace = 0.0
    private var rechargePause = 0.0
    private var reignitePause = 0.0
    private var lastUpdate: TimeInterval?
    private var smoothedSpeedKmh: Double?
    private var smoothedAccelKmhPerSec = 0.0
    private var learnedPeakWatts = 0.0
    private var fastPowerWatts = 0.0
    private var hasPowerHistory = false

    mutating func apply(to snapshot: inout TelemetrySnapshot, at now: TimeInterval,
                        sensitivity: NitroSensitivity = .standard, cooldownEnabled: Bool = true) {
        let dt = min(0.25, max(0.001, now - (lastUpdate ?? now)))
        lastUpdate = now
        let speed = max(0, snapshot.speedKph)
        if let previous = smoothedSpeedKmh {
            let alpha = 1 - exp(-dt / 0.20)
            let filtered = previous + (speed - previous) * alpha
            let rawAccel = min(45, max(-45, (filtered - previous) / dt))
            smoothedAccelKmhPerSec += (rawAccel - smoothedAccelKmhPerSec) * alpha
            smoothedSpeedKmh = filtered
        } else {
            smoothedSpeedKmh = speed
        }

        let powerWatts = snapshot.vehiclePowerWatts
        let longitudinalG = snapshot.longitudinalG
        let voltageFloor = Self.inferReferencePowerFloor(voltageVolts: snapshot.batteryVoltage)

        var dPowerDt = 0.0
        if let w = powerWatts {
            if hasPowerHistory {
                let prevFast = fastPowerWatts
                let pAlpha = 1.0 - exp(-dt / 0.10)
                fastPowerWatts += (w - fastPowerWatts) * pAlpha
                dPowerDt = (fastPowerWatts - prevFast) / dt
            } else {
                hasPowerHistory = true
                fastPowerWatts = w
            }

            let basePeak = max(learnedPeakWatts, voltageFloor)
            if fastPowerWatts > basePeak {
                let upAlpha = 1.0 - exp(-dt / 0.22)
                learnedPeakWatts = basePeak + (fastPowerWatts - basePeak) * upAlpha
            } else {
                // Slow envelope decay (~1.5%/min) so city red lights never erode the learned peak power.
                learnedPeakWatts = max(voltageFloor, basePeak * (1.0 - 0.00025 * dt))
            }
        } else {
            hasPowerHistory = false
        }

        let effectiveRefPower = max(voltageFloor, learnedPeakWatts)

        let isRealtime = sensitivity == .realtime
        let entryPowerRatio: Double
        let holdPowerRatio: Double
        let entryMinAccelForPower: Double
        let entryG: Double
        let entryAccel: Double
        let debounceSec: Double
        switch sensitivity {
        case .realtime:
            entryPowerRatio = 0.0
            holdPowerRatio = 0.0
            entryMinAccelForPower = 0.65
            entryG = 0.06
            entryAccel = 0.90
            debounceSec = 0.0
        case .aggressive:
            entryPowerRatio = 0.74
            holdPowerRatio = 0.45
            entryMinAccelForPower = 2.4
            entryG = 0.16
            entryAccel = 4.5
            debounceSec = 0.50
        case .standard:
            entryPowerRatio = 0.82
            holdPowerRatio = 0.50
            entryMinAccelForPower = 3.2
            entryG = 0.20
            entryAccel = 5.5
            debounceSec = 0.70
        case .mild:
            entryPowerRatio = 0.88
            holdPowerRatio = 0.56
            entryMinAccelForPower = 4.2
            entryG = 0.25
            entryAccel = 6.8
            debounceSec = 0.90
        }

        // Power-aware braking & regen detection: immediate cutoff on real braking/regen or stopping,
        // while coasting/feathering throttle stays non-braking so urban riders get the 1.6s pump-throttle grace.
        let minActiveSpeed = isRealtime ? 3.0 : 6.0
        let brakingOrStopped: Bool
        let isRegen: Bool
        if let watts = powerWatts {
            isRegen = watts < -40.0
            brakingOrStopped = speed < minActiveSpeed
                || watts < -35.0
                || (watts < 120.0 && longitudinalG < -0.18)
                || (watts < 120.0 && smoothedAccelKmhPerSec < -4.5)
                || smoothedAccelKmhPerSec < -7.0
        } else {
            isRegen = longitudinalG < -0.12
            brakingOrStopped = speed < minActiveSpeed
                || smoothedAccelKmhPerSec < -4.2
                || longitudinalG < -0.18
        }

        let rawTrigger: Bool
        let rawHold: Bool

        if isRealtime {
            if let watts = powerWatts {
                rawTrigger = !brakingOrStopped
                    && speed >= 3.0
                    && watts > 60.0
                    && (smoothedAccelKmhPerSec >= entryMinAccelForPower
                        || (dPowerDt >= 120.0 && watts >= 120.0)
                        || (longitudinalG >= 0.05 && watts >= 120.0))
                rawHold = !brakingOrStopped
                    && speed >= 3.0
                    && watts > 60.0
                    && (smoothedAccelKmhPerSec >= 0.55 || dPowerDt >= 80.0 || longitudinalG >= 0.04)
            } else {
                rawTrigger = !brakingOrStopped
                    && speed >= 4.0
                    && (smoothedAccelKmhPerSec >= entryAccel
                        || (longitudinalG >= 0.07 && smoothedAccelKmhPerSec >= 0.30))
                rawHold = !brakingOrStopped
                    && speed >= 3.5
                    && (smoothedAccelKmhPerSec >= 0.55 || longitudinalG >= 0.05)
            }
        } else if let watts = powerWatts {
            let ratio = watts / max(300.0, effectiveRefPower)
            // Sustained hard pull commitment filters out short 0.2-0.5s urban traffic throttle blips.
            let highOutputTrigger = speed >= 12.0
                && ratio >= entryPowerRatio
                && smoothedAccelKmhPerSec >= entryMinAccelForPower
            let punchTrigger = speed >= 10.0
                && ratio >= max(0.88, entryPowerRatio)
                && dPowerDt >= 0.65 * effectiveRefPower
                && smoothedAccelKmhPerSec >= max(4.8, entryMinAccelForPower + 1.6)
            rawTrigger = !brakingOrStopped && watts > 100.0 && (highOutputTrigger || punchTrigger)
            // Once ignited in tank-bounded mode, keep active through top-speed steady throttle cruise so Pure Nitro
            // can run its full ~10s duration; brief throttle lifts (< 1.6s) are bridged by `holdDropGraceLimitSec`.
            let holdMinWatts = cooldownEnabled
                ? min(180.0, max(100.0, effectiveRefPower * 0.15))
                : max(100.0, effectiveRefPower * holdPowerRatio)
            rawHold = !brakingOrStopped
                && speed >= 10.0
                && watts >= holdMinWatts
                && smoothedAccelKmhPerSec >= -1.5
        } else {
            rawTrigger = !brakingOrStopped
                && speed >= 14.0
                && (smoothedAccelKmhPerSec >= entryAccel
                    || (longitudinalG >= entryG && smoothedAccelKmhPerSec >= entryAccel * 0.60))
            if cooldownEnabled {
                rawHold = !brakingOrStopped
                    && speed >= 12.0
                    && smoothedAccelKmhPerSec >= -1.2
            } else {
                rawHold = !brakingOrStopped
                    && speed >= 9.0
                    && (smoothedAccelKmhPerSec >= max(1.2, entryAccel * 0.25)
                        || (longitudinalG >= max(0.07, entryG * 0.40) && smoothedAccelKmhPerSec >= 0.4))
            }
        }

        if !cooldownEnabled { tank = 100 }
        if onset == nil {
            reignitePause = max(0, reignitePause - dt)
            if reignitePause <= 0, tank >= unlockThreshold, rawTrigger {
                triggerHold += dt
                if triggerHold >= debounceSec {
                    onset = now
                    dropGrace = 0
                    rechargePause = 0
                }
            } else {
                triggerHold = max(0, triggerHold - dt * 1.8)
            }

            if onset == nil, cooldownEnabled {
                if rechargePause > 0 {
                    rechargePause = max(0, rechargePause - dt)
                } else {
                    tank = min(100, tank + (isRegen ? 8.5 : 3.2) * dt)
                }
            }
        } else {
            if cooldownEnabled { tank = max(0, tank - 7.8 * dt) }
            dropGrace = rawHold ? max(0, dropGrace - dt * 3) : dropGrace + dt
            let graceLimit = isRealtime ? 0.25 : 1.60
            if tank <= 0.01 || brakingOrStopped || dropGrace >= graceLimit {
                onset = nil
                triggerHold = 0
                dropGrace = 0
                if cooldownEnabled {
                    let quickRecovery = isRealtime && tank >= unlockThreshold
                    rechargePause = quickRecovery ? 0.5 : 3
                    reignitePause = quickRecovery ? 0.35 : 10
                } else {
                    reignitePause = isRealtime ? 0 : 3
                }
            }
        }

        snapshot.stockVehicle.nosPercent = Int(tank.rounded())
        snapshot.stockVehicle.nosReleaseStartedAt = onset
    }

    private static func inferReferencePowerFloor(voltageVolts: Double?) -> Double {
        if let v = voltageVolts, v >= 20.0 {
            if v <= 57.5 { return 650.0 }
            if v <= 69.5 { return 1200.0 }
            return 1800.0
        }
        return 800.0
    }
}
