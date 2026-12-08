// SPDX-License-Identifier: GPL-3.0-only
// Original Starport Sentinel motion. Dash Freedom informed the staged startup concept.

import Foundation

func drawStarportSentinelMotion(canvas: NinebotThemeCanvas, ctx: DashThemeContext) {
    let fx = ctx.fx
    let drive = fx.starportDriveMix
    let boost = fx.starportBoostMix
    let elapsed = dRem(ctx.now, 3600.0)
    let startupRate = ctx.s.speedKmh >= 8.0 ? 3.2 : 1.0
    let startup = fx.starportStartupAge * startupRate
    let sweep = dClamp(startup / 0.95, 0.0, 1.0)
    let ignitionAge = dMax(0.0, startup - 0.85)
    let ignition = dClamp(ignitionAge / 0.16, 0.0, 1.0) * dExp(-ignitionAge / 0.40)
    let charge = dClamp(toDouble(ctx.s.nosPercent ?? 0) / 100.0, 0.0, 1.0)
    let ink = mixColor(rgba(84.0, 221.0, 250.0), rgba(183.0, 255.0, 233.0), boost)
    let energy = dClamp(0.19 + 0.56 * drive + 0.25 * boost + 0.48 * ignition, 0.0, 1.0)
    let motion = drive + 0.70 * boost + 0.55 * ignition

    canvas.save()
    // The HUD occupies the left lane. Keep artwork effects beside the thrusters.
    canvas.clipRect(rect: DashRect(x: 320.0, y: 60.0, width: 528.0, height: 230.0))
    drawStarportThruster(canvas: canvas, x: 376.0, y: 198.0, direction: -1.0, elapsed: elapsed,
                        energy: energy, motion: motion, boost: boost, ink: ink)
    drawStarportThruster(canvas: canvas, x: 748.0, y: 162.0, direction: 1.0, elapsed: elapsed + 0.27,
                        energy: energy, motion: motion, boost: boost, ink: ink)

    let breath = 0.5 + 0.5 * dSin(elapsed * 2.0 * DASH_PI * 0.55)
    let visor = 0.14 + drive * 0.43 + boost * 0.29 + charge * 0.07 + 0.048 * breath
    let visorEndX = dLerp(533.0, 662.0, sweep)
    let visorEndY = dLerp(188.0, 180.0, sweep)
    let scanning = startup >= 0.0 && startup < 0.95
    let endX = scanning ? visorEndX : 662.0
    let endY = scanning ? visorEndY : 180.0
    canvas.drawLine(x1: 533.0, y1: 188.0, x2: endX, y2: endY,
                    color: withAlpha(ink, visor * 0.20), width: 11.0 + 4.0 * boost, cap: DashLineCap.round)
    canvas.drawLine(x1: 533.0, y1: 188.0, x2: endX, y2: endY,
                    color: withAlpha(ink, visor), width: 2.0 + 1.3 * boost, cap: DashLineCap.round)
    if scanning {
        let scanEnvelope = dSin(DASH_PI * sweep)
        canvas.drawRadialGlow(cx: endX, cy: endY, radius: 20.0,
                              innerColor: withAlpha(ink, 0.72 * scanEnvelope), outerColor: withAlpha(ink, 0.0))
        canvas.fillCircle(cx: endX, cy: endY, radius: 2.1, color: rgba(228.0, 253.0, 255.0, scanEnvelope))
    }
    canvas.restore()
}

private func drawStarportThruster(canvas: NinebotThemeCanvas, x: Double, y: Double, direction: Double,
                                  elapsed: Double, energy: Double, motion: Double, boost: Double, ink: DashColor) {
    let flicker = 0.88 + 0.12 * dSin(elapsed * 2.0 * DASH_PI * 2.3)
    let thrust = energy * flicker
    let aperture = 12.0 + 7.0 * motion
    canvas.drawRadialGlow(cx: x, cy: y, radius: aperture * 1.8,
                          innerColor: withAlpha(ink, 0.54 * thrust), outerColor: withAlpha(ink, 0.0))
    canvas.drawArc(cx: x, cy: y, radius: 8.0 + 1.9 * motion, startDeg: 208.0, endDeg: 342.0,
                   color: withAlpha(ink, thrust * 0.7), lineWidth: 1.4, cap: DashLineCap.round)
    if motion > 0.035 {
        let spread = 0.28 + 0.57 * motion
        let tipX = dClamp(x + direction * 78.0 * spread, 321.0, 836.0)
        let tipY = y - 57.0 * spread
        let neckX = dLerp(x, tipX, 0.55)
        let neckY = dLerp(y, tipY, 0.48)
        let width = 4.0 + 8.0 * boost + 2.5 * motion
        let trail = DashPath()
        trail.moveTo(x - direction * width * 0.28, y - width)
        trail.quadTo(neckX, neckY - width * 1.1, tipX, tipY)
        trail.quadTo(neckX, neckY + width * 0.8, x + direction * width * 0.28, y + width)
        trail.close()
        canvas.save()
        canvas.clipPath(path: trail, evenOdd: false)
        let area = DashRect(x: dMin(x, tipX) - 18.0, y: tipY - width * 2.0,
                            width: dAbs(x - tipX) + 36.0, height: y - tipY + width * 4.0)
        canvas.fillLinearGradient(rect: area, x1: x, y1: y, x2: tipX, y2: tipY,
                                  colors: [withAlpha(ink, 0.66 * thrust), withAlpha(ink, 0.17 * thrust), withAlpha(ink, 0.0)],
                                  locations: [0.0, 0.53, 1.0])
        canvas.restore()
        for index in 0..<6 {
            let lane = toDouble(index)
            let phase = dRem(elapsed * (0.68 + 0.50 * motion) + lane * 0.169, 1.0)
            let drift = dSin(lane * 2.2 + phase * 6.0) * (2.0 + phase * 9.0)
            let px = dLerp(x, tipX, phase) + drift * 0.38
            let py = dLerp(y, tipY, phase) + drift
            let alpha = thrust * (1.0 - phase) * (0.28 + 0.42 * boost)
            canvas.fillCircle(cx: px, cy: py, radius: 0.9 + 1.0 * boost * (1.0 - phase),
                              color: withAlpha(ink, alpha))
        }
    }
}
