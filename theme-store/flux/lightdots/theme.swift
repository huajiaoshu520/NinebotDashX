// Copyright (c) 2026 shaun071212-cell <https://github.com/shaun071212-cell>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
// Modified for NinebotDashX on 2026-12-02.
// Upstream source: https://github.com/zyfzsi/NinebotDash/blob/771f4c41aad1ae7668686652c7421bb48d45919b/Sources/NinebotDashCore/Themes/Community/LightDotsTheme.swift



// @ninebot-theme
// id: dashx_lightdots
// swiftCase: lightDots
// kotlinCase: LIGHT_DOTS
// tier: community
// order: 1061
// name: 光点
// shortTag: 金色光点环
// subtitle: 光点阵列 · 0.32 秒恒定脉冲 · 整瓦功率
// description: 黑底点阵画布上，居中的金色光点环以固定 0.32 秒节拍向外扩散冲击波，静止待命显示 READY，起步后切换为大车速；下方整瓦功率/纵向 G 共用读数，底部无框排布时间、电压、里程、电量与续航，导航时地图自动让位。
// author: @shaun071212-cell
// authorUrl: https://github.com/shaun071212-cell
// appearance: dark
// brands: all
// screens: all
// entry: drawLightDotsTheme
// reactive: true
// navigation: true
// mapBackdrop: true
// continuousDynamic: true

// MARK: - Community Theme: Light Dots 光点 (pure vector, Spec v3.2 reactive source)
// Auto-synced to Android Kotlin via `Tools/sync_themes.py`.
// Stateless beat: the pulse phase is derived from the snapshot clock, so every frame is reproducible.

private func makeDotsPalette() -> DashThemePalette {
    return DashThemePalette(
        isDark: true,
        bgPrimary: rgba(0.0, 0.0, 0.0),
        surfaceFill: rgba(20.0, 19.0, 37.0),
        surfaceStroke: rgba(255.0, 255.0, 255.0, 0.12),
        trackFill: rgba(70.0, 70.0, 86.0),
        textPrimary: rgba(255.0, 255.0, 255.0),
        textSecondary: rgba(226.0, 224.0, 240.0),
        textMuted: rgba(170.0, 168.0, 196.0),
        accentPrimary: rgba(255.0, 196.0, 60.0),
        accentSecondary: rgba(197.0, 139.0, 255.0),
        accentWarn: rgba(255.0, 248.0, 223.0),
        accentDanger: rgba(255.0, 240.0, 209.0),
        accentRegen: rgba(87.0, 214.0, 64.0)
    )
}

private func dotsGauss(_ z: Double) -> Double {
    return dExp(-z * z)
}

/// Euclidean distance via Newton iteration (the shared helper set has no sqrt).
private func dotsDist(_ dx: Double, _ dy: Double) -> Double {
    let ax = dAbs(dx)
    let ay = dAbs(dy)
    let v = ax * ax + ay * ay
    if v <= 0.0 {
        return 0.0
    }
    var x = dMax(ax, ay) + 0.4 * dMin(ax, ay)
    var i = 0
    while i < 5 {
        x = 0.5 * (x + v / x)
        i += 1
    }
    return x
}

private func dotsWave(_ r: Double, _ age: Double, _ ringR: Double, _ travel: Double, _ width: Double) -> Double {
    let waveSec = 0.64
    if age < 0.0 || age >= waveSec {
        return 0.0
    }
    let a = age / waveSec
    let radius = ringR + travel * 0.16 + travel * (1.0 - (1.0 - a) * (1.0 - a))
    return 0.84 * (1.0 - 0.72 * a) * dotsGauss((r - radius) / width)
}

private func dotsHeadColor(_ h: Double) -> DashColor {
    if h < 0.5 {
        return mixColor(rgba(226.0, 128.0, 30.0), rgba(255.0, 196.0, 60.0), h / 0.5)
    }
    return mixColor(rgba(255.0, 196.0, 60.0), rgba(255.0, 246.0, 196.0), (h - 0.5) / 0.5)
}

private func drawDotsField(canvas: DashCanvas, ctx: DashThemeContext, stage: ResponsiveStage, cx: Double, cy: Double, ringR: Double) {
    let m = ctx.metrics
    let sp = ctx.screen
    let now = ctx.now

    let beat = 0.32
    let age0 = dRem(now, beat)
    let age1 = age0 + beat
    // The 0.32 s pulse keeps beating at a standstill too (continuousDynamic keeps it smooth at red lights).
    // Spec v3.3: Dynamic shockwave expands across the FULL 0..sp.width x 0..sp.height screen, ignoring keep-outs!
    let flash = dExp(-age0 / 0.17)
    let ringGain = 0.62 + 0.38 * flash
    let gap = mPx(m, 19.0)
    let maxCornerR = dotsDist(dMax(cx, sp.width - cx), dMax(cy, sp.height - cy))
    let travel = dMax(mPx(m, 340.0), (maxCornerR - ringR) * 0.90)
    // Gently attenuate right behind the bottom telemetry readout strip so numbers stay crisp while the wave still passes to all edges.
    let metricsTop = stage.lowerLeftSlot.rect.minY - gap * 0.6
    let metricsBot = stage.lowerLeftSlot.rect.maxY + gap * 0.4
    let metricsX0 = stage.lowerLeftSlot.rect.minX - gap * 0.6
    let metricsX1 = stage.lowerRightSlot.rect.maxX + gap * 0.6
    let waveW = mPx(m, 26.0)

    var xs: [Double] = []
    var ys: [Double] = []
    var hs: [Double] = []
    var rs: [Double] = []

    let faint = rgba(235.0, 232.0, 255.0, 0.55)
    let navOn = stage.navSlot.alpha > 0.05
    let navFade = dClamp(stage.navSlot.alpha, 0.0, 1.0)
    var row = 0
    var y = gap * 0.5
    while y < sp.height {
        var col = 0
        var x = gap * 0.5
        while x < sp.width {
            let dx = x - cx
            let dy = y - cy
            let r = dMax(1.0, dotsDist(dx, dy))
            var maskGain = 1.0
            if x >= metricsX0 && x <= metricsX1 && y >= metricsTop && y <= metricsBot {
                let dyIn = dMin(y - metricsTop, metricsBot - y)
                let fadeK = dClamp(dyIn / (gap * 1.8), 0.0, 1.0)
                maskGain = 1.0 - 0.80 * fadeK
            }
            if navOn {
                let nr = stage.navSlot.rect
                if x >= nr.minX && x <= nr.maxX && y >= nr.minY && y <= nr.maxY {
                    maskGain = maskGain * (1.0 - navFade)
                }
            }
            let near = 1.0 - dClamp((r - ringR * 1.6) / (ringR * 1.6), 0.0, 1.0)
            let faintA = (0.12 + 0.34 * near) * maskGain
            if faintA > 0.03 {
                canvas.fillRect(rect: DashRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6), color: withAlpha(faint, faintA))
            }
            let z = r < ringR ? (ringR - r) / (ringR * 0.23) : (r - ringR) / (ringR * 0.41)
            let ring = dotsGauss(z)
            let wave = dMax(dotsWave(r, age0, ringR, travel, waveW), dotsWave(r, age1, ringR, travel, waveW))
            var h = dMin(1.0, dMax(ring * ringGain, wave)) * maskGain
            h = h * (0.9 + 0.1 * dSin(hashUnit(row * 64 + col, 7) * DASH_PI * 2.0 + dRem(now, 1000.0) * 3.2))
            if h > 0.05 {
                xs.append(x)
                ys.append(y)
                hs.append(h)
                rs.append(r)
            }
            x += gap
            col += 1
        }
        y += gap
        row += 1
    }

    let maxRadius = gap / 3.0
    var i = 0
    while i < hs.count {
        let h = hs[i]
        let px = xs[i]
        let py = ys[i]
        let ux = (px - cx) / rs[i]
        let uy = (py - cy) / rs[i]
        let radius = 1.0 + (maxRadius - 1.0) * h
        let length = mPx(m, 8.0 + 36.0 * h) * (0.5 + rs[i] / mPx(m, 480.0))
        let w0 = radius * 0.42
        let ex = px + ux * length
        let ey = py + uy * length
        let beam = DashPath()
        beam.moveTo(px - uy * w0, py + ux * w0)
        beam.lineTo(ex - uy * 0.6, ey + ux * 0.6)
        beam.lineTo(ex + uy * 0.6, ey - ux * 0.6)
        beam.lineTo(px + uy * w0, py - ux * w0)
        beam.close()
        canvas.fillPath(path: beam, color: rgba(236.0, 132.0, 30.0, 0.22 + 0.45 * h))
        i += 1
    }
    i = 0
    while i < hs.count {
        let h = hs[i]
        let radius = 1.0 + (maxRadius - 1.0) * h
        if h >= 0.2 {
            canvas.fillCircle(cx: xs[i], cy: ys[i], radius: radius * 1.5, color: rgba(255.0, 150.0, 40.0, 0.12 * h))
        }
        canvas.fillCircle(cx: xs[i], cy: ys[i], radius: radius, color: dotsHeadColor(h))
        i += 1
    }
}

private func dotsMetricCx(_ x0: Double, _ span: Double, _ i: Int, _ n: Int) -> Double {
    return x0 + span * (toDouble(i) + 0.5) / toDouble(n)
}

private func drawDotsMetric(
    canvas: DashCanvas, m: DashScaleMetrics, cx: Double, top: Double,
    label: String, value: String, unit: String, color: DashColor, bar: Double, pal: DashThemePalette
) {
    canvas.drawText(
        text: label, x: cx, y: top + mHy(m, 8.0),
        size: mSp(m, 12.5), weight: DashFontWeight.bold, color: pal.accentPrimary, align: DashTextAlign.center
    )
    let line = unit.isEmpty ? value : "\(value) \(unit)"
    canvas.drawText(
        text: line, x: cx, y: top + mHy(m, 32.0),
        size: mSp(m, 24.0), weight: DashFontWeight.heavy, color: color, align: DashTextAlign.center,
        monoDigits: true, glowColor: rgba(0.0, 0.0, 0.0, 0.8)
    )
    if bar >= 0.0 {
        let bw = mWx(m, 74.0)
        let by = top + mHy(m, 54.0)
        canvas.drawLine(x1: cx - bw * 0.5, y1: by, x2: cx + bw * 0.5, y2: by, color: pal.trackFill, width: mLine(m, 5.0), cap: DashLineCap.round)
        if bar > 0.01 {
            canvas.drawLine(x1: cx - bw * 0.5, y1: by, x2: cx - bw * 0.5 + bw * dClamp(bar, 0.0, 1.0), y2: by, color: color, width: mLine(m, 5.0), cap: DashLineCap.round)
        }
    }
}

// Keep the whole number-and-unit group on the speed axis as the digits change.
private func drawDotsCenteredLoadValue(
    canvas: DashCanvas, cx: Double, cy: Double, m: DashScaleMetrics,
    value: String, unit: String, valueSize: Double, valueWidth: Double, unitWidth: Double,
    color: DashColor, glow: DashColor, unitColor: DashColor, opacity: Double, kern: Double
) {
    let gap = mPx(m, 6.5)
    let anchorX = cx + (valueWidth - gap - unitWidth) * 0.5
    canvas.drawText(text: value, x: anchorX, y: cy, size: valueSize, weight: DashFontWeight.heavy,
                    color: withAlpha(color, opacity), align: DashTextAlign.right, monoDigits: true,
                    glowColor: glow, kern: kern)
    canvas.drawText(text: unit, x: anchorX + gap, y: cy + valueSize * 0.16, size: mSp(m, 19.0),
                    weight: DashFontWeight.bold, color: withAlpha(unitColor, opacity), align: DashTextAlign.left)
}

private func drawDotsCenteredLoad(
    canvas: DashCanvas, cx: Double, cy: Double, ctx: DashThemeContext, pal: DashThemePalette
) {
    let m = ctx.metrics
    let powerMix = dClamp(ctx.fx.powerMix, 0.0, 1.0)
    let gMix = 1.0 - powerMix
    let regenerating = ctx.fx.loadRegenFrac > 0.02 && ctx.fx.loadRegenFrac >= ctx.fx.loadOutFrac
    let fill = regenerating ? ctx.fx.loadRegenFrac : ctx.fx.loadOutFrac
    let heat = regenerating ? 0.0 : dClamp((fill - 0.72) / 0.28, 0.0, 1.0)
    let unitSize = mSp(m, 19.0)
    if powerMix > 0.02 {
        let watts = ctx.s.vehiclePowerWatts ?? ctx.fx.lastValidPowerWatts
        let reading = splitPowerValue(watts)
        let count = strLen(reading.value)
        let valueSize = mSp(m, count >= 4 ? 48.0 : 52.0)
        let warm = mixColor(pal.textPrimary, pal.accentWarn, dClamp((fill - 0.48) / 0.30, 0.0, 1.0))
        let color = watts < -40.0 ? lightenColor(pal.accentRegen, 0.22) : mixColor(warm, pal.accentDanger, heat)
        let glow = watts < -40.0 ? pal.accentRegen : mixColor(pal.accentPrimary, pal.accentDanger, heat)
        drawDotsCenteredLoadValue(canvas: canvas, cx: cx, cy: cy, m: m,
                                  value: reading.value, unit: reading.unit, valueSize: valueSize,
                                  valueWidth: toDouble(count) * valueSize * 0.58,
                                  unitWidth: toDouble(strLen(reading.unit)) * unitSize * 0.90,
                                  color: color, glow: withAlpha(glow, 0.38 * powerMix),
                                  unitColor: pal.textSecondary, opacity: powerMix, kern: -1.0)
    }
    if gMix > 0.02 {
        let g = ctx.s.longitudinalG
        let value = dAbs(g) < 0.03 ? "0.00" : fmtSigned2(g)
        let color = g < -0.04 ? lightenColor(pal.accentDanger, 0.20)
            : mixColor(pal.textPrimary, pal.accentWarn, dClamp((fill - 0.5) / 0.5, 0.0, 1.0))
        let glow = g < -0.04 ? pal.accentDanger : pal.accentPrimary
        let valueSize = mSp(m, 46.0)
        drawDotsCenteredLoadValue(canvas: canvas, cx: cx, cy: cy, m: m, value: value, unit: "G",
                                  valueSize: valueSize, valueWidth: (toDouble(strLen(value) - 1) * 0.58 + 0.28) * valueSize,
                                  unitWidth: unitSize * 0.74, color: color, glow: withAlpha(glow, 0.36 * gMix),
                                  unitColor: pal.textSecondary, opacity: gMix, kern: -0.8)
    }
}

func drawLightDotsTheme(
    canvas: DashCanvas,
    powerFX: PowerFXState,
    reactiveFX: ReactiveThemeState,
    s: TelemetrySnapshot
) {
    let ctx = beginReactiveThemeFrame(
        themeKey: "dashx_lightdots",
        canvas: canvas,
        state: reactiveFX,
        powerFX: powerFX,
        s: s
    )
    let pal = makeDotsPalette()
    let stage = resolveResponsiveStage(ctx: ctx, policy: UpperLayoutPolicy.expandHeroWhenNoNav)
    let m = ctx.metrics
    let sp = ctx.screen

    canvas.fillRect(rect: DashRect(x: 0.0, y: 0.0, width: sp.width, height: sp.height), color: pal.bgPrimary)
    // DASHX-ANDROID-WALLPAPER
    let work = stage.workRect
    let heroHeight = stage.upperHeroSlot.rect.height
    let cx = work.midX
    let cy = work.minY + heroHeight * 0.54
    let ringR = dMax(mPx(m, 54.0), dMin(heroHeight * 0.49, mPx(m, 108.0)))
    drawDotsField(canvas: canvas, ctx: ctx, stage: stage, cx: cx, cy: cy, ringR: ringR)

    canvas.save()
    canvas.clipOutKeepouts()


    var halfClear = dMin(cx - work.minX, work.maxX - cx) - mWx(m, 14.0)
    if let fk = sp.floatingKeepout {
        if cy + mHy(m, 56.0) >= fk.minY && cy - mHy(m, 56.0) <= fk.maxY {
            if fk.minX > cx {
                halfClear = dMin(halfClear, fk.minX - cx - mWx(m, 12.0))
            } else if fk.maxX < cx {
                halfClear = dMin(halfClear, cx - fk.maxX - mWx(m, 12.0))
            }
        }
    }
    if stage.navSlot.isVisible {
        let nr = stage.navSlot.rect
        if nr.maxX < cx {
            halfClear = dMin(halfClear, cx - nr.maxX - mWx(m, 12.0))
        } else if nr.minX > cx {
            halfClear = dMin(halfClear, nr.minX - cx - mWx(m, 12.0))
        }
    }

    let glow = rgba(0.0, 0.0, 0.0, 0.8)
    let started = s.speedKmh >= 1.0 || s.maxSpeedKmh >= 1.0
    if started {
        let spStr = "\(iMax(0, roundInt(s.speedKmh)))"
        let baseSp = strLen(spStr) >= 3 ? 114.0 : 132.0
        let maxFitSp = dMax(mSp(m, 64.0), (halfClear * 2.0) / (toDouble(iMax(2, strLen(spStr))) * 0.62))
        let spSize = dMin(mSp(m, baseSp), maxFitSp)
        canvas.drawText(
            text: spStr, x: cx, y: cy - mHy(m, 6.0),
            size: spSize, weight: DashFontWeight.heavy, color: pal.textPrimary,
            align: DashTextAlign.center, monoDigits: true, glowColor: glow
        )
        canvas.drawText(
            text: "km/h", x: cx, y: cy + ringR * 0.60,
            size: mSp(m, 16.5), weight: DashFontWeight.bold, color: rgba(255.0, 255.0, 255.0, 0.76), align: DashTextAlign.center
        )
    } else {
        canvas.drawText(
            text: "READY", x: cx, y: cy,
            size: mSp(m, 48.0), weight: DashFontWeight.heavy, color: pal.textPrimary,
            align: DashTextAlign.center, glowColor: glow
        )
    }

    // Navigation viewport (collapses to zero pixels when not navigating).
    drawNavViewportWidget(
        canvas: canvas,
        slot: stage.navSlot,
        slideOffsetX: stage.navSlideOffsetX, ctx: ctx, pal: pal)

    // Shared motor power (integer W) <-> longitudinal G readout.
    let loadRect = stage.midLoadSlot.rect
    drawNOSTrack(canvas: canvas, ctx: ctx, x1: loadRect.minX + mWx(m, 30.0), y1: loadRect.midY + mHy(m, 14.0),
                 x2: loadRect.minX + mWx(m, 136.0), y2: loadRect.midY + mHy(m, 14.0),
                 labelX: loadRect.minX + mWx(m, 83.0), labelY: loadRect.midY - mHy(m, 2.0))
    drawDotsCenteredLoad(canvas: canvas, cx: cx, cy: loadRect.midY, ctx: ctx, pal: pal)

    // Bottom row: clock, voltage, trip, battery, range, with compact frameless tire pressure above.
    let bx0 = stage.lowerLeftSlot.rect.minX
    let bx1 = stage.lowerRightSlot.rect.maxX
    let span = dMax(120.0, bx1 - bx0)
    var rowTop = stage.lowerLeftSlot.rect.minY + mHy(m, 6.0)
    if hasPriorityTirePressure(ctx) {
        let tpW = dMin(span, mWx(m, 300.0))
        let tpRect = DashRect(x: bx0 + (span - tpW) * 0.5, y: rowTop, width: tpW, height: mHy(m, 24.0))
        drawTirePressureWidget(canvas: canvas, rect: tpRect, ctx: ctx, pal: pal)
        rowTop += mHy(m, 28.0)
    }

    let bat = ctx.battery
    let hasVolt = bat.voltageVolts != nil
    let hasPct = bat.percent != nil
    let hasRange = s.vehicleRangeKm != nil
    var n = 2
    if hasVolt {
        n += 1
    }
    if hasPct {
        n += 1
    }
    if hasRange {
        n += 1
    }
    var idx = 0

    let clock = formatSingleMetric(kind: MetricKind.clock, ctx: ctx, pal: pal)
    drawDotsMetric(canvas: canvas, m: m, cx: dotsMetricCx(bx0, span, idx, n), top: rowTop, label: clock.label, value: clock.value, unit: clock.unit, color: pal.textPrimary, bar: -1.0, pal: pal)
    idx += 1
    if hasVolt {
        let v = formatSingleMetric(kind: MetricKind.batteryVoltage, ctx: ctx, pal: pal)
        drawDotsMetric(canvas: canvas, m: m, cx: dotsMetricCx(bx0, span, idx, n), top: rowTop, label: v.label, value: v.value + v.unit, unit: "", color: pal.textPrimary, bar: -1.0, pal: pal)
        idx += 1
    }
    let trip = formatSingleMetric(kind: MetricKind.tripDistance, ctx: ctx, pal: pal)
    drawDotsMetric(canvas: canvas, m: m, cx: dotsMetricCx(bx0, span, idx, n), top: rowTop, label: trip.label, value: trip.value, unit: trip.unit, color: pal.textPrimary, bar: -1.0, pal: pal)
    idx += 1
    if hasPct {
        let b = formatSingleMetric(kind: MetricKind.vehicleBattery, ctx: ctx, pal: pal)
        drawDotsMetric(canvas: canvas, m: m, cx: dotsMetricCx(bx0, span, idx, n), top: rowTop, label: b.label, value: b.value, unit: b.unit, color: b.color, bar: ctx.fx.batFrac, pal: pal)
        idx += 1
    }
    if hasRange {
        let r = formatSingleMetric(kind: MetricKind.vehicleRange, ctx: ctx, pal: pal)
        drawDotsMetric(canvas: canvas, m: m, cx: dotsMetricCx(bx0, span, idx, n), top: rowTop, label: r.label, value: r.value, unit: r.unit, color: pal.textPrimary, bar: -1.0, pal: pal)
        idx += 1
    }

    canvas.restore()
}


private func drawNOSTrack(canvas: DashCanvas, ctx: DashThemeContext, x1: Double, y1: Double,
                          x2: Double, y2: Double, labelX: Double, labelY: Double,
                          align: DashTextAlign = .center, light: Bool = false) {
    let nitro = ctx.s.nitro
    if !nitro.hasTank {
        return
    }
    let remaining = dClamp(nitro.levelPercent, 0.0, 100.0)
    let accent = nitro.isActive ? rgba(255.0, 106.0, 137.0) : (light ? rgba(91.0, 49.0, 166.0) : rgba(202.0, 165.0, 255.0))
    let width = mLine(ctx.metrics, 3.2)
    canvas.drawLine(x1: x1, y1: y1, x2: x2, y2: y2, color: withAlpha(accent, 0.28), width: width)
    if remaining > 0.0 {
        let pct = remaining / 100.0
        canvas.drawLine(x1: x1, y1: y1, x2: dLerp(x1, x2, pct), y2: dLerp(y1, y2, pct), color: accent, width: width)
    }
    canvas.drawText(text: "NOS " + fmt0(remaining) + "%", x: labelX, y: labelY, size: mSp(ctx.metrics, 13.5),
                    weight: .heavy, color: accent, align: align, monoDigits: true)
}
