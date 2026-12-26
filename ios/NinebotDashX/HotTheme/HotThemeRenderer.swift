#if canImport(DashXThemeRuntime)
import DashXThemeRuntime
import UIKit

struct HotThemeSelection: Sendable {
    let installed: InstalledHotTheme
    let store: HotThemeStore
    var preparedImages: HotThemePreparedImages? = nil
    var compoundsNitro: Bool { installed.manifest.nitroEntry != nil }
}

final class HotThemePreparedImages: @unchecked Sendable {
    private let cache = NSCache<NSString, UIImage>()

    init() {
        // The validated EVA assets are capped at 24 MiB of pixels. Allow for aligned image rows.
        cache.totalCostLimit = 28 * 1024 * 1024
    }

    func image(_ key: String, from store: HotThemeStore) -> UIImage? {
        let cacheKey = key as NSString
        if let image = cache.object(forKey: cacheKey) { return image }
        guard let url = store.resolveAssetURL(scopedKey: key), let image = UIImage(contentsOfFile: url.path) else { return nil }
        let prepared = image.preparingForDisplay() ?? image
        let cost = (prepared.cgImage?.bytesPerRow ?? 0) * (prepared.cgImage?.height ?? 0)
        cache.setObject(prepared, forKey: cacheKey, cost: cost)
        return prepared
    }
}

/// Applies the interpreter to the very same frame consumed by phone preview and video output.
final class HotThemeRenderer {
    private var power = DashXThemeRuntime.PowerFXState()
    private var motion = DashXThemeRuntime.ReactiveThemeState()
    private var nitro = DashXThemeRuntime.NitroOverlayFXState()
    private var imageCache = NSCache<NSString, UIImage>()
    private var activeRevision: String?
    private var wasStrobeOnly = false

    init() {
        imageCache.totalCostLimit = 24 * 1024 * 1024
    }

    func draw(_ selection: HotThemeSelection, target: NinebotThemeCanvas, frame: DashCanvas,
              telemetry: NinebotThemeTelemetry, snapshot: TelemetrySnapshot) {
        let item = selection.installed
        let id = item.installId
        let revision = "\(id)/\(item.installedAtEpochSec)/\(item.sourceSha256)"
        if revision != activeRevision {
            activeRevision = revision
            imageCache.removeAllObjects()
            power = DashXThemeRuntime.PowerFXState()
            motion = DashXThemeRuntime.ReactiveThemeState()
            nitro = DashXThemeRuntime.NitroOverlayFXState()
        }
        if snapshot.nitroStrobeOnly != wasStrobeOnly {
            wasStrobeOnly = snapshot.nitroStrobeOnly
            nitro = DashXThemeRuntime.NitroOverlayFXState()
        }
        let usesCustomNitro = selection.compoundsNitro && !snapshot.nitroStrobeOnly
        let canvas = HotThemeCanvas(target: target, frame: frame) { [imageCache] key in
            if key == "__nav_map_backdrop", telemetry.showsNavigation { return frame.guidance?.image }
            if let preparedImages = selection.preparedImages { return preparedImages.image(key, from: selection.store) }
            let scoped = key as NSString
            if let cached = imageCache.object(forKey: scoped) { return cached }
            guard let url = selection.store.resolveAssetURL(scopedKey: key),
                  let image = UIImage(contentsOfFile: url.path) else { return nil }
            let cost = (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0)
            imageCache.setObject(image, forKey: scoped, cost: cost)
            return image
        }
        let reading = makeTelemetry(telemetry, guidance: telemetry.showsNavigation ? frame.guidance : nil,
                                    snapshot: snapshot, hasWallpaper: item.manifest.capabilities.customWallpaper && frame.wallpaper != nil)
        let compatible = item.manifest.resolvedCompatibility
        guard canvas.screen.isCoveredBy(compatible) else {
            FluxRuntime.drawFailSafeSpeedHUD(canvas: canvas, snapshot: reading, errorSummary: "主题未适配此仪表")
            return
        }
        guard let runtime = selection.store.executable(for: id) else {
            FluxRuntime.drawFailSafeSpeedHUD(canvas: canvas, snapshot: reading, errorSummary: "主题加载失败")
            return
        }
        if usesCustomNitro {
            stepNitroOverlayFX(fx: nitro, s: reading, themeKey: id)
        }
        let takesOver = usesCustomNitro && item.manifest.capabilities.nitroOpaqueTakeover
            && defaultNitroEffectIsFullyOpaque(nitro)
        if !takesOver,
           let failure = FluxRuntime.renderTheme(instance: runtime, installId: id, canvas: canvas,
                                                 powerFX: power, reactiveFX: motion, snapshot: reading) {
            selection.store.recordRuntimeError(failure.localizedDescription, for: id)
            return
        }

        if usesCustomNitro && isNitroOverlayFXVisible(nitro) {
            let context = makeNitroEffectContext(canvas: canvas, nitroFX: nitro, powerFX: power,
                                                 reactiveFX: motion, s: reading, isLightTheme: item.manifest.isLightAppearance)
            if let failure = FluxRuntime.renderNitro(instance: runtime, installId: id, canvas: canvas, ctx: context) {
                selection.store.recordRuntimeError(failure.localizedDescription, for: id)
                if takesOver {
                    FluxRuntime.renderTheme(instance: runtime, installId: id, canvas: canvas,
                                            powerFX: power, reactiveFX: motion, snapshot: reading)
                }
                drawDefaultNitroEffect(canvas: canvas, ctx: context)
                return
            }
        }
        if selection.store.lastRuntimeError(for: id) != nil { selection.store.recordRuntimeError(nil, for: id) }
    }

    private func makeTelemetry(_ s: NinebotThemeTelemetry, guidance: GuidanceFrame?, snapshot: TelemetrySnapshot,
                               hasWallpaper: Bool) -> DashXThemeRuntime.TelemetrySnapshot {
        let source: DashXThemeRuntime.TelemetrySource
        switch s.telemetrySource {
        case .demo: source = .demo
        case .gpsIMU: source = .gpsIMU
        case .vehicleBLE: source = .vehicleBLE
        case .externalController: source = .externalController
        }
        let battery: BatterySourceKind
        switch s.batterySourceKind {
        case .none: battery = .none
        case .demo: battery = .demo
        case .vehicleBLE: battery = .vehicleBLE
        case .smartBMS: battery = .smartBMS
        case .xiaohaBLE: battery = .xiaohaBLE
        case .voltageEstimated: battery = .voltageEstimated
        }
        let tires = TirePressureReading(frontPressureBar: s.tires.frontPressureBar,
                                        frontTemperatureC: s.tires.frontTemperatureC,
                                        rearPressureBar: s.tires.rearPressureBar,
                                        rearTemperatureC: s.tires.rearTemperatureC)
        let gear = VehicleGearReading(rawValue: s.gearRaw, label: s.gearRaw.map(Self.gearLabel) ?? "",
                                      source: s.gearRaw == nil ? .none : s.isSimulated ? .demo : .ninebotBLE)
        let boostActive = !snapshot.nitroStrobeOnly && (s.nosReleasing || snapshot.nitroStrobeElapsed != nil)
        let paletteNames: [NitroPalette: String] = [.purple: "purple", .ice: "cyan", .red: "crimson",
                                                   .gold: "gold", .green: "emerald", .pink: "pink",
                                                   .silver: "ice", .rainbow: "prism"]
        let nos = NitroReading(isEnabled: snapshot.nosEffectStrength > 0, hasTank: s.nosPercent != nil,
                               isOpen: boostActive || s.nosPercent.map({ $0 >= 60 }) == true,
                               isActive: boostActive, levelPercent: Double(s.nosPercent ?? 0),
                               intensity: boostActive ? min(1, snapshot.nosEffectStrength) : 0,
                               colorId: paletteNames[snapshot.nitroPalette ?? .purple] ?? "purple",
                               strobeDelaySec: snapshot.nitroStrobeDelay)
        let weather = WeatherReading(conditionText: s.weatherCondition, temperatureC: s.weatherTemperatureC,
                                     rainAlert: s.weatherAlertText.isEmpty ? 0 : 1, alertText: s.weatherAlertText,
                                     alertSinceSec: s.weatherAlertAge.map({ s.timestamp.timeIntervalSinceReferenceDate - $0 }) ?? 0)
        return DashXThemeRuntime.TelemetrySnapshot(
            speedKmh: s.speedKmh, maxSpeedKmh: s.maxSpeedKmh, avgSpeedKmh: s.avgSpeedKmh, tripDistanceKm: s.tripDistanceKm,
            tripDurationSec: s.tripDurationSec, altitudeMeters: s.altitudeMeters, headingDegrees: s.headingDegrees,
            gpsAccuracyMeters: s.gpsAccuracyMeters, hasGPSFix: s.hasGPSFix, longitudinalG: s.longitudinalG,
            telemetrySource: source, vehiclePowerWatts: s.vehiclePowerWatts, peakPowerWatts: s.peakPowerWatts,
            peakRegenWatts: s.peakRegenWatts, vehicleBatteryPercent: s.vehicleBatteryPercent,
            vehicleBatteryVoltage: s.vehicleBatteryVoltage, batterySourceKind: battery, batteryIsEstimated: s.batteryIsEstimated,
            vehicleRangeKm: s.vehicleRangeKm, vehicleMainPowerOn: s.vehicleMainPowerOn, bleConnected: s.bleConnected,
            batteryLevel: s.batteryLevel, speedHistory: s.speedHistory, timestamp: s.timestamp, isSimulated: s.isSimulated,
            dashboardConnected: s.dashboardConnected, maxScaleKmh: s.maxScaleKmh, navigation: guidance.flatMap(navigation),
            tirePressure: tires, vehicleTripDistanceKm: s.usesVehicleTripDistance ? s.tripDistanceKm : nil,
            vehicleRunningTimeSec: s.usesVehicleRunningTime ? s.tripDurationSec : nil, weather: weather,
            nitro: nos, vehicleGear: gear, wallpaper: WallpaperPresentation(hasWallpaper: hasWallpaper))
    }

    private static func gearLabel(_ raw: Int) -> String {
        [0: "A", 1: "E", 2: "D", 3: "S", 4: "X1", 5: "X2"][raw] ?? String(raw)
    }

    private func navigation(_ f: GuidanceFrame) -> DashXThemeRuntime.NavigationHUDState? {
        guard f.active || f.arrived else { return nil }
        let turns: [String: DashXThemeRuntime.NavigationManeuver] = [
            "←": .left, "→": .right, "↖": .slightLeft, "↗": .slightRight,
            "↙": .sharpLeft, "↘": .sharpRight, "↶": .uTurn
        ]
        let metersPerLongitudeDegree = 111_320 * cos(f.center.lat * .pi / 180)
        let points = f.line.map {
            NavigationMapPoint(x: ($0.lon - f.center.lon) * metersPerLongitudeDegree / 1.8,
                               y: (f.center.lat - $0.lat) * 111_320 / 1.8)
        }
        let destination = points.last
        return DashXThemeRuntime.NavigationHUDState(
            status: f.arrived ? .arrived : f.offRoute ? .rerouting : .navigating,
            travelMode: f.bicycle ? .bicycling : .electrobike, maneuver: turns[f.arrow] ?? .straight,
            nextTurnDistanceMeters: f.next, nextRoadName: f.road, instructionText: f.turn,
            remainingDistanceMeters: f.remaining,
            remainingDurationSeconds: max(0, f.eta?.timeIntervalSinceNow ?? 0),
            hasMapBackdrop: f.image != nil && !f.simple,
            mapHeadingDeg: f.mapAngle * 180 / .pi, riderHeadingDeg: f.travelHeading,
            isNorthUp: !f.headingUp, upcomingPoints: points, hasDestPoint: destination != nil,
            destX: destination?.x ?? 0, destY: destination?.y ?? 0, simpleMode: f.simple)
    }
}
#endif
