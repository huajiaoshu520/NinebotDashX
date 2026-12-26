// Adapted from NinebotDash v1.6.0 (4ed3b90), zyfzsi and contributors.
// SPDX-License-Identifier: GPL-3.0-only

package com.zyfzsi.ninebotdash.renderer

import com.zyfzsi.ninebotdash.core.battery.BatterySourceKind
import com.zyfzsi.ninebotdash.renderer.generated.DashScaleMetrics
import com.zyfzsi.ninebotdash.renderer.generated.DashThemeContext
import com.zyfzsi.ninebotdash.renderer.generated.DashThemePalette
import com.zyfzsi.ninebotdash.renderer.generated.SlotPlacement
import com.zyfzsi.ninebotdash.renderer.generated.mHy
import com.zyfzsi.ninebotdash.renderer.generated.mLine
import com.zyfzsi.ninebotdash.renderer.generated.mPx
import com.zyfzsi.ninebotdash.renderer.generated.mSp
import com.zyfzsi.ninebotdash.renderer.generated.mWx

private fun nosAccent(ctx: DashThemeContext, light: Boolean): DashColor =
    if (ctx.s.nosReleasing) {
        if (light) rgba(167.0, 20.0, 47.0) else rgba(255.0, 106.0, 137.0)
    } else {
        if (light) rgba(91.0, 49.0, 166.0) else rgba(202.0, 165.0, 255.0)
    }

private fun drawNOSLabel(
    canvas: DashCanvas, percent: Int, x: Double, y: Double,
    ctx: DashThemeContext, accent: DashColor, align: DashTextAlign
) {
    canvas.drawText(
        "NOS ${percent}%", x, y, mSp(ctx.metrics, 13.5), DashFontWeight.HEAVY,
        accent, align, monoDigits = true
    )
}

fun drawNOSProgress(
    start: Double, end: Double, gap: ClosedRange<Double>?, percent: Int,
    draw: (Double, Double, Boolean) -> Unit
) {
    val spans = if (gap == null) listOf(start..end)
        else listOf(start..gap.start, gap.endInclusive..end)
    val total = spans.sumOf { it.endInclusive - it.start }
    var fill = total * iClamp(percent, 0, 100) / 100.0
    for (span in spans) {
        draw(span.start, span.endInclusive, false)
        val covered = dMin(fill, span.endInclusive - span.start)
        if (covered > 0) {
            draw(span.start, span.start + covered, true)
            fill -= covered
        }
    }
}

fun drawNOSArc(
    canvas: DashCanvas, ctx: DashThemeContext, cx: Double, cy: Double, radius: Double,
    start: Double, end: Double, labelX: Double, labelY: Double,
    gap: ClosedRange<Double>? = null, strokeWidth: Double = 3.2
) {
    val percent = iClamp(ctx.s.nosPercent ?: return, 0, 100)
    val accent = nosAccent(ctx, light = false)
    val line = mLine(ctx.metrics, strokeWidth)
    drawNOSProgress(start, end, gap, percent) { from, to, filled ->
        canvas.drawArc(
            cx, cy, radius, from, to, if (filled) accent else withAlpha(accent, 0.28),
            line, DashLineCap.ROUND
        )
    }
    drawNOSLabel(canvas, percent, labelX, labelY, ctx, accent, DashTextAlign.CENTER)
}

fun drawNOSTrack(
    canvas: DashCanvas, ctx: DashThemeContext, x1: Double, y1: Double,
    x2: Double, y2: Double, labelX: Double, labelY: Double,
    align: DashTextAlign = DashTextAlign.CENTER, light: Boolean = false
) {
    val percent = iClamp(ctx.s.nosPercent ?: return, 0, 100)
    val accent = nosAccent(ctx, light)
    val line = mLine(ctx.metrics, 3.2)
    canvas.drawLine(x1, y1, x2, y2, withAlpha(accent, 0.28), line)
    if (percent > 0) {
        val fill = percent / 100.0
        canvas.drawLine(x1, y1, dLerp(x1, x2, fill), dLerp(y1, y2, fill), accent, line)
    }
    drawNOSLabel(canvas, percent, labelX, labelY, ctx, accent, align)
}

fun hasPriorityTirePressure(ctx: DashThemeContext): Boolean = ctx.s.tirePressure.hasSamples

fun tireVisibility(ctx: DashThemeContext): Double = if (hasPriorityTirePressure(ctx)) 1.0 else 0.0

/** Frameless TPMS using Dash v1.6.7 spacing. */
fun drawTirePressureWidget(
    canvas: DashCanvas, rect: DashRect, ctx: DashThemeContext, pal: DashThemePalette,
    metrics: DashScaleMetrics = ctx.metrics, animated: Boolean = false, chineseLabels: Boolean = false
) {
    val alpha = if (animated) ctx.fx.tireMix else 1.0
    val tires = if (animated) ctx.fx.lastTirePressure ?: ctx.s.tirePressure else ctx.s.tirePressure
    if (alpha <= 0.02 || !tires.hasSamples || rect.width <= 42.0 || rect.height <= 10.0) return
    val m = metrics
    val minWheelWidth = mPx(m, 6.0) + mWx(m, 4.5) + mSp(m, 12.2) * 0.96
        + mSp(m, 16.0) * 2.02 + mSp(m, 12.0) * 2.55
    val minInlineWidth = minWheelWidth * 2.0 + mWx(m, 8.0)
    val inline = rect.width >= minInlineWidth || rect.height < mSp(m, 16.0) * 1.85
    val gap = if (inline) mWx(m, if (rect.width >= minInlineWidth + mWx(m, 12.0)) 10.0 else 6.0)
        else dClamp(rect.height * 0.08, mHy(m, 2.0), mHy(m, 6.0))
    val width = if (inline) (rect.width - gap) / 2.0 else rect.width
    val height = if (inline) rect.height else dMin(mHy(m, 20.5), (rect.height - gap) / 2.0)
    val tight = inline && width < mSp(m, 17.5) * 4.95
    val fit = dMin(1.0, dMin(width / minWheelWidth, height / mHy(m, 18.0)))
    val dotRadius = mPx(m, 3.0) * fit
    val tagSize = mSp(m, if (tight) 12.2 else 13.5) * fit
    val pressureSize = mSp(m, if (tight) 16.0 else 17.5) * fit
    val temperatureSize = mSp(m, if (tight) 12.0 else 13.5) * fit
    val wheels = listOf(
        Triple(if (chineseLabels) "前" else "F", tires.frontPressureBar, tires.frontTemperatureC),
        Triple(if (chineseLabels) "后" else "R", tires.rearPressureBar, tires.rearTemperatureC)
    )
    canvas.save()
    try {
        canvas.clipRect(rect)
        for ((index, wheel) in wheels.withIndex()) {
            val (tag, pressure, temp) = wheel
            val x = rect.x + if (inline) index * (width + gap) else 0.0
            val cy = rect.midY + if (inline) 0.0 else (index - 0.5) * (height + gap)
            val severity = tireAlertLevel(pressure, temp)
            val tempSeverity = tireAlertLevel(null, temp)
            val alert = tirePressureAlertColor(severity, pal, pal.accentPrimary)
            val tagX = x + dotRadius * 2.0 + mWx(m, 4.5) * fit
            val pressureX = tagX + tagSize * (if (chineseLabels) 1.20 else 0.96)
            val temperatureX = if (inline) pressureX + pressureSize * 2.02 else rect.maxX
            val tagColor = if (severity > 0) alert else pal.textMuted
            val pressureColor = if (severity == 0) pal.textPrimary else alert
            val temperatureColor = tirePressureAlertColor(tempSeverity, pal, pal.textSecondary)
            canvas.fillCircle(x + dotRadius + mWx(m, 1.0), cy, dotRadius, withAlpha(alert, alpha * (if (severity > 0) 1.0 else 0.88)))
            canvas.drawText(tag, tagX, cy, tagSize, DashFontWeight.HEAVY,
                withAlpha(tagColor, tagColor.a * alpha), DashTextAlign.LEFT, monoDigits = true)
            canvas.drawText(pressure?.let(::fmt1) ?: "—", pressureX, cy, pressureSize, DashFontWeight.HEAVY,
                withAlpha(pressureColor, pressureColor.a * alpha), DashTextAlign.LEFT, monoDigits = true)
            canvas.drawText((temp?.let(::fmt0) ?: "—") + "°C", temperatureX,
                cy + if (inline) mHy(m, 0.5) else 0.0, temperatureSize, DashFontWeight.BOLD,
                withAlpha(temperatureColor, temperatureColor.a * alpha),
                if (inline) DashTextAlign.LEFT else DashTextAlign.RIGHT, monoDigits = true)
        }
    } finally {
        canvas.restore()
    }
}

private fun tireAlertLevel(pressureBar: Double?, temperatureC: Double?): Int = when {
    (pressureBar != null && (pressureBar < 1.55 || pressureBar > 3.35)) ||
        (temperatureC != null && temperatureC >= 62.0) -> 2
    (pressureBar != null && (pressureBar < 1.85 || pressureBar > 3.10)) ||
        (temperatureC != null && temperatureC >= 52.0) -> 1
    else -> 0
}

private fun tirePressureAlertColor(severity: Int, pal: DashThemePalette, normal: DashColor): DashColor =
    when (severity) {
        2 -> pal.accentDanger
        1 -> pal.accentWarn
        else -> normal
    }

fun drawNavViewportWidget(canvas: DashCanvas, slot: SlotPlacement, slideOffsetX: Double) {
    if (!slot.isVisible) return
    canvas.save()
    try {
        canvas.clipRect(slot.rect)
        canvas.drawNavigationViewport(slot.rect.copy(x = slot.rect.x + slideOffsetX), slot.alpha)
    } finally {
        canvas.restore()
    }
}

internal fun batterySourceTag(source: BatterySourceKind, percent: Int?, voltage: Double?): String =
    when (source) {
        BatterySourceKind.SMART_BMS -> "BMS"
        BatterySourceKind.XIAOHA_BLE -> "小哈"
        BatterySourceKind.VOLTAGE_ESTIMATED -> "估算"
        BatterySourceKind.VEHICLE_BLE, BatterySourceKind.DEMO -> "电量"
        else -> if (percent == null && voltage != null) "电压" else "电量"
    }

internal fun gpsSourceLabel(accuracy: Double): String = "GPS ±${fmt0(dMax(1.0, accuracy))}m"

internal fun platformVoltageLabel(): String = "电池电压"


@Suppress("UNUSED_PARAMETER")
internal fun cockpitNavigationMaskRect(slot: DashRect, slideOffsetX: Double): DashRect = slot
