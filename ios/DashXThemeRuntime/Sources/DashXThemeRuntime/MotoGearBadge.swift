// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
// Gear badge rendering extracted for NinebotDashX on 2026-12-10.

private func makeMotoSlantedRectPath(x: Double, y: Double, width: Double, height: Double, slantDx: Double) -> DashPath {
    let p = DashPath()
    p.moveTo(x + slantDx, y)
    p.lineTo(x + width + slantDx, y)
    p.lineTo(x + width, y + height)
    p.lineTo(x, y + height)
    p.close()
    return p
}

private struct MotoGearStyle {
    let border: DashColor
    let fillEdge: DashColor
    let fillCenter: DashColor
    let glow: DashColor
}

private func motoEaseOutCubic(_ t: Double) -> Double {
    let u = 1.0 - dClamp(t, 0.0, 1.0)
    return 1.0 - u * u * u
}

private func resolveMotoGearStyle(label: String) -> MotoGearStyle {
    if label == "A" || label == "E" || label == "1" {
        return MotoGearStyle(
            border: rgba(62.0, 224.0, 78.0),
            fillEdge: rgba(14.0, 92.0, 32.0, 0.90),
            fillCenter: rgba(38.0, 154.0, 58.0, 0.96),
            glow: rgba(56.0, 228.0, 82.0)
        )
    } else if label == "D" || label == "2" {
        return MotoGearStyle(
            border: rgba(40.0, 138.0, 232.0),
            fillEdge: rgba(10.0, 58.0, 122.0, 0.90),
            fillCenter: rgba(24.0, 98.0, 182.0, 0.96),
            glow: rgba(48.0, 152.0, 248.0)
        )
    } else if label == "S" || label == "3" || label == "4" || label == "R" {
        return MotoGearStyle(
            border: rgba(226.0, 48.0, 60.0),
            fillEdge: rgba(98.0, 20.0, 32.0, 0.90),
            fillCenter: rgba(160.0, 38.0, 52.0, 0.96),
            glow: rgba(242.0, 56.0, 68.0)
        )
    }
    // P, X1, X2, N, and extended gears: crisp white-silver border + cool slate luminous fill
    return MotoGearStyle(
        border: rgba(240.0, 248.0, 255.0),
        fillEdge: rgba(66.0, 76.0, 89.0, 0.88),
        fillCenter: rgba(124.0, 136.0, 150.0, 0.94),
        glow: rgba(210.0, 228.0, 248.0)
    )
}

private func blendMotoGearStyle(_ a: MotoGearStyle, _ b: MotoGearStyle, _ k: Double) -> MotoGearStyle {
    let t = dClamp(k, 0.0, 1.0)
    return MotoGearStyle(
        border: mixColor(a.border, b.border, t),
        fillEdge: mixColor(a.fillEdge, b.fillEdge, t),
        fillCenter: mixColor(a.fillCenter, b.fillCenter, t),
        glow: mixColor(a.glow, b.glow, t)
    )
}

private func drawMotoGearGlyph(
    canvas: DashCanvas,
    label: String,
    centerX: Double,
    centerY: Double,
    badgeH: Double,
    alpha: Double,
    glow: DashColor
) {
    guard alpha > 0.01 && strLen(label) > 0 else { return }
    let isMultiChar = strLen(label) >= 2
    let fontSize = badgeH * (isMultiChar ? 0.50 : 0.62)
    let skew = 0.14
    // Compensate horizontal optical center for right-leaning italic text skew
    let drawX = centerX - fontSize * 0.36 * skew
    canvas.drawText(
        text: label,
        x: drawX,
        y: centerY,
        size: fontSize,
        weight: DashFontWeight.heavy,
        color: rgba(248.0, 252.0, 255.0, alpha),
        align: DashTextAlign.center,
        monoDigits: true,
        glowColor: withAlpha(glow, 0.42 * alpha),
        skew: skew
    )
}

/// Slanted parallelogram Moto TFT gear badge placed at the upper-right of the speed numerals
/// (above `km/h`), matching P / A / E / D / S / X1 / X2 colors with tactile shift animations.
func drawMotoGearBadge(
    canvas: DashCanvas,
    badgeX: Double,
    badgeY: Double,
    badgeW: Double,
    badgeH: Double,
    compact: Bool,
    ctx: DashThemeContext
) {
    let m = ctx.metrics
    let s = ctx.s
    let isLockedPark = (s.vehicleMainPowerOn == false && s.speedKmh < 0.5 && (s.bleConnected || ctx.signals.hasVehicleGear))
    let rawLabel = strLen(ctx.fx.activeGearLabel) > 0 ? ctx.fx.activeGearLabel : ctx.effectiveGear.label
    let label = isLockedPark ? "P" : rawLabel
    let alpha = isLockedPark ? 1.0 : dClamp(ctx.fx.gearMix, 0.0, 1.0)
    guard alpha > 0.02 && strLen(label) > 0 else { return }

    let prevLabel = ctx.fx.previousGearLabel
    let t = ctx.fx.gearShiftElapsedSec
    let isShifting = !isLockedPark && t < 0.68 && strLen(prevLabel) > 0 && prevLabel != label
    let pulse = isShifting ? dClamp(ctx.fx.gearShiftPulse, 0.0, 1.0) : 0.0
    let shiftDir = ctx.fx.gearShiftDirection

    let targetStyle = resolveMotoGearStyle(label: label)
    let curStyle: MotoGearStyle
    if isShifting {
        let prevStyle = resolveMotoGearStyle(label: prevLabel)
        curStyle = blendMotoGearStyle(prevStyle, targetStyle, motoEaseOutCubic(t / 0.24))
    } else {
        curStyle = targetStyle
    }

    let slantDx = badgeH * 0.165
    let centerX = badgeX + (badgeW + slantDx) * 0.5
    let centerY = badgeY + badgeH * 0.5
    let flashK = isShifting ? dClamp(1.0 - t / 0.22, 0.0, 1.0) : 0.0
    let flashSq = flashK * flashK

    // Tight mechanical pop scale on gear change (peaks ~1.10 at t=0.09s, settles by t=0.34s)
    var popScale = 1.0
    if isShifting && t < 0.34 {
        if t < 0.09 {
            popScale = 1.0 + 0.10 * dSin((t / 0.09) * DASH_PI * 0.5)
        } else {
            popScale = 1.0 + 0.10 * (1.0 - motoEaseOutCubic((t - 0.09) / 0.25))
        }
    }

    // 1. Subtle ambient backlight bloom behind the badge (flares briefly on gear shift)
    let bloomR = dMax(badgeW, badgeH) * (0.86 + 0.34 * pulse)
    let bloomAlpha = (0.16 + 0.42 * pulse) * alpha
    canvas.drawRadialGlow(
        cx: centerX,
        cy: centerY,
        radius: bloomR,
        innerColor: withAlpha(curStyle.glow, bloomAlpha),
        outerColor: rgba(0.0, 0.0, 0.0, 0.0)
    )

    // 2. Expanding slanted parallelogram shockwave echo on gear shift (t = 0.00..0.42s)
    if isShifting && t < 0.42 {
        let echoP = motoEaseOutCubic(t / 0.42)
        let expand = mPx(m, compact ? 7.5 : 10.0) * echoP
        let echoW = badgeW + expand * 2.0
        let echoH = badgeH + expand * 2.0
        let echoSlant = echoH * 0.165
        let echoX = centerX - (echoW + echoSlant) * 0.5
        let echoY = centerY - echoH * 0.5
        let echoAlpha = (1.0 - echoP) * (1.0 - echoP * 0.30) * 0.85 * alpha
        let echoPath = makeMotoSlantedRectPath(x: echoX, y: echoY, width: echoW, height: echoH, slantDx: echoSlant)
        canvas.save()
        canvas.setShadow(blur: mPx(m, 6.0), color: withAlpha(targetStyle.glow, echoAlpha * 0.75))
        canvas.strokePath(
            path: echoPath,
            color: withAlpha(targetStyle.border, echoAlpha),
            lineWidth: mLine(m, (compact ? 1.8 : 2.2) * (1.0 - 0.45 * echoP)),
            cap: DashLineCap.butt,
            join: DashLineJoin.miter,
            dash: nil
        )
        canvas.restore()
    }

    let boxPath = makeMotoSlantedRectPath(x: badgeX, y: badgeY, width: badgeW, height: badgeH, slantDx: slantDx)

    canvas.save()
    if popScale > 1.0005 {
        canvas.translate(dx: centerX, dy: centerY)
        canvas.scale(sx: popScale, sy: popScale)
        canvas.translate(dx: -centerX, dy: -centerY)
    }

    // 3. Clipped interior: luminous radial core + edge depth + specular sweep + rolling glyph
    canvas.save()
    canvas.clipPath(path: boxPath, evenOdd: false)

    let boundsRect = DashRect(x: badgeX - 2.0, y: badgeY - 2.0, width: badgeW + slantDx + 4.0, height: badgeH + 4.0)
    canvas.fillLinearGradient(
        rect: boundsRect,
        x1: centerX, y1: badgeY, x2: centerX, y2: badgeY + badgeH,
        colors: [
            withAlpha(curStyle.fillEdge, curStyle.fillEdge.a * alpha),
            withAlpha(mixColor(curStyle.fillEdge, rgba(6.0, 9.0, 14.0), 0.18), curStyle.fillEdge.a * alpha)
        ]
    )
    canvas.drawRadialGlow(
        cx: centerX,
        cy: centerY,
        radius: dMax(badgeW, badgeH) * 0.64,
        innerColor: withAlpha(curStyle.fillCenter, curStyle.fillCenter.a * alpha),
        outerColor: withAlpha(curStyle.fillEdge, 0.0)
    )
    if flashSq > 0.01 {
        canvas.fillRect(rect: boundsRect, color: withAlpha(targetStyle.border, 0.26 * flashSq * alpha))
    }

    // Feathered diagonal specular glass sheen sweeping left-to-right across the newly engaged badge
    if isShifting && t >= 0.04 && t < 0.40 {
        let sweepP = (t - 0.04) / 0.36
        let sweepAlpha = dSin(sweepP * DASH_PI) * 0.34 * alpha
        let ribbonW = badgeW * 0.48
        let ribbonX = badgeX - ribbonW + (badgeW + slantDx + ribbonW * 1.4) * sweepP
        let ribbonPath = makeMotoSlantedRectPath(
            x: ribbonX, y: badgeY - 2.0,
            width: ribbonW, height: badgeH + 4.0,
            slantDx: slantDx * 1.15
        )
        canvas.save()
        canvas.clipPath(path: ribbonPath, evenOdd: false)
        canvas.fillLinearGradient(
            rect: boundsRect,
            x1: ribbonX, y1: centerY,
            x2: ribbonX + ribbonW, y2: centerY,
            colors: [
                rgba(255.0, 255.0, 255.0, 0.0),
                rgba(255.0, 255.0, 255.0, sweepAlpha),
                rgba(255.0, 255.0, 255.0, 0.0)
            ],
            locations: [0.0, 0.5, 1.0]
        )
        canvas.restore()
    }

    // Directional vertical glyph roll (upshift rises from below; downshift drops from above)
    if isShifting && t < 0.26 {
        let dirSign = shiftDir >= 0 ? 1.0 : -1.0
        if t < 0.14 {
            let outP = motoEaseOutCubic(t / 0.14)
            let outY = centerY - dirSign * badgeH * 0.50 * outP
            let outAlpha = (1.0 - outP) * alpha
            drawMotoGearGlyph(
                canvas: canvas, label: prevLabel,
                centerX: centerX, centerY: outY,
                badgeH: badgeH, alpha: outAlpha, glow: curStyle.glow
            )
        }
        if t >= 0.03 {
            let inP = motoEaseOutCubic((t - 0.03) / 0.23)
            let inY = centerY + dirSign * badgeH * 0.54 * (1.0 - inP)
            let inAlpha = dClamp(inP * 1.15, 0.0, 1.0) * alpha
            drawMotoGearGlyph(
                canvas: canvas, label: label,
                centerX: centerX, centerY: inY,
                badgeH: badgeH, alpha: inAlpha, glow: targetStyle.glow
            )
        }
    } else {
        drawMotoGearGlyph(
            canvas: canvas, label: label,
            centerX: centerX, centerY: centerY,
            badgeH: badgeH, alpha: alpha, glow: curStyle.glow
        )
    }
    canvas.restore()

    // 4. Crisp miter-joined slanted parallelogram border with subtle neon bloom
    let borderCol = mixColor(curStyle.border, rgba(255.0, 255.0, 255.0), 0.35 * flashSq)
    canvas.save()
    canvas.setShadow(
        blur: mPx(m, (compact ? 4.0 : 5.5) + 6.5 * flashK),
        color: withAlpha(curStyle.glow, (0.36 + 0.44 * flashK) * alpha)
    )
    canvas.strokePath(
        path: boxPath,
        color: withAlpha(borderCol, alpha),
        lineWidth: mLine(m, compact ? 1.9 : 2.3),
        cap: DashLineCap.butt,
        join: DashLineJoin.miter,
        dash: nil
    )
    canvas.restore()

    canvas.restore()
}

/// Vertically expanded original Moto Sport center speed numerals (`172pt`, `skew: 0.19`, right-aligned, bottom-right `km/h` + upper-right gear badge).
