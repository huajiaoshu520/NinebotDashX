import UIKit

struct Catalog: Decodable {
    struct Entry: Decodable {
        let id: String
        let sha256: String
    }

    let themes: [Entry]
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let store = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: store.appendingPathComponent("index.json")))
let themes = try catalog.themes.map { entry in
    let file = store.appendingPathComponent("objects/\(entry.sha256).json")
    let bundle = try DownloadedTheme.decode(Data(contentsOf: file))
    precondition(bundle.id == entry.id, "Unexpected theme ID for \(file.lastPathComponent)")
    return DownloadedThemeStore.Installed(bundle: bundle, sha256: entry.sha256)
}
func colorSample(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
    let crop = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1))!
    var rgba = [UInt8](repeating: 0, count: 4)
    rgba.withUnsafeMutableBytes { bytes in
        let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return Array(rgba.prefix(3))
}

func checkMapCoverage(_ theme: DownloadedThemeStore.Installed, model: DashboardScreenModel,
                      snapshot: TelemetrySnapshot) {
    let renderer = DashboardRenderer(model: model)
    let fallback = renderer.renderPreviewImage(snapshot: snapshot, theme: .sport,
                                               showsNavigation: false, downloaded: theme)!.cgImage!
    let statusBoundary = Int(model.screenProfile.topInset.rounded())
    if statusBoundary > 0 {
        let x = max(1, model.width / 70)
        let above = colorSample(fallback, x: x, y: statusBoundary - 1)
        let below = colorSample(fallback, x: x, y: statusBoundary)
        // Allow small raster differences from the gradient's color dithering.
        let maxStep = zip(above, below).map { abs(Int($0.0) - Int($0.1)) }.max() ?? 0
        precondition(maxStep <= 3, "Full map backdrop splits at the status row on \(model)")
    }

    let format = UIGraphicsImageRendererFormat()
    format.opaque = true
    format.scale = 1
    let tile = UIGraphicsImageRenderer(size: CGSize(width: 1280, height: 1280), format: format).image { graphics in
        UIColor(red: 0.09, green: 0.65, blue: 0.31, alpha: 1).setFill()
        graphics.fill(CGRect(x: 0, y: 0, width: 1280, height: 1280))
    }
    for mode: NavigationMapMode in [.flat, .perspective] {
        var guidance = GuidanceFrame.preview(mode: mode)
        guidance.headingUp = false
        guidance.imageCenter = guidance.center
        guidance.image = tile
        let frame = renderer.renderPreviewImage(snapshot: snapshot, theme: .sport,
                                                guidance: guidance, downloaded: theme)!.cgImage!
        for y in [model.height / 12, 11 * model.height / 12] {
            let sample = colorSample(frame, x: model.width * 3 / 4, y: y)
            precondition(sample[1] > 150 && sample[0] < 50 && sample[2] < 110,
                         "Full map's \(mode) map tile didn't fill the viewport on \(model): \(sample)")
        }
    }
}

var snapshot = TelemetrySnapshot()
snapshot.hasGPSFix = true
snapshot.speedKph = 27

for model in DashboardScreenModel.allCases {
    let renderer = DashboardRenderer(model: model)
    let folder = output.appendingPathComponent("\(model.width)x\(model.height)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    func save(_ image: UIImage?, name: String) throws {
        guard let image, let pixels = image.cgImage, let png = image.pngData() else {
            preconditionFailure("Could not render \(name) at \(model)")
        }
        precondition(pixels.width == model.width && pixels.height == model.height, "Wrong dimensions for \(name) at \(model)")
        try png.write(to: folder.appendingPathComponent("\(name).png"))
    }

    for theme in DashboardTheme.allCases {
        try save(renderer.renderPreviewImage(snapshot: snapshot, theme: theme), name: "builtin-\(theme.rawValue)")
    }
    for theme in themes {
        var sample = snapshot
        if theme.id == "gearshift" {
            sample.stockVehicle.gearRaw = 3
            sample.stockVehicle.gearFlash = 0.4
        }
        try save(renderer.renderPreviewImage(snapshot: sample, theme: .sport, downloaded: theme), name: "store-\(theme.id)")

        if theme.id == "chromaflux" {
            sample.batteryPercent = 86
            sample.batteryVoltage = 79.4
            sample.vehicleRangeKm = 55
            for (name, condition, temperature) in [("sun", "晴", 24.0), ("rain", "小雨", 18.0), ("snow", "小雪", -2.0), ("storm", "雷阵雨", 18.0)] {
                sample.weatherCondition = condition
                sample.weatherTemperatureC = temperature
                if name == "rain" {
                    sample.weatherAlertText = "模拟 · 降雨提醒"
                    sample.weatherAlertAge = 1
                } else {
                    sample.weatherAlertText = ""
                    sample.weatherAlertAge = nil
                }
                sample.timestamp = sample.timestamp.addingTimeInterval(0.12)
                try save(renderer.renderPreviewImage(snapshot: sample, theme: .sport, downloaded: theme),
                         name: "store-chromaflux-weather-\(name)")
                if name == "rain" {
                    sample.timestamp = sample.timestamp.addingTimeInterval(0.12)
                    try save(renderer.renderPreviewImage(snapshot: sample, theme: .sport, downloaded: theme),
                             name: "store-chromaflux-weather-rain-next")
                    sample.weatherAlertAge = 12
                    try save(renderer.renderPreviewImage(snapshot: sample, theme: .sport, downloaded: theme),
                             name: "store-chromaflux-weather-rain-alert-expired")
                }
            }
        }
        if theme.id == "papaya720" {
            sample.speedKph = 52
            sample.speedSource = .bluetooth
            sample.bleConnected = true
            sample.vehiclePowerWatts = 1295
            sample.stockVehicle.gearRaw = 3
            sample.stockVehicle.tires = .example
            sample.batteryPercent = 86
            sample.batteryVoltage = 79.4
            sample.tripDistanceKm = 4.4
            sample.tripDurationSec = 517
            sample.avgSpeedKph = 31
            let nav = GuidanceFrame.preview(mode: .flat)
            let navRenderer = DashboardRenderer(model: model)
            try save(navRenderer.renderPreviewImage(snapshot: sample, theme: .sport, guidance: nav,
                                                    showsNavigation: true, downloaded: theme), name: "store-papaya720-navigation")

            var shifted = sample
            shifted.stockVehicle.gearRaw = 5
            shifted.timestamp = shifted.timestamp.addingTimeInterval(0.03)
            _ = navRenderer.renderPreviewImage(snapshot: shifted, theme: .sport, guidance: nav,
                                               showsNavigation: true, downloaded: theme)
            shifted.timestamp = shifted.timestamp.addingTimeInterval(0.10)
            try save(navRenderer.renderPreviewImage(snapshot: shifted, theme: .sport, guidance: nav,
                                                    showsNavigation: true, downloaded: theme), name: "store-papaya720-gear-shift")
            sample.vehiclePowerWatts = -620
            let regenRenderer = DashboardRenderer(model: model)
            try save(regenRenderer.renderPreviewImage(snapshot: sample, theme: .sport, showsNavigation: false,
                                                      downloaded: theme), name: "store-papaya720-regen")
            sample.speedSource = .gps
            sample.bleConnected = false
            sample.vehiclePowerWatts = nil
            sample.stockVehicle.gearRaw = nil
            sample.stockVehicle.tires = StockTires()
            sample.longitudinalG = -0.22
            let gpsRenderer = DashboardRenderer(model: model)
            try save(gpsRenderer.renderPreviewImage(snapshot: sample, theme: .sport, showsNavigation: false,
                                                    downloaded: theme), name: "store-papaya720-gps")
        }
        if theme.id == "starport-sentinel" {
            sample.timestamp = Date(timeIntervalSince1970: 1_700_000_000)
            sample.speedKph = 52
            sample.speedSource = .bluetooth
            sample.bleConnected = true
            sample.vehiclePowerWatts = 1295
            sample.batteryPercent = 86
            sample.tripDistanceKm = 4.4
            sample.tripDurationSec = 517
            sample.vehicleRangeKm = 55
            sample.stockVehicle.tires = .example
            sample.stockVehicle.nosPercent = 76
            let origin = sample.timestamp
            let starport = DashboardRenderer(model: model)
            let comparison = DashboardRenderer(model: model)

            func frame(_ sample: TelemetrySnapshot, at seconds: TimeInterval,
                       using renderer: DashboardRenderer) -> UIImage {
                var timed = sample
                timed.timestamp = origin.addingTimeInterval(seconds)
                return renderer.renderPreviewImage(snapshot: timed, theme: .sport, showsNavigation: false,
                                                   downloaded: theme)!
            }

            let preview = frame(sample, at: 0.25, using: comparison)
            sample.dashboardConnected = true
            _ = frame(sample, at: 0.10, using: starport)
            let startup = frame(sample, at: 0.25, using: starport)
            _ = frame(sample, at: 0.30, using: comparison)
            _ = frame(sample, at: 3.10, using: comparison)
            let ready = frame(sample, at: 3.30, using: comparison)
            _ = frame(sample, at: 3.10, using: starport)
            sample.stockVehicle.nosReleaseStartedAt = 3.10
            sample.nosGlowIntensity = 1
            let boosted = frame(sample, at: 3.30, using: starport)
            try save(preview, name: "store-starport-sentinel-drive")
            try save(startup, name: "store-starport-sentinel-startup")
            try save(ready, name: "store-starport-sentinel-ready")
            try save(boosted, name: "store-starport-sentinel-nos")

            func region(_ image: UIImage, _ designRect: CGRect) -> Data {
                let scale = CGAffineTransform(scaleX: CGFloat(model.width) / 848,
                                              y: CGFloat(model.height) / 480)
                let crop = image.cgImage!.cropping(to: designRect.applying(scale).integral)!
                return UIImage(cgImage: crop).pngData()!
            }

            let speedHUD = CGRect(x: 30, y: 112, width: 193, height: 94)
            let viewport = CGRect(x: 320, y: 65, width: 514, height: 200)
            let normalSpeed = region(preview, speedHUD)
            precondition(normalSpeed == region(startup, speedHUD) && normalSpeed == region(boosted, speedHUD),
                         "Starport startup or NOS changed the live speed area on \(model)")
            precondition(region(preview, viewport) != region(startup, viewport),
                         "Starport startup sweep did not render on \(model)")
            precondition(region(ready, viewport) != region(boosted, viewport),
                         "Starport NOS did not render on \(model)")
        }
        if theme.id == "dom" {
            sample.timestamp = Date(timeIntervalSince1970: 1_700_000_000)
            sample.speedKph = 52
            sample.speedSource = .bluetooth
            sample.bleConnected = true
            sample.vehiclePowerWatts = 1295
            sample.peakPowerWatts = 3134
            sample.batteryPercent = 86
            sample.tripDistanceKm = 4.4
            sample.tripDurationSec = 517
            sample.vehicleRangeKm = 55
            sample.batteryVoltage = 79.4
            sample.stockVehicle.gearRaw = 3
            sample.stockVehicle.tires = .example
            sample.stockVehicle.nosPercent = 76
            let origin = sample.timestamp
            let starport = DashboardRenderer(model: model)
            let comparison = DashboardRenderer(model: model)

            func frame(_ sample: TelemetrySnapshot, at seconds: TimeInterval,
                       using renderer: DashboardRenderer) -> UIImage {
                var timed = sample
                timed.timestamp = origin.addingTimeInterval(seconds)
                return renderer.renderPreviewImage(snapshot: timed, theme: .sport, showsNavigation: false,
                                                   downloaded: theme)!
            }

            let preview = frame(sample, at: 0.25, using: comparison)
            sample.dashboardConnected = true
            _ = frame(sample, at: 0.10, using: starport)
            let startup = frame(sample, at: 0.25, using: starport)
            _ = frame(sample, at: 0.30, using: comparison)
            _ = frame(sample, at: 3.10, using: comparison)
            let ready = frame(sample, at: 3.30, using: comparison)
            _ = frame(sample, at: 3.10, using: starport)
            sample.stockVehicle.nosReleaseStartedAt = 3.10
            sample.nosGlowIntensity = 1
            let boosted = frame(sample, at: 3.30, using: starport)
            _ = frame(sample, at: 4.50, using: starport)
            let sustainedNOS = frame(sample, at: 5.85, using: starport)
            try save(preview, name: "store-dom-drive")
            try save(startup, name: "store-dom-startup")
            try save(ready, name: "store-dom-ready")
            try save(boosted, name: "store-dom-nos")
            try save(sustainedNOS, name: "store-dom-nos-sustain")

            func region(_ image: UIImage, _ designRect: CGRect) -> Data {
                let scale = CGAffineTransform(scaleX: CGFloat(model.width) / 848,
                                              y: CGFloat(model.height) / 480)
                let crop = image.cgImage!.cropping(to: designRect.applying(scale).integral)!
                return UIImage(cgImage: crop).pngData()!
            }

            let speedHUD = CGRect(x: 20, y: 185, width: 214, height: 88)
            let viewport = CGRect(x: 320, y: 65, width: 514, height: 200)
            let normalSpeed = region(preview, speedHUD)
            precondition(normalSpeed == region(startup, speedHUD) && normalSpeed == region(boosted, speedHUD),
                         "DOM startup or NOS changed the live speed area on \(model)")
            precondition(region(preview, viewport) != region(startup, viewport),
                         "DOM startup sweep did not render on \(model)")
            precondition(region(ready, viewport) != region(boosted, viewport),
                         "DOM NOS did not render on \(model)")
            precondition(region(boosted, viewport) != region(sustainedNOS, viewport),
                         "DOM NOS sweep did not advance on \(model)")

            var shiftedSample = sample
            shiftedSample.stockVehicle.nosReleaseStartedAt = nil
            shiftedSample.nosGlowIntensity = 0
            shiftedSample.stockVehicle.gearRaw = 2
            _ = frame(shiftedSample, at: 3.34, using: comparison)
            let shifted = frame(shiftedSample, at: 3.66, using: comparison)
            let speedTrack = CGRect(x: 25, y: 270, width: 223, height: 24)
            precondition(region(ready, speedTrack) != region(shifted, speedTrack),
                         "DOM gear change did not recolor the speed line on \(model)")
            try save(shifted, name: "store-dom-gear-d")

            shiftedSample.speedKph = 48
            let slower = frame(shiftedSample, at: 3.94, using: comparison)
            precondition(region(shifted, speedHUD) != region(slower, speedHUD),
                         "DOM speed digits did not update on \(model)")

            shiftedSample.speedKph = 0
            shiftedSample.vehiclePowerWatts = 0
            let coldBoot = DashboardRenderer(model: model)
            _ = frame(shiftedSample, at: 0.10, using: coldBoot)
            let intro = frame(shiftedSample, at: 0.31, using: coldBoot)
            let opening = frame(shiftedSample, at: 0.66, using: coldBoot)
            let diagnostics = frame(shiftedSample, at: 0.91, using: coldBoot)
            let connected = frame(shiftedSample, at: 2.20, using: coldBoot)
            let sweep = frame(shiftedSample, at: 2.48, using: coldBoot)
            let dissolve = frame(shiftedSample, at: 2.61, using: coldBoot)
            let chest = frame(shiftedSample, at: 2.73, using: coldBoot)
            try save(intro, name: "store-dom-boot-intro")
            try save(opening, name: "store-dom-boot-panel")
            try save(sweep, name: "store-dom-boot-sweep")
            try save(diagnostics, name: "store-dom-boot-check")
            try save(connected, name: "store-dom-boot-ready")
            try save(dissolve, name: "store-dom-boot-dissolve")
            try save(chest, name: "store-dom-boot-chest")
            let bootPanel = CGRect(x: 34, y: 90, width: 495, height: 310)
            precondition(region(intro, bootPanel) != region(opening, bootPanel)
                         && region(opening, bootPanel) != region(diagnostics, bootPanel)
                         && region(diagnostics, bootPanel) != region(connected, bootPanel),
                         "DOM boot stage did not advance on \(model)")
            precondition(region(sweep, bootPanel) != region(connected, bootPanel)
                         && region(dissolve, bootPanel) != region(sweep, bootPanel),
                         "DOM startup sweep or dissolve did not render on \(model)")

            var simulatedSample = shiftedSample
            simulatedSample.speedKph = 67
            simulatedSample.isSimulated = true
            let simulatedBoot = DashboardRenderer(model: model)
            _ = frame(simulatedSample, at: 0.10, using: simulatedBoot)
            let simulatedOpening = frame(simulatedSample, at: 2.20, using: simulatedBoot)
            let simulatedDrive = frame(simulatedSample, at: 2.85, using: simulatedBoot)
            precondition(region(simulatedOpening, speedHUD) == region(connected, speedHUD)
                         && region(simulatedOpening, speedHUD) != region(simulatedDrive, speedHUD),
                         "DOM simulated high speed skipped the opening on \(model)")

            var thresholdSample = shiftedSample
            thresholdSample.speedKph = 8
            let thresholdRenderer = DashboardRenderer(model: model)
            _ = frame(thresholdSample, at: 0.10, using: thresholdRenderer)
            let threshold = frame(thresholdSample, at: 0.91, using: thresholdRenderer)
            thresholdSample.dashboardConnected = false
            let liveSpeed = frame(thresholdSample, at: 0.91, using: thresholdRenderer)
            precondition(region(threshold, speedHUD) == region(liveSpeed, speedHUD),
                         "DOM startup blocked the live speed display at 8 km/h on \(model)")

            shiftedSample.speedKph = 4
            let wing = CGRect(x: 591, y: 215, width: 245, height: 191)
            let lowSpeed = frame(shiftedSample, at: 3.20, using: coldBoot)
            let laterLowSpeed = frame(shiftedSample, at: 3.50, using: coldBoot)
            precondition(region(lowSpeed, wing) != region(laterLowSpeed, wing),
                         "DOM wing motion stalled at low speed on \(model)")
            let exhaust = CGRect(x: 280, y: 273, width: 73, height: 48)
            precondition(region(lowSpeed, exhaust) != region(laterLowSpeed, exhaust),
                         "DOM chest exhaust stalled at low speed on \(model)")
            let armor = CGRect(x: 415, y: 244, width: 32, height: 38)
            precondition(region(lowSpeed, armor) == region(laterLowSpeed, armor),
                         "DOM wing flames crossed the chest armor on \(model)")
            try save(lowSpeed, name: "store-dom-low-speed")
            shiftedSample.speedKph = 0

            if model.width == 848, let bootFrames = ProcessInfo.processInfo.environment["DASHX_DOM_BOOT_FRAMES"] {
                let sequence = DashboardRenderer(model: model)
                let directory = URL(fileURLWithPath: bootFrames, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                for index in 0..<90 {
                    let time = Double(index) / 15.0
                    let drive = min(1.0, max(0.0, (time - 3.2) / 1.4))
                    var animated = shiftedSample
                    animated.speedKph = 52.0 * drive
                    animated.vehiclePowerWatts = 1295.0 * drive
                    let image = frame(animated, at: time, using: sequence)
                    let filename = String(format: "frame-%03d.png", index)
                    try image.pngData()!.write(to: directory.appendingPathComponent(filename))
                }
            }
        }
        if theme.id == "lightdots" {
            sample.speedKph = 52
            for (name, watts, percentage) in [("short", 80.0, false), ("long", 1295.0, false),
                                              ("regen", -650.0, false), ("percent", 1295.0, true)] {
                sample.vehiclePowerWatts = watts
                sample.powerPercentEnabled = percentage
                sample.timestamp = sample.timestamp.addingTimeInterval(0.18)
                try save(renderer.renderPreviewImage(snapshot: sample, theme: .sport, downloaded: theme),
                         name: "store-lightdots-\(name)")
            }
        }
    }

    if let fullMap = themes.first(where: { $0.id == "puremap" }) {
        checkMapCoverage(fullMap, model: model, snapshot: snapshot)
    }

    let buffer = renderer.makePixelBuffer()!
    precondition(renderer.render(snapshot: snapshot, theme: .sport, into: buffer))
    precondition(CVPixelBufferGetWidth(buffer) == model.width && CVPixelBufferGetHeight(buffer) == model.height)
}
print("Rendered \(DashboardTheme.allCases.count) built-in and \(themes.count) store themes at each screen size")
