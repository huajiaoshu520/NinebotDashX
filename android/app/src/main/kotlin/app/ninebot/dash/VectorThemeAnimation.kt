package app.ninebot.dash

import com.zyfzsi.ninebotdash.renderer.DashCanvas
import com.zyfzsi.ninebotdash.renderer.DashColor
import com.zyfzsi.ninebotdash.renderer.DashFontWeight
import com.zyfzsi.ninebotdash.renderer.DashLineCap
import com.zyfzsi.ninebotdash.renderer.DashLineJoin
import com.zyfzsi.ninebotdash.renderer.DashPath
import com.zyfzsi.ninebotdash.renderer.DashRect
import com.zyfzsi.ninebotdash.renderer.DashTextAlign
import com.zyfzsi.ninebotdash.renderer.generated.DashThemeContext
import com.zyfzsi.ninebotdash.renderer.mixColor
import com.zyfzsi.ninebotdash.renderer.rgba
import com.zyfzsi.ninebotdash.renderer.withAlpha
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin

// Adapted from the NinebotDash vector themes (zyfzsi, 2de45ec), 2026-12-08.
// SPDX-License-Identifier: GPL-3.0-only
internal fun drawVectorThemeAtmosphere(id: String, canvas: DashCanvas, context: DashThemeContext) {
    if (id != "asuka" && id != "gearshift") return
    canvas.save()
    try {
        canvas.scale(context.screen.width / 848, context.screen.height / 480)
        if (id == "asuka") drawAsukaAtmosphere(canvas, context) else drawGearshiftCurtain(canvas, context)
    } finally {
        canvas.restore()
    }
}

internal fun drawVectorThemeAnimation(id: String, canvas: DashCanvas, context: DashThemeContext, darkMap: Boolean) {
    val fx = context.fx
    when (id) {
        "puremap" -> {
            val start = 18.0
            val end = 269.0
            val zero = 89.0
            val blue = if (darkMap) rgba(78.0, 184.0, 255.0) else rgba(30.0, 116.0, 255.0)
            val speedEnd = start + (end - start) * fx.speedFrac
            if (speedEnd > start + 0.25) canvas.drawLine(start, 210.0, speedEnd, 210.0, blue, 2.7)
            val recovery = fx.loadRegenFrac > 0.015
            val amount = if (recovery) fx.loadRegenFrac else fx.loadOutFrac
            val x = if (recovery) zero - (zero - start) * amount else zero + (end - zero) * amount
            val ink = if (recovery) rgba(36.0, 200.0, 144.0) else mixColor(blue, rgba(255.0, 123.0, 68.0), fx.redlineGlow)
            if (abs(x - zero) > 0.25) {
                canvas.drawLine(zero, 372.0, x, 372.0, ink, 2.7)
                canvas.fillCircle(x, 372.0, 2.4, ink)
            }
            val zeroInk = if (darkMap) rgba(210.0, 231.0, 250.0, 0.55) else rgba(42.0, 60.0, 79.0, 0.45)
            canvas.drawLine(zero, 369.0, zero, 375.0, zeroInk, 1.1)
            if (!recovery && fx.loadHoldFrac > 0.04) {
                canvas.fillCircle(zero + (end - zero) * fx.loadHoldFrac, 372.0, 2.2, rgba(255.0, 164.0, 65.0))
            }
        }
        "asuka" -> {
            val regen = fx.loadRegenFrac
            if (regen > 0.015) {
                canvas.drawArc(151.0, 243.0, 126.0, 214 - 68 * regen, 214.0, rgba(100.0, 240.0, 151.0, 0.9), 3.0)
            }
            val phase = fx.ambientPhase * 2 * PI
            val amplitude = 3 + 5 * maxOf(fx.loadOutFrac, regen)
            val wave = DashPath()
            for (index in 0..48) {
                val k = index / 48.0
                val y = 349 + sin(k * 19 - phase) * amplitude * sin(k * PI)
                if (index == 0) wave.moveTo(77.0, y) else wave.lineTo(77 + 104 * k, y)
            }
            val ink = if (regen > 0.015) rgba(107.0, 235.0, 165.0, 0.73) else rgba(255.0, 172.0, 103.0, 0.76)
            canvas.strokePath(wave, ink, 1.45, DashLineCap.ROUND, DashLineJoin.ROUND)
        }
        "gearshift" -> {
            val elapsed = fx.vectorGearTransitionElapsed
            val gear = fx.vectorActiveGearRaw ?: return
            if (elapsed < 0 || elapsed >= 1.18) return
            val phase = elapsed / 1.18
            val strength = minOf(1.0, phase * 10) * (1 - phase).pow(1.3)
            val tint = vectorGearColor(gear)
            val direction = if (gear >= (fx.vectorPreviousGearRaw ?: gear)) 1 else -1
            val label = gearshiftMode(gear)?.label ?: "G$gear"
            for (echo in 1..2) {
                val x = 307 + direction * echo * 38 * phase
                canvas.drawText(label, x, 172.0, 100 + 42 * phase, DashFontWeight.HEAVY,
                    withAlpha(tint, strength * 0.38 / echo), DashTextAlign.CENTER)
            }
            canvas.drawText(label, 307.0, 170.0, 113 + 32 * phase, DashFontWeight.HEAVY,
                rgba(255.0, 248.0, 235.0, strength), DashTextAlign.CENTER, glowColor = withAlpha(tint, strength * 0.8))
        }
    }
}

private fun drawAsukaAtmosphere(canvas: DashCanvas, context: DashThemeContext) {
    val time = context.now % 120
    val load = maxOf(context.fx.loadOutFrac, context.fx.speedFrac * 0.75)
    val pulse = 0.5 + 0.5 * sin(time * 3.8)
    val amber = rgba(255.0, 127.0, 55.0)
    for (ring in 0..1) {
        val radius = (if (ring == 0) 184 else 168) + 3 * sin(time * 2.4 + ring * 1.4)
        val octagon = DashPath()
        for (edge in 0..7) {
            val angle = (edge + 0.5) * PI / 4
            val x = 422 + cos(angle) * radius
            val y = 227 + sin(angle) * radius
            if (edge == 0) octagon.moveTo(x, y) else octagon.lineTo(x, y)
        }
        octagon.close()
        canvas.strokePath(octagon, withAlpha(amber, 0.12 + 0.27 * pulse + 0.22 * load),
            7 + 5 * load, DashLineCap.ROUND, DashLineJoin.ROUND)
    }
    for (index in 0..14) {
        val travel = (time * (22 + (index % 5) * 5) + index * 49) % 360
        val opacity = minOf(travel / 32, (360 - travel) / 55, 1.0) * (0.18 + load * 0.43)
        val x = 230 + (index * 137) % 416 + 14 * sin(time * 2 + index)
        val y = 421 - travel
        val ink = withAlpha(if (index % 3 == 0) rgba(255.0, 221.0, 136.0) else amber, opacity)
        canvas.drawLine(x, y, x + 3, y + 5 + 8 * load, ink, 1.35)
        canvas.fillCircle(x, y, 1.25 + load, ink)
        if (index % 3 == 0) canvas.drawRadialGlow(x, y + 4, 14 + 12 * load, withAlpha(amber, 0.22 * opacity), withAlpha(amber, 0.0))
    }
}

private fun drawGearshiftCurtain(canvas: DashCanvas, context: DashThemeContext) {
    val fx = context.fx
    val gear = fx.vectorActiveGearRaw
    val tint = vectorGearColor(gear ?: 3)
    val time = context.now % 60
    for (line in 0..1) {
        val wave = DashPath()
        for (index in 0..32) {
            val x = index * 26.5
            val y = 345 + line * 12 + sin(x / 99 - time * 1.45 + line * 0.7) * 5
            if (index == 0) wave.moveTo(x, y) else wave.lineTo(x, y)
        }
        canvas.strokePath(wave, withAlpha(tint, 0.14), 1.4, DashLineCap.ROUND, DashLineJoin.ROUND)
    }
    val elapsed = fx.vectorGearTransitionElapsed
    if (gear == null || elapsed < 0 || elapsed >= 1.18) return
    val progress = elapsed / 1.18
    val strength = minOf(1.0, progress * 11) * (1 - progress)
    val glow = mixColor(vectorGearColor(fx.vectorPreviousGearRaw ?: 3), tint, minOf(1.0, progress * 2.5))
    for (side in listOf(-1, 1)) {
        val x = 424 + side * (28 + 464 * progress)
        val ribbon = DashPath()
        ribbon.moveTo(x - 63, 0.0)
        ribbon.lineTo(x + 29, 0.0)
        ribbon.lineTo(x + 134, 480.0)
        ribbon.lineTo(x + 35, 480.0)
        ribbon.close()
        canvas.save()
        canvas.clipPath(ribbon)
        val colors = listOf(withAlpha(glow, 0.0), withAlpha(glow, strength * 0.52), withAlpha(glow, 0.0))
        canvas.fillLinearGradient(DashRect(0.0, 0.0, 848.0, 480.0), x - 30, 0.0, x + 100, 0.0, colors, listOf(0.0, 0.6, 1.0))
        canvas.restore()
    }
}

private fun vectorGearColor(value: Int): DashColor =
    gearshiftMode(value)?.accent ?: rgba(173.0, 155.0, 150.0)

internal data class GearshiftMode(val label: String, val title: String, val accent: DashColor, val slot: Int)

private val gearshiftModes = listOf(
    GearshiftMode("A", "ASSIST", rgba(87.0, 172.0, 234.0), 0),
    GearshiftMode("E", "ECO", rgba(90.0, 231.0, 173.0), 1),
    GearshiftMode("D", "DRIVE", rgba(84.0, 185.0, 255.0), 2),
    GearshiftMode("S", "SPORT", rgba(253.0, 74.0, 41.0), 3),
    GearshiftMode("4", "TURBO", rgba(248.0, 38.0, 102.0), 3),
    GearshiftMode("X1", "CUSTOM X1", rgba(246.0, 150.0, 47.0), 4),
    GearshiftMode("X2", "CUSTOM X2", rgba(202.0, 121.0, 255.0), 5),
)

internal fun gearshiftMode(value: Int): GearshiftMode? = gearshiftModes.getOrNull(value)
