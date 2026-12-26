// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
// Modified 2026-12-10 for the unofficial DashX derivative, adapting the NinebotDash v1.7.0 algorithm.

package app.ninebot.dash;

final class NitroSimulation {
    enum Sensitivity {
        MILD("mild", .88, .56, 4.2, .25, 6.8, .90),
        STANDARD("standard", .82, .50, 3.2, .20, 5.5, .70),
        AGGRESSIVE("aggressive", .74, .45, 2.4, .16, 4.5, .50),
        REALTIME("realtime", 0, 0, .65, .06, .90, 0);

        private static final Sensitivity[] ALL = values();
        private final String key;
        final double entryPowerRatio, holdPowerRatio, entryMinAccelForPower, entryG, entryAccel, debounce;

        Sensitivity(String key, double entryPowerRatio, double holdPowerRatio,
                    double entryMinAccelForPower, double entryG, double entryAccel, double debounce) {
            this.key = key;
            this.entryPowerRatio = entryPowerRatio;
            this.holdPowerRatio = holdPowerRatio;
            this.entryMinAccelForPower = entryMinAccelForPower;
            this.entryG = entryG;
            this.entryAccel = entryAccel;
            this.debounce = debounce;
        }

        static Sensitivity fromPreference(String value) {
            for (Sensitivity mode : ALL) if (mode.key.equals(value)) return mode;
            return STANDARD;
        }
    }

    private static final double UNLOCK_PERCENT = 60;
    private static final double DRAIN_PER_SECOND = 7.8;
    private static final double HOLD_DROP_GRACE_SECONDS = 1.60;
    private static final double RECHARGE_DELAY_SECONDS = 3;
    private static final double POST_BURST_COOLDOWN_SECONDS = 10;
    private static final double UNLIMITED_REFRACTORY_SECONDS = 3;
    private static final double CRUISE_RECHARGE_PER_SECOND = 3.2;
    private static final double REGEN_RECHARGE_PER_SECOND = 8.5;

    private double tank = 100, rechargeDelay, reigniteCooldown, triggerHold, dropGrace;
    private double smoothedSpeed, acceleration, peakPower, fastPower;
    private boolean hasSpeedHistory, hasPowerHistory, cooldownLocked;
    private long lastUpdate = -1, onset = -1;

    void apply(Ride ride, long now, Sensitivity sensitivity, boolean cooldownEnabled) {
        long gap = lastUpdate < 0 ? 0 : now - lastUpdate;
        double dt = Math.max(.001, Math.min(.25, gap / 1000.0));
        lastUpdate = now;
        double speed = Math.max(0, ride.speed);
        if (hasSpeedHistory) {
            double previous = smoothedSpeed;
            double alpha = 1 - Math.exp(-dt / .20);
            smoothedSpeed += (speed - smoothedSpeed) * alpha;
            double raw = Math.max(-45, Math.min(45, (smoothedSpeed - previous) / dt));
            acceleration += (raw - acceleration) * alpha;
        } else {
            hasSpeedHistory = true;
            smoothedSpeed = speed;
            acceleration = 0;
        }

        double watts = ride.power;
        double g = ride.g;
        boolean hasPower = Double.isFinite(watts);
        double voltageFloor = referencePowerFloor(ride.batteryVoltage);
        double powerRise = 0;
        if (hasPower) {
            if (hasPowerHistory) {
                double previous = fastPower;
                fastPower += (watts - fastPower) * (1 - Math.exp(-dt / .10));
                powerRise = (fastPower - previous) / dt;
            } else {
                fastPower = watts;
            }

            double base = Math.max(peakPower, voltageFloor);
            peakPower = fastPower > base
                ? base + (fastPower - base) * (1 - Math.exp(-dt / .22))
                : Math.max(voltageFloor, base * (1 - .00025 * dt));
        }
        hasPowerHistory = hasPower;

        double reference = Math.max(voltageFloor, peakPower);
        boolean realtime = sensitivity == Sensitivity.REALTIME;
        double minActiveSpeed = realtime ? 3 : 6;
        boolean regen = hasPower ? watts < -40 : g < -.12;
        boolean braking = speed < minActiveSpeed || (hasPower
            ? watts < -35 || (watts < 120 && g < -.18)
                || (watts < 120 && acceleration < -4.5) || acceleration < -7
            : acceleration < -4.2 || g < -.18);

        boolean trigger;
        boolean hold;
        if (realtime && hasPower) {
            trigger = speed >= 3 && watts > 60 && (acceleration >= sensitivity.entryMinAccelForPower
                || (powerRise >= 120 && watts >= 120) || (g >= .05 && watts >= 120));
            hold = speed >= 3 && watts > 60 && (acceleration >= .55 || powerRise >= 80 || g >= .04);
        } else if (realtime) {
            trigger = speed >= 4 && (acceleration >= sensitivity.entryAccel || (g >= .07 && acceleration >= .30));
            hold = speed >= 3.5 && (acceleration >= .55 || g >= .05);
        } else if (hasPower) {
            double ratio = watts / Math.max(300, reference);
            boolean highOutput = speed >= 12 && ratio >= sensitivity.entryPowerRatio
                && acceleration >= sensitivity.entryMinAccelForPower;
            boolean punch = speed >= 10 && ratio >= Math.max(.88, sensitivity.entryPowerRatio)
                && powerRise >= .65 * reference
                && acceleration >= Math.max(4.8, sensitivity.entryMinAccelForPower + 1.6);
            double holdMinWatts = cooldownEnabled ? Math.min(180, Math.max(100, .15 * reference))
                : Math.max(100, reference * sensitivity.holdPowerRatio);
            trigger = watts > 100 && (highOutput || punch);
            hold = speed >= 10 && watts >= holdMinWatts && acceleration >= -1.5;
        } else {
            trigger = speed >= 14 && (acceleration >= sensitivity.entryAccel
                || (g >= sensitivity.entryG && acceleration >= sensitivity.entryAccel * .60));
            hold = cooldownEnabled ? speed >= 12 && acceleration >= -1.2
                : speed >= 9 && (acceleration >= Math.max(1.2, sensitivity.entryAccel * .25)
                    || (g >= Math.max(.07, sensitivity.entryG * .40) && acceleration >= .4));
        }

        if (!cooldownEnabled) {
            cooldownLocked = false;
            rechargeDelay = 0;
            tank = 100;
        }

        if (onset < 0) {
            reigniteCooldown = Math.max(0, reigniteCooldown - dt);
            if (cooldownLocked && tank >= UNLOCK_PERCENT) cooldownLocked = false;
            boolean canIgnite = !cooldownLocked && tank >= UNLOCK_PERCENT && reigniteCooldown <= 0;
            if (canIgnite && !braking && trigger) {
                triggerHold += dt;
                if (triggerHold >= sensitivity.debounce) {
                    onset = now;
                    dropGrace = 0;
                    rechargeDelay = 0;
                }
            } else {
                triggerHold = Math.max(0, triggerHold - dt * 1.8);
            }

            if (cooldownEnabled && onset < 0) {
                if (rechargeDelay > 0) {
                    rechargeDelay = Math.max(0, rechargeDelay - dt);
                } else {
                    double rate = regen ? REGEN_RECHARGE_PER_SECOND : CRUISE_RECHARGE_PER_SECOND;
                    tank = Math.min(100, tank + rate * dt);
                    if (cooldownLocked && tank >= UNLOCK_PERCENT) cooldownLocked = false;
                }
            }
        } else {
            if (cooldownEnabled) tank = Math.max(0, tank - DRAIN_PER_SECOND * dt);
            if (cooldownEnabled && tank <= .01) {
                tank = 0;
                endBurst(true, cooldownEnabled, realtime);
            } else if (braking) {
                endBurst(false, cooldownEnabled, realtime);
            } else if (!hold) {
                dropGrace += dt;
                if (dropGrace >= (realtime ? .25 : HOLD_DROP_GRACE_SECONDS)) {
                    endBurst(false, cooldownEnabled, realtime);
                }
            } else {
                dropGrace = Math.max(0, dropGrace - dt * 3);
            }
        }

        ride.setSimulatedNos((int) Math.round(tank), onset);
    }

    private void endBurst(boolean depleted, boolean cooldownEnabled, boolean realtime) {
        onset = -1;
        triggerHold = 0;
        dropGrace = 0;
        if (cooldownEnabled) {
            boolean locked = depleted || tank < UNLOCK_PERCENT;
            rechargeDelay = realtime && !locked ? .5 : RECHARGE_DELAY_SECONDS;
            reigniteCooldown = realtime && !locked ? .35 : POST_BURST_COOLDOWN_SECONDS;
            if (locked) cooldownLocked = true;
        } else {
            rechargeDelay = 0;
            reigniteCooldown = realtime ? 0 : UNLIMITED_REFRACTORY_SECONDS;
            cooldownLocked = false;
        }
    }

    // Android Ride supplies pack voltage when an ANT battery is available.
    private static double referencePowerFloor(double voltage) {
        if (!Double.isFinite(voltage) || voltage < 20) return 800;
        if (voltage <= 57.5) return 650;
        if (voltage <= 69.5) return 1200;
        return 1800;
    }
}
