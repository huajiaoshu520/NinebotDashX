// SPDX-License-Identifier: GPL-3.0-only
// @Fancy · https://github.com/zyfzsi/NinebotDash/blob/b0044cc011259a944f7d490f93c77542aedfb5b4/Sources/NinebotDashCore/Themes/GearShiftTheme.swift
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

// Adapted from the NinebotDash vector themes (zyfzsi, 2de45ec), 2026-12-11.
// SPDX-License-Identifier: GPL-3.0-only

private final class GearshiftFluxState {
    var previous: Int = -1
    var current: Int = -1
    var elapsed: Double = 99.0
    var presence: Double = 0.0
    var lastFrame: Double = -1.0
}

private let gearshiftPulseState = GearshiftFluxState()

func advanceGearshiftMotion(_ ctx: DashThemeContext) {
    let state = gearshiftPulseState
    let fx = ctx.fx
    if ctx.now == state.lastFrame {
        return
    }
    state.lastFrame = ctx.now
    let speed = ctx.s.speedKmh
    let simulated = speed >= 58.0 ? 5 : (speed >= 32.0 ? 3 : 2)
    let gear = ctx.s.vehicleGear.rawValue ?? (ctx.s.isSimulated && ctx.s.vehiclePowerWatts != nil ? simulated : -1)
    let target = gear >= 0 ? 1.0 : 0.0
    state.presence = fx.didSnap ? target : reactiveExpEase(state.presence, target, fx.dt, 0.18)
    if fx.didSnap {
        state.current = gear
        state.previous = gear
        state.elapsed = 99.0
    } else if gear >= 0 && gear != state.current {
        state.previous = state.current
        state.current = gear
        state.elapsed = state.previous >= 0 ? 0.0 : 99.0
    } else if gear < 0 && state.presence <= 0.01 {
        state.current = -1
        state.previous = -1
        state.elapsed = 99.0
    } else {
        state.elapsed = dMin(99.0, state.elapsed + fx.dt)
    }
}

func gearshiftGear(_ ctx: DashThemeContext) -> Int {
    return gearshiftPulseState.current
}

struct GearshiftFluxMode {
    let label: String
    let title: String
    let accent: DashColor
    let slot: Int
}

func gearshiftMode(_ value: Int) -> GearshiftFluxMode {
    switch value {
    case 0: return GearshiftFluxMode(label: "A", title: "ASSIST", accent: rgba(87.0, 172.0, 234.0), slot: 0)
    case 1: return GearshiftFluxMode(label: "E", title: "ECO", accent: rgba(90.0, 231.0, 173.0), slot: 1)
    case 2: return GearshiftFluxMode(label: "D", title: "DRIVE", accent: rgba(84.0, 185.0, 255.0), slot: 2)
    case 3: return GearshiftFluxMode(label: "S", title: "SPORT", accent: rgba(253.0, 74.0, 41.0), slot: 3)
    case 4: return GearshiftFluxMode(label: "4", title: "TURBO", accent: rgba(248.0, 38.0, 102.0), slot: 3)
    case 5: return GearshiftFluxMode(label: "X1", title: "CUSTOM X1", accent: rgba(246.0, 150.0, 47.0), slot: 4)
    case 6: return GearshiftFluxMode(label: "X2", title: "CUSTOM X2", accent: rgba(202.0, 121.0, 255.0), slot: 5)
    default: return GearshiftFluxMode(label: "G" + fmt0(toDouble(value)), title: "GEAR " + fmt0(toDouble(value)),
                                     accent: rgba(173.0, 155.0, 150.0), slot: -1)
    }
}

private func gearshiftFalloff(_ phase: Double) -> Double {
    if phase >= 1.0 {
        return 0.0
    }
    // log via atanh series on a reduced [0.5, 1.0] input for the original 1.3 power curve.
    var value = 1.0 - phase
    var scale = 0.0
    while value < 0.5 {
        value = value * 2.0
        scale = scale - 0.69314718056
    }
    let z = (value - 1.0) / (value + 1.0)
    let z2 = z * z
    var term = z
    var sum = 0.0
    for i in 0..<8 {
        sum += term / toDouble(2 * i + 1)
        term = term * z2
    }
    return dMin(1.0, phase * 10.0) * dExp(1.3 * (scale + 2.0 * sum))
}

func gearshiftSpeedOpacity(_ ctx: DashThemeContext) -> Double {
    return 1.0 - gearshiftFalloff(dClamp(gearshiftPulseState.elapsed / 1.18, 0.0, 1.0))
}

func drawGearshiftCurtain(canvas: DashCanvas, ctx: DashThemeContext) {
    let state = gearshiftPulseState
    let tint = gearshiftMode(state.current >= 0 ? state.current : 3).accent
    let time = dRem(ctx.now, 60.0)
    for line in 0..<2 {
        let wave = DashPath()
        for index in 0...32 {
            let x = toDouble(index) * 26.5
            let y = 345.0 + toDouble(line) * 12.0 + dSin(x / 99.0 - time * 1.45 + toDouble(line) * 0.7) * 5.0
            if index == 0 { wave.moveTo(x, y) } else { wave.lineTo(x, y) }
        }
        canvas.strokePath(path: wave, color: withAlpha(tint, 0.14), lineWidth: 1.4, cap: .round, join: .round)
    }
    if state.current < 0 || state.elapsed < 0.0 || state.elapsed >= 1.18 {
        return
    }
    let progress = state.elapsed / 1.18
    let strength = dMin(1.0, progress * 11.0) * (1.0 - progress)
    let previous = gearshiftMode(state.previous >= 0 ? state.previous : 3).accent
    let glow = mixColor(previous, tint, dMin(1.0, progress * 2.5))
    for side in [-1.0, 1.0] {
        let x = 424.0 + side * (28.0 + 464.0 * progress)
        let ribbon = DashPath()
        ribbon.moveTo(x - 63.0, 0.0)
        ribbon.lineTo(x + 29.0, 0.0)
        ribbon.lineTo(x + 134.0, 480.0)
        ribbon.lineTo(x + 35.0, 480.0)
        ribbon.close()
        canvas.save()
        canvas.clipPath(path: ribbon)
        canvas.fillLinearGradient(rect: DashRect(x: 0.0, y: 0.0, width: 848.0, height: 480.0),
                                  x1: x - 30.0, y1: 0.0, x2: x + 100.0, y2: 0.0,
                                  colors: [withAlpha(glow, 0.0), withAlpha(glow, strength * 0.52), withAlpha(glow, 0.0)],
                                  locations: [0.0, 0.6, 1.0])
        canvas.restore()
    }
}

func drawGearshiftEcho(canvas: DashCanvas, ctx: DashThemeContext) {
    let state = gearshiftPulseState
    if state.current >= 0 && state.elapsed >= 0.0 && state.elapsed < 1.18 {
        let phase = state.elapsed / 1.18
        let strength = gearshiftFalloff(phase)
        let mode = gearshiftMode(state.current)
        let sign = state.current >= state.previous ? 1.0 : -1.0
        for echo in 1...2 {
            let shift = toDouble(echo) * 38.0 * phase
            canvas.drawText(text: mode.label, x: 307.0 + sign * shift, y: 172.0, size: 100.0 + 42.0 * phase,
                            weight: .heavy, color: withAlpha(mode.accent, strength * 0.38 / toDouble(echo)),
                            align: .center)
        }
        canvas.drawText(text: mode.label, x: 307.0, y: 170.0, size: 113.0 + 32.0 * phase, weight: .heavy,
                        color: rgba(255.0, 248.0, 235.0, strength), align: .center,
                        glowColor: withAlpha(mode.accent, strength * 0.8))
    }
    let peak = ctx.fx.loadHoldFrac
    if peak > 0.04 {
        let x = 203.0 + 626.0 * dClamp(peak, 0.0, 1.0)
        canvas.drawRadialGlow(cx: x, cy: 356.5, radius: 10.0,
                              innerColor: rgba(255.0, 227.0, 179.0, 0.58), outerColor: rgba(255.0, 139.0, 74.0, 0.0))
        canvas.drawLine(x1: x + 1.5, y1: 351.0, x2: x - 1.5, y2: 362.0,
                        color: rgba(255.0, 252.0, 242.0, 0.96), width: 2.2, cap: .round)
    }
}

func drawGearshiftReadout(canvas: DashCanvas, ctx: DashThemeContext, x: Double, y: Double) {
    let gear = gearshiftGear(ctx)
    if gear < 0 {
        return
    }
    let mode = gearshiftMode(gear)
    if mode.slot >= 0 {
        let gearX = 208.0 + toDouble(mode.slot) * 40.0
        canvas.drawRadialGlow(cx: gearX, cy: 61.0, radius: 22.0,
                              innerColor: withAlpha(mode.accent, 0.47), outerColor: withAlpha(mode.accent, 0.0))
        canvas.drawText(text: mode.label, x: gearX, y: 61.0, size: 19.0, weight: .heavy,
                        color: rgba(255.0, 255.0, 255.0), align: .center, monoDigits: true,
                        glowColor: withAlpha(mode.accent, 0.65))
        if gear == 4 {
            canvas.drawLine(x1: gearX - 13.6, y1: 72.0, x2: gearX + 13.6, y2: 72.0,
                            color: mode.accent, width: 2.8, cap: .round)
        }
    }
    canvas.drawText(text: mode.title, x: x + 24.0, y: y, size: 13.0, weight: .heavy,
                    color: mode.accent, align: .right, monoDigits: true)
}

func vfPath000Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 0)
    path.lineTo(848, 0)
    path.lineTo(848, 480)
    path.lineTo(0, 480)
    path.close()
    return path
}
let vfPath000 = vfPath000Init()
func vfPath001Init() -> DashPath {
    let path = DashPath()
    path.moveTo(491, 166)
    path.lineTo(489.40874421553, 180.0811656167)
    path.lineTo(484.66220368977, 193.92139858566)
    path.lineTo(476.8415930471, 207.28388868355)
    path.lineTo(466.08072510391, 219.94)
    path.lineTo(452.56372129417, 231.67318296146)
    path.lineTo(436.5218613007, 242.2826795544)
    path.lineTo(418.22962579562, 251.58695835062)
    path.lineTo(398, 259.42682056027)
    path.lineTo(376.17911841991, 265.66812396732)
    path.lineTo(353.14034238907, 270.20407814006)
    path.lineTo(329.27787175293, 272.95707164501)
    path.lineTo(305, 273.88)
    path.lineTo(280.72212824707, 272.95707164501)
    path.lineTo(256.85965761093, 270.20407814006)
    path.lineTo(233.82088158009, 265.66812396732)
    path.lineTo(212, 259.42682056027)
    path.lineTo(191.77037420438, 251.58695835062)
    path.lineTo(173.4781386993, 242.2826795544)
    path.lineTo(157.43627870583, 231.67318296146)
    path.lineTo(143.91927489609, 219.94)
    path.lineTo(133.1584069529, 207.28388868355)
    path.lineTo(125.33779631023, 193.92139858566)
    path.lineTo(120.59125578447, 180.0811656167)
    path.lineTo(119, 166)
    path.lineTo(120.59125578447, 151.9188343833)
    path.lineTo(125.33779631023, 138.07860141434)
    path.lineTo(133.1584069529, 124.71611131645)
    path.lineTo(143.91927489609, 112.06)
    path.lineTo(157.43627870583, 100.32681703854)
    path.lineTo(173.4781386993, 89.717320445595)
    path.lineTo(191.77037420438, 80.413041649382)
    path.lineTo(212, 72.573179439735)
    path.lineTo(233.82088158009, 66.331876032682)
    path.lineTo(256.85965761093, 61.795921859935)
    path.lineTo(280.72212824707, 59.042928354993)
    path.lineTo(305, 58.12)
    path.lineTo(329.27787175293, 59.042928354993)
    path.lineTo(353.14034238907, 61.795921859935)
    path.lineTo(376.17911841991, 66.331876032682)
    path.lineTo(398, 72.573179439735)
    path.lineTo(418.22962579562, 80.413041649381)
    path.lineTo(436.5218613007, 89.717320445595)
    path.lineTo(452.56372129417, 100.32681703854)
    path.lineTo(466.08072510391, 112.06)
    path.lineTo(476.8415930471, 124.71611131645)
    path.lineTo(484.66220368977, 138.07860141434)
    path.lineTo(489.40874421553, 151.9188343833)
    path.close()
    return path
}
let vfPath001 = vfPath001Init()
func vfPath002Init() -> DashPath {
    let path = DashPath()
    path.moveTo(455, 166)
    path.lineTo(453.71672920607, 177.35577872314)
    path.lineTo(449.88887394336, 188.51725692392)
    path.lineTo(443.58192987669, 199.29345861576)
    path.lineTo(434.90381056767, 209.5)
    path.lineTo(424.00300104369, 218.96224432376)
    path.lineTo(411.06601717798, 227.51828996323)
    path.lineTo(396.31421435131, 235.02174060534)
    path.lineTo(380, 241.34421012925)
    path.lineTo(362.40251485476, 246.37751932848)
    path.lineTo(343.82285676538, 250.03554688715)
    path.lineTo(324.57892883301, 252.25570293952)
    path.lineTo(305, 253)
    path.lineTo(285.42107116699, 252.25570293952)
    path.lineTo(266.17714323462, 250.03554688715)
    path.lineTo(247.59748514524, 246.37751932848)
    path.lineTo(230, 241.34421012925)
    path.lineTo(213.68578564869, 235.02174060534)
    path.lineTo(198.93398282202, 227.51828996323)
    path.lineTo(185.99699895631, 218.96224432376)
    path.lineTo(175.09618943233, 209.5)
    path.lineTo(166.41807012331, 199.29345861576)
    path.lineTo(160.11112605664, 188.51725692392)
    path.lineTo(156.28327079393, 177.35577872314)
    path.lineTo(155, 166)
    path.lineTo(156.28327079393, 154.64422127686)
    path.lineTo(160.11112605664, 143.48274307608)
    path.lineTo(166.41807012331, 132.70654138424)
    path.lineTo(175.09618943233, 122.5)
    path.lineTo(185.99699895631, 113.03775567624)
    path.lineTo(198.93398282202, 104.48171003677)
    path.lineTo(213.68578564869, 96.978259394663)
    path.lineTo(230, 90.655789870754)
    path.lineTo(247.59748514524, 85.622480671518)
    path.lineTo(266.17714323462, 81.964453112851)
    path.lineTo(285.42107116699, 79.744297060479)
    path.lineTo(305, 79)
    path.lineTo(324.57892883301, 79.744297060479)
    path.lineTo(343.82285676538, 81.964453112851)
    path.lineTo(362.40251485476, 85.622480671518)
    path.lineTo(380, 90.655789870754)
    path.lineTo(396.31421435131, 96.978259394663)
    path.lineTo(411.06601717798, 104.48171003677)
    path.lineTo(424.00300104369, 113.03775567624)
    path.lineTo(434.90381056767, 122.5)
    path.lineTo(443.58192987669, 132.70654138424)
    path.lineTo(449.88887394336, 143.48274307608)
    path.lineTo(453.71672920607, 154.64422127686)
    path.close()
    return path
}
let vfPath002 = vfPath002Init()
func vfPath003Init() -> DashPath {
    let path = DashPath()
    path.moveTo(419, 166)
    path.lineTo(418.02471419661, 174.63039182959)
    path.lineTo(415.11554419695, 183.11311526218)
    path.lineTo(410.32226670629, 191.30302854798)
    path.lineTo(403.72689603143, 199.06)
    path.lineTo(395.4422807932, 206.25130568606)
    path.lineTo(385.61017305527, 212.75390037205)
    path.lineTo(374.39880290699, 218.45652286006)
    path.lineTo(362, 223.26159969823)
    path.lineTo(348.62591128962, 227.08691468965)
    path.lineTo(334.50537114169, 229.86701563423)
    path.lineTo(319.87998591309, 231.55433423404)
    path.lineTo(305, 232.12)
    path.lineTo(290.12001408691, 231.55433423404)
    path.lineTo(275.49462885831, 229.86701563423)
    path.lineTo(261.37408871038, 227.08691468965)
    path.lineTo(248, 223.26159969823)
    path.lineTo(235.60119709301, 218.45652286006)
    path.lineTo(224.38982694473, 212.75390037205)
    path.lineTo(214.5577192068, 206.25130568606)
    path.lineTo(206.27310396857, 199.06)
    path.lineTo(199.67773329371, 191.30302854798)
    path.lineTo(194.88445580305, 183.11311526218)
    path.lineTo(191.97528580339, 174.63039182959)
    path.lineTo(191, 166)
    path.lineTo(191.97528580339, 157.36960817041)
    path.lineTo(194.88445580305, 148.88688473782)
    path.lineTo(199.67773329371, 140.69697145202)
    path.lineTo(206.27310396857, 132.94)
    path.lineTo(214.5577192068, 125.74869431394)
    path.lineTo(224.38982694473, 119.24609962795)
    path.lineTo(235.60119709301, 113.54347713994)
    path.lineTo(248, 108.73840030177)
    path.lineTo(261.37408871038, 104.91308531035)
    path.lineTo(275.49462885831, 102.13298436577)
    path.lineTo(290.12001408691, 100.44566576596)
    path.lineTo(305, 99.88)
    path.lineTo(319.87998591309, 100.44566576596)
    path.lineTo(334.50537114169, 102.13298436577)
    path.lineTo(348.62591128962, 104.91308531035)
    path.lineTo(362, 108.73840030177)
    path.lineTo(374.39880290699, 113.54347713994)
    path.lineTo(385.61017305527, 119.24609962795)
    path.lineTo(395.4422807932, 125.74869431394)
    path.lineTo(403.72689603143, 132.94)
    path.lineTo(410.32226670629, 140.69697145202)
    path.lineTo(415.11554419695, 148.88688473782)
    path.lineTo(418.02471419661, 157.36960817041)
    path.close()
    return path
}
let vfPath003 = vfPath003Init()
func vfPath004Init() -> DashPath {
    let path = DashPath()
    path.moveTo(486, 161)
    path.lineTo(484.45151990866, 178.71893059387)
    path.lineTo(479.83257455832, 196.13468537267)
    path.lineTo(472.22219538454, 212.94927594356)
    path.lineTo(461.75059808498, 228.875)
    path.lineTo(448.59695459271, 243.63936398793)
    path.lineTo(432.98632739477, 256.98974554607)
    path.lineTo(415.18581865058, 268.69771594454)
    path.lineTo(395.5, 278.56294856374)
    path.lineTo(374.26570125808, 286.41664653841)
    path.lineTo(351.84624716356, 292.12443091874)
    path.lineTo(328.62524079183, 295.58863993149)
    path.lineTo(305, 296.75)
    path.lineTo(281.37475920817, 295.58863993149)
    path.lineTo(258.15375283644, 292.12443091874)
    path.lineTo(235.73429874192, 286.41664653841)
    path.lineTo(214.5, 278.56294856374)
    path.lineTo(194.81418134942, 268.69771594454)
    path.lineTo(177.01367260523, 256.98974554607)
    path.lineTo(161.40304540729, 243.63936398793)
    path.lineTo(148.24940191502, 228.875)
    path.lineTo(137.77780461546, 212.94927594356)
    path.lineTo(130.16742544168, 196.13468537267)
    path.lineTo(125.54848009134, 178.71893059387)
    path.lineTo(124, 161)
    path.lineTo(125.54848009134, 143.28106940613)
    path.lineTo(130.16742544168, 125.86531462733)
    path.lineTo(137.77780461546, 109.05072405644)
    path.lineTo(148.24940191502, 93.125)
    path.lineTo(161.40304540729, 78.360636012066)
    path.lineTo(177.01367260523, 65.010254453926)
    path.lineTo(194.81418134942, 53.302284055465)
    path.lineTo(214.5, 43.437051436262)
    path.lineTo(235.73429874192, 35.583353461593)
    path.lineTo(258.15375283644, 29.875569081259)
    path.lineTo(281.37475920817, 26.411360068505)
    path.lineTo(305, 25.25)
    path.lineTo(328.62524079183, 26.411360068505)
    path.lineTo(351.84624716356, 29.875569081259)
    path.lineTo(374.26570125808, 35.583353461593)
    path.lineTo(395.5, 43.437051436262)
    path.lineTo(415.18581865058, 53.302284055465)
    path.lineTo(432.98632739477, 65.010254453926)
    path.lineTo(448.59695459271, 78.360636012066)
    path.lineTo(461.75059808498, 93.125)
    path.lineTo(472.22219538454, 109.05072405644)
    path.lineTo(479.83257455832, 125.86531462733)
    path.lineTo(484.45151990866, 143.28106940613)
    path.close()
    return path
}
let vfPath004 = vfPath004Init()
func vfPath005Init() -> DashPath {
    let path = DashPath()
    path.moveTo(448, 161)
    path.lineTo(446.77661517645, 174.9989341156)
    path.lineTo(443.12739315934, 188.75834258725)
    path.lineTo(437.11477314911, 202.04279812116)
    path.lineTo(428.84163274117, 214.625)
    path.lineTo(418.44952766165, 226.28966326119)
    path.lineTo(406.11626970968, 236.83720228226)
    path.lineTo(392.05288434825, 246.08714574623)
    path.lineTo(376.5, 253.88122455588)
    path.lineTo(359.72373082821, 260.08607986184)
    path.lineTo(342.01112344966, 264.5955448695)
    path.lineTo(323.66524548747, 267.33246138234)
    path.lineTo(305, 268.25)
    path.lineTo(286.33475451253, 267.33246138234)
    path.lineTo(267.98887655034, 264.5955448695)
    path.lineTo(250.27626917179, 260.08607986184)
    path.lineTo(233.5, 253.88122455588)
    path.lineTo(217.94711565175, 246.08714574623)
    path.lineTo(203.88373029032, 236.83720228226)
    path.lineTo(191.55047233835, 226.28966326119)
    path.lineTo(181.15836725883, 214.625)
    path.lineTo(172.88522685089, 202.04279812116)
    path.lineTo(166.87260684066, 188.75834258725)
    path.lineTo(163.22338482355, 174.9989341156)
    path.lineTo(162, 161)
    path.lineTo(163.22338482355, 147.0010658844)
    path.lineTo(166.87260684066, 133.24165741275)
    path.lineTo(172.88522685089, 119.95720187884)
    path.lineTo(181.15836725883, 107.375)
    path.lineTo(191.55047233835, 95.710336738815)
    path.lineTo(203.88373029032, 85.162797717743)
    path.lineTo(217.94711565175, 75.912854253765)
    path.lineTo(233.5, 68.118775444119)
    path.lineTo(250.27626917179, 61.913920138164)
    path.lineTo(267.98887655034, 57.404455130497)
    path.lineTo(286.33475451253, 54.667538617659)
    path.lineTo(305, 53.75)
    path.lineTo(323.66524548747, 54.667538617659)
    path.lineTo(342.01112344966, 57.404455130497)
    path.lineTo(359.72373082821, 61.913920138164)
    path.lineTo(376.5, 68.118775444119)
    path.lineTo(392.05288434825, 75.912854253765)
    path.lineTo(406.11626970968, 85.162797717743)
    path.lineTo(418.44952766165, 95.710336738815)
    path.lineTo(428.84163274117, 107.375)
    path.lineTo(437.11477314911, 119.95720187884)
    path.lineTo(443.12739315934, 133.24165741275)
    path.lineTo(446.77661517645, 147.0010658844)
    path.close()
    return path
}
let vfPath005 = vfPath005Init()
func vfPath006Init() -> DashPath {
    let path = DashPath()
    path.moveTo(410, 161)
    path.lineTo(409.10171044425, 171.27893763733)
    path.lineTo(406.42221176035, 181.38199980182)
    path.lineTo(402.00735091369, 191.13632029875)
    path.lineTo(395.93266739737, 200.375)
    path.lineTo(388.30210073058, 208.93996253444)
    path.lineTo(379.24621202459, 216.68465901844)
    path.lineTo(368.91995004592, 223.47657554793)
    path.lineTo(357.5, 229.19950054802)
    path.lineTo(345.18176039833, 233.75551318526)
    path.lineTo(332.17599973576, 237.06665882026)
    path.lineTo(318.70525018311, 239.07628283319)
    path.lineTo(305, 239.75)
    path.lineTo(291.29474981689, 239.07628283319)
    path.lineTo(277.82400026424, 237.06665882026)
    path.lineTo(264.81823960167, 233.75551318526)
    path.lineTo(252.5, 229.19950054802)
    path.lineTo(241.08004995408, 223.47657554793)
    path.lineTo(230.75378797541, 216.68465901844)
    path.lineTo(221.69789926942, 208.93996253444)
    path.lineTo(214.06733260263, 200.375)
    path.lineTo(207.99264908631, 191.13632029875)
    path.lineTo(203.57778823965, 181.38199980182)
    path.lineTo(200.89828955575, 171.27893763733)
    path.lineTo(200, 161)
    path.lineTo(200.89828955575, 150.72106236267)
    path.lineTo(203.57778823965, 140.61800019818)
    path.lineTo(207.99264908631, 130.86367970125)
    path.lineTo(214.06733260263, 121.625)
    path.lineTo(221.69789926942, 113.06003746556)
    path.lineTo(230.75378797541, 105.31534098156)
    path.lineTo(241.08004995408, 98.523424452065)
    path.lineTo(252.5, 92.800499451975)
    path.lineTo(264.81823960167, 88.244486814736)
    path.lineTo(277.82400026424, 84.933341179736)
    path.lineTo(291.29474981689, 82.923717166812)
    path.lineTo(305, 82.25)
    path.lineTo(318.70525018311, 82.923717166812)
    path.lineTo(332.17599973576, 84.933341179736)
    path.lineTo(345.18176039833, 88.244486814736)
    path.lineTo(357.5, 92.800499451975)
    path.lineTo(368.91995004592, 98.523424452065)
    path.lineTo(379.24621202459, 105.31534098156)
    path.lineTo(388.30210073058, 113.06003746556)
    path.lineTo(395.93266739737, 121.625)
    path.lineTo(402.00735091369, 130.86367970125)
    path.lineTo(406.42221176035, 140.61800019818)
    path.lineTo(409.10171044425, 150.72106236267)
    path.close()
    return path
}
let vfPath006 = vfPath006Init()
func vfPath007Init() -> DashPath {
    let path = DashPath()
    path.moveTo(377, 161)
    path.lineTo(376.38403001891, 168.04841437988)
    path.lineTo(374.54665949281, 174.97622843554)
    path.lineTo(371.51932634081, 181.66490534771)
    path.lineTo(367.35382907248, 188)
    path.lineTo(362.12144050097, 193.87311716647)
    path.lineTo(355.91168824543, 199.18376618407)
    path.lineTo(348.83082288863, 203.84108037573)
    path.lineTo(341, 207.76537180436)
    path.lineTo(332.55320713029, 210.88949475561)
    path.lineTo(323.63497124738, 213.15999461961)
    path.lineTo(314.39788583984, 214.53802251419)
    path.lineTo(305, 215)
    path.lineTo(295.60211416016, 214.53802251419)
    path.lineTo(286.36502875262, 213.15999461961)
    path.lineTo(277.44679286971, 210.88949475561)
    path.lineTo(269, 207.76537180436)
    path.lineTo(261.16917711137, 203.84108037573)
    path.lineTo(254.08831175457, 199.18376618407)
    path.lineTo(247.87855949903, 193.87311716647)
    path.lineTo(242.64617092752, 188)
    path.lineTo(238.48067365919, 181.66490534771)
    path.lineTo(235.45334050719, 174.97622843554)
    path.lineTo(233.61596998109, 168.04841437988)
    path.lineTo(233, 161)
    path.lineTo(233.61596998109, 153.95158562012)
    path.lineTo(235.45334050719, 147.02377156446)
    path.lineTo(238.48067365919, 140.33509465229)
    path.lineTo(242.64617092752, 134)
    path.lineTo(247.87855949903, 128.12688283353)
    path.lineTo(254.08831175457, 122.81623381593)
    path.lineTo(261.16917711137, 118.15891962427)
    path.lineTo(269, 114.23462819564)
    path.lineTo(277.44679286971, 111.11050524439)
    path.lineTo(286.36502875262, 108.84000538039)
    path.lineTo(295.60211416016, 107.46197748581)
    path.lineTo(305, 107)
    path.lineTo(314.39788583984, 107.46197748581)
    path.lineTo(323.63497124738, 108.84000538039)
    path.lineTo(332.55320713029, 111.11050524439)
    path.lineTo(341, 114.23462819564)
    path.lineTo(348.83082288863, 118.15891962427)
    path.lineTo(355.91168824543, 122.81623381593)
    path.lineTo(362.12144050097, 128.12688283353)
    path.lineTo(367.35382907248, 134)
    path.lineTo(371.51932634081, 140.33509465229)
    path.lineTo(374.54665949281, 147.02377156446)
    path.lineTo(376.38403001891, 153.95158562012)
    path.close()
    return path
}
let vfPath007 = vfPath007Init()
func vfPath008Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 346.53658704123)
    path.lineTo(17.65, 344.69548507389)
    path.lineTo(35.3, 342.51120116605)
    path.lineTo(52.95, 340.01676421255)
    path.lineTo(70.6, 337.24989298042)
    path.lineTo(88.25, 334.25242575757)
    path.lineTo(105.9, 331.06968770955)
    path.lineTo(123.55, 327.7498055107)
    path.lineTo(141.2, 324.3429796133)
    path.lineTo(158.85, 320.90072515875)
    path.lineTo(176.5, 317.47509300911)
    path.lineTo(194.15, 314.11788267802)
    path.lineTo(211.8, 310.87985906223)
    path.lineTo(229.45, 307.8099848177)
    path.lineTo(247.1, 304.95467998776)
    path.lineTo(264.75, 302.35712007842)
    path.lineTo(282.4, 300.05658319488)
    path.lineTo(300.05, 298.08785611122)
    path.lineTo(317.7, 296.48070825421)
    path.lineTo(335.35, 295.2594415552)
    path.lineTo(353, 294.44252297686)
    path.lineTo(370.65, 294.04230527138)
    path.lineTo(388.3, 294.0648401926)
    path.lineTo(405.95, 294.50978698649)
    path.lineTo(423.6, 295.37041754374)
    path.lineTo(441.25, 296.63371813657)
    path.lineTo(458.9, 298.2805862013)
    path.lineTo(476.55, 300.28611919118)
    path.lineTo(494.2, 302.61999113163)
    path.lineTo(511.85, 305.24691118402)
    path.lineTo(529.5, 308.12715728389)
    path.lineTo(547.15, 311.21717678443)
    path.lineTo(564.8, 314.47024502277)
    path.lineTo(582.45, 317.83717185089)
    path.lineTo(600.1, 321.26704544738)
    path.lineTo(617.75, 324.70800216304)
    path.lineTo(635.4, 328.1080107591)
    path.lineTo(653.05, 331.41565917964)
    path.lineTo(670.7, 334.58093196125)
    path.lineTo(688.35, 337.55596652455)
    path.lineTo(706, 340.29577691172)
    path.lineTo(723.65, 342.75893402609)
    path.lineTo(741.3, 344.9081920879)
    path.lineTo(758.95, 346.71105183354)
    path.lineTo(776.6, 348.14025194192)
    path.lineTo(794.25, 349.17418125712)
    path.lineTo(811.9, 349.79720557402)
    path.lineTo(829.55, 349.99990404557)
    path.lineTo(847.2, 349.77921163681)
    path.lineTo(847.2, 383)
    path.lineTo(0, 383)
    path.close()
    return path
}
let vfPath008 = vfPath008Init()
func vfPath009Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 346.53658704123)
    path.lineTo(17.65, 344.69548507389)
    path.lineTo(35.3, 342.51120116605)
    path.lineTo(52.95, 340.01676421255)
    path.lineTo(70.6, 337.24989298042)
    path.lineTo(88.25, 334.25242575757)
    path.lineTo(105.9, 331.06968770955)
    path.lineTo(123.55, 327.7498055107)
    path.lineTo(141.2, 324.3429796133)
    path.lineTo(158.85, 320.90072515875)
    path.lineTo(176.5, 317.47509300911)
    path.lineTo(194.15, 314.11788267802)
    path.lineTo(211.8, 310.87985906223)
    path.lineTo(229.45, 307.8099848177)
    path.lineTo(247.1, 304.95467998776)
    path.lineTo(264.75, 302.35712007842)
    path.lineTo(282.4, 300.05658319488)
    path.lineTo(300.05, 298.08785611122)
    path.lineTo(317.7, 296.48070825421)
    path.lineTo(335.35, 295.2594415552)
    path.lineTo(353, 294.44252297686)
    path.lineTo(370.65, 294.04230527138)
    path.lineTo(388.3, 294.0648401926)
    path.lineTo(405.95, 294.50978698649)
    path.lineTo(423.6, 295.37041754374)
    path.lineTo(441.25, 296.63371813657)
    path.lineTo(458.9, 298.2805862013)
    path.lineTo(476.55, 300.28611919118)
    path.lineTo(494.2, 302.61999113163)
    path.lineTo(511.85, 305.24691118402)
    path.lineTo(529.5, 308.12715728389)
    path.lineTo(547.15, 311.21717678443)
    path.lineTo(564.8, 314.47024502277)
    path.lineTo(582.45, 317.83717185089)
    path.lineTo(600.1, 321.26704544738)
    path.lineTo(617.75, 324.70800216304)
    path.lineTo(635.4, 328.1080107591)
    path.lineTo(653.05, 331.41565917964)
    path.lineTo(670.7, 334.58093196125)
    path.lineTo(688.35, 337.55596652455)
    path.lineTo(706, 340.29577691172)
    path.lineTo(723.65, 342.75893402609)
    path.lineTo(741.3, 344.9081920879)
    path.lineTo(758.95, 346.71105183354)
    path.lineTo(776.6, 348.14025194192)
    path.lineTo(794.25, 349.17418125712)
    path.lineTo(811.9, 349.79720557402)
    path.lineTo(829.55, 349.99990404557)
    path.lineTo(847.2, 349.77921163681)
    return path
}
let vfPath009 = vfPath009Init()
func vfPath010Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 345.89721356075)
    path.lineTo(17.65, 344.77940165201)
    path.lineTo(35.3, 343.45322927939)
    path.lineTo(52.95, 341.93874970047)
    path.lineTo(70.6, 340.25886359526)
    path.lineTo(88.25, 338.43897278138)
    path.lineTo(105.9, 336.50659610937)
    path.lineTo(123.55, 334.49095334578)
    path.lineTo(141.2, 332.42252333665)
    path.lineTo(158.85, 330.3325831321)
    path.lineTo(176.5, 328.25273504124)
    path.lineTo(194.15, 326.2144287688)
    path.lineTo(211.8, 324.24848585921)
    path.lineTo(229.45, 322.38463363932)
    path.lineTo(247.1, 320.65105570685)
    path.lineTo(264.75, 319.0739657619)
    path.lineTo(282.4, 317.67721122546)
    path.lineTo(300.05, 316.48191263895)
    path.lineTo(317.7, 315.5061442972)
    path.lineTo(335.35, 314.76466094423)
    path.lineTo(353, 314.26867466452)
    path.lineTo(370.65, 314.02568534334)
    path.lineTo(388.3, 314.03936725979)
    path.lineTo(405.95, 314.30951352751)
    path.lineTo(423.6, 314.83203922298)
    path.lineTo(441.25, 315.59904315434)
    path.lineTo(458.9, 316.5989273365)
    path.lineTo(476.55, 317.81657236607)
    path.lineTo(494.2, 319.2335660442)
    path.lineTo(511.85, 320.8284817903)
    path.lineTo(529.5, 322.57720263665)
    path.lineTo(547.15, 324.45328590483)
    path.lineTo(564.8, 326.42836304954)
    path.lineTo(582.45, 328.47256862375)
    path.lineTo(600.1, 330.55499187877)
    path.lineTo(617.75, 332.64414417042)
    path.lineTo(635.4, 334.70843510374)
    path.lineTo(653.05, 336.71665021621)
    path.lineTo(670.7, 338.63842297647)
    path.lineTo(688.35, 340.44469396133)
    path.lineTo(706, 342.10815026783)
    path.lineTo(723.65, 343.60363851584)
    path.lineTo(741.3, 344.90854519623)
    path.lineTo(758.95, 346.00313861322)
    path.lineTo(776.6, 346.87086725045)
    path.lineTo(794.25, 347.49861004897)
    path.lineTo(811.9, 347.8768748128)
    path.lineTo(829.55, 347.99994174195)
    path.lineTo(847.2, 347.86594992235)
    path.lineTo(847.2, 383)
    path.lineTo(0, 383)
    path.close()
    return path
}
let vfPath010 = vfPath010Init()
func vfPath011Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 345.89721356075)
    path.lineTo(17.65, 344.77940165201)
    path.lineTo(35.3, 343.45322927939)
    path.lineTo(52.95, 341.93874970047)
    path.lineTo(70.6, 340.25886359526)
    path.lineTo(88.25, 338.43897278138)
    path.lineTo(105.9, 336.50659610937)
    path.lineTo(123.55, 334.49095334578)
    path.lineTo(141.2, 332.42252333665)
    path.lineTo(158.85, 330.3325831321)
    path.lineTo(176.5, 328.25273504124)
    path.lineTo(194.15, 326.2144287688)
    path.lineTo(211.8, 324.24848585921)
    path.lineTo(229.45, 322.38463363932)
    path.lineTo(247.1, 320.65105570685)
    path.lineTo(264.75, 319.0739657619)
    path.lineTo(282.4, 317.67721122546)
    path.lineTo(300.05, 316.48191263895)
    path.lineTo(317.7, 315.5061442972)
    path.lineTo(335.35, 314.76466094423)
    path.lineTo(353, 314.26867466452)
    path.lineTo(370.65, 314.02568534334)
    path.lineTo(388.3, 314.03936725979)
    path.lineTo(405.95, 314.30951352751)
    path.lineTo(423.6, 314.83203922298)
    path.lineTo(441.25, 315.59904315434)
    path.lineTo(458.9, 316.5989273365)
    path.lineTo(476.55, 317.81657236607)
    path.lineTo(494.2, 319.2335660442)
    path.lineTo(511.85, 320.8284817903)
    path.lineTo(529.5, 322.57720263665)
    path.lineTo(547.15, 324.45328590483)
    path.lineTo(564.8, 326.42836304954)
    path.lineTo(582.45, 328.47256862375)
    path.lineTo(600.1, 330.55499187877)
    path.lineTo(617.75, 332.64414417042)
    path.lineTo(635.4, 334.70843510374)
    path.lineTo(653.05, 336.71665021621)
    path.lineTo(670.7, 338.63842297647)
    path.lineTo(688.35, 340.44469396133)
    path.lineTo(706, 342.10815026783)
    path.lineTo(723.65, 343.60363851584)
    path.lineTo(741.3, 344.90854519623)
    path.lineTo(758.95, 346.00313861322)
    path.lineTo(776.6, 346.87086725045)
    path.lineTo(794.25, 347.49861004897)
    path.lineTo(811.9, 347.8768748128)
    path.lineTo(829.55, 347.99994174195)
    path.lineTo(847.2, 347.86594992235)
    return path
}
let vfPath011 = vfPath011Init()
func vfPath012Init() -> DashPath {
    let path = DashPath()
    path.moveTo(23.2, 352.25)
    path.lineTo(45.311428571429, 352.25)
    path.lineTo(42.111428571429, 361.75)
    path.lineTo(20, 361.75)
    path.close()
    return path
}
let vfPath012 = vfPath012Init()
func vfPath013Init() -> DashPath {
    let path = DashPath()
    path.moveTo(47.911428571429, 352.25)
    path.lineTo(70.022857142857, 352.25)
    path.lineTo(66.822857142857, 361.75)
    path.lineTo(44.711428571429, 361.75)
    path.close()
    return path
}
let vfPath013 = vfPath013Init()
func vfPath014Init() -> DashPath {
    let path = DashPath()
    path.moveTo(72.622857142857, 352.25)
    path.lineTo(94.734285714286, 352.25)
    path.lineTo(91.534285714286, 361.75)
    path.lineTo(69.422857142857, 361.75)
    path.close()
    return path
}
let vfPath014 = vfPath014Init()
func vfPath015Init() -> DashPath {
    let path = DashPath()
    path.moveTo(97.334285714286, 352.25)
    path.lineTo(119.44571428571, 352.25)
    path.lineTo(116.24571428571, 361.75)
    path.lineTo(94.134285714286, 361.75)
    path.close()
    return path
}
let vfPath015 = vfPath015Init()
func vfPath016Init() -> DashPath {
    let path = DashPath()
    path.moveTo(122.04571428571, 352.25)
    path.lineTo(144.15714285714, 352.25)
    path.lineTo(140.95714285714, 361.75)
    path.lineTo(118.84571428571, 361.75)
    path.close()
    return path
}
let vfPath016 = vfPath016Init()
func vfPath017Init() -> DashPath {
    let path = DashPath()
    path.moveTo(146.75714285714, 352.25)
    path.lineTo(168.86857142857, 352.25)
    path.lineTo(165.66857142857, 361.75)
    path.lineTo(143.55714285714, 361.75)
    path.close()
    return path
}
let vfPath017 = vfPath017Init()
func vfPath018Init() -> DashPath {
    let path = DashPath()
    path.moveTo(171.46857142857, 352.25)
    path.lineTo(193.58, 352.25)
    path.lineTo(190.38, 361.75)
    path.lineTo(168.26857142857, 361.75)
    path.close()
    return path
}
let vfPath018 = vfPath018Init()
func vfPath019Init() -> DashPath {
    let path = DashPath()
    path.moveTo(206.18, 352.25)
    path.lineTo(229.66416666667, 352.25)
    path.lineTo(226.46416666667, 361.75)
    path.lineTo(202.98, 361.75)
    path.close()
    return path
}
let vfPath019 = vfPath019Init()
func vfPath020Init() -> DashPath {
    let path = DashPath()
    path.moveTo(232.26416666667, 352.25)
    path.lineTo(255.74833333333, 352.25)
    path.lineTo(252.54833333333, 361.75)
    path.lineTo(229.06416666667, 361.75)
    path.close()
    return path
}
let vfPath020 = vfPath020Init()
func vfPath021Init() -> DashPath {
    let path = DashPath()
    path.moveTo(258.34833333333, 352.25)
    path.lineTo(281.8325, 352.25)
    path.lineTo(278.6325, 361.75)
    path.lineTo(255.14833333333, 361.75)
    path.close()
    return path
}
let vfPath021 = vfPath021Init()
func vfPath022Init() -> DashPath {
    let path = DashPath()
    path.moveTo(284.4325, 352.25)
    path.lineTo(307.91666666667, 352.25)
    path.lineTo(304.71666666667, 361.75)
    path.lineTo(281.2325, 361.75)
    path.close()
    return path
}
let vfPath022 = vfPath022Init()
func vfPath023Init() -> DashPath {
    let path = DashPath()
    path.moveTo(310.51666666667, 352.25)
    path.lineTo(334.00083333333, 352.25)
    path.lineTo(330.80083333333, 361.75)
    path.lineTo(307.31666666667, 361.75)
    path.close()
    return path
}
let vfPath023 = vfPath023Init()
func vfPath024Init() -> DashPath {
    let path = DashPath()
    path.moveTo(336.60083333333, 352.25)
    path.lineTo(360.085, 352.25)
    path.lineTo(356.885, 361.75)
    path.lineTo(333.40083333333, 361.75)
    path.close()
    return path
}
let vfPath024 = vfPath024Init()
func vfPath025Init() -> DashPath {
    let path = DashPath()
    path.moveTo(362.685, 352.25)
    path.lineTo(386.16916666667, 352.25)
    path.lineTo(382.96916666667, 361.75)
    path.lineTo(359.485, 361.75)
    path.close()
    return path
}
let vfPath025 = vfPath025Init()
func vfPath026Init() -> DashPath {
    let path = DashPath()
    path.moveTo(388.76916666667, 352.25)
    path.lineTo(412.25333333333, 352.25)
    path.lineTo(409.05333333333, 361.75)
    path.lineTo(385.56916666667, 361.75)
    path.close()
    return path
}
let vfPath026 = vfPath026Init()
func vfPath027Init() -> DashPath {
    let path = DashPath()
    path.moveTo(414.85333333333, 352.25)
    path.lineTo(438.3375, 352.25)
    path.lineTo(435.1375, 361.75)
    path.lineTo(411.65333333333, 361.75)
    path.close()
    return path
}
let vfPath027 = vfPath027Init()
func vfPath028Init() -> DashPath {
    let path = DashPath()
    path.moveTo(440.9375, 352.25)
    path.lineTo(464.42166666667, 352.25)
    path.lineTo(461.22166666667, 361.75)
    path.lineTo(437.7375, 361.75)
    path.close()
    return path
}
let vfPath028 = vfPath028Init()
func vfPath029Init() -> DashPath {
    let path = DashPath()
    path.moveTo(467.02166666667, 352.25)
    path.lineTo(490.50583333333, 352.25)
    path.lineTo(487.30583333333, 361.75)
    path.lineTo(463.82166666667, 361.75)
    path.close()
    return path
}
let vfPath029 = vfPath029Init()
func vfPath030Init() -> DashPath {
    let path = DashPath()
    path.moveTo(493.10583333333, 352.25)
    path.lineTo(516.59, 352.25)
    path.lineTo(513.39, 361.75)
    path.lineTo(489.90583333333, 361.75)
    path.close()
    return path
}
let vfPath030 = vfPath030Init()
func vfPath031Init() -> DashPath {
    let path = DashPath()
    path.moveTo(519.19, 352.25)
    path.lineTo(542.67416666667, 352.25)
    path.lineTo(539.47416666667, 361.75)
    path.lineTo(515.99, 361.75)
    path.close()
    return path
}
let vfPath031 = vfPath031Init()
func vfPath032Init() -> DashPath {
    let path = DashPath()
    path.moveTo(545.27416666667, 352.25)
    path.lineTo(568.75833333333, 352.25)
    path.lineTo(565.55833333333, 361.75)
    path.lineTo(542.07416666667, 361.75)
    path.close()
    return path
}
let vfPath032 = vfPath032Init()
func vfPath033Init() -> DashPath {
    let path = DashPath()
    path.moveTo(571.35833333333, 352.25)
    path.lineTo(594.8425, 352.25)
    path.lineTo(591.6425, 361.75)
    path.lineTo(568.15833333333, 361.75)
    path.close()
    return path
}
let vfPath033 = vfPath033Init()
func vfPath034Init() -> DashPath {
    let path = DashPath()
    path.moveTo(597.4425, 352.25)
    path.lineTo(620.92666666667, 352.25)
    path.lineTo(617.72666666667, 361.75)
    path.lineTo(594.2425, 361.75)
    path.close()
    return path
}
let vfPath034 = vfPath034Init()
func vfPath035Init() -> DashPath {
    let path = DashPath()
    path.moveTo(623.52666666667, 352.25)
    path.lineTo(647.01083333333, 352.25)
    path.lineTo(643.81083333333, 361.75)
    path.lineTo(620.32666666667, 361.75)
    path.close()
    return path
}
let vfPath035 = vfPath035Init()
func vfPath036Init() -> DashPath {
    let path = DashPath()
    path.moveTo(649.61083333333, 352.25)
    path.lineTo(673.095, 352.25)
    path.lineTo(669.895, 361.75)
    path.lineTo(646.41083333333, 361.75)
    path.close()
    return path
}
let vfPath036 = vfPath036Init()
func vfPath037Init() -> DashPath {
    let path = DashPath()
    path.moveTo(675.695, 352.25)
    path.lineTo(699.17916666667, 352.25)
    path.lineTo(695.97916666667, 361.75)
    path.lineTo(672.495, 361.75)
    path.close()
    return path
}
let vfPath037 = vfPath037Init()
func vfPath038Init() -> DashPath {
    let path = DashPath()
    path.moveTo(701.77916666667, 352.25)
    path.lineTo(725.26333333333, 352.25)
    path.lineTo(722.06333333333, 361.75)
    path.lineTo(698.57916666667, 361.75)
    path.close()
    return path
}
let vfPath038 = vfPath038Init()
func vfPath039Init() -> DashPath {
    let path = DashPath()
    path.moveTo(727.86333333333, 352.25)
    path.lineTo(751.3475, 352.25)
    path.lineTo(748.1475, 361.75)
    path.lineTo(724.66333333333, 361.75)
    path.close()
    return path
}
let vfPath039 = vfPath039Init()
func vfPath040Init() -> DashPath {
    let path = DashPath()
    path.moveTo(753.9475, 352.25)
    path.lineTo(777.43166666667, 352.25)
    path.lineTo(774.23166666667, 361.75)
    path.lineTo(750.7475, 361.75)
    path.close()
    return path
}
let vfPath040 = vfPath040Init()
func vfPath041Init() -> DashPath {
    let path = DashPath()
    path.moveTo(780.03166666667, 352.25)
    path.lineTo(803.51583333333, 352.25)
    path.lineTo(800.31583333333, 361.75)
    path.lineTo(776.83166666667, 361.75)
    path.close()
    return path
}
let vfPath041 = vfPath041Init()
func vfPath042Init() -> DashPath {
    let path = DashPath()
    path.moveTo(806.11583333333, 352.25)
    path.lineTo(829.6, 352.25)
    path.lineTo(826.4, 361.75)
    path.lineTo(802.91583333333, 361.75)
    path.close()
    return path
}
let vfPath042 = vfPath042Init()
func vfPath043Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 0)
    path.lineTo(34, 0)
    path.lineTo(34, 480)
    path.lineTo(0, 480)
    path.close()
    return path
}
let vfPath043 = vfPath043Init()
func vfPath044Init() -> DashPath {
    let path = DashPath()
    path.moveTo(814, 0)
    path.lineTo(848, 0)
    path.lineTo(848, 480)
    path.lineTo(814, 480)
    path.close()
    return path
}
let vfPath044 = vfPath044Init()
func vfScene0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.save()
    canvas.clipPath(path: vfPath000)
    canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480), x1: 44, y1: 75, x2: 825, y2: 443, colors: [vfPaint(ctx, rgba(20, 17, 23, 1), rgba(20, 17, 23, 1), rgba(20, 17, 23, 1)), vfPaint(ctx, rgba(13, 10, 16, 1), rgba(13, 10, 16, 1), rgba(13, 10, 16, 1)), vfPaint(ctx, rgba(39, 24, 19, 1), rgba(39, 24, 19, 1), rgba(39, 24, 19, 1))], locations: [0, 0.5, 1])
    canvas.restore()
    canvas.save()
    canvas.clipPath(path: vfPath000)
    canvas.translate(dx: 305, dy: 161)
    canvas.scale(sx: 483, sy: 349)
    canvas.drawRadialGradient(cx: 0.0, cy: 0.0, radius: 1.0, colors: [vfPaint(ctx, rgba(159, 55, 28, 0.62), rgba(32, 115, 98, 0.58), rgba(230, 74, 31, 0.74)), vfPaint(ctx, rgba(45, 23, 20, 0), rgba(45, 23, 20, 0), rgba(45, 23, 20, 0))], locations: [0, 1])
    canvas.restore()
    canvas.save()
    canvas.clipPath(path: vfPath043)
    canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480), x1: 0, y1: 240, x2: 34, y2: 240, colors: [vfPaint(ctx, rgba(255, 72, 42, 0.19), rgba(255, 72, 42, 0.19), rgba(255, 72, 42, 0.19)), vfPaint(ctx, rgba(255, 72, 42, 0), rgba(255, 72, 42, 0), rgba(255, 72, 42, 0))], locations: [0, 1])
    canvas.restore()
    canvas.fillRect(rect: DashRect(x: 0, y: 0, width: 2, height: 480), color: rgba(255, 72, 42, 0.36))
    canvas.save()
    canvas.clipPath(path: vfPath044)
    canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480), x1: 848, y1: 240, x2: 814, y2: 240, colors: [vfPaint(ctx, rgba(255, 152, 36, 0.19), rgba(255, 152, 36, 0.19), rgba(255, 152, 36, 0.19)), vfPaint(ctx, rgba(255, 152, 36, 0), rgba(255, 152, 36, 0), rgba(255, 152, 36, 0))], locations: [0, 1])
    canvas.restore()
    canvas.fillRect(rect: DashRect(x: 846, y: 0, width: 2, height: 480), color: rgba(255, 152, 36, 0.36))
    drawGearshiftCurtain(canvas: canvas, ctx: ctx)
}
func vfForeground0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath001, color: vfGearInk(ctx, 0, rgba(87, 172, 234, 0), rgba(87, 172, 234, 0.023)))
    canvas.fillPath(path: vfPath001, color: vfGearInk(ctx, 0.066666666666667, rgba(90, 231, 173, 0), rgba(90, 231, 173, 0.023)))
    canvas.fillPath(path: vfPath001, color: vfGearInk(ctx, 0.13333333333333, rgba(84, 185, 255, 0), rgba(84, 185, 255, 0.023)))
    canvas.fillPath(path: vfPath001, color: vfGearInk(ctx, 0.2, rgba(253, 74, 41, 0), rgba(253, 74, 41, 0.023)))
    canvas.fillPath(path: vfPath001, color: vfGearInk(ctx, 0.33333333333333, rgba(246, 150, 47, 0), rgba(246, 150, 47, 0.023)))
    canvas.fillPath(path: vfPath001, color: vfGearInk(ctx, 0.4, rgba(202, 121, 255, 0), rgba(202, 121, 255, 0.023)))
    canvas.fillPath(path: vfPath002, color: vfGearInk(ctx, 0, rgba(87, 172, 234, 0), rgba(87, 172, 234, 0.034)))
    canvas.fillPath(path: vfPath002, color: vfGearInk(ctx, 0.066666666666667, rgba(90, 231, 173, 0), rgba(90, 231, 173, 0.034)))
    canvas.fillPath(path: vfPath002, color: vfGearInk(ctx, 0.13333333333333, rgba(84, 185, 255, 0), rgba(84, 185, 255, 0.034)))
    canvas.fillPath(path: vfPath002, color: vfGearInk(ctx, 0.2, rgba(253, 74, 41, 0), rgba(253, 74, 41, 0.034)))
    canvas.fillPath(path: vfPath002, color: vfGearInk(ctx, 0.33333333333333, rgba(246, 150, 47, 0), rgba(246, 150, 47, 0.034)))
    canvas.fillPath(path: vfPath002, color: vfGearInk(ctx, 0.4, rgba(202, 121, 255, 0), rgba(202, 121, 255, 0.034)))
}
func vfForeground1(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath003, color: vfGearInk(ctx, 0, rgba(87, 172, 234, 0), rgba(87, 172, 234, 0.047)))
    canvas.fillPath(path: vfPath003, color: vfGearInk(ctx, 0.066666666666667, rgba(90, 231, 173, 0), rgba(90, 231, 173, 0.047)))
    canvas.fillPath(path: vfPath003, color: vfGearInk(ctx, 0.13333333333333, rgba(84, 185, 255, 0), rgba(84, 185, 255, 0.047)))
    canvas.fillPath(path: vfPath003, color: vfGearInk(ctx, 0.2, rgba(253, 74, 41, 0), rgba(253, 74, 41, 0.047)))
    canvas.fillPath(path: vfPath003, color: vfGearInk(ctx, 0.33333333333333, rgba(246, 150, 47, 0), rgba(246, 150, 47, 0.047)))
    canvas.fillPath(path: vfPath003, color: vfGearInk(ctx, 0.4, rgba(202, 121, 255, 0), rgba(202, 121, 255, 0.047)))
    canvas.fillPath(path: vfPath004, color: mixColor(rgba(255, 83, 52, 0), rgba(255, 184, 86, 0.04), ctx.fx.gearShiftElapsedSec < 0.2 ? 0.65 : 0.0))
    canvas.fillPath(path: vfPath005, color: mixColor(rgba(255, 83, 52, 0), rgba(255, 184, 86, 0.045), ctx.fx.gearShiftElapsedSec < 0.2 ? 0.65 : 0.0))
    canvas.fillPath(path: vfPath006, color: mixColor(rgba(255, 83, 52, 0), rgba(255, 184, 86, 0.052), ctx.fx.gearShiftElapsedSec < 0.2 ? 0.65 : 0.0))
    canvas.fillPath(path: vfPath007, color: mixColor(rgba(255, 83, 52, 0), rgba(255, 184, 86, 0.048), ctx.fx.gearShiftElapsedSec < 0.2 ? 0.65 : 0.0))
    canvas.drawLine(x1: 193.6, y1: 72, x2: 422.4, y2: 72, color: rgba(164, 186, 212, 0.12), width: 1.4)
    vfDrawText(canvas, "A", 208, 63, 12, 0, 0.65, 0, rgba(173, 155, 150, 0.38), DashTextAlign.center, 0)
}
func vfForeground2(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 194.4, y1: 72, x2: 221.6, y2: 72, color: vfGearInk(ctx, 0, rgba(87, 172, 234, 0), rgba(87, 172, 234, 1)), width: 2.8)
    vfDrawText(canvas, "E", 248, 63, 12, 0, 0.65, 0, rgba(173, 155, 150, 0.38), DashTextAlign.center, 0)
    canvas.drawLine(x1: 234.4, y1: 72, x2: 261.6, y2: 72, color: vfGearInk(ctx, 0.066666666666667, rgba(90, 231, 173, 0), rgba(90, 231, 173, 1)), width: 2.8)
    vfDrawText(canvas, "D", 288, 63, 12, 0, 0.65, 0, rgba(173, 155, 150, 0.38), DashTextAlign.center, 0)
    canvas.drawLine(x1: 274.4, y1: 72, x2: 301.6, y2: 72, color: vfGearInk(ctx, 0.13333333333333, rgba(84, 185, 255, 0), rgba(84, 185, 255, 1)), width: 2.8)
    vfDrawText(canvas, "S", 328, 63, 12, 0, 0.65, 0, rgba(173, 155, 150, 0.38), DashTextAlign.center, 0)
    canvas.drawLine(x1: 314.4, y1: 72, x2: 341.6, y2: 72, color: vfGearInk(ctx, 0.2, rgba(253, 74, 41, 0), rgba(253, 74, 41, 1)), width: 2.8)
    vfDrawText(canvas, "X1", 368, 63, 12, 0, 0.65, 0, rgba(173, 155, 150, 0.38), DashTextAlign.center, 0)
    canvas.drawLine(x1: 354.4, y1: 72, x2: 381.6, y2: 72, color: vfGearInk(ctx, 0.33333333333333, rgba(246, 150, 47, 0), rgba(246, 150, 47, 1)), width: 2.8)
    vfDrawText(canvas, "X2", 408, 63, 12, 0, 0.65, 0, rgba(173, 155, 150, 0.38), DashTextAlign.center, 0)
    canvas.drawLine(x1: 394.4, y1: 72, x2: 421.6, y2: 72, color: vfGearInk(ctx, 0.4, rgba(202, 121, 255, 0), rgba(202, 121, 255, 1)), width: 2.8)
    canvas.drawLine(x1: 154.70948805347, y1: 218.06524307543, x2: 152.79330097541, y2: 212.48441546577, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.071428571428571, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
}
func vfForeground3(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 152.03493428995, y1: 210.07184446036, x2: 150.41345122927, y2: 204.39837969791, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.14285714285714, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 149.78238806956, y1: 201.94942519155, x2: 148.46005339861, y2: 196.19887384886, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.21428571428571, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 147.95802346493, y1: 193.72024825562, x2: 146.93846161113, y2: 187.90837219421, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.28571428571429, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 146.56684093261, y1: 185.40686925457, x2: 145.85284644413, y2: 179.54959842275, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.35714285714286, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 145.61265360723, y1: 177.03207458237, x2: 145.20618349335, y2: 171.14546335235, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.42857142857143, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 145.09807684993, y1: 168.6188189691, x2: 145.00024521696, y2: 162.71900213309, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.5, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 145.02452107982, y1: 160.1901625636, x2: 145.23559607748, y2: 154.29331110945, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.57142857142857, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 145.39218790817, y1: 151.7692077272, x2: 145.91159099455, y2: 145.89148451487, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.64285714285714, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 146.20006958575, y1: 143.37903571177, x2: 147.0263771131, y2: 137.53655117203, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.71428571428571, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 147.44595176503, y1: 135.04264339562, x2: 148.57689888186, y2: 129.25141137248, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.78571428571429, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 149.12641956958, y1: 126.78288025064, x2: 150.55890642844, y2: 121.05877410853, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.85714285714286, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 151.23686695393, y1: 118.62238571346, x2: 152.96696720793, y2: 112.98109482945, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.92857142857143, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
}
func vfForeground4(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 153.77150932851, y1: 110.5835271324, x2: 155.7944808931, y2: 105.04051389267, color: vfSignalInk(ctx.fx.loadRegenFrac, 1, 1, 0, rgba(118, 55, 46, 0.42), rgba(106, 231, 159, 0.57)), width: 4)
    canvas.drawLine(x1: 160.34764377818, y1: 216.01312221548, x2: 158.50286739869, y2: 210.64027575897, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.071428571428571, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 157.77276282573, y1: 208.31761423202, x2: 156.21170770519, y2: 202.85558293898, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.14285714285714, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 155.60416242722, y1: 200.49789381795, x2: 154.33110730922, y2: 194.96164873648, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.21428571428571, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 153.84778656561, y1: 192.57539428336, x2: 152.86622080574, y2: 186.98010987642, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.28571428571429, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 152.50844934506, y1: 184.57183064881, x2: 151.82106334684, y2: 178.93284320202, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.35714285714286, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 151.58982179578, y1: 176.50914012589, x2: 151.19849963645, y2: 170.84190571189, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.42857142857143, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 151.09442181204, y1: 168.40942198889, x2: 151.00023607844, y2: 162.72947410329, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.5, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 151.02360725076, y1: 160.29487700222, x2: 151.22681609944, y2: 154.61778398736, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.57142857142857, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 151.37757220973, y1: 152.18774656966, x2: 151.87761865935, y2: 146.52906894288, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.64285714285714, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 152.1553464956, y1: 144.1102517722, x2: 152.95085995361, y2: 138.48549957556, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.71428571428571, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 153.35479828311, y1: 136.08453246163, x2: 154.44359830242, y2: 130.50912274991, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.78571428571429, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
}
func vfForeground5(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 154.97263995829, y1: 128.1325865767, x2: 156.35174221372, y2: 122.62180116039, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.85714285714286, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 157.00443712956, y1: 120.27620984837, x2: 158.67006159769, y2: 114.84515340724, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.92857142857143, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 159.44462078211, y1: 112.53693605914, x2: 161.39220210205, y2: 107.20049474139, color: vfSignalInk(ctx.fx.loadRegenFrac, 1, 1, 0, rgba(240, 96, 70, 0.86), rgba(78, 237, 179, 1)), width: 4)
    canvas.drawLine(x1: 456.30644866605, y1: 220.69723987679, x2: 458.31974277123, y2: 215.1507043299, color: vfSignalInk(ctx.fx.loadOutFrac, 0.071428571428571, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 459.12009912352, y1: 212.75173609437, x2: 460.84035083742, y2: 207.10743420948, color: vfSignalInk(ctx.fx.loadOutFrac, 0.14285714285714, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 461.51405803254, y1: 204.66986626151, x2: 462.93655226479, y2: 198.94326867776, color: vfSignalInk(ctx.fx.loadOutFrac, 0.21428571428571, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 463.48176371814, y1: 196.47378222166, x2: 464.60260151092, y2: 190.68058514498, color: vfSignalInk(ctx.fx.loadOutFrac, 0.28571428571429, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 465.01782283582, y1: 188.18594887148, x2: 465.83393205064, y2: 182.34203105238, color: vfSignalInk(ctx.fx.loadOutFrac, 0.35714285714286, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 466.11802515429, y1: 179.82908258609, x2: 466.62716889253, y2: 173.9504617971, color: vfSignalInk(ctx.fx.loadOutFrac, 0.42857142857143, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 466.77935509549, y1: 171.42608895511, x2: 466.98013782955, y2: 165.5288780872, color: vfSignalInk(ctx.fx.loadOutFrac, 0.5, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 467, y1: 163, x2: 466.89187139836, y2: 157.10036289824, color: vfSignalInk(ctx.fx.loadOutFrac, 0.57142857142857, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 466.77935509549, y1: 154.57391104489, x2: 466.36261153113, y2: 148.6880182045, color: vfSignalInk(ctx.fx.loadOutFrac, 0.64285714285714, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
}
func vfForeground6(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 466.11802515429, y1: 146.17091741391, x2: 465.39380889237, y2: 140.31490165805, color: vfSignalInk(ctx.fx.loadOutFrac, 0.71428571428571, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 465.01782283582, y1: 137.81405112852, x2: 463.98811890275, y2: 132.00396338933, color: vfSignalInk(ctx.fx.loadOutFrac, 0.78571428571429, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 463.48176371814, y1: 129.52621777834, x2: 462.14939446084, y2: 123.77798310245, color: vfSignalInk(ctx.fx.loadOutFrac, 0.85714285714286, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 461.51405803254, y1: 121.33013373849, x2: 459.88267538253, y2: 115.6595076376, color: vfSignalInk(ctx.fx.loadOutFrac, 0.92857142857143, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 459.12009912352, y1: 113.24826390563, x2: 457.19417458725, y2: 107.67078917172, color: vfSignalInk(ctx.fx.loadOutFrac, 1, 1, 0, rgba(122, 79, 25, 0.52), rgba(244, 133, 68, 0.56)), width: 4)
    canvas.drawLine(x1: 450.70496610707, y1: 218.54703217952, x2: 452.64323061827, y2: 213.20719982071, color: vfSignalInk(ctx.fx.loadOutFrac, 0.071428571428571, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 453.41376002575, y1: 210.89763412812, x2: 455.06990298013, y2: 205.46367889733, color: vfSignalInk(ctx.fx.loadOutFrac, 0.14285714285714, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 455.71850307481, y1: 203.11695199089, x2: 457.08798509964, y2: 197.6037679817, color: vfSignalInk(ctx.fx.loadOutFrac, 0.21428571428571, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 457.61287811374, y1: 195.22631207675, x2: 458.69194555399, y2: 189.64901054331, color: vfSignalInk(ctx.fx.loadOutFrac, 0.28571428571429, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 459.09169279225, y1: 187.24734208124, x2: 459.87738799906, y2: 181.62121001937, color: vfSignalInk(ctx.fx.loadOutFrac, 0.35714285714286, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 460.15089378208, y1: 179.20191180649, x2: 460.64106321952, y2: 173.54237005311, color: vfSignalInk(ctx.fx.loadOutFrac, 0.42857142857143, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 460.78757788696, y1: 171.11207321766, x2: 460.98087803466, y2: 165.43463418333, color: vfSignalInk(ctx.fx.loadOutFrac, 0.5, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
}
func vfForeground7(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 461, y1: 163, x2: 460.89590103569, y2: 157.32022515048, color: vfSignalInk(ctx.fx.loadOutFrac, 0.57142857142857, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 460.78757788696, y1: 154.88792678234, x2: 460.38636513867, y2: 149.2213839857, color: vfSignalInk(ctx.fx.loadOutFrac, 0.64285714285714, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 460.15089378208, y1: 146.79808819351, x2: 459.45366694607, y2: 141.16030904967, color: vfSignalInk(ctx.fx.loadOutFrac, 0.71428571428571, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 459.09169279225, y1: 138.75265791876, x2: 458.1003629188, y2: 133.15909518848, color: vfSignalInk(ctx.fx.loadOutFrac, 0.78571428571429, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 457.61287811374, y1: 130.77368792325, x2: 456.33016236914, y2: 125.23967317317, color: vfSignalInk(ctx.fx.loadOutFrac, 0.85714285714286, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 455.71850307481, y1: 122.88304800911, x2: 454.14791729374, y2: 117.42374958899, color: vfSignalInk(ctx.fx.loadOutFrac, 0.92857142857143, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    canvas.drawLine(x1: 453.41376002575, y1: 115.10236587188, x2: 451.55960907468, y2: 109.73274733923, color: vfSignalInk(ctx.fx.loadOutFrac, 1, 1, 0, rgba(228, 133, 72, 0.88), rgba(255, 184, 86, 1)), width: 4)
    vfDrawText(canvas, dashboardSpeedText(s), 306, 169, 193, 306, 0.65, 0, withAlpha(rgba(255, 248, 239, 1), gearshiftSpeedOpacity(ctx)), DashTextAlign.center, 0)
    vfDrawText(canvas, "km/h", 307, 266, 15, 0, 0.65, 0, rgba(255, 83, 52, 1), DashTextAlign.center, 0)
    vfDrawText(canvas, vfPower(s), 89, 310, 35, 210, 0.65, 0, rgba(255, 248, 239, 1), DashTextAlign.center, 0)
    canvas.save()
    canvas.clipPath(path: vfPath008)
    canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480), x1: 0, y1: 298, x2: 0, y2: 383, colors: [vfPaint(ctx, rgba(204, 91, 44, 0.29), rgba(204, 91, 44, 0.29), rgba(204, 91, 44, 0.29)), vfPaint(ctx, rgba(204, 91, 44, 0), rgba(204, 91, 44, 0), rgba(204, 91, 44, 0))], locations: [0, 1])
    canvas.restore()
    canvas.strokePath(path: vfPath009, color: rgba(204, 91, 44, 0.36), lineWidth: 1, cap: .round, join: .round)
}
func vfForeground8(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.save()
    canvas.clipPath(path: vfPath010)
    canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480), x1: 0, y1: 298, x2: 0, y2: 383, colors: [vfPaint(ctx, rgba(170, 57, 33, 0.29), rgba(170, 57, 33, 0.29), rgba(170, 57, 33, 0.29)), vfPaint(ctx, rgba(170, 57, 33, 0), rgba(170, 57, 33, 0), rgba(170, 57, 33, 0))], locations: [0, 1])
    canvas.restore()
    canvas.strokePath(path: vfPath011, color: rgba(170, 57, 33, 0.38), lineWidth: 1, cap: .round, join: .round)
    canvas.fillPath(path: vfPath012, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.92857142857143, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath013, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.78571428571429, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath014, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.64285714285714, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath015, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.5, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath016, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.35714285714286, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath017, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.21428571428571, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath018, color: vfSignalInk(ctx.fx.loadRegenFrac, 0.071428571428571, 1, 0, rgba(164, 186, 214, 0.15), rgba(78, 237, 179, 1)))
    canvas.fillPath(path: vfPath019, color: vfSignalInk(ctx.fx.loadOutFrac, 0.020833333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 83, 52, 1)))
    canvas.fillPath(path: vfPath020, color: vfSignalInk(ctx.fx.loadOutFrac, 0.0625, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 90, 54, 1)))
    canvas.fillPath(path: vfPath021, color: vfSignalInk(ctx.fx.loadOutFrac, 0.10416666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 96, 57, 1)))
}
func vfForeground9(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath022, color: vfSignalInk(ctx.fx.loadOutFrac, 0.14583333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 103, 59, 1)))
    canvas.fillPath(path: vfPath023, color: vfSignalInk(ctx.fx.loadOutFrac, 0.1875, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 110, 61, 1)))
    canvas.fillPath(path: vfPath024, color: vfSignalInk(ctx.fx.loadOutFrac, 0.22916666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 117, 63, 1)))
    canvas.fillPath(path: vfPath025, color: vfSignalInk(ctx.fx.loadOutFrac, 0.27083333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 123, 66, 1)))
    canvas.fillPath(path: vfPath026, color: vfSignalInk(ctx.fx.loadOutFrac, 0.3125, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 130, 68, 1)))
    canvas.fillPath(path: vfPath027, color: vfSignalInk(ctx.fx.loadOutFrac, 0.35416666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 137, 70, 1)))
    canvas.fillPath(path: vfPath028, color: vfSignalInk(ctx.fx.loadOutFrac, 0.39583333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 144, 72, 1)))
    canvas.fillPath(path: vfPath029, color: vfSignalInk(ctx.fx.loadOutFrac, 0.4375, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 150, 75, 1)))
    canvas.fillPath(path: vfPath030, color: vfSignalInk(ctx.fx.loadOutFrac, 0.47916666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 157, 77, 1)))
    canvas.fillPath(path: vfPath031, color: vfSignalInk(ctx.fx.loadOutFrac, 0.52083333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 164, 79, 1)))
    canvas.fillPath(path: vfPath032, color: vfSignalInk(ctx.fx.loadOutFrac, 0.5625, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 171, 81, 1)))
    canvas.fillPath(path: vfPath033, color: vfSignalInk(ctx.fx.loadOutFrac, 0.60416666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 177, 84, 1)))
}
func vfForeground10(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillPath(path: vfPath034, color: vfSignalInk(ctx.fx.loadOutFrac, 0.64583333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath035, color: vfSignalInk(ctx.fx.loadOutFrac, 0.6875, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath036, color: vfSignalInk(ctx.fx.loadOutFrac, 0.72916666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath037, color: vfSignalInk(ctx.fx.loadOutFrac, 0.77083333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath038, color: vfSignalInk(ctx.fx.loadOutFrac, 0.8125, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath039, color: vfSignalInk(ctx.fx.loadOutFrac, 0.85416666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath040, color: vfSignalInk(ctx.fx.loadOutFrac, 0.89583333333333, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath041, color: vfSignalInk(ctx.fx.loadOutFrac, 0.9375, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.fillPath(path: vfPath042, color: vfSignalInk(ctx.fx.loadOutFrac, 0.97916666666667, 1, 0, rgba(164, 186, 214, 0.15), rgba(255, 184, 86, 1)))
    canvas.drawLine(x1: 199.48, y1: 350, x2: 197.98, y2: 363, color: rgba(255, 248, 237, 0.76), width: 1.6)
    canvas.drawLine(x1: 18, y1: 385, x2: 829, y2: 385, color: rgba(143, 75, 56, 0.7), width: 1)
    vfDrawText(canvas, snapshotClockText(s), 19, 414, 20, 62, 0.65, 0, rgba(255, 248, 239, 1), DashTextAlign.left, 0)
}
func vfForeground11(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    vfDrawText(canvas, fmt1(s.displayedTripDistanceKm) + " km", 89, 414, 19, 133, 0.65, 0, rgba(255, 248, 239, 1), DashTextAlign.left, 0)
    drawGearshiftReadout(canvas: canvas, ctx: ctx, x: 382, y: 414)
    vfDrawText(canvas, "电量", 443, 413, 14, 0, 0.65, 0, rgba(78, 237, 179, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, ctx.battery.percentText, 477, 413, 20, 87, 0.65, 0, rgba(78, 237, 179, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, ctx.battery.voltageText ?? "", 758, 413, 18, 111, 0.65, 0, rgba(255, 248, 239, 1), DashTextAlign.right, 0)
    vfDrawText(canvas, vfRange(s.vehicleRangeKm), 830, 413, 18, 72, 0.65, 0, rgba(255, 248, 239, 1), DashTextAlign.right, 0)
    vfBatteryBar(canvas, ctx, DashRect(x: 442, y: 451.16, width: 388, height: 3.2), rgba(78, 237, 179, 1), rgba(164, 186, 214, 0.14))
    vfTires(canvas, ctx, DashRect(x: 15, y: 446, width: 392, height: 31), rgba(255, 83, 52, 1), false, ctx.metrics)
    vfNitroBar(canvas, ctx, DashRect(x: 704, y: 466, width: 77, height: 4), 790, 468, 10, rgba(112, 56, 48, 0.9), rgba(255, 184, 86, 1))
    drawGearshiftEcho(canvas: canvas, ctx: ctx)
}
func drawDashXTheme(canvas: DashCanvas, powerFX: PowerFXState, reactiveFX: ReactiveThemeState, s: TelemetrySnapshot) {
    let ctx = beginReactiveThemeFrame(themeKey: "gearshift", canvas: canvas, state: reactiveFX, powerFX: powerFX, s: s)
    let stage = resolveResponsiveStage(ctx: ctx, policy: .swapUpperLeftWidget)
    let screen = ctx.screen
    let lowerCard = screen.floatingAnchor == KeepoutAnchor.bottomLeft || screen.floatingAnchor == KeepoutAnchor.bottomRight
    let left = lowerCard ? stage.lowerLeftSlot.rect.minX : stage.workRect.minX
    let right = lowerCard ? stage.lowerRightSlot.rect.maxX : stage.workRect.maxX
    let sx = (right - left) / 848.0
    let sy = stage.workRect.height / 432.0
    canvas.fillRect(rect: DashRect(x: 0.0, y: 0.0, width: screen.width, height: screen.height), color: rgba(0, 0, 0))
    advanceGearshiftMotion(ctx)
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
    vfForeground7(canvas, ctx, stage, left, sx)
    vfForeground8(canvas, ctx, stage, left, sx)
    vfForeground9(canvas, ctx, stage, left, sx)
    vfForeground10(canvas, ctx, stage, left, sx)
    vfForeground11(canvas, ctx, stage, left, sx)
    canvas.restore()
    drawNavViewportWidget(canvas: canvas, slot: stage.navSlot, slideOffsetX: stage.navSlideOffsetX, ctx: ctx, pal: vfPalette(rgba(118, 195, 255), false))
}
