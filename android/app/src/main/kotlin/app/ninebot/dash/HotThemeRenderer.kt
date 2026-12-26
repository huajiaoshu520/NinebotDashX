package app.ninebot.dash

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.util.LruCache
import app.ninebot.dash.hotruntime.core.battery.BatterySourceKind
import app.ninebot.dash.hotruntime.core.navigation.NavigationHUDState
import app.ninebot.dash.hotruntime.core.navigation.NavigationManeuver
import app.ninebot.dash.hotruntime.core.navigation.NavigationMapPoint
import app.ninebot.dash.hotruntime.core.navigation.NavigationStatus
import app.ninebot.dash.hotruntime.core.navigation.NavigationTravelMode
import app.ninebot.dash.hotruntime.core.telemetry.NitroReading
import app.ninebot.dash.hotruntime.core.telemetry.TelemetrySnapshot
import app.ninebot.dash.hotruntime.core.telemetry.TelemetrySource
import app.ninebot.dash.hotruntime.core.telemetry.TirePressureReading
import app.ninebot.dash.hotruntime.core.telemetry.VehicleGearReading
import app.ninebot.dash.hotruntime.core.telemetry.VehicleGearSource
import app.ninebot.dash.hotruntime.core.telemetry.WallpaperPresentation
import app.ninebot.dash.hotruntime.core.telemetry.WeatherReading
import app.ninebot.dash.hotruntime.renderer.AndroidDashCanvas
import app.ninebot.dash.hotruntime.renderer.DashCanvas
import app.ninebot.dash.hotruntime.renderer.DashRect
import app.ninebot.dash.hotruntime.renderer.DashScreenProfile
import app.ninebot.dash.hotruntime.renderer.KeepoutAnchor
import app.ninebot.dash.hotruntime.renderer.generated.NitroOverlayFXState
import app.ninebot.dash.hotruntime.renderer.generated.PowerFXState
import app.ninebot.dash.hotruntime.renderer.generated.ReactiveThemeState
import app.ninebot.dash.hotruntime.renderer.generated.defaultNitroEffectIsFullyOpaque
import app.ninebot.dash.hotruntime.renderer.generated.isNitroOverlayFXVisible
import app.ninebot.dash.hotruntime.renderer.generated.makeNitroEffectContext
import app.ninebot.dash.hotruntime.renderer.generated.stepNitroOverlayFX
import app.ninebot.dash.hotruntime.renderer.hottheme.FluxModuleInstance
import app.ninebot.dash.hotruntime.renderer.hottheme.FluxRuntime
import com.zyfzsi.ninebotdash.core.telemetry.TelemetrySnapshot as RideFrame
import com.zyfzsi.ninebotdash.renderer.DashCanvas as RideCanvas
import com.zyfzsi.ninebotdash.renderer.DashRect as RideRect

internal class HotThemeRenderer {
    private var selected: ThemeStore.HotTheme? = null
    private var power = PowerFXState()
    private var reactive = ReactiveThemeState()
    private var nitro = NitroOverlayFXState()
    private var strobeOnly = false
    private var runtime: FluxModuleInstance? = null
    private var drawingSurface: AndroidDashCanvas? = null
    private var navigationBitmap: Bitmap? = null
    private val sprites = object : LruCache<String, Bitmap>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, bitmap: Bitmap): Int = bitmap.allocationByteCount
    }

    fun draw(
        hot: ThemeStore.HotTheme,
        nativeCanvas: Canvas,
        rideCanvas: RideCanvas,
        frame: RideFrame,
        nos: DashboardNOS.Frame,
        navigation: RideNavigation?
    ): Boolean {
        val record = hot.record
        val id = record.installId
        val store = hot.library.store
        if (hot.record !== selected?.record) {
            selected = hot
            sprites.evictAll()
            power = PowerFXState()
            reactive = ReactiveThemeState()
            nitro = NitroOverlayFXState()
            runtime = runCatching { store.executable(id)?.program?.let(FluxRuntime::instantiate) }
                .getOrNull()
        }
        if (strobeOnly != nos.strobeOnly) {
            strobeOnly = nos.strobeOnly
            nitro = NitroOverlayFXState()
        }
        val current = rideCanvas.screen
        val base = DashScreenProfile.fromKey(current.id) ?: DashScreenProfile.FIVE_INCH
        val profile = base.copy(
            width = current.width, height = current.height,
            topInset = current.topInset, bottomInset = current.bottomInset,
            leftInset = current.leftInset, rightInset = current.rightInset,
            floatingAnchor = KeepoutAnchor.valueOf(current.floatingAnchor.name),
            floatingKeepout = current.floatingKeepout?.let { DashRect(it.x, it.y, it.width, it.height) }
        )
        val surface = drawingSurface ?: AndroidDashCanvas(nativeCanvas, profile, imageProvider = ::image)
            .also { drawingSurface = it }
        surface.bind(nativeCanvas, profile)
        val nav = navigation?.let { host ->
            host.navigationSnapshot(if (frame.isSimulated) RideNavigation.demo() else host.frame, frame)
        }
        navigationBitmap = navigation?.tile?.takeIf { nav?.hasMapBackdrop == true }?.image
        val hasWallpaper = record.manifest.capabilities.customWallpaper && rideCanvas.hasWallpaper
        val canvas = object : DashCanvas by surface {
            override val hasCustomWallpaper: Boolean get() = hasWallpaper
            override fun drawCustomWallpaper(rect: DashRect) {
                if (!hasWallpaper) return
                surface.save()
                try {
                    surface.clipRect(rect)
                    rideCanvas.drawWallpaper()
                } finally {
                    surface.restore()
                }
            }
            override fun drawHostNavigation(rect: DashRect, alpha: Double): Boolean {
                if (nav == null || alpha <= 0 || rect.width <= 0 || rect.height <= 0) return false
                rideCanvas.drawNavigationViewport(RideRect(rect.x, rect.y, rect.width, rect.height), alpha)
                return true
            }
        }
        val snapshot = frame.hotSnapshot(nos, nav, hasWallpaper)
        if (!profile.isCoveredBy(record.manifest.resolvedCompatibility)) {
            FluxRuntime.drawFailSafeSpeedHUD(canvas, snapshot, "主题未适配此仪表")
            return false
        }
        val runtime = runtime
        if (runtime == null) {
            FluxRuntime.drawFailSafeSpeedHUD(canvas, snapshot, store.lastRuntimeError(id).orEmpty())
            return false
        }

        val customNitro = record.manifest.nitroEntry != null && runtime.program.nitroFunctionId != null
        val effectContext = if (customNitro && !strobeOnly && !nos.hasWallpaper && nos.strength > 0) {
            stepNitroOverlayFX(nitro, snapshot, id)
            if (isNitroOverlayFXVisible(nitro)) {
                makeNitroEffectContext(canvas, nitro, power, reactive, snapshot, record.manifest.isLightAppearance)
            } else null
        } else null

        val opaqueFailure = if (effectContext != null && record.manifest.capabilities.nitroOpaqueTakeover &&
            defaultNitroEffectIsFullyOpaque(nitro)) {
            val failure = FluxRuntime.renderNitro(runtime, id, canvas, effectContext)
            if (failure == null) {
                store.recordRuntimeError(id, null)
                return true
            }
            // A failing opaque frame may have partially painted before the VM stopped.
            nativeCanvas.drawColor(Color.BLACK)
            surface.bind(nativeCanvas, profile)
            failure
        } else null

        val baseFailure = FluxRuntime.renderTheme(runtime, id, canvas, power, reactive, snapshot)
        if (baseFailure != null || opaqueFailure != null) {
            store.recordRuntimeError(id, (baseFailure ?: opaqueFailure)?.message)
            return false
        }
        val nitroFailure = effectContext?.let { FluxRuntime.renderNitro(runtime, id, canvas, it) }
        store.recordRuntimeError(id, nitroFailure?.message)
        return effectContext != null && nitroFailure == null
    }

    private fun image(name: String): Bitmap? {
        if (name == "__nav_map_backdrop") return navigationBitmap
        return sprites[name] ?: selected?.library?.store?.resolveAssetFile(name)?.let { file ->
            BitmapFactory.decodeFile(file.absolutePath)?.also { sprites.put(name, it) }
        }
    }

    private fun RideNavigation.navigationSnapshot(route: RideNavigation.Frame, frame: RideFrame): NavigationHUDState {
        val metersPerPixel = 1.8
        val points = route.line.map { point ->
            NavigationMapPoint(point.east(route.center) / metersPerPixel, -point.north(route.center) / metersPerPixel)
        }
        val destination = points.lastOrNull()
        val heading = frame.headingDegrees.takeIf { frame.isSimulated } ?: travelDegrees(Math.toDegrees(route.bearing))
        return NavigationHUDState(
            status = when {
                route.arrived -> NavigationStatus.ARRIVED
                route.off -> NavigationStatus.REROUTING
                else -> NavigationStatus.NAVIGATING
            },
            travelMode = if (prefs.getBoolean("nav.bike", false)) NavigationTravelMode.BICYCLING else NavigationTravelMode.ELECTROBIKE,
            maneuver = when (route.arrow) {
                "←" -> NavigationManeuver.LEFT
                "→" -> NavigationManeuver.RIGHT
                "↖" -> NavigationManeuver.SLIGHT_LEFT
                "↗" -> NavigationManeuver.SLIGHT_RIGHT
                "↙" -> NavigationManeuver.SHARP_LEFT
                "↘" -> NavigationManeuver.SHARP_RIGHT
                "↶" -> NavigationManeuver.U_TURN
                else -> NavigationManeuver.STRAIGHT
            },
            nextTurnDistanceMeters = route.next, nextRoadName = route.road, instructionText = route.road,
            remainingDistanceMeters = route.remaining,
            remainingDurationSeconds = ((route.eta - System.currentTimeMillis()) / 1000.0).coerceAtLeast(0.0),
            hasMapBackdrop = streets() && !simple() && tile?.center?.meters(route.center)?.let { it < 170 } == true,
            mapHeadingDeg = heading, riderHeadingDeg = heading, isNorthUp = !headingUp(),
            mapScaleMetersPerPx = metersPerPixel, upcomingPoints = points,
            hasDestPoint = destination != null, destX = destination?.x ?: 0.0, destY = destination?.y ?: 0.0,
            simpleMode = simple(), isDemoRoute = frame.isSimulated
        )
    }

    private fun RideFrame.hotSnapshot(nos: DashboardNOS.Frame, nav: NavigationHUDState?, hasWallpaper: Boolean) = TelemetrySnapshot(
        speedKmh = speedKmh, maxSpeedKmh = maxSpeedKmh, avgSpeedKmh = avgSpeedKmh,
        tripDistanceKm = tripDistanceKm, tripDurationSec = tripDurationSec, altitudeMeters = altitudeMeters,
        headingDegrees = headingDegrees, gpsAccuracyMeters = gpsAccuracyMeters, hasGPSFix = hasGPSFix,
        leanAngleDeg = leanAngleDeg, maxLeftLeanDeg = maxLeftLeanDeg, maxRightLeanDeg = maxRightLeanDeg,
        longitudinalG = longitudinalG, telemetrySource = TelemetrySource.fromRaw(telemetrySource.rawValue)
            ?: TelemetrySource.GPS_IMU,
        vehiclePowerWatts = vehiclePowerWatts, peakPowerWatts = peakPowerWatts, peakRegenWatts = peakRegenWatts,
        vehicleBatteryPercent = vehicleBatteryPercent, vehicleBatteryVoltage = vehicleBatteryVoltage,
        batterySourceKind = BatterySourceKind.fromRaw(batterySourceKind.rawValue),
        batteryNominalVoltage = batteryNominalVoltage, batteryIsEstimated = batteryIsEstimated,
        vehicleRangeKm = vehicleRangeKm, vehicleMainPowerOn = vehicleMainPowerOn, bleConnected = bleConnected,
        batteryLevel = batteryLevel, isCharging = isCharging, speedHistory = speedHistory,
        timestampMs = timestampMs, isSimulated = isSimulated, dashboardConnected = dashboardConnected,
        maxScaleKmh = maxScaleKmh,
        navigation = nav,
        tirePressure = TirePressureReading(tirePressure.frontPressureBar, tirePressure.frontTemperatureC,
            tirePressure.rearPressureBar, tirePressure.rearTemperatureC),
        vehicleTripDistanceKm = tripDistanceKm.takeIf { usesVehicleTripDistance },
        vehicleRunningTimeSec = tripDurationSec.takeIf { durationLabel == "运行时长" },
        weather = WeatherReading(weatherCondition, weatherTemperatureC, if (weatherAlertText.isBlank()) 0 else 1,
            weatherAlertText, weatherAlertAge?.let { timestampMs / 1000.0 - it } ?: 0.0),
        nitro = NitroReading(isEnabled = nos.strength > 0, hasTank = nosPercent != null,
            isOpen = nosReleasing || nos.strobeStart >= 0 || (nosPercent ?: 0) >= 60,
            isActive = !nos.strobeOnly && (nosReleasing || nos.strobeStart >= 0),
            levelPercent = nosPercent?.toDouble() ?: 0.0,
            intensity = nos.strength.coerceIn(0.0, 1.0), strobeDelaySec = nos.strobeDelayMillis / 1000.0,
            colorId = when (nos.palette) {
                NitroPalette.PURPLE -> "purple"
                NitroPalette.BLUE -> "cyan"
                NitroPalette.RED -> "crimson"
                NitroPalette.GOLD -> "gold"
                NitroPalette.GREEN -> "emerald"
                NitroPalette.PINK -> "pink"
                NitroPalette.SILVER -> "ice"
                NitroPalette.RGB -> "prism"
            }),
        vehicleGear = vehicleGear?.let {
            VehicleGearReading.fromNinebotRaw(it).let { gear ->
                if (isSimulated) gear.copy(source = VehicleGearSource.DEMO) else gear
            }
        } ?: VehicleGearReading(),
        wallpaper = WallpaperPresentation(hasWallpaper = hasWallpaper)
    )
}
