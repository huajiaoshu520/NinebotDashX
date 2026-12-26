// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Adapted for NinebotDashX on 2026-12-11 from the v1.7.0 FreedomGundamTheme rendering source.
// See the upstream NOTICE. The animation code license does not grant rights to franchise artwork.

import Foundation

struct DOMBootStyle: Sendable {
    let panel: DashRect
    let title: String
    let checks: [String]
    let durationSec: Double
    let trace: DashColor
    let accent: DashColor
}

func defaultDOMBootStyle() -> DOMBootStyle {
    return DOMBootStyle(panel: DashRect(x: 22.0, y: 58.0, width: 586.0, height: 411.0),
                        title: "DOM / 链路自检",
                        checks: ["仪表握手", "画面同步", "车速通道", "遥测总线", "光效回路", "投屏接口"],
                        durationSec: 2.85, trace: rgba(112.0, 207.0, 255.0), accent: rgba(103.0, 247.0, 207.0))
}

final class DOMThemeMotion {
    private var nosStartedAt: Double? = nil
    private(set) var nosAge = -1.0
    private(set) var overdriveMix = 0.0
    private(set) var wingFlow = 0.24
    private(set) var ventFlow = 0.38
    let wingMask = makeDOMWingMask()

    func trackNOS(releasing: Bool, now: Double) {
        if releasing {
            let start = nosStartedAt ?? now
            nosStartedAt = start
            nosAge = dMax(nosAge, dClamp(now - start, 0.0, 30.0))
        } else {
            nosStartedAt = nil
            nosAge = -1.0
        }
    }

    func advance(fx: ReactiveThemeState, watts: Double?, longitudinalG: Double) {
        let power = watts ?? 0.0
        let fast = fx.speedFrac >= 0.86
        let overdrive = fast || (watts != nil
            ? power >= 2600.0 || (power >= 2200.0 && fx.loadOutFrac >= 0.78)
            : longitudinalG >= 0.48)
        let target = overdrive ? 1.0 : 0.0
        overdriveMix = fx.didSnap ? target : reactiveExpEase(overdriveMix, target, fx.dt, overdrive ? 0.12 : 0.22)
        let ventRate = 0.78 + 0.85 * fx.speedFrac + 0.55 * fx.loadOutFrac + 0.45 * overdriveMix
        let wingRate = 0.56 + 0.76 * fx.speedFrac + 0.46 * fx.loadOutFrac + 0.60 * overdriveMix
        ventFlow = dRem(ventFlow + fx.dt * ventRate, 10000.0)
        wingFlow = dRem(wingFlow + fx.dt * wingRate, 10000.0)
    }
}

private func domGearInk(_ gear: Int) -> DashColor {
    if gear == 3 {
        return rgba(255.0, 80.0, 118.0)
    }
    if gear >= 4 {
        return rgba(255.0, 196.0, 92.0)
    }
    if gear == 2 {
        return rgba(100.0, 203.0, 255.0)
    }
    if gear == 1 {
        return rgba(101.0, 241.0, 203.0)
    }
    return rgba(182.0, 151.0, 250.0)
}

func drawDOMReadouts(canvas: NinebotThemeCanvas, ctx: DashThemeContext) {
    let fx = ctx.fx
    let gear = fx.vectorActiveGearRaw ?? -1
    let previousGear = fx.vectorPreviousGearRaw ?? gear
    let swap = dClamp(fx.vectorGearTransitionElapsed / 0.26, 0.0, 1.0)
    let accent = mixColor(domGearInk(previousGear), domGearInk(gear), swap)
    let source = sourceIndicator(s: ctx.s, darkStyle: true)
    canvas.fillCircle(cx: 214.0, cy: 65.0, radius: 1.8, color: source.color)
    canvas.drawText(text: source.label, x: 222.0, y: 65.0, size: 11.5, weight: DashFontWeight.bold,
                    color: source.color, align: DashTextAlign.left, monoDigits: true,
                    glowColor: rgba(9.0, 17.0, 44.0, 0.55))

    let trackStart = 24.0
    let trackWidth = 218.0
    let trackY = 289.0
    canvas.drawLine(x1: trackStart, y1: trackY, x2: trackStart + trackWidth, y2: trackY,
                    color: rgba(216.0, 226.0, 253.0, 0.28), width: 2.0, cap: DashLineCap.round)
    let fraction = dClamp(dMax(fx.speedFrac, fx.loadOutFrac), 0.0, 1.0)
    if fraction > 0.005 {
        let tip = trackStart + trackWidth * fraction
        let tipColor = lightenColor(accent, 0.37)
        canvas.drawLine(x1: trackStart, y1: trackY, x2: tip, y2: trackY,
                        color: accent, width: 2.9, cap: DashLineCap.round)
        canvas.drawRadialGlow(cx: tip, cy: trackY, radius: 10.0,
                              innerColor: withAlpha(accent, 0.76), outerColor: withAlpha(accent, 0.0))
        canvas.fillCircle(cx: tip, cy: trackY, radius: 2.7, color: tipColor)
    }

    let gears = ["A ASSIST", "E CRUISE", "D FREEDOM", "S HiMAT", "4 MULTI LOCK", "X1 MULTI LOCK", "X2 FULL BURST"]
    if gear >= 0 && gear < gears.count && fx.vectorGearPresence > 0.02 {
        canvas.drawText(text: gears[gear], x: 24.0, y: 307.0, size: 14.5, weight: DashFontWeight.heavy,
                        color: withAlpha(accent, fx.vectorGearPresence), align: DashTextAlign.left, monoDigits: true)
    }
    let load: String
    if let watts = ctx.s.vehiclePowerWatts {
        load = fmt1(watts / 1000.0) + " kW"
    } else {
        load = fmtSigned2(ctx.s.longitudinalG) + " G"
    }
    canvas.drawText(text: load, x: 242.0, y: 307.0, size: 16.0, weight: DashFontWeight.heavy,
                    color: rgba(246.0, 248.0, 255.0), align: DashTextAlign.right, monoDigits: true)

    if ctx.battery.hasData {
        let mint = rgba(113.0, 252.0, 215.0)
        let outline = DashRect(x: 21.0, y: 453.0, width: 11.0, height: 10.0)
        canvas.drawPill(rect: outline, fill: withAlpha(mint, 0.12), stroke: mint, radius: 2.0)
        canvas.drawLine(x1: 33.0, y1: 456.0, x2: 33.0, y2: 460.0,
                        color: mint, width: 1.1, cap: DashLineCap.round)
        canvas.drawLine(x1: 24.0, y1: 460.0, x2: 29.0, y2: 456.0,
                        color: mint, width: 1.2, cap: DashLineCap.round)
    }

    let trip = "TRIP " + fmt1(ctx.s.tripDistanceKm) + " km  ·  " + ctx.s.formattedDuration
    let tripSize = dMin(14.0, 183.0 / (toDouble(strLen(trip)) * 0.58))
    canvas.drawText(text: trip, x: 824.0, y: 458.0, size: tripSize, weight: DashFontWeight.heavy,
                    color: rgba(246.0, 248.0, 255.0), align: DashTextAlign.right, monoDigits: true)
}

func drawDOMMotion(canvas: NinebotThemeCanvas, ctx: DashThemeContext) {
    let fx = ctx.fx
    let motion = fx.domMotion
    let flameDrive = dClamp(fx.speedFrac * 0.50 + fx.loadOutFrac * 0.35 + motion.overdriveMix * 0.45, 0.0, 1.0)
    let ventDrive = dClamp(fx.speedFrac * 0.55 + fx.loadOutFrac * 0.45 + motion.overdriveMix * 0.35, 0.0, 1.0)
    drawDOMWingFlames(canvas: canvas, motion: motion, drive: flameDrive)
    drawDOMRedExhaust(canvas: canvas, x: 348.0, y: 288.0,
                      slatX: 0.0, slatY: 1.0, slatSpan: 11.0, jetX: -0.92, jetY: 0.38,
                      travel: 54.0 + 20.0 * ventDrive, spread: 22.0, count: 16,
                      flow: motion.ventFlow, drive: ventDrive, seed: 7100)
    drawDOMRedExhaust(canvas: canvas, x: 548.0, y: 174.0,
                      slatX: -0.18, slatY: 0.98, slatSpan: 19.0, jetX: 0.90, jetY: 0.43,
                      travel: 66.0 + 24.0 * ventDrive, spread: 28.0, count: 20,
                      flow: motion.ventFlow, drive: ventDrive, seed: 7200)
    drawDOMEye(canvas: canvas, ctx: ctx)
    if fx.domMotion.nosAge >= 0.0 && ctx.s.nosGlowIntensity > 0.005 {
        canvas.save()
        canvas.clipRect(rect: DashRect(x: 328.0, y: 8.0, width: 520.0, height: 400.0))
        drawDOMNOS(canvas: canvas, age: motion.nosAge, strength: ctx.s.nosGlowIntensity, phase: dRem(motion.wingFlow, 1.0))
        canvas.restore()
    }
}

// Boot animation derived from Fancy's FreedomGundamTheme.swift, v1.7.0
// (1387babacab52655fd154430186ae32234e2338f), adapted for DOM on 2026-12-11.
// The DOM mark, labels and configurable theme styling are local to DashX.
private func domCanShowBoot(ctx: DashThemeContext) -> Bool {
    return ctx.s.isSimulated || ctx.s.speedKmh < 8.0
}

private func domBootAge(ctx: DashThemeContext, style: DOMBootStyle) -> Double {
    return ctx.fx.domStartupAge * (2.85 / style.durationSec)
}

func domBootOpacity(ctx: DashThemeContext, style: DOMBootStyle) -> Double {
    let age = domBootAge(ctx: ctx, style: style)
    if !domCanShowBoot(ctx: ctx) || age < 0.0 {
        return 0.0
    }
    return 1.0 - smoothstep((age - 2.35) / 0.50)
}

private func domBootEaseOutCubic(_ t: Double) -> Double {
    let remaining = 1.0 - dClamp(t, 0.0, 1.0)
    return 1.0 - remaining * remaining * remaining
}

private func domBootEaseOutQuart(_ t: Double) -> Double {
    let remaining = 1.0 - dClamp(t, 0.0, 1.0)
    return 1.0 - remaining * remaining * remaining * remaining
}

func drawDOMBootScreen(canvas: NinebotThemeCanvas, ctx: DashThemeContext, opacity: Double, style: DOMBootStyle) {
    let age = domBootAge(ctx: ctx, style: style)
    let scaleX = ctx.screen.width / DASH_WIDTH
    let scaleY = ctx.screen.height / DASH_HEIGHT
    canvas.save()
    canvas.scale(sx: scaleX, sy: scaleY)
    drawDOMBootBackdrop(canvas: canvas, age: age, style: style)
    canvas.restore()

    canvas.save()
    canvas.clipOutKeepouts()
    canvas.scale(sx: scaleX, sy: scaleY)
    if age < 0.55 {
        let intro = domBootEaseOutQuart(age / 0.16)
        let fade = 1.0 - smoothstep((age - 0.42) / 0.13)
        drawDOMBootIntro(canvas: canvas, style: style, openness: intro, opacity: intro * fade * opacity)
    } else {
        if age < 2.48 {
            drawDOMBootPanel(canvas: canvas, age: age, style: style)
        }
        if age >= 2.35 {
            drawDOMOpeningScanner(canvas: canvas, age: age, style: style)
        }
    }
    canvas.restore()
}

private func domBootInk(_ ink: DashColor, _ strength: Double) -> DashColor {
    return withAlpha(ink, ink.a * strength)
}

private func drawDOMBootBackdrop(canvas: NinebotThemeCanvas, age: Double, style: DOMBootStyle) {
    let backgroundAlpha = 1.0 - smoothstep((age - 2.35) / 0.34)
    if backgroundAlpha <= 0.01 {
        return
    }

    let midX = DASH_WIDTH * 0.5
    let midY = DASH_HEIGHT * 0.5
    let radius = dMax(DASH_WIDTH, DASH_HEIGHT)
    let cool = mixColor(rgba(21.0, 25.0, 76.0), style.trace, 0.15)
    canvas.fillRect(rect: DashRect(x: 0.0, y: 0.0, width: DASH_WIDTH, height: DASH_HEIGHT),
                    color: withAlpha(cool, backgroundAlpha))
    canvas.drawRadialGlow(cx: midX, cy: midY, radius: radius * 0.72,
                          innerColor: domBootInk(style.trace, 0.44 * backgroundAlpha),
                          outerColor: withAlpha(cool, 0.0))

    let rayFade = age < 0.55 ? 1.0 : dClamp(1.0 - (age - 0.55) / 1.40, 0.22, 1.0)
    for i in 0..<24 {
        let angle = (toDouble(i) * 15.0 + age * 6.0) * DASH_PI / 180.0
        let bright = i % 3 == 0
        canvas.drawLine(x1: midX, y1: midY, x2: midX + dCos(angle) * radius * 0.85,
                        y2: midY + dSin(angle) * radius * 0.85,
                        color: domBootInk(bright ? lightenColor(style.trace, 0.80) : style.trace,
                                          (bright ? 0.16 : 0.08) * rayFade * backgroundAlpha),
                        width: bright ? 3.0 : 1.5, cap: DashLineCap.butt)
    }
}

private func drawDOMBootMark(canvas: NinebotThemeCanvas, x: Double, y: Double, scale: Double,
                             style: DOMBootStyle, opacity: Double) {
    canvas.save()
    canvas.translate(dx: x, dy: y)
    canvas.scale(sx: scale, sy: scale)
    let left = DashPath()
    left.moveTo(-51.0, 18.0)
    left.lineTo(-19.0, -28.0)
    left.lineTo(7.0, -28.0)
    left.lineTo(-1.0, -16.0)
    left.lineTo(-12.0, -16.0)
    left.lineTo(-28.0, 7.0)
    left.lineTo(-13.0, 7.0)
    left.lineTo(-21.0, 18.0)
    left.close()
    canvas.fillPath(path: left, color: domBootInk(style.trace, opacity))

    let right = DashPath()
    right.moveTo(51.0, -18.0)
    right.lineTo(19.0, 28.0)
    right.lineTo(-7.0, 28.0)
    right.lineTo(1.0, 16.0)
    right.lineTo(12.0, 16.0)
    right.lineTo(28.0, -7.0)
    right.lineTo(13.0, -7.0)
    right.lineTo(21.0, -18.0)
    right.close()
    canvas.fillPath(path: right, color: domBootInk(style.accent, opacity))
    canvas.drawLine(x1: -6.0, y1: 8.0, x2: 6.0, y2: -9.0,
                    color: domBootInk(lightenColor(style.accent, 0.60), opacity), width: 3.0, cap: DashLineCap.round)
    canvas.restore()
}

private func drawDOMBootIntro(canvas: NinebotThemeCanvas, style: DOMBootStyle, openness: Double, opacity: Double) {
    let panel = style.panel
    let x = panel.midX
    let y = panel.minY + panel.height * 0.42
    let markHeight = dClamp(panel.height * 0.52, 110.0, 220.0) * (0.86 + 0.14 * openness)
    canvas.drawRadialGlow(cx: x, cy: y, radius: markHeight * 0.72,
                          innerColor: domBootInk(style.trace, opacity * 0.42), outerColor: withAlpha(style.trace, 0.0))
    drawDOMBootMark(canvas: canvas, x: x, y: y, scale: markHeight / 118.0, style: style, opacity: opacity)

    let titleSize = dMin(dClamp(panel.width * 0.036, 12.0, 23.0),
                         panel.width * 0.84 / dMax(1.0, toDouble(strLen(style.title))))
    canvas.drawText(text: style.title, x: x, y: panel.minY + panel.height * 0.79, size: titleSize,
                    weight: DashFontWeight.heavy, color: domBootInk(lightenColor(style.trace, 0.80), opacity),
                    align: DashTextAlign.center, glowColor: domBootInk(style.trace, opacity * 0.72))
}

private func domBootFrame(rect: DashRect, bevel: Double) -> DashPath {
    let c = dMin(bevel, dMin(rect.width * 0.40, rect.height * 0.40))
    let p = DashPath()
    p.moveTo(rect.minX + c, rect.minY)
    p.lineTo(rect.maxX - c, rect.minY)
    p.lineTo(rect.maxX, rect.minY + c)
    p.lineTo(rect.maxX, rect.maxY - c)
    p.lineTo(rect.maxX - c, rect.maxY)
    p.lineTo(rect.minX + c, rect.maxY)
    p.lineTo(rect.minX, rect.maxY - c)
    p.lineTo(rect.minX, rect.minY + c)
    p.close()
    return p
}

private func drawDOMBootPanel(canvas: NinebotThemeCanvas, age: Double, style: DOMBootStyle) {
    let panel = style.panel
    let opacity = 1.0 - smoothstep((age - 2.35) / 0.13)
    let open = domBootEaseOutCubic((age - 0.55) / 0.18)
    let drop = domBootEaseOutQuart((age - 0.58) / 0.22)
    let width = panel.width * (0.25 + 0.75 * open)
    let frame = DashRect(x: panel.midX - width * 0.5, y: panel.y, width: width, height: panel.height)
    let inner = DashRect(x: frame.x + 4.0, y: frame.y + 4.0, width: frame.width - 8.0, height: frame.height - 8.0)
    canvas.strokePath(path: domBootFrame(rect: frame, bevel: 2.0), color: domBootInk(style.trace, 0.90 * opacity),
                      lineWidth: 1.4)
    canvas.strokePath(path: domBootFrame(rect: inner, bevel: 1.0), color: domBootInk(style.trace, 0.45 * opacity),
                      lineWidth: 1.0)

    let bottom = inner.maxY - 26.0
    let boxHeight = inner.height - 42.0
    let box = DashRect(x: inner.x + 18.0, y: inner.y + 10.0, width: inner.width - 36.0, height: boxHeight * drop)
    let fill = mixColor(rgba(27.0, 35.0, 104.0), style.trace, 0.24)
    if box.height > 0.0 {
        canvas.fillRect(rect: box, color: withAlpha(fill, 0.86 * opacity))
        canvas.strokePath(path: domBootFrame(rect: box, bevel: 0.0), color: domBootInk(style.trace, 0.82 * opacity),
                          lineWidth: 1.4)
    }
    canvas.drawLine(x1: inner.minX + 12.0, y1: bottom, x2: inner.maxX - 12.0, y2: bottom,
                    color: domBootInk(style.accent, 0.90 * opacity), width: 1.8, cap: DashLineCap.butt)
    if open > 0.48 {
        let ready = smoothstep((age - 1.62) / 0.18)
        let footer = ready >= 0.45 ? "DOM   /   链路已就绪" : "DOM   /   链路初始化"
        canvas.drawText(text: footer, x: inner.midX, y: bottom + 13.5, size: 11.0, weight: DashFontWeight.bold,
                        color: domBootInk(style.accent, opacity * 0.95), align: DashTextAlign.center)
    }
    if drop > 0.35 {
        canvas.save()
        canvas.clipRect(rect: box)
        drawDOMBootMark(canvas: canvas, x: box.midX + box.width * 0.14, y: box.minY + boxHeight * 0.52,
                        scale: boxHeight * 0.78 / 118.0, style: style, opacity: 0.16 * drop * opacity)
        if drop > 0.70 {
            drawDOMBootChecks(canvas: canvas, box: box, height: boxHeight, age: age, opacity: opacity, style: style)
        }
        canvas.restore()
    }
}

private func drawDOMBootChecks(canvas: NinebotThemeCanvas, box: DashRect, height: Double, age: Double,
                               opacity: Double, style: DOMBootStyle) {
    let headerH = dClamp(height * 0.175, 26.0, 44.0)
    let rowTop = box.minY + headerH + 12.0
    let rowH = (height - headerH - 34.0) / 6.0
    let signSize = dClamp(rowH * 0.86, 16.0, 29.0)
    let textX = box.minX + 24.0 + signSize * 1.58
    let textWidth = box.maxX - textX - 16.0
    let deep = mixColor(rgba(9.0, 14.0, 43.0), style.trace, 0.14)
    let bright = lightenColor(style.accent, 0.38)

    for i in 0..<style.checks.count {
        let label = style.checks[i]
        let rowY = rowTop + toDouble(i) * rowH + rowH * 0.36
        let rowProgress = dClamp((age - (0.72 + toDouble(i) * 0.145)) / 0.20, 0.0, 1.0)
        let labelSize = dMin(dClamp(rowH * 0.68, 13.0, 26.0),
                             textWidth / dMax(1.0, toDouble(strLen(label))))
        let splitX = textX + dMin(textWidth, labelSize * toDouble(strLen(label)) + 10.0) * rowProgress
        canvas.drawText(text: fmtInt2(i + 1), x: box.minX + 24.0, y: rowY, size: signSize,
                        weight: DashFontWeight.heavy, color: domBootInk(style.accent, opacity * 0.98),
                        align: DashTextAlign.left, monoDigits: true, glowColor: domBootInk(style.accent, opacity * 0.50))
        if rowProgress < 0.995 {
            canvas.save()
            canvas.clipRect(rect: DashRect(x: splitX, y: rowY - rowH * 0.60,
                                           width: dMax(1.0, box.maxX - splitX), height: rowH * 1.25))
            canvas.drawText(text: label, x: textX, y: rowY + 2.0, size: labelSize, weight: DashFontWeight.bold,
                            color: domBootInk(deep, opacity * 0.90), align: DashTextAlign.left)
            canvas.restore()
        }
        if rowProgress > 0.005 {
            canvas.save()
            canvas.clipRect(rect: DashRect(x: textX - 4.0, y: rowY - rowH * 0.60,
                                           width: splitX - textX + 4.0, height: rowH * 1.25))
            canvas.drawText(text: label, x: textX, y: rowY + 2.0, size: labelSize, weight: DashFontWeight.heavy,
                            color: domBootInk(bright, opacity * 0.98), align: DashTextAlign.left,
                            glowColor: domBootInk(style.accent, opacity * 0.38))
            canvas.restore()
        }
        if rowProgress > 0.02 && rowProgress < 0.98 {
            canvas.drawLine(x1: splitX, y1: rowY - rowH * 0.42, x2: splitX, y2: rowY + rowH * 0.42,
                            color: domBootInk(lightenColor(style.trace, 0.88), 0.90 * opacity),
                            width: 2.2, cap: DashLineCap.butt)
        }
    }

    if age >= 1.85 {
        let open = domBootEaseOutQuart((age - 1.85) / 0.14)
        let headerWidth = box.width * open
        let header = DashRect(x: box.midX - headerWidth * 0.5, y: box.y, width: headerWidth, height: headerH)
        canvas.fillRect(rect: header, color: domBootInk(lightenColor(style.trace, 0.86), 0.97 * opacity))
        if open > 0.45 {
            let size = dMin(dClamp(headerH * 0.64, 15.0, 30.0),
                            header.width * 0.86 / dMax(1.0, toDouble(strLen(style.title))))
            canvas.drawText(text: style.title, x: box.midX, y: header.midY, size: size,
                            weight: DashFontWeight.heavy, color: domBootInk(deep, opacity * 0.98),
                            align: DashTextAlign.center)
        }
    }
}

private func drawDOMOpeningScanner(canvas: NinebotThemeCanvas, age: Double, style: DOMBootStyle) {
    let progress = dClamp((age - 2.35) / 0.50, 0.0, 1.0)
    let radius = dMax(DASH_WIDTH, DASH_HEIGHT) * (0.14 + 0.56 * domBootEaseOutQuart(progress))
    let strength = 1.0 - smoothstep((progress - 0.52) / 0.48)
    let x = style.panel.midX
    let y = style.panel.midY
    let rotation = progress * 0.42
    let outerDegrees = rotation * 360.0
    let innerDegrees = -rotation * 216.0
    let outer = style.accent
    let inner = style.trace
    let glint = lightenColor(style.accent, 0.70)
    for i in 0..<4 {
        let angle = toDouble(i) * 90.0
        canvas.drawArc(cx: x, cy: y, radius: radius, startDeg: outerDegrees + angle + 10.0,
                       endDeg: outerDegrees + angle + 80.0, color: domBootInk(outer, strength * 0.69),
                       lineWidth: 2.30, cap: DashLineCap.butt)
        canvas.drawArc(cx: x, cy: y, radius: radius * 0.72, startDeg: innerDegrees + angle + 16.0,
                       endDeg: innerDegrees + angle + 70.0, color: domBootInk(inner, strength * 0.71),
                       lineWidth: 2.60, cap: DashLineCap.butt)
    }
    let tooth = radius * 0.08
    for i in 0..<12 {
        let angle = (outerDegrees + toDouble(i) * 30.0) * DASH_PI / 180.0
        let major = i % 2 == 0
        let start = radius - tooth * (major ? 1.15 : 0.55)
        let end = radius + tooth * (major ? 0.70 : 0.25)
        canvas.drawLine(x1: x + dCos(angle) * start, y1: y + dSin(angle) * start,
                        x2: x + dCos(angle) * end, y2: y + dSin(angle) * end,
                        color: domBootInk(major ? outer : inner, strength * (major ? 0.82 : 0.43)),
                        width: major ? 2.9 : 2.0, cap: DashLineCap.butt)
    }
    let arm = dClamp(radius * 0.12, 3.5, 10.0)
    let cross = domBootInk(glint, strength * 0.88)
    canvas.drawLine(x1: x - arm, y1: y, x2: x + arm, y2: y, color: cross, width: 2.30, cap: DashLineCap.square)
    canvas.drawLine(x1: x, y1: y - arm, x2: x, y2: y + arm, color: cross, width: 2.30, cap: DashLineCap.square)
    let flash = dClamp(1.0 - dAbs(progress - 0.22) * 3.8, 0.0, 1.0)
    if flash > 0.02 {
        canvas.drawRadialGlow(cx: x, cy: y, radius: radius * 0.65,
                              innerColor: domBootInk(inner, flash * 0.48), outerColor: withAlpha(outer, 0.0))
    }
}


private func makeDOMWingMask() -> DashPath {
    // Follow the existing DOM backdrop around the shoulder and dark wing binder.
    let path = DashPath()
    path.moveTo(498.0, 0.0)
    path.lineTo(848.0, 0.0)
    path.lineTo(848.0, 480.0)
    path.lineTo(571.0, 480.0)
    path.quadTo(587.0, 421.0, 577.0, 343.0)
    path.quadTo(560.0, 330.0, 567.0, 310.0)
    path.quadTo(546.0, 287.0, 562.0, 244.0)
    path.quadTo(593.0, 149.0, 575.0, 136.0)
    path.quadTo(533.0, 130.0, 488.0, 155.0)
    path.lineTo(438.0, 186.0)
    path.quadTo(455.0, 130.0, 470.0, 78.0)
    path.close()
    return path
}

private func drawDOMWingFlames(canvas: NinebotThemeCanvas, motion: DOMThemeMotion, drive: Double) {
    let hubX = 497.5
    let hubY = 163.0
    let span = 865.0
    let cyan = rgba(58.0, 232.0, 255.0)
    let blue = rgba(44.0, 136.0, 255.0)
    let pink = rgba(255.0, 64.0, 148.0)
    let angles: [Double] = [
        -66.0, -61.0, -56.0, -51.0, -46.0, -41.0, -37.0, -33.0, -30.0, -49.0,
        -7.0, -4.0, -1.0, 2.0, 5.0, 8.0, 11.0, 13.0,
        35.0, 38.0, 40.5, 43.0, 45.0, 46.5, 48.0, 49.5, 51.0, 53.0,
        60.5, 63.5, 66.5, 69.5
    ]
    let tipAngles: [Double] = [-54.0, -45.0, -36.0, -3.0, 4.0, 10.0, 38.0, 44.0, 50.0, 56.0, 61.0, 66.0]
    canvas.save()
    canvas.clipPath(path: motion.wingMask, evenOdd: false)
    for index in 0..<32 {
        let baseDegrees = angles[index] + (hashUnit(index, 8101) - 0.5) * 3.0
        let angle = baseDegrees * DASH_PI / 180.0
        let ux = dCos(angle)
        let uy = dSin(angle)
        let start: Double
        let travel: Double
        if index < 10 {
            start = 0.085
            travel = 0.27 + 0.05 * drive
        } else if index < 18 {
            start = 0.225
            travel = 0.22 + 0.05 * drive
        } else if index < 28 {
            start = 0.115
            travel = 0.33 + 0.06 * drive
        } else {
            start = 0.110
            travel = 0.28 + 0.05 * drive
        }
        let rate = index % 2 == 0 ? 0.86 + hashUnit(index, 8102) * 0.28 : 1.16 + hashUnit(index, 8102) * 0.34
        let offset = hashUnit(index, 8103)
        let p = dRem(motion.wingFlow * rate + offset, 1.0)
        let radius = (start + (0.85 * p + 0.15 * p * p) * travel) * span
        let swirl = p * 5.2 + offset * 2.0 * DASH_PI
        let curl = dSin(swirl) * 3.8 * p
        let x = hubX + ux * radius - uy * curl
        let y = hubY + uy * radius + ux * curl
        let length = span * (0.14 + 0.09 * p) * (0.84 + hashUnit(index, 8104) * 0.42)
        let fadeIn = smoothstep(dClamp(p / 0.22, 0.0, 1.0))
        let fadeOut = 1.0 - smoothstep(dClamp((p - 0.46) / 0.54, 0.0, 1.0))
        let isPink = index >= 10 && index < 23
        let strength = fadeIn * fadeOut * ((isPink ? 0.68 : 0.62) + 0.20 * drive)
        if strength > 0.012 {
            let ink = isPink ? pink : cyan
            drawDOMFlameTongue(canvas: canvas, x: x, y: y,
                               degrees: baseDegrees + dCos(swirl) * 2.2 * p, length: length,
                               thickness: length * (0.34 + 0.10 * p),
                               ink: ink, edge: isPink ? pink : blue, strength: strength)
        }
    }

    for index in 0..<12 {
        let base = tipAngles[index]
        let angle = (base + (hashUnit(index, 8201) - 0.5) * 4.0) * DASH_PI / 180.0
        let ux = dCos(angle)
        let uy = dSin(angle)
        let p = dRem(motion.wingFlow * (0.90 + hashUnit(index, 8202) * 0.45) + hashUnit(index, 8203), 1.0)
        let isPink = index == 3 || index == 4 || index == 5 || index == 6 || index == 8
        let start = isPink && base < 20.0 ? 0.33 : 0.24
        let travel = span * (start + p * (0.18 + 0.06 * drive))
        let curl = dSin(p * 5.0 + toDouble(index) * 1.9) * 6.0 * p
        let x = hubX + ux * travel - uy * curl
        let y = hubY + uy * travel + ux * curl
        let strength = dClamp(p * 5.0, 0.0, 1.0) * (1.0 - p) * (0.64 + 0.24 * drive)
        let ink = isPink ? pink : cyan
        canvas.drawRadialGlow(cx: x, cy: y, radius: (3.2 + hashUnit(index, 8204) * 3.8) * (0.75 + 0.45 * p),
                              innerColor: withAlpha(ink, 0.56 * strength), outerColor: withAlpha(ink, 0.0))
        canvas.fillCircle(cx: x, cy: y, radius: (0.95 + hashUnit(index, 8205) * 0.95) * (1.0 - 0.40 * p),
                          color: withAlpha(lightenColor(ink, 0.76), 0.88 * strength))
    }
    canvas.restore()
}

private func drawDOMFlameTongue(canvas: NinebotThemeCanvas, x: Double, y: Double, degrees: Double,
                                length: Double, thickness: Double, ink: DashColor, edge: DashColor, strength: Double) {
    canvas.save()
    canvas.translate(dx: x, dy: y)
    canvas.rotate(degrees: degrees)
    canvas.scale(sx: length * 0.50, sy: thickness * 0.50)
    canvas.drawRadialGradient(cx: 0.0, cy: 0.0, radius: 1.0,
                              colors: [withAlpha(ink, strength * 0.60), withAlpha(ink, strength * 0.39),
                                       withAlpha(edge, strength * 0.10), withAlpha(edge, 0.0)],
                              locations: [0.0, 0.27, 0.64, 1.0])
    canvas.scale(sx: 0.84, sy: 0.35)
    canvas.drawRadialGradient(cx: 0.12, cy: -0.05, radius: 1.0,
                              colors: [withAlpha(lightenColor(ink, 0.72), strength * 0.81),
                                       withAlpha(ink, strength * 0.33), withAlpha(ink, 0.0)],
                              locations: [0.0, 0.33, 1.0])
    canvas.restore()
}

private func drawDOMRedExhaust(canvas: NinebotThemeCanvas, x: Double, y: Double, slatX: Double, slatY: Double,
                               slatSpan: Double, jetX: Double, jetY: Double, travel: Double, spread: Double,
                               count: Int, flow: Double, drive: Double, seed: Int) {
    let crimson = rgba(255.0, 38.0, 72.0)
    let hot = rgba(255.0, 132.0, 148.0)
    let core = rgba(255.0, 212.0, 216.0)
    let clear = withAlpha(crimson, 0.0)
    canvas.drawRadialGlow(cx: x, cy: y, radius: 15.0 + 4.0 * drive,
                          innerColor: withAlpha(crimson, 0.36 + 0.24 * drive), outerColor: clear)
    for index in 0..<count {
        let slat = (hashUnit(index, seed + 1) - 0.5) * 2.0 * slatSpan
        let rate = 0.80 + hashUnit(index, seed + 2) * 0.44
        let p = dRem(flow * rate + hashUnit(index, seed + 3), 1.0)
        let outEase = 1.0 - (1.0 - p) * (1.0 - p)
        let distance = outEase * travel * (0.72 + hashUnit(index, seed + 5) * 0.46)
        let fan = (hashUnit(index, seed + 4) - 0.5) * 2.0 * (0.14 + p * 0.96) * spread
        let curl = dSin(p * 4.4 + toDouble(index) * 1.3) * 4.0 * p
        let px = x + slatX * slat + jetX * distance - jetY * (fan + curl)
        let py = y + slatY * slat + jetY * distance + jetX * (fan + curl) - p * p * 6.5
        let fade = dClamp(p * 6.5, 0.0, 1.0) * (1.0 - p) * (1.0 - p * 0.35) * (0.72 + 0.24 * drive)
        canvas.drawRadialGlow(cx: px, cy: py, radius: 3.8 + p * 7.2,
                              innerColor: withAlpha(crimson, 0.64 * fade), outerColor: clear)
        let radius = (1.35 + hashUnit(index, seed + 6) * 1.45) * (1.05 - 0.50 * p)
        canvas.fillCircle(cx: px, cy: py, radius: radius, color: withAlpha(p < 0.30 ? core : hot, 0.95 * fade))
    }
}

private func drawDOMEye(canvas: NinebotThemeCanvas, ctx: DashThemeContext) {
    let fx = ctx.fx
    let gear = fx.vectorActiveGearRaw ?? -1
    let previousGear = fx.vectorPreviousGearRaw ?? gear
    let age = fx.vectorGearTransitionElapsed
    let mix = smoothstep(dClamp(age / 0.19, 0.0, 1.0))
    let visor = gear < 0 ? rgba(255.0, 62.0, 89.0) : mixColor(domGearInk(previousGear), domGearInk(gear), mix)
    let eye = (0.90 + 0.10 * fx.speedFrac) * (0.90 + 0.10 * dSin(dRem(ctx.now, 3600.0) * 4.2))
    let clear = withAlpha(visor, 0.0)
    let x = 358.0
    let y = 167.0
    canvas.drawRadialGlow(cx: x, cy: y, radius: 16.5,
                          innerColor: withAlpha(visor, 0.58 * eye), outerColor: clear)
    canvas.drawRadialGlow(cx: x, cy: y, radius: 7.8,
                          innerColor: withAlpha(lightenColor(visor, 0.25), 0.94 * eye), outerColor: clear)
    canvas.drawLine(x1: x - 4.5, y1: y + 1.05, x2: x + 4.5, y2: y - 1.05,
                    color: withAlpha(lightenColor(visor, 0.35), 0.96 * eye), width: 3.1, cap: DashLineCap.round)
    canvas.drawLine(x1: x - 2.6, y1: y + 0.6, x2: x + 2.6, y2: y - 0.6,
                    color: withAlpha(lightenColor(visor, 0.80), 0.98 * eye), width: 1.5, cap: DashLineCap.round)
    if age < 0.95 {
        let inRamp = 1.0 - dClamp(age / 0.12, 0.0, 1.0)
        let flare = (1.0 - inRamp * inRamp * inRamp * inRamp) * (1.0 - smoothstep(dClamp((age - 0.28) / 0.67, 0.0, 1.0)))
        let span = 42.0 + 78.0 * flare
        canvas.fillLinearGradient(rect: DashRect(x: x - span, y: y - 1.0, width: 2.0 * span, height: 2.0),
                                  x1: x - span, y1: y, x2: x + span, y2: y,
                                  colors: [clear, withAlpha(lightenColor(visor, 0.45), flare), clear],
                                  locations: [0.0, 0.50, 1.0])
        canvas.drawRadialGlow(cx: x, cy: y, radius: 9.0 + 6.0 * flare,
                              innerColor: withAlpha(lightenColor(visor, 0.45), flare), outerColor: clear)
    }
}

private func drawDOMNOS(canvas: NinebotThemeCanvas, age: Double, strength: Double, phase: Double) {
    let lockEnd = 2.24
    let gain = dClamp(strength, 0.0, 1.0)
    let blue = rgba(91.0, 228.0, 255.0)
    let rose = rgba(252.0, 108.0, 225.0)
    if age < lockEnd {
        let travel = dClamp(age / lockEnd, 0.0, 1.0)
        let x = dLerp(798.0, 575.0, travel)
        let y = dLerp(236.0, 211.0, travel)
        let tint = mixColor(blue, rose, travel * 0.72)
        let radius = dLerp(34.0, 17.0, travel)
        canvas.drawRadialGlow(cx: x, cy: y, radius: radius * 1.6,
                              innerColor: withAlpha(tint, gain * 0.36), outerColor: withAlpha(tint, 0.0))
        canvas.drawArc(cx: x, cy: y, radius: radius, startDeg: 204.0 + travel * 94.0,
                       endDeg: 460.0 + travel * 94.0, color: withAlpha(tint, gain * 0.87),
                       lineWidth: 2.0, cap: DashLineCap.round)
    } else {
        let fire = dClamp((age - lockEnd) / 0.16, 0.0, 1.0) * gain
        drawDOMWingRibbon(canvas: canvas, startX: 535.0, startY: 202.0, endX: 847.0, endY: 87.0,
                               bend: -53.0, phase: phase, power: fire, boost: fire, ink: blue)
        drawDOMWingRibbon(canvas: canvas, startX: 555.0, startY: 242.0, endX: 848.0, endY: 351.0,
                               bend: -28.0, phase: dRem(phase + 0.40, 1.0), power: fire, boost: fire, ink: rose)
    }
}

private func drawDOMWingRibbon(canvas: NinebotThemeCanvas, startX: Double, startY: Double,
                                    endX: Double, endY: Double, bend: Double, phase: Double,
                                    power: Double, boost: Double, ink: DashColor) {
    let midX = dLerp(startX, endX, 0.48)
    let midY = dLerp(startY, endY, 0.48) + bend
    let width = 5.0 + 11.0 * power + 8.0 * boost
    let inverse = 1.0 - phase
    let dx = inverse * inverse * startX + 2.0 * inverse * phase * midX + phase * phase * endX
    let dy = inverse * inverse * startY + 2.0 * inverse * phase * midY + phase * phase * endY
    let pulse = dSin(phase * DASH_PI) * power
    canvas.drawRadialGlow(cx: dx, cy: dy, radius: 32.0 + boost * 18.0,
                          innerColor: withAlpha(ink, pulse * 0.38), outerColor: withAlpha(ink, 0.0))
    let ribbon = DashPath()
    ribbon.moveTo(startX, startY)
    ribbon.quadTo(midX, midY - width, endX, endY)
    ribbon.quadTo(midX, midY + width * 0.68, startX, startY)
    ribbon.close()
    canvas.save()
    canvas.clipPath(path: ribbon, evenOdd: false)
    let area = DashRect(x: startX - 2.0, y: dMin(dMin(startY, endY), midY) - width - 2.0,
                        width: endX - startX + 4.0, height: dAbs(endY - startY) + dAbs(bend) + 2.0 * width + 4.0)
    canvas.fillLinearGradient(rect: area, x1: startX, y1: startY, x2: endX, y2: endY,
                              colors: [withAlpha(ink, 0.0), withAlpha(ink, 0.57 * power), withAlpha(ink, 0.0)],
                              locations: [0.0, 0.43, 1.0])
    canvas.drawRadialGlow(cx: dx, cy: dy, radius: 19.0 + boost * 13.0,
                          innerColor: withAlpha(lightenColor(ink, 0.65), pulse * 0.98), outerColor: withAlpha(ink, 0.0))
    canvas.restore()
}
