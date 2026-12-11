// SPDX-License-Identifier: GPL-3.0-only
// @Fancy · https://github.com/zyfzsi/NinebotDash/blob/d77df4b6fb264bba6f0355a6a89e57035513896b/Sources/NinebotDashCore/Themes/PureMapTheme.swift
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

// Full-screen map readout overlays adapted from DashX's vector motion layer.
func vfPureMapMotion(_ canvas: DashCanvas, _ ctx: DashThemeContext) {
    let s = ctx.s
    let fx = ctx.fx
    let begin = 18.0
    let end = 269.0
    let zero = 89.0
    let blue = rgba(30, 116, 255)
    let tip = begin + (end - begin) * fx.speedFrac
    if tip > begin + 0.25 {
        canvas.drawLine(x1: begin, y1: 210.0, x2: tip, y2: 210.0, color: blue, width: 2.7)
    }
    let regen = fx.loadRegenFrac > 0.015
    let load = regen ? fx.loadRegenFrac : fx.loadOutFrac
    let barPosition = regen ? zero - (zero - begin) * load : zero + (end - zero) * load
    let tint = regen ? rgba(36, 200, 144) : mixColor(blue, rgba(255, 123, 68), fx.redlineGlow)
    if dAbs(barPosition - zero) > 0.25 {
        canvas.drawLine(x1: zero, y1: 372.0, x2: barPosition, y2: 372.0, color: tint, width: 2.7)
        canvas.fillCircle(cx: barPosition, cy: 372.0, radius: 2.4, color: tint)
    }
    canvas.drawLine(x1: zero, y1: 369.0, x2: zero, y2: 375.0, color: rgba(42,60,79,0.45), width: 1.1)
    if !regen && fx.loadHoldFrac > 0.04 {
        let peak = zero + (end - zero) * fx.loadHoldFrac
        canvas.fillCircle(cx: peak, cy: 372.0, radius: 2.2, color: rgba(255,164,65))
    }
    let heading = s.hasGPSFix || s.isSimulated ? s.compassLabel + " " + fmtDeg3(dRem(dRem(s.headingDegrees,360.0)+360.0,360.0)) + "°" : "—"
    vfDrawText(canvas, heading, 18.0, 256.0, 22.0, 0.0, 0.65, 0.0, rgba(20,36,59), .left, 0.0)
}

func vfPath010Init() -> DashPath {
    let path = DashPath()
    path.moveTo(327, 97)
    path.lineTo(398, 49)
    path.lineTo(510, 140)
    path.lineTo(442, 206)
    path.close()
    return path
}
let vfPath010 = vfPath010Init()
func vfPath011Init() -> DashPath {
    let path = DashPath()
    path.moveTo(545.24, 0)
    path.lineTo(573.35, 0)
    path.lineTo(848, 184)
    path.lineTo(848, 221)
    path.close()
    return path
}
let vfPath011 = vfPath011Init()
func vfPath012Init() -> DashPath {
    let path = DashPath()
    path.moveTo(0, 0)
    path.lineTo(350, 0)
    path.lineTo(350, 480)
    path.lineTo(0, 480)
    path.close()
    return path
}
let vfPath012 = vfPath012Init()
func vfScene0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.fillRect(rect: DashRect(x: 0, y: 0, width: 848, height: 480), color: rgba(228, 230, 218, 1))
    canvas.fillPath(path: vfPath010, color: rgba(178, 217, 174, 1))
    canvas.fillPath(path: vfPath011, color: rgba(148, 202, 235, 1))
    canvas.drawLine(x1: 67.56, y1: 0, x2: 512, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 158.56, y1: 0, x2: 603, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 249.56, y1: 0, x2: 694, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 340.56, y1: 0, x2: 785, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 431.56, y1: 0, x2: 876, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 522.56, y1: 0, x2: 967, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 613.56, y1: 0, x2: 1058, y2: 480, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 252, y1: 96, x2: 827, y2: -122, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 252, y1: 168, x2: 827, y2: -50, color: rgba(250, 249, 243, 1), width: 12)
}
func vfScene1(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.drawLine(x1: 252, y1: 240, x2: 827, y2: 22, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 252, y1: 312, x2: 827, y2: 94, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 252, y1: 384, x2: 827, y2: 166, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 252, y1: 456, x2: 827, y2: 238, color: rgba(250, 249, 243, 1), width: 12)
    canvas.drawLine(x1: 252, y1: 528, x2: 827, y2: 310, color: rgba(250, 249, 243, 1), width: 12)
}
func vfOverlay0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    canvas.save()
    canvas.clipPath(path: vfPath012)
    canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480), x1: 0, y1: 0, x2: 350, y2: 0, colors: [vfPaint(ctx, rgba(250, 251, 253, 0.94), rgba(250, 251, 253, 0.94), rgba(250, 251, 253, 0.94)), vfPaint(ctx, rgba(250, 251, 253, 0.84), rgba(250, 251, 253, 0.84), rgba(250, 251, 253, 0.84)), vfPaint(ctx, rgba(250, 251, 253, 0.42), rgba(250, 251, 253, 0.42), rgba(250, 251, 253, 0.42)), vfPaint(ctx, rgba(250, 251, 253, 0), rgba(250, 251, 253, 0), rgba(250, 251, 253, 0))], locations: [0, 0.55, 0.8, 1])
    canvas.restore()
}
func vfForeground0(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    vfDrawText(canvas, snapshotClockText(s), 18, 71, 20, 112, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, dashboardSpeedText(s), 18, 146, 123.9, 216, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, "km/h", 269, 177, 14, 0, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.right, 0)
    canvas.drawLine(x1: 18, y1: 210, x2: 269, y2: 210, color: rgba(135, 150, 164, 0.55), width: 1.5)
    vfDrawText(canvas, "街景巡航", 18, 288, 12, 0, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, s.vehiclePowerWatts == nil ? "纵向 G" : "功率", 18, 347, 14, 105, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, vfPower(s), 232, 345, 28, 168, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.center, 0)
    canvas.drawLine(x1: 18, y1: 372, x2: 269, y2: 372, color: rgba(135, 150, 164, 0.55), width: 1.5)
    vfTires(canvas, ctx, DashRect(x: 18, y: 395, width: 251, height: 22), rgba(20, 36, 59, 1), true, ctx.metrics)
    vfDrawText(canvas, fmt1(s.displayedTripDistanceKm) + " km", 18, 438, 19, 113, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, "极速", 191, 438, 12, 0, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, vfPeak(s, ""), 230, 438, 17, 76, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
}
func vfForeground1(_ canvas: DashCanvas, _ ctx: DashThemeContext, _ stage: ResponsiveStage, _ startX: Double, _ fitX: Double) {
    let s = ctx.s
    vfDrawText(canvas, ctx.battery.percentText, 18, 461, 15, 83, 0.65, 0, rgba(15, 133, 94, 1), DashTextAlign.left, 0)
    vfDrawText(canvas, vfRange(s.vehicleRangeKm), 93, 461, 15, 132, 0.65, 0, rgba(20, 36, 59, 1), DashTextAlign.left, 0)
    vfNitroBar(canvas, ctx, DashRect(x: 184, y: 460, width: 56, height: 4), 246, 461, 9, rgba(28, 112, 223, 1), rgba(20, 36, 59, 1))
    vfPureMapMotion(canvas, ctx)
}
func drawDashXTheme(canvas: DashCanvas, powerFX: PowerFXState, reactiveFX: ReactiveThemeState, s: TelemetrySnapshot) {
    let ctx = beginReactiveThemeFrame(themeKey: "puremap", canvas: canvas, state: reactiveFX, powerFX: powerFX, s: s)
    let stage = resolveResponsiveStage(ctx: ctx, policy: .swapUpperLeftWidget)
    let screen = ctx.screen
    let lowerCard = screen.floatingAnchor == KeepoutAnchor.bottomLeft || screen.floatingAnchor == KeepoutAnchor.bottomRight
    let left = lowerCard ? stage.lowerLeftSlot.rect.minX : stage.workRect.minX
    let right = lowerCard ? stage.lowerRightSlot.rect.maxX : stage.workRect.maxX
    let sx = (right - left) / 848.0
    let sy = stage.workRect.height / 432.0
    canvas.fillRect(rect: DashRect(x: 0.0, y: 0.0, width: screen.width, height: screen.height), color: rgba(228, 230, 218))
    canvas.save()
    canvas.scale(sx: screen.width / 848.0, sy: screen.height / 480.0)
    vfScene0(canvas, ctx, stage, left, sx)
    vfScene1(canvas, ctx, stage, left, sx)
    canvas.restore()
    if let nav = s.navigation {
        if nav.hasMapBackdrop {
            canvas.drawImage(name: "__nav_map_backdrop", cx: screen.width / 2.0, cy: screen.height / 2.0, width: screen.width, height: screen.height)
        }
    }
    canvas.save()
    canvas.scale(sx: screen.width / 848.0, sy: screen.height / 480.0)
    vfOverlay0(canvas, ctx, stage, left, sx)
    canvas.restore()
    canvas.save()
    canvas.clipOutKeepouts()
    canvas.translate(dx: left, dy: stage.workRect.y - 48.0 * sy)
    canvas.scale(sx: sx, sy: sy)
    vfForeground0(canvas, ctx, stage, left, sx)
    vfForeground1(canvas, ctx, stage, left, sx)
    canvas.restore()
}
