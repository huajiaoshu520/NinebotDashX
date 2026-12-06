import Foundation

extension DownloadedVectorTheme {
    func makePaths() -> [DashPath] {
        paths.map { commands in
            let path = DashPath()
            for command in commands {
                switch command {
                case let .move(x, y): path.moveTo(x, y)
                case let .line(x, y): path.lineTo(x, y)
                case let .quad(cx, cy, x, y): path.quadTo(cx, cy, x, y)
                case .close: path.close()
                }
            }
            return path
        }
    }

    func draw(id: String, on canvas: NinebotThemeCanvas, paths: [DashPath], powerFX: PowerFXState,
              reactiveFX: ReactiveThemeState, telemetry: NinebotThemeTelemetry, darkBasemap: Bool = false) {
        let context = beginReactiveThemeFrame(themeKey: id, canvas: canvas, state: reactiveFX, powerFX: powerFX, s: telemetry)
        let stage = resolveResponsiveStage(ctx: context, policy: .swapUpperLeftWidget)
        let work = stage.workRect
        let lowerCard = context.screen.floatingAnchor == .bottomLeft || context.screen.floatingAnchor == .bottomRight
        let left = lowerCard ? stage.lowerLeftSlot.rect.minX : work.minX
        let right = lowerCard ? stage.lowerRightSlot.rect.maxX : work.maxX
        let sx = (right - left) / 848
        let sy = work.height / 432
        guard sx > 0, sy > 0 else { return }

        let fullMap = usesFullMap(id: id)
        let darkMap = fullMap && darkBasemap
        canvas.fillRect(rect: DashRect(x: 0, y: 0, width: context.screen.width, height: context.screen.height),
                        color: darkMap ? rgba(12, 21, 29) : (fullMap ? rgba(228, 230, 218) : rgba(0, 0, 0)))
        canvas.save()
        defer { canvas.restore() }
        let frame = DrawFrame(themeID: id, canvas: canvas, paths: paths, context: context, stage: stage, left: left, scaleX: sx, fullMap: fullMap, darkMap: darkMap)
        if schema == 3 && !darkMap {
            canvas.save()
            canvas.scale(sx: context.screen.width / 848, sy: context.screen.height / 480)
            for op in background { frame.draw(op) }
            // Character ornaments belong to the scenery, including behind the vehicle card.
            for op in layers where frame.isCharacterScenery(op) { frame.draw(op) }
            canvas.restore()
        }
        if fullMap && stage.navSlot.isVisible {
            let screen = context.screen
            canvas.drawNavigation(in: DashRect(x: 0, y: 0, width: screen.width, height: screen.height), alpha: stage.navSlot.alpha)
        }
        // The full-height map feather belongs with the map, beneath the firmware keepouts.
        let mapFeather: Operation?
        if fullMap, let first = layers.first, case .paintLinear = first {
            mapFeather = first
        } else {
            mapFeather = nil
        }
        if let mapFeather, !darkMap {
            canvas.save()
            canvas.scale(sx: context.screen.width / 848, sy: context.screen.height / 480)
            frame.draw(mapFeather)
            canvas.restore()
        }
        if darkMap {
            let width = context.screen.width * 0.44
            canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: width, height: context.screen.height),
                                      x1: 0, y1: 0, x2: width, y2: 0,
                                      colors: [rgba(4, 9, 15, 0.9), rgba(4, 9, 15, 0.75), rgba(4, 9, 15, 0)],
                                      locations: [0, 0.60, 1])
        }
        if schema == 2 && !canvas.hasWallpaper {
            canvas.save()
            canvas.scale(sx: context.screen.width / 848, sy: context.screen.height / 480)
            for op in background { frame.draw(op) }
            canvas.restore()
        }
        canvas.clipOutKeepouts()
        if schema == 2 { canvas.drawNOSBackdrop() }
        canvas.save()
        canvas.translate(dx: left, dy: work.y - 48 * sy)
        canvas.scale(sx: sx, sy: sy)
        for op in layers.dropFirst(mapFeather == nil ? 0 : 1) where !frame.isCharacterScenery(op) {
            frame.draw(op)
        }
        frame.drawCharacterSpeedHistory()
        frame.drawCharacterIndicators()
        if id == "gearshift", context.fx.loadHoldFrac > 0.04 {
            let x = 203 + 626 * dClamp(context.fx.loadHoldFrac, 0, 1)
            canvas.drawRadialGlow(cx: x, cy: 356.5, radius: 10,
                                  innerColor: rgba(255, 227, 179, 0.58), outerColor: rgba(255, 139, 74, 0))
            canvas.drawLine(x1: x+1.5, y1: 351, x2: x-1.5, y2: 362,
                            color: rgba(255, 252, 242, 0.96), width: 2.2, cap: .round)
        }
        if fullMap, layers.contains(where: {
            if case .value(.loadLabel, _, _, _, _, _) = $0 { return true }
            return false
        }) { frame.drawMapHeading() }
        canvas.restore()
        guard !fullMap else { return }
        if let navigationFrame, stage.navSlot.isVisible {
            let scaleX = context.screen.width / 848
            let scaleY = context.screen.height / 480
            let rect = DashRect(x: navigationFrame.minX * scaleX + stage.navSlideOffsetX,
                                y: navigationFrame.minY * scaleY,
                                width: navigationFrame.width * scaleX, height: navigationFrame.height * scaleY)
            canvas.drawNavigation(in: rect, alpha: stage.navSlot.alpha)
        } else if navigation && navigationFrame == nil {
            drawNavViewportWidget(canvas: canvas, slot: stage.navSlot, slideOffsetX: stage.navSlideOffsetX)
        }
    }
}

private extension DownloadedVectorTheme.Color {
    var ink: DashColor { rgba(red, green, blue, alpha) }
}

private extension DownloadedVectorTheme.Alignment {
    var textAlignment: DashTextAlign {
        switch self {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        }
    }
}

private struct DrawFrame {
    private static let designMetrics = computeScaleMetrics(screen: .fiveInch)
    let themeID: String
    let canvas: NinebotThemeCanvas
    let paths: [DashPath]
    let context: DashThemeContext
    let stage: ResponsiveStage
    let left: Double
    let scaleX: Double
    let fullMap: Bool
    let darkMap: Bool

    private var isCharacterTheme: Bool {
        themeID == "bigfish" || themeID == "claudenoble" || themeID == "hajimiao"
    }

    func isCharacterScenery(_ op: DownloadedVectorTheme.Operation) -> Bool {
        if case .pathCycle = op { return isCharacterTheme }
        return false
    }

    private var characterInk: (top: DashColor, mist: DashColor, warmth: DashColor, glow: DashColor) {
        switch themeID {
        case "claudenoble": return (rgba(255, 250, 242), rgba(255, 225, 167), rgba(255, 209, 129), rgba(255, 157, 62))
        case "hajimiao": return (rgba(252, 249, 255), rgba(176, 233, 255), rgba(255, 187, 143), rgba(193, 139, 255))
        default: return (rgba(246, 252, 255), rgba(191, 241, 255), rgba(216, 234, 150), rgba(119, 205, 255))
        }
    }

    private var validSpeed: Bool {
        let s = context.s
        return s.isSimulated || s.telemetrySource == .demo
            || (s.telemetrySource == .gpsIMU ? s.hasGPSFix : s.bleConnected)
    }

    func draw(_ op: DownloadedVectorTheme.Operation) {
        switch op {
        case let .rect(box, color):
            canvas.fillRect(rect: box.dashRect, color: color.ink)
        case let .path(index, color, modifier):
            canvas.fillPath(path: paths[index], color: ink(color, modifier: modifier))
        case let .stroke(index, color, width):
            canvas.strokePath(path: paths[index], color: color.ink, lineWidth: width, cap: .round, join: .round, dash: nil)
        case let .circle(x, y, radius, color):
            canvas.fillCircle(cx: x, cy: y, radius: radius, color: color.ink)
        case let .line(x1, y1, x2, y2, width, color, modifier):
            canvas.drawLine(x1: x1, y1: y1, x2: x2, y2: y2, color: ink(color, modifier: modifier), width: width)
        case let .text(text, style):
            drawText(text, x: style.x, y: style.y, size: style.size, color: style.color.ink,
                     align: style.align.textAlignment, skew: style.skew)
        case let .value(key, style, width, scale, padding, navYOffset):
            if themeID == "gearshift", key == .vehicleGear {
                drawGearshiftGear(x: style.x, y: style.y)
                return
            }
            guard let value = value(for: key) else { return }
            let fit = width > 0 ? min(style.size, width / (Double(value.count) * scale + padding)) : style.size
            let y = style.y + (navYOffset ?? 0) * stage.navMixEase
            if themeID == "aurorachord", key == .speedKph {
                canvas.drawGradientText(text: value, x: style.x, y: y, size: fit,
                    colors: [rgba(254, 255, 255), rgba(221, 246, 255), rgba(142, 205, 236)],
                    glowColor: rgba(72, 192, 235, 0.34), skew: style.skew,
                    align: style.align.textAlignment, kern: 0, horizontal: false)
                return
            }
            if key == .speedKph, isCharacterTheme {
                let ink = characterInk
                let heat = dClamp(context.fx.redlineGlow, 0, 1)
                canvas.drawGradientText(text: value, x: style.x, y: y, size: fit,
                    colors: [ink.top, mixColor(ink.mist, ink.top, 0.44), mixColor(ink.warmth, rgba(255, 89, 117), heat * 0.75)],
                    glowColor: withAlpha(ink.glow, 0.53), skew: style.skew,
                    align: style.align.textAlignment, kern: -1.6, horizontal: false)
                return
            }
            drawText(value, x: style.x, y: y, size: fit, color: valueInk(key, fallback: style.color.ink),
                     align: style.align.textAlignment, skew: style.skew)
        case let .speed(box, color, digits, advance, tail, stretch, leftGap, rightGap):
            drawSpeed(box, color: color.ink, digits: digits, advance: advance, tail: tail, stretch: stretch,
                      leftGap: leftGap, rightGap: rightGap)
        case let .power(x, y, size, color, skew):
            drawPower(x: x, y: y, size: size, color: color.ink, skew: skew)
        case let .needle(x, y, radius, start, sweep, span, width, color):
            let s = context.s
            let fraction = s.vehiclePowerWatts.map { max(0, $0).truncatingRemainder(dividingBy: span) / span }
                ?? min(1, abs(s.longitudinalG))
            let angle = (start + sweep * fraction) * Double.pi / 180
            canvas.drawLine(x1: x, y1: y, x2: x + radius * cos(angle), y2: y + radius * sin(angle),
                            color: color.ink, width: width, cap: .round)
        case let .spriteCycle(sprite):
            if let band = sprite.speedBand, !band.contains(validSpeed ? context.s.speedKmh : 0) { return }
            let elapsed = context.now
            guard elapsed.isFinite, elapsed >= 0 else { return }
            let phase = elapsed.truncatingRemainder(dividingBy: Double(sprite.frameCount) / sprite.fps)
            let index = min(sprite.frameCount - 1, Int(phase * sprite.fps))
            if let image = sprite.frame(at: index) { canvas.drawThemeFrame(image, in: sprite.rect) }
        case let .pathCycle(frames, fps, color):
            let elapsed = context.now
            guard elapsed.isFinite, elapsed >= 0 else { return }
            let phase = elapsed.truncatingRemainder(dividingBy: Double(frames.count) / fps)
            let index = min(frames.count - 1, Int(phase * fps))
            canvas.fillPath(path: paths[frames[index]], color: color.ink)
        case let .portrait(shift, inks):
            let alpha = stage.upperAltSlot.alpha
            guard alpha > 0.01 else { return }
            canvas.save()
            if !stage.navDockedLeft { canvas.translate(dx: shift, dy: 0) }
            for ink in inks {
                canvas.fillPath(path: paths[ink.path], color: withAlpha(ink.color.ink, alpha))
            }
            canvas.restore()
        case let .tires(box, color):
            let accent = fullMap ? rgba(60, 135, 255) : color.ink
            let textInk = fullMap && !darkMap ? color.ink : rgba(247, 249, 253)
            let detailInk = fullMap && !darkMap ? color.ink : rgba(193, 208, 229)
            let palette = DashThemePalette(isDark: !fullMap || darkMap, bgPrimary: rgba(0, 0, 0),
                                           surfaceFill: rgba(0, 0, 0), surfaceStroke: accent, trackFill: rgba(0, 0, 0),
                                           textPrimary: textInk, textSecondary: detailInk, textMuted: detailInk,
                                           accentPrimary: accent, accentSecondary: accent,
                                           accentWarn: rgba(255, 187, 64), accentDanger: rgba(255, 75, 70), accentRegen: accent)
            drawTirePressureWidget(canvas: canvas, rect: box.dashRect, ctx: context, pal: palette,
                                   metrics: Self.designMetrics)
        case let .nosTrack(x1, y1, x2, y2, labelX, labelY):
            drawNOSTrack(canvas: canvas, ctx: context, x1: x1, y1: y1, x2: x2, y2: y2, labelX: labelX, labelY: labelY)
        case let .nosArc(cx, cy, radius, start, end, labelX, labelY):
            drawNOSArc(canvas: canvas, ctx: context, cx: cx, cy: cy, radius: radius, start: start, end: end,
                       labelX: labelX, labelY: labelY)
        case let .paintLinear(index, x1, y1, x2, y2, stops):
            guard !darkMap else { return }
            canvas.save()
            canvas.clipPath(path: paths[index])
            canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480),
                                      x1: x1, y1: y1, x2: x2, y2: y2,
                                      colors: stops.map { ink($0.color) }, locations: stops.map(\.position))
            canvas.restore()
        case let .paintRadial(index, x, y, rx, ry, stops):
            canvas.save()
            canvas.clipPath(path: paths[index])
            canvas.translate(dx: x, dy: y)
            canvas.scale(sx: rx, sy: ry)
            canvas.drawRadialGradient(cx: 0, cy: 0, radius: 1,
                                      colors: stops.map { ink($0.color) }, locations: stops.map(\.position))
            canvas.restore()
        case let .paintStroke(index, width, paint):
            canvas.strokePath(path: paths[index], color: ink(paint), lineWidth: width,
                              cap: .round, join: .round, dash: nil)
        case let .nosBar(box, labelX, labelY, labelSize, base, active):
            drawNOSBar(box.dashRect, labelX: labelX, labelY: labelY, labelSize: labelSize,
                       base: base.ink, active: active.ink)
        case let .batteryBar(box, fill, track):
            guard let percent = context.battery.percent else { return }
            drawBar(box.dashRect, percent: percent, fill: fill.ink, track: track.ink)
        }
    }

    private var nosPulse: Double {
        context.s.nosReleasing ? dClamp(context.s.nosGlowIntensity, 0, 1) : 0
    }

    private func ink(_ color: DownloadedVectorTheme.PaintColor) -> DashColor {
        let isRegenerating = (context.s.vehiclePowerWatts ?? 0) < 0
        let base = isRegenerating ? color.regen.ink : color.normal.ink
        return mixColor(base, color.nos.ink, nosPulse)
    }

    private func drawBar(_ box: DashRect, percent: Int, fill: DashColor, track: DashColor) {
        let radius = min(box.width, box.height) / 2
        canvas.drawPill(rect: box, fill: track, stroke: track, radius: radius)
        let width = box.width * Double(iClamp(percent, 0, 100)) / 100
        guard width > 0 else { return }
        let progress = DashRect(x: box.x, y: box.y, width: width, height: box.height)
        canvas.drawPill(rect: progress, fill: fill, stroke: fill, radius: min(radius, width / 2))
        if themeID == "gearshift", width > 2 {
            canvas.fillCircle(cx: progress.maxX, cy: box.midY, radius: 2.6, color: rgba(255, 255, 255, 0.92))
        }
    }

    private func drawNOSBar(_ box: DashRect, labelX: Double, labelY: Double, labelSize: Double,
                            base: DashColor, active: DashColor) {
        guard let percent = context.s.nosPercent else { return }
        let fill = mixColor(base, active, nosPulse)
        let track = rgba(22, 32, 44)
        let labelColor = mixColor(rgba(247, 251, 255), active, nosPulse)
        drawText("NOS", x: labelX, y: labelY, size: labelSize, color: labelColor, align: .left, skew: 0)
        canvas.save()
        let radius = min(1.5, min(box.width, box.height) / 2)
        canvas.drawPill(rect: box, fill: track, stroke: track, radius: radius)
        let width = box.width * Double(iClamp(percent, 0, 100)) / 100
        if width > 0 {
            let progress = DashRect(x: box.x, y: box.y, width: width, height: box.height)
            let halo = DashRect(x: progress.x - 2, y: progress.y - 2, width: width + 4, height: progress.height + 4)
            let shimmer = withAlpha(fill, 0.19 + 0.15 * nosPulse)
            canvas.drawPill(rect: halo, fill: shimmer, stroke: shimmer, radius: 2)
            let core = mixColor(fill, rgba(255, 255, 255), 0.68)
            let edge = mixColor(fill, rgba(0, 0, 0), 0.26)
            canvas.fillLinearGradient(rect: progress, x1: progress.x, y1: progress.minY,
                                      x2: progress.x, y2: progress.maxY,
                                      colors: [edge, core, edge], locations: [0, 0.38, 1])
        }
        canvas.restore()
    }

    private func ink(_ color: DownloadedVectorTheme.Color, modifier: DownloadedVectorTheme.Modifier?) -> DashColor {
        guard let modifier else { return color.ink }
        let s = context.s
        let sample: Double?
        switch modifier.signal {
        case .drive: sample = context.fx.loadOutFrac
        case .regen: sample = context.fx.loadRegenFrac
        case .speed: sample = validSpeed ? s.speedKmh : nil
        case .speedRatio: sample = validSpeed ? s.speedKmh / max(1, s.maxScaleKmh) : nil
        case .power: sample = s.vehiclePowerWatts
        case .charge: sample = context.battery.percent.map(Double.init)
        case .voltage: sample = s.vehicleBatteryVoltage
        case .range: sample = s.vehicleRangeKm
        case .acceleration: sample = s.longitudinalG
        case .nos: sample = s.nosPercent.map(Double.init)
        case .gearMatch:
            guard let gear = themeID == "gearshift" ? gearshiftGear : s.gearRaw else { return color.ink }
            return abs(Double(gear) / 15 - modifier.threshold) < 0.0001 ? modifier.activeColor.ink : color.ink
        case .gearFlash:
            return mixColor(color.ink, modifier.activeColor.ink, dClamp(s.gearFlash, 0, 1))
        }
        guard let sample, sample.isFinite else { return color.ink }
        let value = sample * modifier.scale + modifier.offset
        return value.isFinite && value > modifier.threshold ? modifier.activeColor.ink : color.ink
    }

    private func drawText(_ text: String, x: Double, y: Double, size: Double, color: DashColor,
                          align: DashTextAlign = .center, skew: Double) {
        guard !text.isEmpty, size >= 0.1 else { return }
        canvas.drawText(text: text, x: x, y: y, size: size, weight: .heavy,
                        color: darkMap ? rgba(246, 250, 255, color.a) : color, align: align, monoDigits: true, skew: skew)
    }

    private func value(for key: DownloadedVectorTheme.ValueKey) -> String? {
        let s = context.s
        switch key {
        case .duration: return s.formattedDuration
        case .speedKph: return validSpeed ? fmt0(s.speedKmh) : "—"
        case .vehicleGear:
            guard let gear = s.gearRaw else { return nil }
            let labels = ["A", "E", "D", "S", "4", "X1", "X2"]
            return gear < labels.count ? labels[gear] : "G\(gear)"
        case .averageKph: return fmt1(s.avgSpeedKmh) + " km/h"
        case .virtualPowerGear:
            return s.vehiclePowerWatts.map { $0 < 0 ? "REG" : fmt0(floor($0 / 1000) + 1) }
                ?? String(format: "%+.2f G", s.longitudinalG)
        case .peak, .peakKm:
            let peak = validSpeed ? max(s.speedKmh, s.maxSpeedKmh) : s.maxSpeedKmh
            let number = peak > 0 || validSpeed ? fmt1(peak) : "--"
            return key == .peakKm ? number + " km/h" : number
        case .distance: return fmt1(s.tripDistanceKm) + " km"
        case .voltage: return context.battery.voltageText
        case .loadLabel: return context.fx.powerMix > 0.5 ? "功率" : "纵向 G"
        case .powerSign: return splitLoad.sign
        case .powerNumber: return splitLoad.number
        case .powerUnit: return splitLoad.unit
        case .powerCaption: return splitLoad.caption
        case .batteryPercent: return context.battery.percent.map { "\($0)%" } ?? context.battery.voltageText ?? "—"
        case .range: return s.vehicleRangeKm.map { fmt1($0) + " km" } ?? "—"
        case .frontPressure: return s.tires.frontPressureBar.map(fmt1) ?? "—"
        case .frontTemperature: return s.tires.frontTemperatureC.map { fmt0($0) + " °C" } ?? "—"
        case .rearPressure: return s.tires.rearPressureBar.map(fmt1) ?? "—"
        case .rearTemperature: return s.tires.rearTemperatureC.map { fmt0($0) + " °C" } ?? "—"
        }
    }

    private var splitLoad: (sign: String?, number: String, unit: String, caption: String) {
        let telemetry = context.s
        if let watts = telemetry.vehiclePowerWatts {
            let parts = splitPowerValue(watts, percentage: telemetry.powerPercentDisplay, compact: false)
            let negative = parts.value.hasPrefix("-")
            let magnitude = negative ? String(parts.value.dropFirst()) : parts.value
            let sign = magnitude == "0" ? nil : (negative ? "−" : "+")
            return (sign, magnitude, parts.unit, "POWER \(parts.unit)")
        }
        let acceleration = telemetry.longitudinalG
        if abs(acceleration) < 0.03 { return (nil, "0.00", "G", "纵向 G") }
        let slowing = acceleration < 0
        return (slowing ? "−" : "+", fmt2(abs(acceleration)), "G", slowing ? "减速 G" : "加速 G")
    }

    private func valueInk(_ key: DownloadedVectorTheme.ValueKey, fallback: DashColor) -> DashColor {
        let tires = context.s.tires
        let alert: Int
        switch key {
        case .frontPressure:
            guard let pressure = tires.frontPressureBar else { return fallback }
            alert = StockTires.alertLevel(pressureBar: pressure, temperatureC: tires.frontTemperatureC)
        case .rearPressure:
            guard let pressure = tires.rearPressureBar else { return fallback }
            alert = StockTires.alertLevel(pressureBar: pressure, temperatureC: tires.rearTemperatureC)
        case .frontTemperature:
            alert = StockTires.alertLevel(pressureBar: nil, temperatureC: tires.frontTemperatureC)
        case .rearTemperature:
            alert = StockTires.alertLevel(pressureBar: nil, temperatureC: tires.rearTemperatureC)
        default: return fallback
        }
        switch alert {
        case 2: return rgba(255, 71, 85)
        case 1: return rgba(255, 180, 85)
        default: return fallback
        }
    }

    func drawCharacterIndicators() {
        guard isCharacterTheme else { return }
        let ink = characterInk
        let source = sourceIndicator(s: context.s, darkStyle: true)
        canvas.fillCircle(cx: 470, cy: 69, radius: 3, color: source.color)
        canvas.drawText(text: String(source.label.prefix(6)), x: 480, y: 69, size: 11, weight: .bold,
                        color: withAlpha(ink.top, 0.75), align: .left)

        let speed = validSpeed ? context.s.speedKmh : 0
        if speed > 0.3 {
            let angle = (132 + 276 * dClamp(context.fx.speedFrac, 0, 1)) * Double.pi / 180
            let x = 185 + 125 * cos(angle)
            let y = 233 + 125 * sin(angle)
            canvas.drawRadialGlow(cx: x, cy: y, radius: 23,
                                  innerColor: withAlpha(ink.warmth, 0.82), outerColor: withAlpha(ink.warmth, 0))
            let tip = DashPath()
            tip.moveTo(x, y - 8)
            tip.quadTo(x + 1.1, y - 1.1, x + 8, y)
            tip.quadTo(x + 1.1, y + 1.1, x, y + 8)
            tip.quadTo(x - 1.1, y + 1.1, x - 8, y)
            tip.quadTo(x - 1.1, y - 1.1, x, y - 8)
            tip.close()
            canvas.fillPath(path: tip, color: ink.top)
        }

        let zones: [DashColor]
        switch themeID {
        case "claudenoble": zones = [rgba(251, 146, 60), rgba(251, 191, 36), rgba(254, 240, 138)]
        case "hajimiao": zones = [rgba(168, 98, 255), rgba(98, 214, 255), rgba(255, 214, 102)]
        default: zones = [rgba(56, 165, 255), rgba(129, 140, 248), rgba(255, 214, 102)]
        }
        let peak = context.s.vehiclePowerWatts.map { $0 >= 2200 || context.fx.loadOutFrac >= 0.84 }
            ?? (context.s.longitudinalG >= 0.35)
        let active = speed >= 50 || peak ? 2 : (speed >= 25 ? 1 : 0)
        let left = 83.0, width = 208.0, top = 405.0, height = 7.0, gap = 4.0
        let segmentWidth = (width - 2 * gap) / 3
        for (index, color) in zones.enumerated() {
            let x = left + Double(index) * (segmentWidth + gap)
            if index == active {
                canvas.drawRadialGlow(cx: x + segmentWidth / 2, cy: top + height / 2, radius: 29,
                                      innerColor: withAlpha(color, 0.34), outerColor: withAlpha(color, 0))
            }
            let segment = DashPath()
            segment.moveTo(x + 2.2, top)
            segment.lineTo(x + segmentWidth + 2.2, top)
            segment.lineTo(x + segmentWidth, top + height)
            segment.lineTo(x, top + height)
            segment.close()
            let fill = index == active ? mixColor(color, ink.top, 0.18) : withAlpha(color, index < active ? 0.54 : 0.16)
            canvas.fillPath(path: segment, color: fill)
            for tick in 1..<4 {
                let tx = x + segmentWidth * Double(tick) / 4
                canvas.drawLine(x1: tx, y1: top + 1, x2: tx, y2: top + height - 1,
                                color: rgba(13, 15, 28, 0.38), width: 1)
            }
        }
        let speedPosition = dClamp(speed / 75, 0, 1)
        let position = active == 2 && speed < 50 ? max(speedPosition, 0.70 + 0.30 * context.fx.loadOutFrac) : speedPosition
        let x = left + dClamp(position, 0, 1) * width
        let y = top + height / 2
        canvas.drawRadialGlow(cx: x, cy: y, radius: 17,
                              innerColor: withAlpha(zones[active], 0.88), outerColor: withAlpha(zones[active], 0))
        let wiper = DashPath()
        wiper.moveTo(x, y - 6)
        wiper.lineTo(x + 5, y)
        wiper.lineTo(x, y + 6)
        wiper.lineTo(x - 5, y)
        wiper.close()
        canvas.fillPath(path: wiper, color: ink.top)
    }

    func drawCharacterSpeedHistory() {
        let colors: (DashColor, DashColor)
        switch themeID {
        case "bigfish": colors = (rgba(76, 238, 255), rgba(255, 224, 132))
        case "claudenoble": colors = (rgba(255, 206, 94), rgba(255, 242, 182))
        case "hajimiao": colors = (rgba(255, 104, 188), rgba(255, 220, 132))
        default: return
        }
        let s = context.s
        let history = s.speedHistory.suffix(60).filter { $0.isFinite && $0 >= 0 }
        guard validSpeed, history.count >= 2, let last = history.last else { return }

        let chart = DashRect(x: 622, y: 350, width: 209, height: 59)
        let scale = max(40, s.maxScaleKmh)
        let trace = mixColor(colors.0, colors.1, dClamp((context.fx.speedFrac - 0.32) / 0.45, 0, 1))
        let path = DashPath()
        let area = DashPath()
        area.moveTo(chart.minX, chart.maxY)
        for (index, sample) in history.enumerated() {
            let x = chart.minX + chart.width * Double(index) / Double(history.count - 1)
            let y = chart.maxY - (chart.height - 5) * dClamp(sample / scale, 0, 1)
            if index == 0 { path.moveTo(x, y) } else { path.lineTo(x, y) }
            area.lineTo(x, y)
        }
        area.lineTo(chart.maxX, chart.maxY)
        area.close()

        canvas.save()
        defer { canvas.restore() }
        canvas.clipRect(rect: chart)
        canvas.save()
        canvas.clipPath(path: area)
        canvas.fillLinearGradient(rect: chart, x1: chart.midX, y1: chart.minY, x2: chart.midX, y2: chart.maxY,
                                  colors: [withAlpha(trace, 0.32), withAlpha(trace, 0)], locations: [0, 1])
        canvas.restore()
        if s.avgSpeedKmh.isFinite && s.avgSpeedKmh > 0 {
            let y = chart.maxY - (chart.height - 5) * dClamp(s.avgSpeedKmh / scale, 0, 1)
            let guide = DashPath()
            guide.moveTo(chart.minX, y)
            guide.lineTo(chart.maxX, y)
            canvas.strokePath(path: guide, color: withAlpha(trace, 0.26), lineWidth: 1.2,
                              cap: .butt, join: .miter, dash: [4, 4])
        }
        canvas.strokePath(path: path, color: trace, lineWidth: 2.2, cap: .round, join: .round, dash: nil)
        let tipY = chart.maxY - (chart.height - 5) * dClamp(last / scale, 0, 1)
        canvas.drawRadialGlow(cx: chart.maxX, cy: tipY, radius: 8,
                              innerColor: withAlpha(colors.1, 0.8), outerColor: withAlpha(colors.1, 0))
        canvas.fillCircle(cx: chart.maxX - 1.5, cy: tipY, radius: 2.8, color: rgba(246, 252, 255))
    }

    func drawMapHeading() {
        let s = context.s
        let degrees = s.headingDegrees
        let label = (s.hasGPSFix || s.isSimulated) && degrees.isFinite
            ? "\(s.compassLabel) \(fmtDeg3((degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)))°" : "—"
        drawText(label, x: 18, y: 256, size: 22, color: rgba(20, 36, 59), align: .left, skew: 0)
    }

    private func drawSpeed(_ box: CGRect, color: DashColor, digits: [Int], advance: Double, tail: Double,
                           stretch: Double, leftGap: Double, rightGap: Double) {
        let text = validSpeed ? fmt0(context.s.speedKmh) : "--"
        if fullMap {
            let size = min(box.height * 1.05, box.width / (0.68 * Double(text.count)))
            drawText(text, x: box.minX, y: box.midY, size: size, color: color, align: .left, skew: 0)
            return
        }
        let dock = stage.navSlot.rect
        let from = !fullMap && stage.navDockedLeft ? max(box.minX, (dock.maxX - left) / scaleX + leftGap) : box.minX
        let to = fullMap || stage.navDockedLeft ? box.maxX : min(box.maxX, (dock.minX - left) / scaleX - rightGap)
        guard to > from else { return }
        let span = advance * Double(text.count - 1) + tail
        let sy = box.height / 100
        let sx = min((to - from) / span, sy * stretch)
        var x = (from + to - span * sx) / 2
        for character in text {
            canvas.save()
            canvas.translate(dx: x, dy: box.minY)
            canvas.scale(sx: sx, sy: sy)
            if let index = character.wholeNumberValue, digits.indices.contains(index) {
                canvas.fillPath(path: paths[digits[index]], color: color)
            } else {
                canvas.fillRect(rect: DashRect(x: 12, y: 45, width: 65, height: 12), color: color)
            }
            canvas.restore()
            x += sx * advance
        }
    }

    private func drawCharacterLoad(_ reading: String, unit: String, x: Double, y: Double, size: Double,
                                   color: DashColor, opacity: Double, skew: Double) {
        let digitSize = min(size, 100 / (Double(reading.count) * 0.58))
        let unitSize = min(14.5, digitSize * 0.52)
        let ink = characterInk
        let anchor = x + (Double(reading.count) * digitSize * 0.56 - 4.5 - unitSize * Double(unit.count) * 0.87) / 2
        canvas.drawText(text: reading, x: anchor, y: y, size: digitSize, weight: .heavy,
                        color: withAlpha(color, opacity), align: .right, monoDigits: true, skew: skew)
        canvas.drawText(text: unit, x: anchor + 4.5, y: y + digitSize * 0.12, size: unitSize,
                        weight: .heavy, color: withAlpha(ink.mist, opacity), align: .left)
    }

    private func drawPower(x: Double, y: Double, size: Double, color: DashColor, skew: Double) {
        let mix = context.fx.powerMix
        if mix > 0.01 {
            let watts = context.s.vehiclePowerWatts ?? context.fx.lastValidPowerWatts
            let parts = splitPowerValue(watts, percentage: context.s.powerPercentDisplay, compact: false)
            if themeID == "gearshift" {
                let left = x - 70
                let numberSize = size + 3
                let regenerating = watts < -40
                let accent = regenerating ? rgba(111, 239, 188) : rgba(255, 83, 52)
                drawText(parts.value, x: left, y: y, size: numberSize,
                         color: withAlpha(regenerating ? accent : color, mix), align: .left, skew: skew)
                drawText(parts.unit, x: left + Double(parts.value.count) * numberSize * 0.68 + 9, y: y + 5.3,
                         size: 16.5, color: withAlpha(accent, mix), align: .left, skew: 0)
                let peak = max(context.s.peakPowerWatts, watts)
                let label = regenerating ? "动能回收" : (peak >= 50 ? "峰值 \(fmt0(peak)) W" : "实时功率")
                drawText(label, x: 830, y: y + 4, size: 14, color: withAlpha(regenerating ? accent : rgba(194, 205, 218), mix),
                         align: .right, skew: 0)
            } else if isCharacterTheme {
                let loadColor = watts < 0 ? rgba(99, 242, 196) : color
                drawCharacterLoad(parts.value, unit: parts.unit, x: x, y: y, size: size,
                                  color: loadColor, opacity: mix, skew: skew)
            } else {
                let sign = watts > 0 && parts.value != "0" ? "+" : ""
                let value = "\(sign)\(parts.value) \(parts.unit)"
                let fit = min(size, size * 6 / Double(value.count))
                drawText(value, x: x, y: y, size: fit, color: withAlpha(color, mix), skew: skew)
            }
        }
        if mix < 0.99 {
            let g = context.s.longitudinalG
            let reading = abs(g) < 0.005 ? "0.00" : fmtSigned2(g)
            if isCharacterTheme {
                drawCharacterLoad(reading, unit: "G", x: x, y: y, size: size,
                                  color: characterInk.top, opacity: 1 - mix, skew: skew)
            } else {
                drawText(reading + " G", x: x, y: y, size: size * 0.86, color: withAlpha(color, 1 - mix), skew: skew)
            }
        }
    }

    private var gearshiftGear: Int? {
        let s = context.s
        if let gear = s.gearRaw { return gear }
        guard s.isSimulated, s.vehiclePowerWatts != nil else { return nil }
        if s.speedKmh >= 58 { return 5 }
        return s.speedKmh >= 32 ? 3 : 2
    }

    private func drawGearshiftGear(x: Double, y: Double) {
        guard let gear = gearshiftGear else { return }
        let modes: [Int: (short: String, title: String, accent: DashColor, slot: Int)] = [
            0: ("A", "ASSIST", rgba(87, 172, 234), 0),
            1: ("E", "ECO", rgba(90, 231, 173), 1),
            2: ("D", "DRIVE", rgba(84, 185, 255), 2),
            3: ("S", "SPORT", rgba(253, 74, 41), 3),
            4: ("4", "TURBO", rgba(248, 38, 102), 3),
            5: ("X1", "CUSTOM X1", rgba(246, 150, 47), 4),
            6: ("X2", "CUSTOM X2", rgba(202, 121, 255), 5)
        ]
        guard let mode = modes[gear] else {
            drawText("GEAR \(gear)", x: x + 24, y: y, size: 13,
                     color: rgba(173, 155, 150), align: .right, skew: 0)
            return
        }
        let gearX = 208 + Double(mode.slot) * 40
        canvas.drawRadialGlow(cx: gearX, cy: 61, radius: 22, innerColor: withAlpha(mode.accent, 0.47),
                              outerColor: withAlpha(mode.accent, 0))
        canvas.drawText(text: mode.short, x: gearX, y: 61, size: 19, weight: .heavy,
                        color: rgba(255, 255, 255), align: .center, monoDigits: true,
                        glowColor: withAlpha(mode.accent, 0.65))
        if gear == 4 {
            canvas.drawLine(x1: gearX - 13.6, y1: 72, x2: gearX + 13.6, y2: 72,
                            color: mode.accent, width: 2.8, cap: .round)
        }
        drawText(mode.title, x: x + 24, y: y, size: 13, color: mode.accent, align: .right, skew: 0)
    }
}

private extension CGRect {
    var dashRect: DashRect { DashRect(x: minX, y: minY, width: width, height: height) }
}
