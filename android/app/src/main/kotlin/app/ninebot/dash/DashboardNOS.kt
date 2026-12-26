package app.ninebot.dash

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import com.zyfzsi.ninebotdash.renderer.DashScreenProfile
import com.zyfzsi.ninebotdash.renderer.drawNOSProgress
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt

/** Dashboard effects painted behind the telemetry, and the fixed-artwork Firefly contour. */
internal class DashboardNOS {
    data class Frame(
        val releaseStart: Long,
        val strobeStart: Long,
        val strength: Double,
        val backdropStrength: Double,
        val color: Int,
        val hasWallpaper: Boolean,
        val palette: NitroPalette,
        val strobeDelayMillis: Long,
        val screen: DashScreenProfile
    ) {
        val strobeOnly: Boolean get() = strobeDelayMillis == Dashboard.NOS_STROBE_ONLY_MILLIS

        fun glowIntensity(now: Long): Double {
            if (releaseStart < 0 || now < releaseStart) return 0.0
            val phase = ((now - releaseStart) % Ride.NOS_GLOW_PERIOD_MILLIS) / 1000.0
            return smooth(phase / .17) * (1 - smooth((phase - .21) / .49))
        }
    }

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private var glow = GlowPalette(0xf41944)
    private val keepoutBackgrounds = Path()

    fun drawBackdrop(canvas: Canvas, now: Long, frame: Frame, light: Boolean) {
        val strength = frame.backdropStrength
        if (frame.releaseStart < 0 || now < frame.releaseStart || strength <= 0.0) return
        val intensity = frame.glowIntensity(now)
        if (frame.hasWallpaper && intensity <= 0.0) return
        selectColor(frame.color)
        val screen = frame.screen
        val bottom = screen.height.toFloat()
        val width = screen.width.toFloat()
        paintBackdrop(canvas) {
            canvas.clipRect(0f, screen.topInset.toFloat(), width, bottom)
            screen.floatingKeepout?.let {
                canvas.clipOutRect(it.minX.toFloat(), it.minY.toFloat(), it.maxX.toFloat(), it.maxY.toFloat())
            }
            if (frame.hasWallpaper) {
                val themeOpacity = if (light) DAYLIGHT_OPACITY else 1.0
                drawGlow(strength) { scale ->
                    paint.alpha = (intensity.coerceIn(0.0, 1.0) * themeOpacity * scale * 255).roundToInt()
                    paint.shader = glow.floor
                    canvas.drawRect(0f, bottom - FLOOR_DEPTH, width, bottom, paint)
                    paint.shader = glow.side
                    drawSide(canvas, 0f, 0.52f)
                    drawSide(canvas, width, -0.52f)
                }
            } else {
                drawCenterWave(canvas, now, frame, light)
            }
        }
    }

    fun drawStrobe(canvas: Canvas, now: Long, frame: Frame) {
        if (frame.strobeStart < 0 || now < frame.strobeStart || frame.strength <= 0.0) return
        selectColor(frame.color)
        val screen = frame.screen
        val width = screen.width.toFloat()
        val elapsed = (now - frame.strobeStart) / 1000.0
        val pulse = .5 + .5 * cos(elapsed * 2.2 * 2 * Math.PI)
        paintBackdrop(canvas) {
            canvas.clipRect(0f, screen.topInset.toFloat(), width, screen.height.toFloat())
            screen.floatingKeepout?.let {
                canvas.clipOutRect(it.minX.toFloat(), it.minY.toFloat(), it.maxX.toFloat(), it.maxY.toFloat())
            }
            paint.shader = glow.side
            drawGlow(frame.strength) { scale ->
                paint.alpha = ((.22 + .78 * pulse * pulse) * scale * 255).roundToInt()
                drawSide(canvas, 0f, .16f)
                drawSide(canvas, width, -.16f)
            }
        }
    }

    /** Draws the complete wave for hot themes or extends the native wave through its keepouts. */
    fun drawCenterWaveOverlay(canvas: Canvas, now: Long, frame: Frame, light: Boolean, wholeFrame: Boolean) {
        if (frame.releaseStart < 0 || now < frame.releaseStart || frame.backdropStrength <= 0.0) return
        selectColor(frame.color)
        paintBackdrop(canvas) {
            if (!wholeFrame) {
                val screen = frame.screen
                keepoutBackgrounds.rewind()
                keepoutBackgrounds.addRect(0f, 0f, screen.width.toFloat(), screen.topInset.toFloat(), Path.Direction.CW)
                screen.floatingKeepout?.let {
                    keepoutBackgrounds.addRect(it.minX.toFloat(), it.minY.toFloat(), it.maxX.toFloat(), it.maxY.toFloat(), Path.Direction.CW)
                }
                canvas.clipPath(keepoutBackgrounds)
            }
            drawCenterWave(canvas, now, frame, light)
        }
    }

    private fun selectColor(rgb: Int) {
        if (glow.rgb != rgb) glow = GlowPalette(rgb)
    }

    private inline fun drawGlow(strength: Double, draw: (Double) -> Unit) {
        draw(strength.coerceAtMost(1.0))
        // Composite the excess so that the brightest part of the wave can still get stronger.
        if (strength > 1.0) draw(strength - 1.0)
    }

    private inline fun paintBackdrop(canvas: Canvas, draw: () -> Unit) {
        val saved = canvas.save()
        try {
            paint.style = Paint.Style.FILL
            paint.color = Color.WHITE
            draw()
        } finally {
            paint.shader = null
            paint.alpha = 255
            canvas.restoreToCount(saved)
        }
    }

    private fun drawCenterWave(canvas: Canvas, now: Long, frame: Frame, light: Boolean) {
        val screen = frame.screen
        val width = screen.width.toFloat()
        val height = screen.height.toFloat()
        val period = Ride.NOS_GLOW_PERIOD_MILLIS
        val phase = ((now - frame.releaseStart) % period).toDouble() / period
        val themeOpacity = if (light) DAYLIGHT_OPACITY else 1.0
        val grow = (phase / 0.82).coerceAtMost(1.0)
        val centerGlowExpansion = hypot(screen.width, screen.height) * 0.82
        val radius = (40 + centerGlowExpansion * grow * (2 - grow)).toFloat()
        val rise = (phase / 0.14).coerceAtMost(1.0)
        val fade = ((phase - 0.58) / 0.42).coerceIn(0.0, 1.0)
        val opacity = (0.30 + 0.70 * rise * rise * (3 - 2 * rise)) * (1 - fade * fade * (3 - 2 * fade))
        paint.shader = glow.center
        canvas.translate(width / 2, height / 2)
        canvas.scale(radius, radius)
        drawGlow(frame.backdropStrength) { scale ->
            paint.alpha = (opacity * themeOpacity * scale * 255).roundToInt()
            canvas.drawRect(-1f, -1f, 1f, 1f, paint)
        }
    }

    private fun drawSide(canvas: Canvas, edge: Float, horizontalScale: Float) {
        val saved = canvas.save()
        canvas.translate(edge, 418f)
        canvas.scale(horizontalScale, 1f)
        canvas.drawRect(0f, -SIDE_RADIUS, SIDE_RADIUS, SIDE_RADIUS, paint)
        canvas.restoreToCount(saved)
    }

    fun drawFireflyArc(canvas: Canvas, remaining: Int?, releasing: Boolean, activeColor: Int) {
        val percent = remaining?.coerceIn(0, 100) ?: return
        val ink = if (releasing) activeColor or (0xff shl 24) else 0xffcca5ff.toInt()
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 3.2f
        paint.strokeCap = Paint.Cap.ROUND
        // The projected Firefly artwork uses the same dial centre and logo opening as iOS.
        drawNOSProgress(137.0, 403.0, 233.0..264.0, percent) { from, to, filled ->
            paint.color = ink
            paint.alpha = if (filled) 255 else 71
            canvas.drawArc(fireflyRing, from.toFloat(), (to - from).toFloat(), false, paint)
        }
        paint.style = Paint.Style.FILL
        paint.color = ink
        paint.typeface = nosFont
        paint.textAlign = Paint.Align.CENTER
        paint.textSize = 14f
        canvas.drawText("NOS $percent%", 269f, 388f, paint)
    }

    private class GlowPalette(val rgb: Int) {
        private fun color(alpha: Int) = rgb or (alpha shl 24)
        private val glowColors = intArrayOf(color(0x99), color(0x5e), color(0x1c), rgb)
        val floor = LinearGradient(
            0f, 480f, 0f, 480f - FLOOR_DEPTH,
            intArrayOf(color(0x7d), color(0x3b), color(0x0e), rgb),
            floatArrayOf(0f, 0.27f, 0.62f, 1f), Shader.TileMode.CLAMP
        )
        val side = RadialGradient(-10f, 0f, SIDE_RADIUS, glowColors, glowStops, Shader.TileMode.CLAMP)
        val center = RadialGradient(0f, 0f, 1f, glowColors, glowStops, Shader.TileMode.CLAMP)
    }

    private companion object {
        const val FLOOR_DEPTH = 116f
        const val DAYLIGHT_OPACITY = 0.78
        const val SIDE_RADIUS = 286f
        val glowStops = floatArrayOf(0f, 0.24f, 0.60f, 1f)
        val fireflyRing = RectF(25f, 99f, 343f, 417f)
        val nosFont: Typeface = Typeface.create("sans-serif-black", Typeface.NORMAL)

        fun smooth(value: Double): Double {
            val x = value.coerceIn(0.0, 1.0)
            return x * x * (3 - 2 * x)
        }
    }
}
