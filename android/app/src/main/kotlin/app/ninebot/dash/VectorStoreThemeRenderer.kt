package app.ninebot.dash

import com.zyfzsi.ninebotdash.core.telemetry.TelemetrySource
import com.zyfzsi.ninebotdash.renderer.DashCanvas
import com.zyfzsi.ninebotdash.renderer.DashColor
import com.zyfzsi.ninebotdash.renderer.DashFontWeight
import com.zyfzsi.ninebotdash.renderer.DashLineCap
import com.zyfzsi.ninebotdash.renderer.DashLineJoin
import com.zyfzsi.ninebotdash.renderer.DashPath
import com.zyfzsi.ninebotdash.renderer.DashRect
import com.zyfzsi.ninebotdash.renderer.DashScreenProfile
import com.zyfzsi.ninebotdash.renderer.DashTextAlign
import com.zyfzsi.ninebotdash.renderer.KeepoutAnchor
import com.zyfzsi.ninebotdash.renderer.drawNOSArc
import com.zyfzsi.ninebotdash.renderer.drawNOSTrack
import com.zyfzsi.ninebotdash.renderer.drawNavViewportWidget
import com.zyfzsi.ninebotdash.renderer.drawTirePressureWidget
import com.zyfzsi.ninebotdash.renderer.fmt0
import com.zyfzsi.ninebotdash.renderer.fmt1
import com.zyfzsi.ninebotdash.renderer.fmt2
import com.zyfzsi.ninebotdash.renderer.fmtSigned2
import com.zyfzsi.ninebotdash.renderer.hashUnit
import com.zyfzsi.ninebotdash.renderer.generated.DashThemeContext
import com.zyfzsi.ninebotdash.renderer.generated.ResponsiveStage
import com.zyfzsi.ninebotdash.renderer.generated.UpperLayoutPolicy
import com.zyfzsi.ninebotdash.renderer.generated.computeScaleMetrics
import com.zyfzsi.ninebotdash.renderer.generated.defaultDOMBootStyle
import com.zyfzsi.ninebotdash.renderer.generated.domBootOpacity
import com.zyfzsi.ninebotdash.renderer.generated.drawDOMBootScreen
import com.zyfzsi.ninebotdash.renderer.generated.drawDOMMotion
import com.zyfzsi.ninebotdash.renderer.generated.drawDOMReadouts
import com.zyfzsi.ninebotdash.renderer.generated.drawMotoGearBadge
import com.zyfzsi.ninebotdash.renderer.generated.drawPapayaWheelGauge
import com.zyfzsi.ninebotdash.renderer.generated.drawStarportSentinelMotion
import com.zyfzsi.ninebotdash.renderer.generated.resolveResponsiveStage
import com.zyfzsi.ninebotdash.renderer.generated.sourceIndicator
import com.zyfzsi.ninebotdash.renderer.mixColor
import com.zyfzsi.ninebotdash.renderer.splitPowerValue
import com.zyfzsi.ninebotdash.renderer.withAlpha
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin

/** Render downloaded scenes into the same software frame used by built-in themes. */
internal object VectorStoreThemeRenderer {
    private const val DESIGN_WIDTH = 848.0
    private const val DESIGN_HEIGHT = 480.0
    private const val DESIGN_TOP = 48.0
    private val designMetrics = computeScaleMetrics(DashScreenProfile.FIVE_INCH)
    private val fallbackDOMBoot = defaultDOMBootStyle()
    private val BLACK = DashColor(0.0, 0.0, 0.0)
    private val WHITE = DashColor(255.0, 255.0, 255.0)
    private val NOS_LABEL = DashColor(247.0, 251.0, 255.0)
    private val NOS_TRACK = DashColor(22.0, 32.0, 44.0)
    private val TIRE_WARNING = DashColor(255.0, 180.0, 85.0)
    private val TIRE_DANGER = DashColor(255.0, 71.0, 85.0)
    private val DESIGN_FRAME = DashRect(0.0, 0.0, DESIGN_WIDTH, DESIGN_HEIGHT)
    @JvmStatic
    fun usesFullMap(themeId: String, theme: VectorStoreTheme?): Boolean =
        themeId.removePrefix(ThemeStore.PREFIX) == "puremap" && theme?.schema == 3 && theme.navigation

    fun draw(canvas: DashCanvas, theme: VectorStoreTheme, ctx: DashThemeContext,
             hasNOSWallpaper: Boolean, themeId: String, fullMap: Boolean, darkMap: Boolean) {
        val bootStyle = if (themeId == "dom") theme.domBoot ?: fallbackDOMBoot else null
        val bootOpacity = bootStyle?.let { domBootOpacity(ctx, it) } ?: 0.0
        if (bootStyle != null && bootOpacity >= 1.0) {
            drawDOMBootScreen(canvas, ctx, bootOpacity, bootStyle)
            return
        }

        val stage = resolveResponsiveStage(ctx, UpperLayoutPolicy.SWAP_UPPER_LEFT_WIDGET)
        val work = stage.workRect
        val lowerCard = ctx.screen.floatingAnchor == KeepoutAnchor.BOTTOM_LEFT ||
            ctx.screen.floatingAnchor == KeepoutAnchor.BOTTOM_RIGHT
        val left = if (lowerCard) stage.lowerLeftSlot.rect.minX else work.minX
        val right = if (lowerCard) stage.lowerRightSlot.rect.maxX else work.maxX
        val sx = (right - left) / DESIGN_WIDTH
        val sy = work.height / (DESIGN_HEIGHT - DESIGN_TOP)
        if (sx <= 0 || sy <= 0) return
        val screen = ctx.screen
        val bounds = DashRect(0.0, 0.0, screen.width, screen.height)
        val authoredBackdrop = theme.schema == 3
        val mechBackdrop = if ((themeId == "starport-sentinel" || themeId == "dom") && authoredBackdrop) {
            (theme.layers.firstOrNull() as? VectorStoreTheme.SpriteCycle)?.takeIf {
                it.frames.size == 1 && it.box == DESIGN_FRAME
            }
        } else null
        val frame = Frame(themeId, canvas, theme, ctx, stage, left, sx, hasNOSWallpaper, fullMap, darkMap)
        canvas.fillRect(bounds, when {
            darkMap -> DashColor(12.0, 21.0, 29.0)
            fullMap -> DashColor(228.0, 230.0, 218.0)
            else -> BLACK
        })
        canvas.save()
        try {
            if (authoredBackdrop && !darkMap) {
                canvas.save()
                try {
                    if (canvas.hasWallpaper) {
                        canvas.save()
                        try {
                            if (!fullMap) canvas.clipRect(DashRect(0.0, screen.topInset, screen.width, screen.height - screen.topInset))
                            canvas.drawWallpaper()
                        } finally {
                            canvas.restore()
                        }
                    }
                    canvas.scale(screen.width / DESIGN_WIDTH, screen.height / DESIGN_HEIGHT)
                    frame.replay(theme.background)
                    // Character ornaments continue behind the vehicle card with the backdrop.
                    frame.drawCharacterScenery()
                    if (mechBackdrop != null) {
                        frame.replay(listOf(mechBackdrop))
                        if (bootStyle != null) {
                            drawDOMMotion(canvas, ctx)
                        } else {
                            drawStarportSentinelMotion(canvas, ctx)
                        }
                    }
                } finally {
                    canvas.restore()
                }
            }
            if (fullMap) {
                drawNavViewportWidget(canvas, stage.navSlot.copy(rect = bounds), 0.0)
            }
            // Cover the complete map before clipping the instrument readings.
            val mapFeather = if (fullMap) theme.layers.firstOrNull() as? VectorStoreTheme.PaintLinear else null
            if (mapFeather != null && !darkMap) {
                canvas.save()
                try {
                    canvas.scale(screen.width / DESIGN_WIDTH, screen.height / DESIGN_HEIGHT)
                    frame.replay(listOf(mapFeather))
                } finally {
                    canvas.restore()
                }
            }
            if (darkMap) {
                val width = screen.width * 0.44
                val tint = DashColor(4.0, 9.0, 15.0)
                canvas.fillLinearGradient(DashRect(0.0, 0.0, width, screen.height), 0.0, 0.0, width, 0.0,
                    listOf(withAlpha(tint, .90), withAlpha(tint, .75), withAlpha(tint, 0.0)), listOf(0.0, .60, 1.0))
            }
            if (!authoredBackdrop) {
                if (canvas.hasWallpaper) {
                    canvas.drawWallpaper()
                } else if (theme.background.isNotEmpty()) {
                    canvas.save()
                    try {
                        canvas.scale(screen.width / DESIGN_WIDTH, screen.height / DESIGN_HEIGHT)
                        frame.replay(theme.background)
                    } finally {
                        canvas.restore()
                    }
                }
            }
            drawVectorThemeAtmosphere(themeId, canvas, ctx)
            canvas.clipOutNinebotKeepouts()
            if (!authoredBackdrop) canvas.drawNOSBackdrop()
            canvas.save()
            try {
                canvas.translate(left, work.y - DESIGN_TOP * sy)
                canvas.scale(sx, sy)
                val artworkLayers = if (mapFeather != null || mechBackdrop != null) 1 else 0
                val readings = theme.layers.subList(artworkLayers, theme.layers.size)
                frame.replay(readings, skipCharacterScenery = true)
                if (themeId == "dom") {
                    drawDOMReadouts(canvas, ctx)
                }
                drawVectorThemeAnimation(themeId, canvas, ctx, darkMap)
                frame.drawCharacterSpeedHistory()
                frame.drawCharacterIndicators()
                if (themeId == "gearshift" && ctx.fx.loadHoldFrac > 0.04) {
                    val x = 203 + 626 * ctx.fx.loadHoldFrac.coerceIn(0.0, 1.0)
                    canvas.drawRadialGlow(x, 356.5, 10.0, DashColor(255.0, 227.0, 179.0, .58), DashColor(255.0, 139.0, 74.0, 0.0))
                    canvas.drawLine(x+1.5, 351.0, x-1.5, 362.0, DashColor(255.0, 252.0, 242.0, .96), 2.2, DashLineCap.ROUND)
                }
                if (fullMap && theme.layers.any { it is VectorStoreTheme.Reading && it.key == VectorStoreTheme.Value.LOAD_LABEL }) {
                    frame.drawMapHeading()
                }
            } finally {
                canvas.restore()
            }
            if (theme.navigation && !fullMap) {
                val viewport = theme.navigationFrame
                if (viewport == null) {
                    drawNavViewportWidget(canvas, stage.navSlot, stage.navSlideOffsetX)
                } else {
                    val translated = viewport.copy(x = viewport.x + stage.navSlideOffsetX)
                    drawNavViewportWidget(canvas, stage.navSlot.copy(rect = translated), 0.0)
                }
            }
        } finally {
            canvas.restore()
        }
        if (bootStyle != null && bootOpacity > 0.0) {
            drawDOMBootScreen(canvas, ctx, bootOpacity, bootStyle)
        }
    }

    private class Frame(
        val themeId: String,
        val canvas: DashCanvas,
        val theme: VectorStoreTheme,
        val ctx: DashThemeContext,
        val stage: ResponsiveStage,
        val left: Double,
        val sx: Double,
        hasNOSWallpaper: Boolean,
        val fullMap: Boolean,
        val darkMap: Boolean
    ) {
        private val s = ctx.s
        private val nosPulse = if (s.nosReleasing && !hasNOSWallpaper) s.nosGlowIntensity.coerceIn(0.0, 1.0) else 0.0
        private val splitLoad by lazy(LazyThreadSafetyMode.NONE, ::currentLoad)
        private val usesMechanicalPowerDial = themeId == "studio4580012345" || themeId == "papaya720"
        private val isCharacterTheme = themeId == "bigfish" || themeId == "claudenoble" || themeId == "hajimiao"

        private data class CharacterInk(val top: DashColor, val mist: DashColor, val warmth: DashColor, val glow: DashColor)

        private val characterInk by lazy(LazyThreadSafetyMode.NONE) {
            when (themeId) {
                "claudenoble" -> CharacterInk(DashColor(255.0, 250.0, 242.0), DashColor(255.0, 225.0, 167.0),
                    DashColor(255.0, 209.0, 129.0), DashColor(255.0, 157.0, 62.0))
                "hajimiao" -> CharacterInk(DashColor(252.0, 249.0, 255.0), DashColor(176.0, 233.0, 255.0),
                    DashColor(255.0, 187.0, 143.0), DashColor(193.0, 139.0, 255.0))
                else -> CharacterInk(DashColor(246.0, 252.0, 255.0), DashColor(191.0, 241.0, 255.0),
                    DashColor(216.0, 234.0, 150.0), DashColor(119.0, 205.0, 255.0))
            }
        }

        private val hasSpeed = s.speedKmh >= 0 && s.speedKmh.isFinite() && (
            s.isSimulated || s.telemetrySource == TelemetrySource.DEMO ||
                if (s.telemetrySource == TelemetrySource.GPS_IMU) s.hasGPSFix else s.bleConnected
            )

        fun replay(ops: List<VectorStoreTheme.Op>, skipCharacterScenery: Boolean = false) {
            for (op in ops) {
                if (skipCharacterScenery && isCharacterTheme && op is VectorStoreTheme.PathCycle) continue
                when (op) {
                    is VectorStoreTheme.Rect -> canvas.fillRect(op.frame, op.color)
                    is VectorStoreTheme.FillPath -> canvas.fillPath(theme.paths[op.path], color(op.paint))
                    is VectorStoreTheme.StrokePath -> canvas.strokePath(theme.paths[op.path], op.color, op.width,
                        DashLineCap.ROUND, DashLineJoin.ROUND)
                    is VectorStoreTheme.Circle -> canvas.fillCircle(op.x, op.y, op.radius, op.color)
                    is VectorStoreTheme.Line -> {
                        if (!isCharacterTheme || op.paint.signal != VectorStoreTheme.Signal.DRIVE) {
                            canvas.drawLine(op.x1, op.y1, op.x2, op.y2, color(op.paint), op.width)
                        }
                    }
                    is VectorStoreTheme.Text -> text(op.text, op.style)
                    is VectorStoreTheme.Reading -> reading(op)
                    is VectorStoreTheme.Speed -> speed(op)
                    is VectorStoreTheme.Power -> power(op)
                    is VectorStoreTheme.SpriteCycle -> {
                    val elapsed = ctx.now
                    val opacity = spriteOpacity(op)
                    if (elapsed.isFinite() && elapsed >= 0.0 && opacity > 0.005) {
                        val phase = elapsed % (op.frames.size / op.fps)
                        val index = (phase * op.fps).toInt().coerceAtMost(op.frames.lastIndex)
                        val lean = if (isCharacterTheme && op.maximumSpeed.isFinite()) {
                            (ctx.fx.loadOutFrac - ctx.fx.loadRegenFrac) * 3.5
                        } else 0.0
                        op.sheet?.let { canvas.drawThemeFrame(it, op.frames[index], op.box.copy(x = op.box.x + lean), opacity) }
                    }
                }
                is VectorStoreTheme.PathCycle -> {
                    val elapsed = ctx.now
                    if (elapsed.isFinite() && elapsed >= 0.0) {
                        val phase = elapsed % (op.frames.size / op.fps)
                        val index = (phase * op.fps).toInt().coerceAtMost(op.frames.lastIndex)
                        canvas.fillPath(theme.paths[op.frames[index]], op.color)
                    }
                }
                is VectorStoreTheme.Needle -> {
                        val fraction = if (usesMechanicalPowerDial) ctx.fx.powerDialNeedleFrac
                            else s.vehiclePowerWatts?.let { (it.coerceAtLeast(0.0) % op.span) / op.span }
                                ?: abs(s.longitudinalG).coerceAtMost(1.0)
                        val angle = Math.toRadians(op.start + op.sweep * fraction)
                        val dx = cos(angle)
                        val dy = sin(angle)
                        if (themeId == "papaya720") {
                            val blade = DashPath()
                            val heel = op.radius * 62 / 99
                            val shoulder = op.radius * 67 / 99
                            val halfWidth = op.width / 2
                            blade.moveTo(op.x + dx * op.radius, op.y + dy * op.radius)
                            blade.lineTo(op.x + dx * shoulder - dy * halfWidth, op.y + dy * shoulder + dx * halfWidth)
                            blade.lineTo(op.x + dx * heel, op.y + dy * heel)
                            blade.lineTo(op.x + dx * shoulder + dy * halfWidth, op.y + dy * shoulder - dx * halfWidth)
                            blade.close()
                            canvas.fillPath(blade, op.color)
                            val highlightStart = op.radius * 68 / 99
                            val highlightEnd = op.radius * 97 / 99
                            canvas.drawLine(op.x + dx * highlightStart, op.y + dy * highlightStart,
                                op.x + dx * highlightEnd, op.y + dy * highlightEnd,
                                DashColor(255.0, 230.0, 174.0), op.width / 5.4, DashLineCap.ROUND)
                        } else {
                            canvas.drawLine(op.x, op.y, op.x + op.radius * dx, op.y + op.radius * dy,
                                op.color, op.width, DashLineCap.ROUND)
                        }
                    }
                    is VectorStoreTheme.Portrait -> portrait(op)
                    is VectorStoreTheme.Tires -> {
                        if (themeId == "papaya720") {
                            drawPapayaWheelGauge(canvas, op.frame, ctx)
                            continue
                        }
                        val light = fullMap && !darkMap
                        val accent = if (fullMap) DashColor(60.0, 135.0, 255.0) else op.color
                        val primary = if (light) op.color else DashColor(247.0, 249.0, 253.0)
                        val detail = if (light) op.color else DashColor(193.0, 208.0, 229.0)
                        val palette = storeTirePalette(if (light) WHITE else BLACK, primary).copy(
                            textSecondary = detail, textMuted = detail, accentPrimary = accent
                        )
                        drawTirePressureWidget(canvas, op.frame, ctx, palette, designMetrics,
                            chineseLabels = themeId == "dom")
                    }
                    is VectorStoreTheme.NosTrack -> drawNOSTrack(canvas, ctx, op.x1, op.y1, op.x2, op.y2,
                        op.labelX, op.labelY)
                    is VectorStoreTheme.NosArc -> drawNOSArc(canvas, ctx, op.cx, op.cy, op.radius, op.start, op.end,
                        op.labelX, op.labelY)
                    is VectorStoreTheme.PaintLinear -> linear(op)
                    is VectorStoreTheme.PaintRadial -> radial(op)
                    is VectorStoreTheme.PaintStroke -> canvas.strokePath(theme.paths[op.path], color(op.color), op.width,
                        DashLineCap.ROUND, DashLineJoin.ROUND)
                    is VectorStoreTheme.NosBar -> nosBar(op)
                    is VectorStoreTheme.BatteryBar -> ctx.battery.percent?.let { batteryBar(op, it) }
                }
            }
        }

        private fun color(paint: VectorStoreTheme.Paint): DashColor {
            val load = when (paint.signal) {
                VectorStoreTheme.Signal.DRIVE -> ctx.fx.loadOutFrac
                VectorStoreTheme.Signal.REGEN -> ctx.fx.loadRegenFrac
                VectorStoreTheme.Signal.SPEED -> s.speedKmh.takeIf { hasSpeed }
                VectorStoreTheme.Signal.SPEED_RATIO -> (s.speedKmh / s.maxScaleKmh.coerceAtLeast(1.0)).takeIf { hasSpeed }
                VectorStoreTheme.Signal.POWER -> s.vehiclePowerWatts
                VectorStoreTheme.Signal.CHARGE -> ctx.battery.percent?.toDouble()
                VectorStoreTheme.Signal.VOLTAGE -> s.vehicleBatteryVoltage
                VectorStoreTheme.Signal.RANGE -> s.vehicleRangeKm
                VectorStoreTheme.Signal.ACCELERATION -> s.longitudinalG
                VectorStoreTheme.Signal.NOS -> s.nosPercent?.toDouble()
                VectorStoreTheme.Signal.GEAR_MATCH -> {
                    val gear = (if (themeId == "gearshift") gearshiftGear() else s.vehicleGear) ?: return paint.color
                    return if (kotlin.math.abs(gear / 15.0 - paint.threshold) < 0.0001) paint.active else paint.color
                }
                VectorStoreTheme.Signal.GEAR_FLASH -> return mixColor(paint.color, paint.active, s.vehicleGearFlash.coerceIn(0.0, 1.0))
                null -> return paint.color
            }
            val value = load?.takeIf { it.isFinite() }?.let { it * paint.scale + paint.offset }
            return if (value != null && value.isFinite() && value > paint.threshold) paint.active else paint.color
        }

        private fun color(paint: VectorStoreTheme.PaintColor): DashColor {
            val base = if ((s.vehiclePowerWatts ?: 0.0) < 0.0) paint.regen else paint.normal
            return mixColor(base, paint.nos, nosPulse)
        }

        private fun linear(op: VectorStoreTheme.PaintLinear) {
            if (darkMap) return
            canvas.save()
            try {
                canvas.clipPath(theme.paths[op.path])
                canvas.fillLinearGradient(DESIGN_FRAME, op.x1, op.y1, op.x2, op.y2,
                    op.stops.map { color(it.color) }, op.stops.map { it.position })
            } finally {
                canvas.restore()
            }
        }

        private fun radial(op: VectorStoreTheme.PaintRadial) {
            canvas.save()
            try {
                canvas.clipPath(theme.paths[op.path])
                canvas.translate(op.cx, op.cy)
                canvas.scale(op.rx, op.ry)
                canvas.drawRadialGradient(0.0, 0.0, 1.0, op.stops.map { color(it.color) },
                    op.stops.map { it.position })
            } finally {
                canvas.restore()
            }
        }

        private fun nosBar(op: VectorStoreTheme.NosBar) {
            val percent = s.nosPercent ?: return
            val fill = mixColor(op.base, op.active, nosPulse)
            val label = mixColor(NOS_LABEL, op.active, nosPulse)
            text("NOS", op.labelX, op.labelY, op.labelSize, label, DashTextAlign.LEFT, 0.0)
            val box = op.frame
            val radius = minOf(1.5, box.width / 2, box.height / 2)
            canvas.drawPill(box, NOS_TRACK, NOS_TRACK, radius)
            val width = box.width * percent.coerceIn(0, 100) / 100
            if (width <= 0) return
            val progress = box.copy(width = width)
            val halo = DashRect(box.x - 2, box.y - 2, width + 4, box.height + 4)
            val shimmer = withAlpha(fill, 0.19 + 0.15 * nosPulse)
            canvas.drawPill(halo, shimmer, shimmer, 2.0)
            val core = mixColor(fill, WHITE, 0.68)
            val edge = mixColor(fill, BLACK, 0.26)
            canvas.fillLinearGradient(progress, progress.x, progress.minY, progress.x, progress.maxY,
                listOf(edge, core, edge), listOf(0.0, 0.38, 1.0))
        }

        private fun batteryBar(op: VectorStoreTheme.BatteryBar, percent: Int) {
            val box = op.frame
            val radius = minOf(box.width, box.height) / 2
            canvas.drawPill(box, op.active, op.active, radius)
            val width = box.width * percent.coerceIn(0, 100) / 100
            if (width <= 0) return
            canvas.drawPill(box.copy(width = width), op.base, op.base, minOf(radius, width / 2))
            if (themeId == "gearshift" && width > 2) {
                canvas.fillCircle(box.x + width, box.midY, 2.6, DashColor(255.0, 255.0, 255.0, .92))
            }
        }

        private fun reading(op: VectorStoreTheme.Reading) {
            if (op.key == VectorStoreTheme.Value.VEHICLE_GEAR) {
                if (themeId == "gearshift") {
                    drawGearshiftGear(op.style.x, op.style.y)
                    return
                }
                if (themeId == "papaya720") {
                    val height = op.style.size * 1.76
                    val badgeWidth = op.fitWidth + 9
                    drawMotoGearBadge(canvas, op.style.x - (badgeWidth + height * 0.165) * 0.5,
                        op.style.y - height * 0.5, badgeWidth, height, true, ctx)
                    return
                }
            }
            val tires = s.tirePressure
            val value = when (op.key) {
                VectorStoreTheme.Value.DURATION -> s.formattedDuration
                VectorStoreTheme.Value.SPEED_KPH -> if (hasSpeed) fmt0(s.speedKmh) else "—"
                VectorStoreTheme.Value.VEHICLE_GEAR -> s.vehicleGear?.let { gear ->
                    when (gear) { 0 -> "A"; 1 -> "E"; 2 -> "D"; 3 -> "S"; 4 -> "4"; 5 -> "X1"; 6 -> "X2"; else -> "G$gear" }
                } ?: return
                VectorStoreTheme.Value.AVERAGE_KPH -> if (themeId == "papaya720") fmt0(s.avgSpeedKmh) else fmt1(s.avgSpeedKmh) + " km/h"
                VectorStoreTheme.Value.VIRTUAL_POWER_GEAR -> if (usesMechanicalPowerDial) {
                    val g = ctx.fx.powerDialGSmooth
                    if (s.vehiclePowerWatts != null) {
                        if (ctx.fx.powerDialRegenActive) "REG" else ctx.fx.virtualPowerGear.toString()
                    } else fmtSigned2(if (abs(g) < 0.005) 0.0 else g) + "G"
                } else s.vehiclePowerWatts?.let {
                    if (it < 0) "REG" else fmt0(kotlin.math.floor(it / 1000) + 1)
                } ?: String.format(java.util.Locale.US, "%+.2f G", s.longitudinalG)
                VectorStoreTheme.Value.PEAK -> peak()
                VectorStoreTheme.Value.PEAK_KM -> peak() + " km/h"
                VectorStoreTheme.Value.DISTANCE -> fmt1(s.tripDistanceKm) + if (themeId == "papaya720") "" else " km"
                VectorStoreTheme.Value.VOLTAGE -> ctx.battery.voltageText ?: return
                VectorStoreTheme.Value.LOAD_LABEL -> if (ctx.fx.powerMix > 0.5) "功率" else "纵向 G"
                VectorStoreTheme.Value.POWER_SIGN -> splitLoad.sign ?: return
                VectorStoreTheme.Value.POWER_NUMBER -> splitLoad.number
                VectorStoreTheme.Value.POWER_UNIT -> splitLoad.unit
                VectorStoreTheme.Value.POWER_CAPTION -> splitLoad.caption
                VectorStoreTheme.Value.BATTERY_PERCENT -> ctx.battery.percent?.let { "$it%" }
                    ?: ctx.battery.voltageText ?: "—"
                VectorStoreTheme.Value.RANGE -> s.vehicleRangeKm?.let { fmt1(it) + " km" } ?: "—"
                VectorStoreTheme.Value.FRONT_PRESSURE -> tires.frontPressureBar?.let(::fmt1) ?: "—"
                VectorStoreTheme.Value.FRONT_TEMPERATURE -> tires.frontTemperatureC?.let { fmt0(it) + " °C" } ?: "—"
                VectorStoreTheme.Value.REAR_PRESSURE -> tires.rearPressureBar?.let(::fmt1) ?: "—"
                VectorStoreTheme.Value.REAR_TEMPERATURE -> tires.rearTemperatureC?.let { fmt0(it) + " °C" } ?: "—"
            }
            val fit = if (op.fitWidth > 0) op.fitWidth / (value.length * op.lengthScale + op.padding)
                      else op.style.size
            val style = op.style
            val y = style.y + (op.navYOffset ?: 0.0) * stage.navMixEase
            if (themeId == "gearshift" && op.key == VectorStoreTheme.Value.SPEED_KPH) {
                val phase = (ctx.fx.vectorGearTransitionElapsed / 1.18).coerceIn(0.0, 1.0)
                val opacity = 1 - minOf(1.0, phase * 10) * (1 - phase).pow(1.3)
                text(value, style.x, y, minOf(style.size, fit), withAlpha(style.color, opacity), style.align, style.skew)
                return
            }
            if (themeId == "aurorachord" && op.key == VectorStoreTheme.Value.SPEED_KPH) {
                canvas.drawGradientText(value, style.x, y, minOf(style.size, fit),
                    listOf(DashColor(254.0, 255.0, 255.0), DashColor(221.0, 246.0, 255.0), DashColor(142.0, 205.0, 236.0)),
                    DashColor(72.0, 192.0, 235.0, .34), style.skew, style.align)
                return
            }
            if (op.key == VectorStoreTheme.Value.SPEED_KPH && isCharacterTheme) {
                val ink = characterInk
                val heat = ctx.fx.redlineGlow.coerceIn(0.0, 1.0)
                canvas.drawGradientText(value, style.x, y, minOf(style.size, fit),
                    listOf(ink.top, mixColor(ink.mist, ink.top, 0.44),
                        mixColor(ink.warmth, DashColor(255.0, 89.0, 117.0), heat * 0.75)),
                    withAlpha(ink.glow, 0.53), style.skew, style.align, kern = -1.6)
                return
            }
            text(value, style.x, y, minOf(style.size, fit), valueColor(op.key, style.color), style.align, style.skew)
        }

        private data class Load(val sign: String?, val number: String, val unit: String, val caption: String)

        private fun currentLoad(): Load {
            val watts = s.vehiclePowerWatts
            if (watts != null && watts.isFinite()) {
                val parts = splitPowerValue(watts, s.powerDisplay, compact = false)
                val negative = parts.value.startsWith('-')
                val number = parts.value.removePrefix("-")
                val sign = if (number == "0") null else if (negative) "−" else "+"
                return Load(sign, number, parts.unit, "POWER ${parts.unit}")
            }
            val g = s.longitudinalG
            if (!g.isFinite() || abs(g) < 0.03) return Load(null, "0.00", "G", "纵向 G")
            return Load(if (g < 0) "−" else "+", fmt2(abs(g)), "G", if (g < 0) "减速 G" else "加速 G")
        }

        private fun valueColor(key: VectorStoreTheme.Value, fallback: DashColor): DashColor {
            val tires = s.tirePressure
            val level = when (key) {
                VectorStoreTheme.Value.VIRTUAL_POWER_GEAR -> {
                    return if (usesMechanicalPowerDial && (ctx.fx.powerDialRegenActive ||
                        (s.vehiclePowerWatts == null && ctx.fx.powerDialGSmooth < -0.03))) {
                        DashColor(182.0, 248.0, 212.0)
                    } else fallback
                }
                VectorStoreTheme.Value.FRONT_PRESSURE -> Ride.TireReadings.alertLevel(
                    tires.frontPressureBar ?: return fallback, tires.frontTemperatureC ?: Double.NaN)
                VectorStoreTheme.Value.REAR_PRESSURE -> Ride.TireReadings.alertLevel(
                    tires.rearPressureBar ?: return fallback, tires.rearTemperatureC ?: Double.NaN)
                VectorStoreTheme.Value.FRONT_TEMPERATURE ->
                    Ride.TireReadings.alertLevel(Double.NaN, tires.frontTemperatureC ?: Double.NaN)
                VectorStoreTheme.Value.REAR_TEMPERATURE ->
                    Ride.TireReadings.alertLevel(Double.NaN, tires.rearTemperatureC ?: Double.NaN)
                else -> return fallback
            }
            return when (level) {
                2 -> TIRE_DANGER
                1 -> TIRE_WARNING
                else -> fallback
            }
        }

        private fun peak(): String {
            val peak = if (hasSpeed) maxOf(s.maxSpeedKmh, s.speedKmh) else s.maxSpeedKmh
            return if (peak > 0 || (hasSpeed && peak == 0.0)) fmt1(peak) else "--"
        }

        private fun text(value: String, style: VectorStoreTheme.TextStyle, size: Double = style.size) {
            text(value, style.x, style.y, size, style.color, style.align, style.skew)
        }

        private fun text(value: String, x: Double, y: Double, size: Double, color: DashColor, align: DashTextAlign, skew: Double) {
            if (value.isEmpty() || size < 0.1) return
            canvas.drawText(value, x, y, size, DashFontWeight.HEAVY, if (darkMap) withAlpha(WHITE, color.a) else color, align, monoDigits = true, skew = skew)
        }

        private fun spriteOpacity(op: VectorStoreTheme.SpriteCycle): Double {
            if (isCharacterTheme) {
                when {
                    op.minimumSpeed == 0.0 && op.maximumSpeed == 25.0 -> return ctx.fx.characterWeights[0]
                    op.minimumSpeed == 25.0 && op.maximumSpeed == 50.0 -> return ctx.fx.characterWeights[1]
                    op.minimumSpeed == 50.0 && op.maximumSpeed >= 300.0 -> return ctx.fx.characterWeights[2]
                }
            }
            val speed = if (hasSpeed) s.speedKmh else 0.0
            return if (speed >= op.minimumSpeed && speed < op.maximumSpeed) 1.0 else 0.0
        }

        fun drawCharacterScenery() {
            if (!isCharacterTheme) return
            val time = ctx.now
            if (!time.isFinite()) return
            val ink = characterInk
            drawCharacterHalo(time)
            val count = if (themeId == "bigfish") 18 else 14
            for (index in 0 until count) {
                val seed = hashUnit(index, 389)
                val rate = 0.25 + 0.50 * hashUnit(index, 461)
                val age = (hashUnit(index, 271) + time * 0.05 * rate) % 1
                val x = hashUnit(index, 131) * 848 + sin(time * 1.8 + index * 1.3) * 8
                val y = (if (themeId == "claudenoble") age else 1 - age) * 500 - 10
                val dim = if (y > 420) 0.18 else 1.0
                val radius = 3 + 6 * seed
                val color = withAlpha(if (index % 2 == 0) ink.glow else ink.warmth, (0.22 + 0.30 * seed) * dim)
                if (themeId == "bigfish") {
                    canvas.drawArc(x, y, radius, 0.0, 360.0, color, 1.2, DashLineCap.ROUND)
                    canvas.fillCircle(x - radius * 0.34, y - radius * 0.34, radius * 0.18, withAlpha(ink.top, 0.36 * dim))
                    continue
                }
                val path = DashPath()
                if (themeId == "hajimiao") {
                    path.moveTo(x, y + 0.84 * radius)
                    path.quadTo(x - 1.24 * radius, y + 0.08 * radius, x - 0.90 * radius, y - 0.56 * radius)
                    path.quadTo(x - 0.54 * radius, y - 1.04 * radius, x, y - 0.34 * radius)
                    path.quadTo(x + 0.54 * radius, y - 1.04 * radius, x + 0.90 * radius, y - 0.56 * radius)
                    path.quadTo(x + 1.24 * radius, y + 0.08 * radius, x, y + 0.84 * radius)
                    canvas.strokePath(path, color, 1.2, DashLineCap.ROUND, DashLineJoin.ROUND)
                } else {
                    val angle = time * (0.8 + seed) + index
                    val dx = radius * cos(angle)
                    val dy = radius * sin(angle)
                    path.moveTo(x - dx, y - dy)
                    path.quadTo(x - 0.52 * dy, y + 0.52 * dx, x + dx, y + dy)
                    path.quadTo(x + 0.52 * dy, y - 0.52 * dx, x - dx, y - dy)
                    path.close()
                    canvas.fillPath(path, color)
                }
            }
            for (index in 0 until 20) {
                val x = (0.03 + 0.94 * hashUnit(index, 503)) * 848
                val y = (0.03 + 0.92 * hashUnit(index, 607)) * 480
                val pulse = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * (2.1 + 2.2 * hashUnit(index, 709)) + index * 1.7))
                val radius = (2.5 + 4.8 * hashUnit(index, 809)) * (0.72 + 0.38 * pulse)
                val path = DashPath()
                path.moveTo(x, y - radius)
                path.quadTo(x + radius * 0.16, y - radius * 0.16, x + radius, y)
                path.quadTo(x + radius * 0.16, y + radius * 0.16, x, y + radius)
                path.quadTo(x - radius * 0.16, y + radius * 0.16, x - radius, y)
                path.quadTo(x - radius * 0.16, y - radius * 0.16, x, y - radius)
                path.close()
                canvas.fillPath(path, withAlpha(ink.warmth, (0.26 + 0.52 * pulse) * if (y > 420) 0.18 else 1.0))
            }
        }

        private fun drawCharacterHalo(time: Double) {
            val ink = characterInk
            val intensity = 0.4 + 0.6 * ctx.fx.characterWeights[2]
            val angle = (time * if (themeId == "hajimiao") -18.3 else 15.5) % 360
            val haloRadius = if (themeId == "claudenoble") 125.0 else 122.0
            val pulse = 0.5 + 0.5 * sin(time * 2.4)
            val glow = withAlpha(ink.glow, (0.16 + 0.23 * pulse) * intensity)
            for (offset in listOf(0.0, 180.0)) {
                canvas.drawArc(479.0, 182.0, haloRadius, angle + offset, angle + offset + 52,
                    glow, 2.0, DashLineCap.ROUND)
            }
            val highlights = withAlpha(ink.warmth, (0.21 + 0.36 * pulse) * intensity)
            for (index in 0 until 8) {
                val a = Math.toRadians(angle + index * 45)
                val x = 479 + haloRadius * cos(a)
                val y = 182 + haloRadius * sin(a)
                canvas.fillCircle(x, y, if (index % 2 == 0) 2.7 else 1.7, highlights)
            }
        }

        private fun drawCharacterLoadArc() {
            val fx = ctx.fx
            val ink = characterInk
            val start = 148.0
            val span = 244.0
            val radius = 88.0
            val mint = DashColor(99.0, 242.0, 196.0)
            val brake = DashColor(255.0, 119.0, 128.0)
            fun arc(r: Double, from: Double, to: Double, color: DashColor, width: Double) {
                canvas.drawArc(185.0, 233.0, r, from, to, color, width, DashLineCap.ROUND)
            }
            arc(radius, start, start + span, withAlpha(ink.mist, 0.16), 3.2)
            val power = fx.powerMix.coerceIn(0.0, 1.0)
            if (power > 0.02) {
                val isRegen = fx.loadRegenFrac > 0.02
                val load = if (isRegen) fx.loadRegenFrac * 0.78 else fx.loadOutFrac
                if (load > 0.02) {
                    val color = if (isRegen) mint else mixColor(ink.warmth, brake, fx.redlineGlow)
                    arc(radius, start, start + span * load, withAlpha(color, 0.90 * power), 4.2)
                }
            }
            if (power < 0.98) {
                val load = maxOf(fx.loadOutFrac, fx.loadRegenFrac)
                if (load > 0.02) {
                    val center = start + span / 2
                    val length = span * 0.46 * load
                    val isBraking = fx.loadRegenFrac > fx.loadOutFrac
                    arc(radius, if (isBraking) center - length else center, if (isBraking) center else center + length,
                        withAlpha(if (isBraking) brake else mint, 0.92 * (1 - power)), 4.2)
                }
            }
            val rotation = (ctx.now * 34) % 360
            arc(radius * 0.88, rotation, rotation + 54, withAlpha(ink.mist, 0.34), 1.4)
            arc(radius * 0.88, rotation + 180, rotation + 234, withAlpha(ink.glow, 0.34), 1.4)
        }

        fun drawCharacterIndicators() {
            if (!isCharacterTheme) return
            val ink = characterInk
            val source = sourceIndicator(s, darkStyle = true)
            canvas.fillCircle(470.0, 69.0, 3.0, source.color)
            canvas.drawText(source.label.take(6), 480.0, 69.0, 11.0, DashFontWeight.BOLD,
                withAlpha(ink.top, 0.75), DashTextAlign.LEFT)

            val speed = if (hasSpeed) s.speedKmh else 0.0
            if (speed > 0.3) {
                val angle = (132 + 276 * ctx.fx.speedFrac.coerceIn(0.0, 1.0)) * Math.PI / 180
                val x = 185 + 125 * cos(angle)
                val y = 233 + 125 * sin(angle)
                canvas.drawRadialGlow(x, y, 23.0, withAlpha(ink.warmth, 0.82), withAlpha(ink.warmth, 0.0))
                val tip = DashPath()
                tip.moveTo(x, y - 8)
                tip.quadTo(x + 1.1, y - 1.1, x + 8, y)
                tip.quadTo(x + 1.1, y + 1.1, x, y + 8)
                tip.quadTo(x - 1.1, y + 1.1, x - 8, y)
                tip.quadTo(x - 1.1, y - 1.1, x, y - 8)
                tip.close()
                canvas.fillPath(tip, ink.top)
            }

            val zones = when (themeId) {
                "claudenoble" -> listOf(DashColor(251.0, 146.0, 60.0), DashColor(251.0, 191.0, 36.0), DashColor(254.0, 240.0, 138.0))
                "hajimiao" -> listOf(DashColor(168.0, 98.0, 255.0), DashColor(98.0, 214.0, 255.0), DashColor(255.0, 214.0, 102.0))
                else -> listOf(DashColor(56.0, 165.0, 255.0), DashColor(129.0, 140.0, 248.0), DashColor(255.0, 214.0, 102.0))
            }
            drawCharacterLoadArc()
            val active = ctx.fx.characterTier - 1
            val left = 83.0
            val width = 208.0
            val top = 405.0
            val height = 7.0
            val gap = 4.0
            val segmentWidth = (width - 2 * gap) / 3
            for ((index, color) in zones.withIndex()) {
                val x = left + index * (segmentWidth + gap)
                if (index == active) {
                    canvas.drawRadialGlow(x + segmentWidth / 2, top + height / 2, 29.0,
                        withAlpha(color, 0.34), withAlpha(color, 0.0))
                }
                val segment = DashPath()
                segment.moveTo(x + 2.2, top)
                segment.lineTo(x + segmentWidth + 2.2, top)
                segment.lineTo(x + segmentWidth, top + height)
                segment.lineTo(x, top + height)
                segment.close()
                val fill = if (index == active) mixColor(color, ink.top, 0.18)
                    else withAlpha(color, if (index < active) 0.54 else 0.16)
                canvas.fillPath(segment, fill)
                for (tick in 1..3) {
                    val tx = x + segmentWidth * tick / 4
                    canvas.drawLine(tx, top + 1, tx, top + height - 1, DashColor(13.0, 15.0, 28.0, 0.38), 1.0)
                }
            }
            val x = left + ctx.fx.characterSliderPos * width
            val y = top + height / 2
            val color = zones[active]
            canvas.drawRadialGlow(x, y, 17.0, withAlpha(color, 0.88), withAlpha(color, 0.0))
            val wiper = DashPath()
            wiper.moveTo(x, y - 6)
            wiper.lineTo(x + 5, y)
            wiper.lineTo(x, y + 6)
            wiper.lineTo(x - 5, y)
            wiper.close()
            canvas.fillPath(wiper, ink.top)
        }

        fun drawCharacterSpeedHistory() {
            val (base, warm) = when (themeId) {
                "bigfish" -> DashColor(76.0, 238.0, 255.0) to DashColor(255.0, 224.0, 132.0)
                "claudenoble" -> DashColor(255.0, 206.0, 94.0) to DashColor(255.0, 242.0, 182.0)
                "hajimiao" -> DashColor(255.0, 104.0, 188.0) to DashColor(255.0, 220.0, 132.0)
                else -> return
            }
            val history = s.speedHistory.takeLast(60).filter { it.isFinite() && it >= 0 }
            if (!hasSpeed || history.size < 2) return

            val chart = DashRect(622.0, 350.0, 209.0, 59.0)
            val scale = s.maxScaleKmh.coerceAtLeast(40.0)
            val trace = mixColor(base, warm, ((ctx.fx.speedFrac - 0.32) / 0.45).coerceIn(0.0, 1.0))
            val path = DashPath()
            val area = DashPath()
            area.moveTo(chart.minX, chart.maxY)
            history.forEachIndexed { index, sample ->
                val x = chart.minX + chart.width * index / (history.size - 1)
                val y = chart.maxY - (chart.height - 5) * (sample / scale).coerceIn(0.0, 1.0)
                if (index == 0) path.moveTo(x, y) else path.lineTo(x, y)
                area.lineTo(x, y)
            }
            area.lineTo(chart.maxX, chart.maxY)
            area.close()

            canvas.save()
            try {
                canvas.clipRect(chart)
                canvas.save()
                try {
                    canvas.clipPath(area)
                    canvas.fillLinearGradient(chart, chart.midX, chart.minY, chart.midX, chart.maxY,
                        listOf(withAlpha(trace, 0.32), withAlpha(trace, 0.0)), listOf(0.0, 1.0))
                } finally {
                    canvas.restore()
                }
                if (s.avgSpeedKmh.isFinite() && s.avgSpeedKmh > 0) {
                    val y = chart.maxY - (chart.height - 5) * (s.avgSpeedKmh / scale).coerceIn(0.0, 1.0)
                    val guide = DashPath()
                    guide.moveTo(chart.minX, y)
                    guide.lineTo(chart.maxX, y)
                    canvas.strokePath(guide, withAlpha(trace, 0.26), 1.2, dash = listOf(4.0, 4.0))
                }
                canvas.strokePath(path, trace, 2.2, DashLineCap.ROUND, DashLineJoin.ROUND)
                val tipY = chart.maxY - (chart.height - 5) * (history.last() / scale).coerceIn(0.0, 1.0)
                canvas.drawRadialGlow(chart.maxX, tipY, 8.0, withAlpha(warm, 0.8), withAlpha(warm, 0.0))
                canvas.fillCircle(chart.maxX - 1.5, tipY, 2.8, DashColor(246.0, 252.0, 255.0))
            } finally {
                canvas.restore()
            }
        }

        fun drawMapHeading() {
            val degrees = s.headingDegrees
            val label = if ((s.hasGPSFix || s.isSimulated) && degrees.isFinite()) {
                val normalized = ((degrees % 360) + 360) % 360
                "${s.compassLabel} ${com.zyfzsi.ninebotdash.renderer.fmtDeg3(normalized)}°"
            } else "—"
            text(label, 18.0, 256.0, 22.0, DashColor(20.0, 36.0, 59.0), DashTextAlign.LEFT, 0.0)
        }

        private fun speed(op: VectorStoreTheme.Speed) {
            val value = if (hasSpeed) fmt0(s.speedKmh) else "--"
            if (fullMap) {
                val size = minOf(op.box.height * 1.05, op.box.width / (0.68 * value.length))
                text(value, op.box.minX, op.box.midY, size, op.color, DashTextAlign.LEFT, 0.0)
                return
            }
            val domSpeed = themeId == "dom"
            val dock = stage.navSlot.rect
            val start = if (!domSpeed && stage.navDockedLeft) maxOf(op.box.minX, (dock.maxX - left) / sx + op.leftGap)
                        else op.box.minX
            val end = if (domSpeed || stage.navDockedLeft) op.box.maxX
                      else minOf(op.box.maxX, (dock.minX - left) / sx - op.rightGap)
            if (end <= start) return
            val span = op.advance * (value.length - 1) + op.tail
            val digitScale = minOf((end - start) / span, op.box.height / 100 * op.stretch)
            var x = if (domSpeed) start else (start + end - span * digitScale) * 0.5
            for (digit in value) {
                canvas.save()
                try {
                    canvas.translate(x, op.box.y)
                    canvas.scale(digitScale, op.box.height / 100)
                    if (digit in '0'..'9') canvas.fillPath(theme.paths[op.digits[digit - '0']], op.color)
                    else canvas.fillRect(DashRect(12.0, 45.0, 65.0, 12.0), op.color)
                } finally {
                    canvas.restore()
                }
                x += digitScale * op.advance
            }
            if (domSpeed) {
                text("KM/H", start + span * digitScale + 5.0, op.box.maxY - 9.0, 15.0,
                    DashColor(218.0, 230.0, 250.0), DashTextAlign.LEFT, 0.0)
            }
        }

        private fun drawCharacterLoad(reading: String, unit: String, op: VectorStoreTheme.Power, color: DashColor, opacity: Double) {
            val digitSize = minOf(op.size, 100 / (reading.length * 0.58))
            val unitSize = minOf(14.5, digitSize * 0.52)
            val anchor = op.x + (reading.length * digitSize * 0.56 - 4.5 - unitSize * unit.length * 0.87) / 2
            canvas.drawText(reading, anchor, op.y, digitSize, DashFontWeight.HEAVY,
                withAlpha(color, opacity), DashTextAlign.RIGHT, monoDigits = true, skew = op.skew)
            canvas.drawText(unit, anchor + 4.5, op.y + digitSize * 0.12, unitSize,
                DashFontWeight.HEAVY, withAlpha(characterInk.mist, opacity), DashTextAlign.LEFT)
        }

        private fun power(op: VectorStoreTheme.Power) {
            if (usesMechanicalPowerDial) {
                val units = if (s.vehiclePowerWatts == null) "×0.1 G" else "×100 W"
                val x = if (themeId == "papaya720") op.x else op.x + 11
                text(units, x, op.y, op.size, op.color, DashTextAlign.CENTER, op.skew)
                return
            }

            val mix = ctx.fx.powerMix
            if (mix > 0.01) {
                val watts = s.vehiclePowerWatts ?: ctx.fx.lastValidPowerWatts
                val power = splitPowerValue(watts, s.powerDisplay, compact = false)
                if (themeId == "gearshift") {
                    val left = op.x - 70
                    val numberSize = op.size + 3
                    val regenerating = watts < -40
                    val accent = if (regenerating) DashColor(111.0, 239.0, 188.0) else DashColor(255.0, 83.0, 52.0)
                    text(power.value, left, op.y, numberSize, withAlpha(if (regenerating) accent else op.color, mix),
                        DashTextAlign.LEFT, op.skew)
                    text(power.unit, left + power.value.length * numberSize * 0.68 + 9, op.y + 5.3, 16.5,
                        withAlpha(accent, mix), DashTextAlign.LEFT, 0.0)
                    val peak = maxOf(s.peakPowerWatts, watts)
                    val label = when {
                        regenerating -> "动能回收"
                        peak >= 50 -> "峰值 ${fmt0(peak)} W"
                        else -> "实时功率"
                    }
                    text(label, 830.0, op.y + 4, 14.0,
                        withAlpha(if (regenerating) accent else DashColor(194.0, 205.0, 218.0), mix),
                        DashTextAlign.RIGHT, 0.0)
                } else if (isCharacterTheme) {
                    val color = if (watts < 0) DashColor(99.0, 242.0, 196.0) else op.color
                    drawCharacterLoad(power.value, power.unit, op, color, mix)
                } else {
                    val sign = if (watts > 0 && power.value != "0") "+" else ""
                    val value = sign + power.value + " " + power.unit
                    text(value, op.x, op.y, minOf(op.size, op.size * 6 / value.length),
                        withAlpha(op.color, mix), DashTextAlign.CENTER, op.skew)
                }
            }
            if (mix < 0.99) {
                val g = s.longitudinalG
                val reading = if (abs(g) < 0.005) "0.00" else fmtSigned2(g)
                if (isCharacterTheme) {
                    drawCharacterLoad(reading, "G", op, characterInk.top, 1 - mix)
                } else {
                    text("$reading G", op.x, op.y, op.size * 0.86, withAlpha(op.color, 1 - mix), DashTextAlign.CENTER, op.skew)
                }
            }
        }

        private fun gearshiftGear(): Int? {
            s.vehicleGear?.let { return it }
            if (!s.isSimulated || s.vehiclePowerWatts == null) return null
            return if (s.speedKmh >= 58) 5 else if (s.speedKmh >= 32) 3 else 2
        }

        private fun drawGearshiftGear(x: Double, y: Double) {
            val gear = gearshiftGear() ?: return
            val mode = gearshiftMode(gear)
            if (mode == null) {
                text("GEAR $gear", x + 24, y, 13.0, DashColor(173.0, 155.0, 150.0), DashTextAlign.RIGHT, 0.0)
                return
            }
            val gearX = 208.0 + mode.slot * 40
            canvas.drawRadialGlow(gearX, 61.0, 22.0, withAlpha(mode.accent, 0.47), withAlpha(mode.accent, 0.0))
            canvas.drawText(mode.label, gearX, 61.0, 19.0, DashFontWeight.HEAVY, WHITE,
                DashTextAlign.CENTER, monoDigits = true, glowColor = withAlpha(mode.accent, 0.65))
            if (gear == 4) {
                canvas.drawLine(gearX - 13.6, 72.0, gearX + 13.6, 72.0, mode.accent, 2.8, DashLineCap.ROUND)
            }
            text(mode.title, x + 24, y, 13.0, mode.accent, DashTextAlign.RIGHT, 0.0)
        }

        private fun portrait(op: VectorStoreTheme.Portrait) {
            val alpha = stage.upperAltSlot.alpha
            if (alpha <= 0.01) return
            canvas.save()
            try {
                if (!stage.navDockedLeft) canvas.translate(op.rightShift, 0.0)
                for (ink in op.inks) canvas.fillPath(theme.paths[ink.path], withAlpha(ink.color, alpha))
            } finally {
                canvas.restore()
            }
        }
    }
}
