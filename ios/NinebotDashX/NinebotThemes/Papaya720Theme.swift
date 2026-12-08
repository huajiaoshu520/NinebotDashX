// Copyright (c) 2026 @chang797
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under GPL-3.0 with the additional terms in NOTICE.
// Adapted for NinebotDashX on 2026-12-08.
// Upstream: https://github.com/zyfzsi/NinebotDash/blob/2de45ec838c373c1806227d4888041cf60fc8836/Sources/NinebotDashCore/Themes/Community/Papaya720Theme.swift

import Foundation

private func drawPapayaWheelHalf(canvas: NinebotThemeCanvas, cx: Double, cy: Double, unit: Double,
                                pressure: Double?, temperature: Double?, front: Bool, opacity: Double) {
    let start = front ? 106.0 : 277.0
    let end = front ? 263.0 : 434.0
    let x = cx + (front ? -18.0 : 19.0) * unit
    let white = rgba(248.0, 249.0, 252.0, opacity)
    let soft = rgba(202.0, 201.0, 214.0, opacity)
    let green = rgba(147.0, 235.0, 112.0, opacity)
    canvas.drawArc(cx: cx, cy: cy, radius: 37.0 * unit, startDeg: start, endDeg: end,
                   color: rgba(91.0, 89.0, 106.0, opacity), lineWidth: 3.8 * unit, cap: DashLineCap.butt)

    var label = front ? "F" : "R"
    var value = "—"
    var fraction = 0.0
    var valueSize = 17.0
    if let bar = pressure {
        value = fmt1(bar)
        fraction = bar / 4.0
        if let degrees = temperature {
            label += " " + fmt0(degrees) + "°C"
        }
    } else {
        if let degrees = temperature {
            value = fmt0(degrees) + "°C"
            valueSize = 12.0
            fraction = (degrees + 20.0) / 120.0
        }
    }
    let sweep = (end - start) * dClamp(fraction, 0.0, 1.0)
    if sweep > 0.0 {
        let from = front ? start : end - sweep
        canvas.drawArc(cx: cx, cy: cy, radius: 37.0 * unit, startDeg: from, endDeg: from + sweep,
                       color: green, lineWidth: 4.2 * unit, cap: DashLineCap.butt)
    }
    canvas.drawText(text: value, x: x, y: cy - 3.0 * unit, size: valueSize * unit, weight: DashFontWeight.bold,
                    color: white, align: DashTextAlign.center, monoDigits: true)
    canvas.drawText(text: label, x: x, y: cy + 13.0 * unit, size: 9.0 * unit, weight: DashFontWeight.semibold,
                    color: soft, align: DashTextAlign.center)
}

func drawPapayaWheelGauge(canvas: NinebotThemeCanvas, box: DashRect, ctx: DashThemeContext) {
    let cx = box.midX
    let cy = box.midY
    let unit = dMin(box.width / 109.0, box.height / 80.0)
    let tires = ctx.fx.lastTirePressure ?? ctx.s.tires
    let tireAlpha = tires.hasSamples ? dClamp(ctx.fx.tireMix, 0.0, 1.0) : 0.0
    let fallbackAlpha = 1.0 - tireAlpha
    if fallbackAlpha > 0.01 {
        var label = "MAX km/h"
        var value = fmt0(dMax(0.0, ctx.s.maxSpeedKmh))
        var fill = ctx.s.maxSpeedKmh / dMax(1.0, ctx.s.maxScaleKmh)
        if let percent = ctx.battery.percent {
            label = "BATTERY"
            value = ctx.battery.percentText
            fill = toDouble(percent) / 100.0
        }
        canvas.drawArc(cx: cx, cy: cy, radius: 34.0 * unit, startDeg: 113.0, endDeg: 427.0,
                       color: rgba(91.0, 89.0, 106.0, fallbackAlpha), lineWidth: 3.0 * unit, cap: DashLineCap.butt)
        if fill > 0.0 {
            canvas.drawArc(cx: cx, cy: cy, radius: 34.0 * unit, startDeg: 113.0,
                           endDeg: 113.0 + 314.0 * dClamp(fill, 0.0, 1.0),
                           color: rgba(147.0, 235.0, 112.0, fallbackAlpha), lineWidth: 3.5 * unit, cap: DashLineCap.butt)
        }
        canvas.drawText(text: value, x: cx, y: cy - 4.0 * unit, size: 21.0 * unit, weight: DashFontWeight.bold,
                        color: rgba(248.0, 249.0, 252.0, fallbackAlpha), align: DashTextAlign.center, monoDigits: true)
        canvas.drawText(text: label, x: cx, y: cy + 15.0 * unit, size: 9.0 * unit, weight: DashFontWeight.semibold,
                        color: rgba(202.0, 201.0, 214.0, fallbackAlpha), align: DashTextAlign.center)
    }
    if tireAlpha > 0.01 {
        drawPapayaWheelHalf(canvas: canvas, cx: cx, cy: cy, unit: unit, pressure: tires.frontPressureBar,
                            temperature: tires.frontTemperatureC, front: true, opacity: tireAlpha)
        drawPapayaWheelHalf(canvas: canvas, cx: cx, cy: cy, unit: unit, pressure: tires.rearPressureBar,
                            temperature: tires.rearTemperatureC, front: false, opacity: tireAlpha)
    }
}
