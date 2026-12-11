// SPDX-License-Identifier: GPL-3.0-only
// NinebotDashX · https://github.com/huajiaoshu520/NinebotDashX
// Adapted by NinebotDashX from the corresponding vector layout.

// Runtime adapters for the DashX vector-to-Flux migration.
func vfDrawText(_ canvas: DashCanvas, _ text: String, _ x: Double, _ y: Double,
                _ size: Double, _ width: Double, _ scale: Double, _ padding: Double,
                _ color: DashColor, _ align: DashTextAlign, _ skew: Double) {
    if strLen(text) == 0 { return }
    let fitted = width > 0.0 ? dMin(size, width / (toDouble(strLen(text)) * scale + padding)) : size
    canvas.drawText(text: text, x: x, y: y, size: fitted, weight: .heavy, color: color,
                    align: align, monoDigits: true, skew: skew)
}

func vfRange(_ value: Double?) -> String {
    if let value = value { return fmt1(value) + " km" }
    return "—"
}

func vfPeak(_ s: TelemetrySnapshot, _ unit: String) -> String {
    let value = dMax(s.maxSpeedKmh, s.speedKmh)
    return fmt1(value) + unit
}

func vfGear(_ s: TelemetrySnapshot) -> String {
    if s.vehicleGear.hasData { return s.vehicleGear.label }
    return ""
}

func vfVirtualGear(_ ctx: DashThemeContext, _ mechanical: Bool) -> String {
    if let watts = ctx.s.vehiclePowerWatts {
        if watts < 0.0 { return "REG" }
        if mechanical { return fmt0(toDouble(ctx.fx.virtualPowerGear)) }
        return fmt0(toDouble(floorInt(watts / 1000.0)) + 1.0)
    }
    return fmtSigned2(ctx.s.longitudinalG) + " G"
}

func vfPower(_ s: TelemetrySnapshot) -> String {
    if let watts = s.vehiclePowerWatts {
        let part = splitPowerValue(watts)
        return part.value + " " + part.unit
    }
    return fmtSigned2(s.longitudinalG) + " G"
}

func vfPowerMagnitude(_ s: TelemetrySnapshot) -> String {
    if let watts = s.vehiclePowerWatts { return fmt0(dAbs(watts)) }
    return fmt2(dAbs(s.longitudinalG))
}

func vfPowerSign(_ s: TelemetrySnapshot) -> String {
    if let watts = s.vehiclePowerWatts { return watts < 0.0 ? "−" : (watts > 0.0 ? "+" : "") }
    if dAbs(s.longitudinalG) < 0.03 { return "" }
    return s.longitudinalG < 0.0 ? "−" : "+"
}

func vfSignalInk(_ value: Double?, _ threshold: Double, _ scale: Double, _ offset: Double,
                 _ base: DashColor, _ active: DashColor) -> DashColor {
    if let value = value {
        return value * scale + offset > threshold ? active : base
    }
    return base
}

func vfCharge(_ ctx: DashThemeContext) -> Double? {
    if let percent = ctx.battery.percent { return toDouble(percent) }
    return nil
}

func vfGearInk(_ ctx: DashThemeContext, _ threshold: Double, _ base: DashColor,
               _ active: DashColor) -> DashColor {
    if let gear = ctx.s.vehicleGear.rawValue {
        return dAbs(toDouble(gear) / 15.0 - threshold) < 0.0001 ? active : base
    }
    return base
}

func vfPaint(_ ctx: DashThemeContext, _ normal: DashColor, _ regen: DashColor, _ nos: DashColor) -> DashColor {
    let watts = ctx.s.vehiclePowerWatts ?? 0.0
    let base = watts < 0.0 ? regen : normal
    let activation = ctx.s.nitro.isActive ? dClamp(ctx.s.nitro.intensity, 0.0, 1.0) : 0.0
    return mixColor(base, nos, activation)
}

func vfBar(_ canvas: DashCanvas, _ r: DashRect, _ percent: Double, _ ink: DashColor, _ track: DashColor) {
    let radius = dMin(r.width, r.height) * 0.5
    canvas.drawPill(rect: r, fill: track, stroke: track, radius: radius)
    let progress = r.width * dClamp(percent * 0.01, 0.0, 1.0)
    if progress > 0.0 {
        canvas.drawPill(rect: DashRect(x: r.x, y: r.y, width: progress, height: r.height),
                        fill: ink, stroke: ink, radius: dMin(radius, progress * 0.5))
    }
}

func vfBatteryBar(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ r: DashRect,
                  _ ink: DashColor, _ track: DashColor) {
    if let charge = ctx.battery.percent { vfBar(canvas, r, toDouble(charge), ink, track) }
}

func vfNitroBar(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ r: DashRect, _ lx: Double, _ ly: Double,
                _ label: Double, _ base: DashColor, _ active: DashColor) {
    if !ctx.s.nitro.hasTank { return }
    let fill = mixColor(base, active, ctx.s.nitro.isActive ? ctx.s.nitro.intensity : 0.0)
    canvas.drawText(text: "NOS", x: lx, y: ly, size: label, weight: .heavy, color: rgba(247, 251, 255), align: .left)
    vfBar(canvas, r, ctx.s.nitro.levelPercent, fill, rgba(22, 32, 44))
}

func vfNitroArc(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ cx: Double, _ cy: Double,
                _ radius: Double, _ start: Double, _ end: Double, _ lx: Double, _ ly: Double) {
    if !ctx.s.nitro.hasTank { return }
    let filled = start + (end - start) * dClamp(ctx.s.nitro.levelPercent * 0.01, 0.0, 1.0)
    canvas.drawArc(cx: cx, cy: cy, radius: radius, startDeg: start, endDeg: end,
                   color: rgba(22, 32, 44), lineWidth: 4.0)
    if filled > start {
        canvas.drawArc(cx: cx, cy: cy, radius: radius, startDeg: start, endDeg: filled,
                       color: rgba(156, 174, 233), lineWidth: 4.0)
    }
    canvas.drawText(text: "NOS", x: lx, y: ly, size: 10.0, weight: .heavy,
                    color: rgba(247, 251, 255), align: .center)
}

func vfPalette(_ accent: DashColor, _ light: Bool) -> DashThemePalette {
    let fg = light ? rgba(24, 41, 65) : rgba(247, 249, 253)
    let detail = light ? rgba(36, 55, 82) : rgba(193, 208, 229)
    return DashThemePalette(isDark: !light, bgPrimary: rgba(0, 0, 0),
                            surfaceFill: rgba(0, 0, 0, 0), surfaceStroke: accent,
                            trackFill: rgba(0, 0, 0, 0), textPrimary: fg,
                            textSecondary: detail, textMuted: detail, accentPrimary: accent,
                            accentSecondary: accent, accentWarn: rgba(255, 187, 64),
                            accentDanger: rgba(255, 75, 70), accentRegen: accent)
}

func vfTires(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ r: DashRect,
             _ accent: DashColor, _ light: Bool, _ metric: DashScaleMetrics) {
    drawTirePressureWidget(canvas: canvas, rect: r, ctx: ctx, pal: vfPalette(accent, light))
}

func vfEllipse(_ canvas: DashCanvas, _ r: DashRect, _ ink: DashColor, _ start: Double,
               _ sweep: Double, _ stroke: Double, _ fill: Bool) {
    canvas.save()
    canvas.translate(dx: r.x + r.width / 2.0, dy: r.y + r.height / 2.0)
    canvas.scale(sx: 1.0, sy: r.height / r.width)
    if fill {
        canvas.fillCircle(cx: 0.0, cy: 0.0, radius: r.width / 2.0, color: ink)
    } else if sweep > 0.0 {
        canvas.drawArc(cx: 0.0, cy: 0.0, radius: dMax(0.1, (r.width - stroke) / 2.0),
                       startDeg: start, endDeg: start + sweep, color: ink, lineWidth: stroke)
    }
    canvas.restore()
}

func vfSpeedPaths(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ box: DashRect,
                  _ color: DashColor, _ digits: [DashPath], _ advance: Double, _ tail: Double, _ stretch: Double,
                  _ from: Double, _ to: Double) {
    if to <= from { return }
    let number = iClamp(roundInt(ctx.s.speedKmh), 0, 999)
    let count = number >= 100 ? 3 : (number >= 10 ? 2 : 1)
    let w = advance * toDouble(count - 1) + tail
    let sy = box.height / 100.0
    let sx = dMin((to - from) / w, sy * stretch)
    var x = (from + to - w * sx) / 2.0
    var digit = number
    var divisor = count == 3 ? 100 : (count == 2 ? 10 : 1)
    for step in 0..<count {
        let index = digit / divisor
        canvas.save()
        canvas.translate(dx: x, dy: box.y)
        canvas.scale(sx: sx, sy: sy)
        canvas.fillPath(path: digits[index], color: color)
        canvas.restore()
        digit = digit % divisor
        divisor = divisor / 10
        x += sx * advance
    }
}

func vfNeedle(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ x: Double, _ y: Double,
              _ r: Double, _ start: Double, _ sweep: Double, _ span: Double, _ width: Double,
              _ ink: DashColor, _ mechanical: Bool, _ ferrari: Bool) {
    var fraction = dClamp(dAbs(ctx.s.longitudinalG), 0.0, 1.0)
    if mechanical {
        fraction = ctx.fx.powerDialNeedleFrac
    } else if let watts = ctx.s.vehiclePowerWatts {
        fraction = dRem(dMax(0.0, watts), span) / span
    }
    let rad = (start + sweep * fraction) * DASH_PI / 180.0
    let dx = dCos(rad)
    let dy = dSin(rad)
    if ferrari {
        let blade = DashPath()
        let heel = r * 62.0 / 99.0
        let shoulder = r * 67.0 / 99.0
        let half = width * 0.5
        blade.moveTo(x + dx * r, y + dy * r)
        blade.lineTo(x + dx * shoulder - dy * half, y + dy * shoulder + dx * half)
        blade.lineTo(x + dx * heel, y + dy * heel)
        blade.lineTo(x + dx * shoulder + dy * half, y + dy * shoulder - dx * half)
        blade.close()
        canvas.fillPath(path: blade, color: ink)
    } else {
        canvas.drawLine(x1: x, y1: y, x2: x + r * dx, y2: y + r * dy, color: ink, width: width)
    }
}

// SPDX-License-Identifier: GPL-3.0-only
// Original Starport Sentinel motion. Dash Freedom informed the staged startup concept.

private final class StarportFluxMotion {
    var connectedAt: Double = -1.0
    var lastStamp: Double = -1.0
    var driveMix: Double = 0.0
    var boostMix: Double = 0.0
}

private let starportFluxMotion = StarportFluxMotion()

func drawStarportSentinelMotion(canvas: DashCanvas, ctx: DashThemeContext) {
    let fx = ctx.fx
    let state = starportFluxMotion
    let now = ctx.now
    let gap = state.lastStamp < 0.0 || now < state.lastStamp
    if !ctx.s.dashboardConnected || gap {
        state.connectedAt = -1.0
    }
    if ctx.s.dashboardConnected && state.connectedAt < 0.0 {
        state.connectedAt = now
    }
    if gap || state.lastStamp != now {
        let release = ctx.s.nitro.isActive
        let driveTarget = dClamp(fx.speedFrac * 0.52 + fx.loadOutFrac * 0.64 - fx.loadRegenFrac * 0.32, 0.0, 1.0)
        let boostTarget = release ? 1.0 : 0.0
        state.driveMix = fx.didSnap ? driveTarget : reactiveExpEase(state.driveMix, driveTarget, fx.dt, 0.14)
        state.boostMix = fx.didSnap ? boostTarget : reactiveExpEase(state.boostMix, boostTarget, fx.dt, release ? 0.075 : 0.22)
        state.lastStamp = now
    }
    let drive = state.driveMix
    let boost = state.boostMix
    let elapsed = dRem(ctx.now, 3600.0)
    let startupRate = ctx.s.speedKmh >= 8.0 ? 3.2 : 1.0
    let startup = state.connectedAt < 0.0 ? -1.0 : dClamp(now - state.connectedAt, 0.0, 2.85) * startupRate
    let sweep = dClamp(startup / 0.95, 0.0, 1.0)
    let ignitionAge = dMax(0.0, startup - 0.85)
    let ignition = dClamp(ignitionAge / 0.16, 0.0, 1.0) * dExp(-ignitionAge / 0.40)
    let charge = dClamp(ctx.s.nitro.levelPercent / 100.0, 0.0, 1.0)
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

private func drawStarportThruster(canvas: DashCanvas, x: Double, y: Double, direction: Double,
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

func vfPath000Init() -> DashPath {
    let path = DashPath()
    path.moveTo(20, 57)
    path.lineTo(303, 57)
    path.lineTo(322, 76)
    path.lineTo(322, 381)
    path.lineTo(308, 396)
    path.lineTo(20, 396)
    path.close()
    return path
}
let vfPath000 = vfPath000Init()
func vfPath001Init() -> DashPath {
    let path = DashPath()
    path.moveTo(20, 414)
    path.lineTo(828, 414)
    path.lineTo(828, 465)
    path.lineTo(817, 475)
    path.lineTo(20, 475)
    path.close()
    return path
}
let vfPath001 = vfPath001Init()
func vfPath002Init() -> DashPath {
    let path = DashPath()
    path.moveTo(34, 220)
    path.lineTo(42, 220)
    path.lineTo(40, 233)
    path.lineTo(32, 233)
    path.close()
    return path
}
let vfPath002 = vfPath002Init()
func vfPath003Init() -> DashPath {
    let path = DashPath()
    path.moveTo(45.35, 220)
    path.lineTo(53.35, 220)
    path.lineTo(51.35, 233)
    path.lineTo(43.35, 233)
    path.close()
    return path
}
let vfPath003 = vfPath003Init()
func vfPath004Init() -> DashPath {
    let path = DashPath()
    path.moveTo(56.7, 220)
    path.lineTo(64.7, 220)
    path.lineTo(62.7, 233)
    path.lineTo(54.7, 233)
    path.close()
    return path
}
let vfPath004 = vfPath004Init()
func vfPath005Init() -> DashPath {
    let path = DashPath()
    path.moveTo(68.05, 220)
    path.lineTo(76.05, 220)
    path.lineTo(74.05, 233)
    path.lineTo(66.05, 233)
    path.close()
    return path
}
let vfPath005 = vfPath005Init()
func vfPath006Init() -> DashPath {
    let path = DashPath()
    path.moveTo(79.4, 220)
    path.lineTo(87.4, 220)
    path.lineTo(85.4, 233)
    path.lineTo(77.4, 233)
    path.close()
    return path
}
let vfPath006 = vfPath006Init()
func vfPath007Init() -> DashPath {
    let path = DashPath()
    path.moveTo(90.75, 220)
    path.lineTo(98.75, 220)
    path.lineTo(96.75, 233)
    path.lineTo(88.75, 233)
    path.close()
    return path
}
let vfPath007 = vfPath007Init()
func vfPath008Init() -> DashPath {
    let path = DashPath()
    path.moveTo(102.1, 220)
    path.lineTo(110.1, 220)
    path.lineTo(108.1, 233)
    path.lineTo(100.1, 233)
    path.close()
    return path
}
let vfPath008 = vfPath008Init()
func vfPath009Init() -> DashPath {
    let path = DashPath()
    path.moveTo(113.45, 220)
    path.lineTo(121.45, 220)
    path.lineTo(119.45, 233)
    path.lineTo(111.45, 233)
    path.close()
    return path
}
let vfPath009 = vfPath009Init()
func vfPath010Init() -> DashPath {
    let path = DashPath()
    path.moveTo(124.8, 220)
    path.lineTo(132.8, 220)
    path.lineTo(130.8, 233)
    path.lineTo(122.8, 233)
    path.close()
    return path
}
let vfPath010 = vfPath010Init()
func vfPath011Init() -> DashPath {
    let path = DashPath()
    path.moveTo(136.15, 220)
    path.lineTo(144.15, 220)
    path.lineTo(142.15, 233)
    path.lineTo(134.15, 233)
    path.close()
    return path
}
let vfPath011 = vfPath011Init()
func vfPath012Init() -> DashPath {
    let path = DashPath()
    path.moveTo(147.5, 220)
    path.lineTo(155.5, 220)
    path.lineTo(153.5, 233)
    path.lineTo(145.5, 233)
    path.close()
    return path
}
let vfPath012 = vfPath012Init()
func vfPath013Init() -> DashPath {
    let path = DashPath()
    path.moveTo(158.85, 220)
    path.lineTo(166.85, 220)
    path.lineTo(164.85, 233)
    path.lineTo(156.85, 233)
    path.close()
    return path
}
let vfPath013 = vfPath013Init()
func vfPath014Init() -> DashPath {
    let path = DashPath()
    path.moveTo(170.2, 220)
    path.lineTo(178.2, 220)
    path.lineTo(176.2, 233)
    path.lineTo(168.2, 233)
    path.close()
    return path
}
let vfPath014 = vfPath014Init()
func vfPath015Init() -> DashPath {
    let path = DashPath()
    path.moveTo(181.55, 220)
    path.lineTo(189.55, 220)
    path.lineTo(187.55, 233)
    path.lineTo(179.55, 233)
    path.close()
    return path
}
let vfPath015 = vfPath015Init()
func vfPath016Init() -> DashPath {
    let path = DashPath()
    path.moveTo(192.9, 220)
    path.lineTo(200.9, 220)
    path.lineTo(198.9, 233)
    path.lineTo(190.9, 233)
    path.close()
    return path
}
let vfPath016 = vfPath016Init()
func vfPath017Init() -> DashPath {
    let path = DashPath()
    path.moveTo(204.25, 220)
    path.lineTo(212.25, 220)
    path.lineTo(210.25, 233)
    path.lineTo(202.25, 233)
    path.close()
    return path
}
let vfPath017 = vfPath017Init()
func vfPath018Init() -> DashPath {
    let path = DashPath()
    path.moveTo(215.6, 220)
    path.lineTo(223.6, 220)
    path.lineTo(221.6, 233)
    path.lineTo(213.6, 233)
    path.close()
    return path
}
let vfPath018 = vfPath018Init()
func vfPath019Init() -> DashPath {
    let path = DashPath()
    path.moveTo(226.95, 220)
    path.lineTo(234.95, 220)
    path.lineTo(232.95, 233)
    path.lineTo(224.95, 233)
    path.close()
    return path
}
let vfPath019 = vfPath019Init()
func vfPath020Init() -> DashPath {
    let path = DashPath()
    path.moveTo(238.3, 220)
    path.lineTo(246.3, 220)
    path.lineTo(244.3, 233)
    path.lineTo(236.3, 233)
    path.close()
    return path
}
let vfPath020 = vfPath020Init()
func vfPath021Init() -> DashPath {
    let path = DashPath()
    path.moveTo(249.65, 220)
    path.lineTo(257.65, 220)
    path.lineTo(255.65, 233)
    path.lineTo(247.65, 233)
    path.close()
    return path
}
let vfPath021 = vfPath021Init()
func vfPath022Init() -> DashPath {
    let path = DashPath()
    path.moveTo(261, 220)
    path.lineTo(269, 220)
    path.lineTo(267, 233)
    path.lineTo(259, 233)
    path.close()
    return path
}
let vfPath022 = vfPath022Init()
func vfPath023Init() -> DashPath {
    let path = DashPath()
    path.moveTo(272.35, 220)
    path.lineTo(280.35, 220)
    path.lineTo(278.35, 233)
    path.lineTo(270.35, 233)
    path.close()
    return path
}
let vfPath023 = vfPath023Init()
func vfPath024Init() -> DashPath {
    let path = DashPath()
    path.moveTo(283.7, 220)
    path.lineTo(291.7, 220)
    path.lineTo(289.7, 233)
    path.lineTo(281.7, 233)
    path.close()
    return path
}
let vfPath024 = vfPath024Init()
func vfPath025Init() -> DashPath {
    let path = DashPath()
    path.moveTo(295.05, 220)
    path.lineTo(303.05, 220)
    path.lineTo(301.05, 233)
    path.lineTo(293.05, 233)
    path.close()
    return path
}
let vfPath025 = vfPath025Init()
func vfScene0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillRect(rect: DashRect(x: 0, y: 0, width: 848, height: 480), color: rgba(6, 14, 18, 1))
    canvas.drawImage(name: "sprite00_00", cx: 424, cy: 240, width: 848, height: 480, alpha: 1.0)
    drawStarportSentinelMotion(canvas: canvas, ctx: ctx)
}
func vfForeground0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath000, color: rgba(8, 19, 23, 0.75))
    canvas.strokePath(path: vfPath000, color: rgba(105, 164, 159, 0.42), lineWidth: 1.35, cap: .round, join: .round)
    canvas.fillPath(path: vfPath001, color: rgba(7, 18, 22, 0.92))
    canvas.strokePath(path: vfPath001, color: rgba(105, 164, 159, 0.42), lineWidth: 1.35, cap: .round, join: .round)
    canvas.drawLine(x1: 21, y1: 75, x2: 21, y2: 107, color: rgba(111, 234, 220, 1), width: 2.5)
    vfDrawText(canvas, "星港哨兵", 35, 77, 18, 0, 0.65, 0, rgba(239, 250, 249, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, snapshotClockText(s), 298, 77, 19, 95, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.right, 0)
    canvas.drawLine(x1: 30, y1: 97, x2: 310, y2: 97, color: rgba(95, 141, 143, 0.24), width: 1.1)
    vfDrawText(canvas, dashboardSpeedText(s), 32, 157, 134, 216, 0.65, 0, rgba(239, 250, 249, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, "km/h", 248, 182, 18, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
    canvas.fillPath(path: vfPath002, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath003, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.041666666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
}
func vfForeground1(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath004, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.083333333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath005, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.125, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath006, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.16666666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath007, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.20833333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath008, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.25, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath009, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.29166666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath010, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.33333333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath011, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.375, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath012, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.41666666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath013, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.45833333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath014, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.5, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath015, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.54166666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
}
func vfForeground2(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath016, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.58333333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath017, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.625, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath018, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.66666666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath019, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.70833333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath020, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.75, 1, 0, rgba(110, 149, 149, 0.22), rgba(111, 234, 220, 1)))
    canvas.fillPath(path: vfPath021, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.79166666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(242, 173, 118, 1)))
    canvas.fillPath(path: vfPath022, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.83333333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(242, 173, 118, 1)))
    canvas.fillPath(path: vfPath023, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.875, 1, 0, rgba(110, 149, 149, 0.22), rgba(242, 173, 118, 1)))
    canvas.fillPath(path: vfPath024, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.91666666666667, 1, 0, rgba(110, 149, 149, 0.22), rgba(242, 173, 118, 1)))
    canvas.fillPath(path: vfPath025, color: vfSignalInk(s.speedKmh / dMax(1.0, s.maxScaleKmh), 0.95833333333333, 1, 0, rgba(110, 149, 149, 0.22), rgba(242, 173, 118, 1)))
    vfDrawText(canvas, "0", 32, 247, 10, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, "1/2", 165, 247, 10, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
}
func vfForeground3(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    vfDrawText(canvas, "MAX", 280, 247, 10, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
    canvas.drawLine(x1: 30, y1: 263, x2: 310, y2: 263, color: rgba(95, 141, 143, 0.24), width: 1.1)
    vfDrawText(canvas, s.vehiclePowerWatts == nil ? "纵向 G" : "功率", 33, 287, 15, 101, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, vfPower(s), 225, 288, 32, 192, 0.65, 0, rgba(239, 250, 249, 1), DashTextAlign.center, 0)
    canvas.drawLine(x1: 33, y1: 320, x2: 303, y2: 320, color: rgba(95, 141, 143, 0.24), width: 1.3)
    canvas.drawLine(x1: 115, y1: 313, x2: 115, y2: 327, color: rgba(105, 164, 159, 0.42), width: 1.3)
    canvas.drawLine(x1: 119, y1: 320, x2: 125.1, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 128.1, y1: 320, x2: 134.2, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.05, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 137.2, y1: 320, x2: 143.3, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.1, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 146.3, y1: 320, x2: 152.4, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.15, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 155.4, y1: 320, x2: 161.5, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.2, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 164.5, y1: 320, x2: 170.6, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.25, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
}
func vfForeground4(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 173.6, y1: 320, x2: 179.7, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.3, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 182.7, y1: 320, x2: 188.8, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.35, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 191.8, y1: 320, x2: 197.9, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.4, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 200.9, y1: 320, x2: 207, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.45, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 210, y1: 320, x2: 216.1, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.5, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 219.1, y1: 320, x2: 225.2, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.55, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 228.2, y1: 320, x2: 234.3, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.6, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 237.3, y1: 320, x2: 243.4, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.65, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 246.4, y1: 320, x2: 252.5, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.7, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 255.5, y1: 320, x2: 261.6, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.75, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 264.6, y1: 320, x2: 270.7, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.8, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 273.7, y1: 320, x2: 279.8, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.85, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
}
func vfForeground5(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 282.8, y1: 320, x2: 288.9, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.9, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 291.9, y1: 320, x2: 298, y2: 320, color: vfSignalInk(ctx.fx.loadOutFrac, 0.95, 1, 0, rgba(95, 141, 143, 0.24), rgba(111, 234, 220, 1)), width: 2.8)
    canvas.drawLine(x1: 105, y1: 320, x2: 111.1, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 95.1, y1: 320, x2: 101.2, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.125, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 85.2, y1: 320, x2: 91.3, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.25, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 75.3, y1: 320, x2: 81.4, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.375, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 65.4, y1: 320, x2: 71.5, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.5, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 55.5, y1: 320, x2: 61.6, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.625, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 45.6, y1: 320, x2: 51.7, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.75, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    canvas.drawLine(x1: 35.7, y1: 320, x2: 41.8, y2: 320, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.875, 1, 0, rgba(95, 141, 143, 0.24), rgba(242, 173, 118, 1)), width: 2.8)
    vfNitroBar(canvas, ctx, DashRect(x: 79, y: 356, width: 221, height: 7), 33, 360, 14, rgba(111, 234, 220, 1), rgba(166, 255, 221, 1))
    vfDrawText(canvas, "电量", 34, 429, 13, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
}
func vfForeground6(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    vfDrawText(canvas, ctx.battery.percentText, 34, 451, 22, 107, 0.65, 0, rgba(239, 250, 249, 1), DashTextAlign.left, 0)
    vfBatteryBar(canvas, ctx, DashRect(x: 105, y: 449, width: 54, height: 5), rgba(111, 234, 220, 1), rgba(95, 141, 143, 0.24))
    vfDrawText(canvas, "续航", 192, 429, 13, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, vfRange(s.vehicleRangeKm), 192, 451, 22, 115, 0.65, 0, rgba(239, 250, 249, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, "里程", 349, 429, 13, 0, 0.65, 0, rgba(170, 200, 199, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, fmt1(s.displayedTripDistanceKm) + " km", 349, 451, 22, 116, 0.65, 0, rgba(239, 250, 249, 1), DashTextAlign.left, 0)
    canvas.drawLine(x1: 174, y1: 427, x2: 174, y2: 463, color: rgba(105, 164, 159, 0.42), width: 1)
    canvas.drawLine(x1: 330, y1: 427, x2: 330, y2: 463, color: rgba(105, 164, 159, 0.42), width: 1)
    canvas.drawLine(x1: 499, y1: 427, x2: 499, y2: 463, color: rgba(105, 164, 159, 0.42), width: 1)
    vfTires(canvas, ctx, DashRect(x: 522, y: 424, width: 283, height: 40), rgba(242, 173, 118, 1), false, ctx.metrics)
}
func drawDashXTheme(canvas: DashCanvas, powerFX: PowerFXState, reactiveFX: ReactiveThemeState, s: TelemetrySnapshot) {
    let ctx = beginReactiveThemeFrame(themeKey: "starport-sentinel", canvas: canvas, state: reactiveFX, powerFX: powerFX, s: s)
    let stage = resolveResponsiveStage(ctx: ctx, policy: .swapUpperLeftWidget)
    let screen = ctx.screen
    let lowerCard = screen.floatingAnchor == KeepoutAnchor.bottomLeft || screen.floatingAnchor == KeepoutAnchor.bottomRight
    let left = lowerCard ? stage.lowerLeftSlot.rect.minX : stage.workRect.minX
    let right = lowerCard ? stage.lowerRightSlot.rect.maxX : stage.workRect.maxX
    let sx = (right - left) / 848.0
    let sy = stage.workRect.height / 432.0
    canvas.fillRect(rect: DashRect(x: 0.0, y: 0.0, width: screen.width, height: screen.height), color: rgba(0, 0, 0))
    canvas.drawCustomWallpaper(rect: DashRect(x: 0.0, y: 0.0, width: screen.width, height: screen.height))
    canvas.save()
    canvas.scale(sx: screen.width / 848.0, sy: screen.height / 480.0)
    vfScene0(canvas, ctx, stage, left, sx)
    canvas.restore()
    canvas.save()
    canvas.clipOutKeepouts()
    canvas.translate(dx: left, dy: stage.workRect.y - 48.0 * sy)
    canvas.scale(sx: sx, sy: sy)
    vfForeground0(canvas, ctx, stage, left, sx)
    vfForeground1(canvas, ctx, stage, left, sx)
    vfForeground2(canvas, ctx, stage, left, sx)
    vfForeground3(canvas, ctx, stage, left, sx)
    vfForeground4(canvas, ctx, stage, left, sx)
    vfForeground5(canvas, ctx, stage, left, sx)
    vfForeground6(canvas, ctx, stage, left, sx)
    canvas.restore()
    drawNavViewportWidget(canvas: canvas, slot: stage.navSlot, slideOffsetX: stage.navSlideOffsetX, ctx: ctx, pal: vfPalette(rgba(118, 195, 255), false))
}
