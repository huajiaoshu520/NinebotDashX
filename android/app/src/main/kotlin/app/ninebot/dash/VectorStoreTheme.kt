package app.ninebot.dash

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Rect as BitmapRect
import android.util.Base64
import android.util.JsonReader
import android.util.JsonToken
import com.zyfzsi.ninebotdash.renderer.DashColor
import com.zyfzsi.ninebotdash.renderer.DashPath
import com.zyfzsi.ninebotdash.renderer.DashRect
import com.zyfzsi.ninebotdash.renderer.DashTextAlign
import com.zyfzsi.ninebotdash.renderer.generated.DOMBootStyle
import java.io.IOException

/** A versioned theme's validated drawing data. Paths are sealed before publication to renderers. */
internal class VectorStoreTheme(
    val paths: List<DashPath>,
    val background: List<Op>,
    val layers: List<Op>,
    val navigation: Boolean,
    val schema: Int = 2,
    val navigationFrame: DashRect? = null,
    val domBoot: DOMBootStyle? = null
) {
    enum class Signal { DRIVE, REGEN, SPEED, SPEED_RATIO, POWER, CHARGE, VOLTAGE, RANGE, ACCELERATION, NOS, GEAR_MATCH, GEAR_FLASH }
    enum class Value(val requiresV3: Boolean = false) {
        DURATION, PEAK, PEAK_KM, DISTANCE, VOLTAGE, LOAD_LABEL,
        SPEED_KPH(true), AVERAGE_KPH(true), VIRTUAL_POWER_GEAR(true), VEHICLE_GEAR(true), POWER_SIGN(true), POWER_NUMBER(true), POWER_UNIT(true), POWER_CAPTION(true),
        BATTERY_PERCENT(true), RANGE(true), FRONT_PRESSURE(true), FRONT_TEMPERATURE(true),
        REAR_PRESSURE(true), REAR_TEMPERATURE(true)
    }
    data class Paint(
        val color: DashColor, val signal: Signal? = null, val threshold: Double = 0.0,
        val active: DashColor = color, val scale: Double = 1.0, val offset: Double = 0.0
    ) {
        val requiresExtendedRules: Boolean
            get() = (signal != null && signal != Signal.DRIVE && signal != Signal.REGEN) || scale != 1.0 || offset != 0.0
    }
    data class PaintColor(val normal: DashColor, val regen: DashColor, val nos: DashColor)
    data class GradientStop(val position: Double, val color: PaintColor)
    data class Ink(val path: Int, val color: DashColor)
    data class TextStyle(val x: Double, val y: Double, val size: Double, val color: DashColor, val align: DashTextAlign,
                         val skew: Double)

    sealed interface Op
    data class Rect(val frame: DashRect, val color: DashColor) : Op
    data class FillPath(val path: Int, val paint: Paint) : Op
    data class StrokePath(val path: Int, val color: DashColor, val width: Double) : Op
    data class Circle(val x: Double, val y: Double, val radius: Double, val color: DashColor) : Op
    data class Line(val x1: Double, val y1: Double, val x2: Double, val y2: Double, val width: Double, val paint: Paint) : Op
    data class Text(val text: String, val style: TextStyle) : Op
    data class Reading(val key: Value, val style: TextStyle, val fitWidth: Double, val lengthScale: Double,
                       val padding: Double, val navYOffset: Double? = null) : Op
    data class Speed(val box: DashRect, val color: DashColor, val digits: List<Int>, val advance: Double, val tail: Double,
                     val stretch: Double, val leftGap: Double, val rightGap: Double) : Op
    data class Power(val x: Double, val y: Double, val size: Double, val color: DashColor, val skew: Double) : Op
    data class Needle(val x: Double, val y: Double, val radius: Double, val start: Double, val sweep: Double,
                      val span: Double, val width: Double, val color: DashColor) : Op
    class SpriteCycle(val box: DashRect, val fps: Double, val pixels: Int, val frames: List<BitmapRect>, bytes: ByteArray, val minimumSpeed: Double, val maximumSpeed: Double) : Op {
        val sheet: Bitmap? by lazy { BitmapFactory.decodeByteArray(bytes, 0, bytes.size) }
    }
    data class PathCycle(val frames: List<Int>, val fps: Double, val color: DashColor) : Op
    data class Portrait(val rightShift: Double, val inks: List<Ink>) : Op
    data class Tires(val frame: DashRect, val color: DashColor) : Op
    data class NosTrack(val x1: Double, val y1: Double, val x2: Double, val y2: Double, val labelX: Double, val labelY: Double) : Op
    data class NosArc(val cx: Double, val cy: Double, val radius: Double, val start: Double, val end: Double,
                      val labelX: Double, val labelY: Double) : Op
    data class PaintLinear(val path: Int, val x1: Double, val y1: Double, val x2: Double, val y2: Double,
                           val stops: List<GradientStop>) : Op
    data class PaintRadial(val path: Int, val cx: Double, val cy: Double, val rx: Double, val ry: Double,
                           val stops: List<GradientStop>) : Op
    data class PaintStroke(val path: Int, val width: Double, val color: PaintColor) : Op
    data class NosBar(val frame: DashRect, val labelX: Double, val labelY: Double, val labelSize: Double,
                      val base: DashColor, val active: DashColor) : Op
    data class BatteryBar(val frame: DashRect, val base: DashColor, val active: DashColor) : Op

    companion object {
        const val MAX_PACKAGE_BYTES = 2 * 1024 * 1024
        private const val MAX_PATHS = 160
        private const val MAX_PATH_COMMANDS = 30_000
        private const val MAX_FRAME_PATH_COMMANDS = 60_000
        private const val MAX_DRAW_OPS = 180

        fun readPaths(reader: JsonReader, schema: Int = 2): List<DashPath> {
            var commandCount = 0
            return reader.vectorArray(MAX_PATHS) {
                val path = DashPath()
                var needsMove = true
                reader.beginArray()
                while (reader.hasNext()) {
                    if (++commandCount > MAX_PATH_COMMANDS) invalid()
                    reader.beginArray()
                    val operation = reader.vectorString(1)
                    if (needsMove && operation != "M") invalid()
                    when (operation) {
                        "M" -> path.moveTo(reader.coordinate(), reader.coordinate())
                        "L" -> path.lineTo(reader.coordinate(), reader.coordinate())
                        "Q" -> path.quadTo(reader.coordinate(), reader.coordinate(), reader.coordinate(), reader.coordinate())
                        "Z" -> path.close()
                        else -> invalid()
                    }
                    reader.endArray()
                    needsMove = schema == 3 && operation == "Z"
                }
                reader.endArray()
                if (path.ops.isEmpty()) invalid()
                path.seal()
            }
        }

        fun readNavigationFrame(reader: JsonReader): DashRect {
            val frame = reader.vectorRect()
            if (frame.minX < 0 || frame.maxX > 848 || frame.minY < 48 || frame.maxY > 480) invalid()
            return frame
        }

        fun readDOMBoot(reader: JsonReader): DOMBootStyle {
            var panel: DashRect? = null
            var title: String? = null
            var checks: List<String>? = null
            var duration: Double? = null
            var trace: DashColor? = null
            var accent: DashColor? = null
            val seen = HashSet<String>()
            reader.beginObject()
            while (reader.hasNext()) {
                val name = reader.nextName()
                if (!seen.add(name)) invalid()
                when (name) {
                    "panel" -> {
                        reader.beginArray()
                        val rect = DashRect(reader.vectorNumber(0.0, 848.0), reader.vectorNumber(0.0, 480.0),
                            reader.vectorNumber(360.0, 848.0), reader.vectorNumber(260.0, 480.0))
                        reader.endArray()
                        if (rect.maxX > 848 || rect.maxY > 480) invalid()
                        panel = rect
                    }
                    "title" -> title = reader.vectorString(40).takeIf(String::isNotEmpty) ?: invalid()
                    "checks" -> checks = reader.vectorArray(6) {
                        reader.vectorString(12).takeIf(String::isNotEmpty) ?: invalid()
                    }.takeIf { it.size == 6 } ?: invalid()
                    "durationSec" -> duration = reader.vectorNumber(1.2, 2.85)
                    "trace" -> trace = reader.vectorColor()
                    "accent" -> accent = reader.vectorColor()
                    else -> reader.skipValue()
                }
            }
            reader.endObject()
            return DOMBootStyle(panel ?: invalid(), title ?: invalid(), checks ?: invalid(), duration ?: invalid(),
                trace ?: invalid(), accent ?: invalid())
        }

        fun readOps(reader: JsonReader): List<Op> = reader.vectorArray(MAX_DRAW_OPS) {
            reader.beginArray()
            val op = when (reader.vectorString(11)) {
                "rect" -> Rect(reader.vectorRect(), reader.vectorColor())
                "path" -> FillPath(reader.pathId(), reader.vectorPaint())
                "stroke" -> StrokePath(reader.pathId(), reader.vectorColor(), reader.positive(256.0))
                "circle" -> Circle(reader.coordinate(), reader.coordinate(), reader.positive(4096.0), reader.vectorColor())
                "line" -> Line(reader.coordinate(), reader.coordinate(), reader.coordinate(), reader.coordinate(),
                    reader.positive(256.0), reader.vectorPaint())
                "text" -> Text(reader.vectorString(80), reader.vectorTextStyle())
                "value" -> Reading(reader.vectorValue(), reader.vectorTextStyle(), reader.vectorNumber(0.0, 4096.0),
                    reader.vectorNumber(0.001, 4.0), reader.vectorNumber(0.0, 4.0),
                    if (reader.hasNext()) reader.vectorNumber(-480.0, 480.0) else null)
                "speed" -> readSpeed(reader)
                "power" -> Power(reader.coordinate(), reader.coordinate(), reader.positive(256.0),
                    reader.vectorColor(), reader.vectorNumber(-1.0, 1.0))
                "needle" -> Needle(reader.coordinate(), reader.coordinate(), reader.positive(4096.0),
                    reader.vectorNumber(-360.0, 360.0), reader.positive(360.0), reader.positive(4096.0),
                    reader.positive(40.0), reader.vectorColor())
                "spriteCycle" -> readSpriteCycle(reader)
                "pathCycle" -> {
                    val frames = reader.vectorArray(64) { reader.pathId() }
                    if (frames.size < 2) invalid()
                    PathCycle(frames, reader.vectorNumber(1.0, 30.0), reader.vectorColor())
                }
                "portrait" -> readPortrait(reader)
                "tires" -> Tires(reader.vectorRect(), reader.vectorColor())
                "nosTrack" -> NosTrack(reader.coordinate(), reader.coordinate(), reader.coordinate(), reader.coordinate(),
                    reader.coordinate(), reader.coordinate())
                "nosArc" -> {
                    val cx = reader.coordinate()
                    val cy = reader.coordinate()
                    val radius = reader.positive(4096.0)
                    val start = reader.vectorNumber(-720.0, 720.0)
                    val end = reader.vectorNumber(-720.0, 720.0)
                    if (end < start) invalid()
                    NosArc(cx, cy, radius, start, end, reader.coordinate(), reader.coordinate())
                }
                "paintLinear" -> {
                    val path = reader.pathId()
                    val x1 = reader.coordinate()
                    val y1 = reader.coordinate()
                    val x2 = reader.coordinate()
                    val y2 = reader.coordinate()
                    if (x1 == x2 && y1 == y2) invalid()
                    PaintLinear(path, x1, y1, x2, y2, reader.vectorGradient())
                }
                "paintRadial" -> PaintRadial(reader.pathId(), reader.coordinate(), reader.coordinate(),
                    reader.positive(4096.0), reader.positive(4096.0), reader.vectorGradient())
                "paintStroke" -> PaintStroke(reader.pathId(), reader.positive(256.0), reader.vectorPalette())
                "nosBar" -> NosBar(reader.vectorRect(), reader.coordinate(), reader.coordinate(), reader.positive(256.0),
                    reader.vectorColor(), reader.vectorColor())
                "batteryBar" -> BatteryBar(reader.vectorRect(), reader.vectorColor(), reader.vectorColor())
                else -> invalid()
            }
            reader.endArray()
            op
        }

        fun validated(paths: List<DashPath>, background: List<Op>, layers: List<Op>, navigation: Boolean,
                      schema: Int = 2, navigationFrame: DashRect? = null, domBoot: DOMBootStyle? = null): VectorStoreTheme {
            if (schema !in 2..3 || background.size + layers.size > MAX_DRAW_OPS || layers.none { it is Speed || (it is Reading && it.key == Value.SPEED_KPH) }) invalid()
            if (navigationFrame != null && (schema != 3 || !navigation)) invalid()
            val operations = background + layers
            val pathCost = operations.sumOf { it.pathCost(paths) }
            val spritePixels = operations.filterIsInstance<SpriteCycle>().sumOf { it.pixels }
            if (spritePixels > 4_194_304) invalid()
            if (schema == 2 && operations.any { it.requiresV3() }) invalid()
            if (schema == 3 && (pathCost > MAX_FRAME_PATH_COMMANDS || background.any { !it.isDecoration() }
                    || operations.any { it is NosArc && (it.end <= it.start || it.end - it.start > 360) })) invalid()
            return VectorStoreTheme(paths, background, layers, navigation, schema, navigationFrame, domBoot)
        }

        private fun Op.pathCost(paths: List<DashPath>): Int {
            fun commandCount(index: Int): Int = paths.getOrNull(index)?.ops?.size ?: invalid()
            return when (this) {
                is FillPath -> commandCount(path)
                is StrokePath -> commandCount(path)
                is PaintLinear -> commandCount(path)
                is PaintRadial -> commandCount(path)
                is PaintStroke -> commandCount(path)
                is Speed -> 4 * digits.maxOf(::commandCount)
                is PathCycle -> frames.maxOf(::commandCount)
                is Portrait -> inks.sumOf { commandCount(it.path) }
                else -> 0
            }
        }

        private fun Op.requiresV3(): Boolean = when (this) {
            is Reading -> key.requiresV3 || navYOffset != null
            is FillPath -> paint.requiresExtendedRules
            is Line -> paint.requiresExtendedRules
            is PaintLinear, is PaintRadial, is PaintStroke, is NosBar, is BatteryBar, is Needle, is PathCycle, is SpriteCycle -> true
            else -> false
        }

        private fun Op.isDecoration(): Boolean = when (this) {
            is FillPath -> paint.signal == null
            is Line -> paint.signal == null
            is Rect, is StrokePath, is Circle, is Text, is PaintLinear, is PaintRadial, is PaintStroke -> true
            else -> false
        }

        private fun readSpriteCycle(reader: JsonReader): SpriteCycle {
            val box = reader.vectorRect()
            val columns = reader.nextInt()
            val rows = reader.nextInt()
            val count = reader.nextInt()
            val fps = reader.vectorNumber(1.0, 30.0)
            val encoded = reader.vectorString(1_500_000)
            val hasBand = reader.hasNext()
            val minimumSpeed = if (hasBand) reader.vectorNumber(0.0, 300.0) else 0.0
            val maximumSpeed = if (hasBand) reader.vectorNumber(0.0, 4096.0) else Double.POSITIVE_INFINITY
            if (maximumSpeed <= minimumSpeed) invalid()
            if (columns !in 1..16 || rows !in 1..16 || count !in 1..64 || count > columns * rows) invalid()
            val bytes = try { Base64.decode(encoded, Base64.NO_WRAP) }
                        catch (_: IllegalArgumentException) { invalid() }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            val width = bounds.outWidth
            val height = bounds.outHeight
            if (bounds.outMimeType != "image/png" || width !in 1..2048 || height !in 1..2048 ||
                width * height > 2_097_152 || width % columns != 0 || height % rows != 0) invalid()
            val cellWidth = width / columns
            val cellHeight = height / rows
            val frames = List(count) { index ->
                val x = index % columns * cellWidth
                val y = index / columns * cellHeight
                BitmapRect(x, y, x + cellWidth, y + cellHeight)
            }
            return SpriteCycle(box, fps, width * height, frames, bytes, minimumSpeed, maximumSpeed)
        }

        private fun readSpeed(reader: JsonReader): Speed {
            val box = reader.vectorRect()
            val color = reader.vectorColor()
            val digits = reader.vectorArray(10) { reader.pathId() }
            if (digits.size != 10) invalid()
            return Speed(box, color, digits, reader.positive(1024.0), reader.positive(1024.0),
                reader.vectorNumber(0.01, 4.0), reader.vectorNumber(-256.0, 256.0), reader.vectorNumber(-256.0, 256.0))
        }

        private fun readPortrait(reader: JsonReader): Portrait {
            val shift = reader.coordinate()
            val inks = reader.vectorArray(64) {
                reader.beginArray()
                val ink = Ink(reader.pathId(), reader.vectorColor())
                reader.endArray()
                ink
            }
            return Portrait(shift, inks)
        }

        private fun JsonReader.pathId(): Int {
            val index = vectorNumber(0.0, (MAX_PATHS - 1).toDouble())
            return index.toInt().takeIf { it.toDouble() == index } ?: invalid()
        }

        private fun JsonReader.vectorRect(): DashRect {
            beginArray()
            val frame = DashRect(coordinate(), coordinate(), positive(4096.0), positive(4096.0))
            endArray()
            return frame
        }

        private fun JsonReader.vectorColor(): DashColor {
            beginArray()
            val color = DashColor(vectorNumber(0.0, 255.0), vectorNumber(0.0, 255.0),
                vectorNumber(0.0, 255.0), vectorNumber(0.0, 1.0))
            endArray()
            return color
        }

        private fun JsonReader.vectorPalette(): PaintColor {
            beginArray()
            val color = PaintColor(vectorColor(), vectorColor(), vectorColor())
            endArray()
            return color
        }

        private fun JsonReader.vectorGradient(): List<GradientStop> {
            var previous = -1.0
            val stops = vectorArray(8) {
                beginArray()
                val position = vectorNumber(0.0, 1.0)
                if (position <= previous || (previous < 0.0 && position != 0.0)) invalid()
                val color = vectorPalette()
                endArray()
                previous = position
                GradientStop(position, color)
            }
            if (stops.size < 2 || previous != 1.0) invalid()
            return stops
        }

        private fun JsonReader.vectorPaint(): Paint {
            val color = vectorColor()
            if (!hasNext()) return Paint(color)
            beginArray()
            val signal = when (vectorString(12)) {
                "drive" -> Signal.DRIVE
                "regen" -> Signal.REGEN
                "speed" -> Signal.SPEED
                "speedRatio" -> Signal.SPEED_RATIO
                "gearMatch" -> Signal.GEAR_MATCH
                "gearFlash" -> Signal.GEAR_FLASH
                "power" -> Signal.POWER
                "charge" -> Signal.CHARGE
                "voltage" -> Signal.VOLTAGE
                "range" -> Signal.RANGE
                "acceleration" -> Signal.ACCELERATION
                "nos" -> Signal.NOS
                else -> invalid()
            }
            val threshold = vectorNumber(0.0, 1.0)
            val active = vectorColor()
            val extended = hasNext()
            val scale = if (extended) vectorNumber(-4096.0, 4096.0) else 1.0
            val offset = if (extended) vectorNumber(-4096.0, 4096.0) else 0.0
            endArray()
            return Paint(color, signal, threshold, active, scale, offset)
        }

        private fun JsonReader.vectorTextStyle(): TextStyle {
            val x = coordinate()
            val y = coordinate()
            val size = positive(256.0)
            val color = vectorColor()
            val align = when (vectorString(6)) {
                "left" -> DashTextAlign.LEFT
                "center" -> DashTextAlign.CENTER
                "right" -> DashTextAlign.RIGHT
                else -> invalid()
            }
            return TextStyle(x, y, size, color, align, vectorNumber(-1.0, 1.0))
        }

        private fun JsonReader.vectorValue(): Value = when (vectorString(16)) {
            "duration" -> Value.DURATION
            "speedKph" -> Value.SPEED_KPH
            "averageKph" -> Value.AVERAGE_KPH
            "virtualPowerGear" -> Value.VIRTUAL_POWER_GEAR
            "vehicleGear" -> Value.VEHICLE_GEAR
            "peak" -> Value.PEAK
            "peakKm" -> Value.PEAK_KM
            "distance" -> Value.DISTANCE
            "voltage" -> Value.VOLTAGE
            "loadLabel" -> Value.LOAD_LABEL
            "powerSign" -> Value.POWER_SIGN
            "powerNumber" -> Value.POWER_NUMBER
            "powerUnit" -> Value.POWER_UNIT
            "powerCaption" -> Value.POWER_CAPTION
            "batteryPercent" -> Value.BATTERY_PERCENT
            "range" -> Value.RANGE
            "frontPressure" -> Value.FRONT_PRESSURE
            "frontTemperature" -> Value.FRONT_TEMPERATURE
            "rearPressure" -> Value.REAR_PRESSURE
            "rearTemperature" -> Value.REAR_TEMPERATURE
            else -> invalid()
        }

        private fun JsonReader.coordinate(): Double = vectorNumber(-4096.0, 4096.0)

        private fun JsonReader.positive(max: Double): Double = vectorNumber(0.0, max).takeIf { it > 0 } ?: invalid()

        private fun JsonReader.vectorNumber(min: Double, max: Double): Double {
            if (peek() != JsonToken.NUMBER) invalid()
            val number = nextDouble()
            if (!number.isFinite() || number !in min..max) invalid()
            return number
        }

        private fun JsonReader.vectorString(limit: Int): String {
            if (peek() != JsonToken.STRING) invalid()
            val text = nextString()
            if (text.codePointCount(0, text.length) > limit) invalid()
            return text
        }

        private inline fun <T> JsonReader.vectorArray(limit: Int, readElement: () -> T): List<T> {
            val elements = ArrayList<T>()
            beginArray()
            while (hasNext()) {
                if (elements.size >= limit) invalid()
                elements.add(readElement())
            }
            endArray()
            return elements
        }

        private fun invalid(): Nothing = throw IOException("向量主题格式不兼容")
    }
}
