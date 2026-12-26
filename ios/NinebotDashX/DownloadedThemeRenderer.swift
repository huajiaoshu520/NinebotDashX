import UIKit

// These store objects opt into compiled renderers adapted from NinebotDash.
// A new revision uses its downloaded drawing data until it has a matched native renderer.
enum NativeStoreTheme: String, Sendable {
    case apex, moon, pocketarcade, lightdots, coinop, aurorachord, chromaflux

    init?(id: String, sha256: String) {
        guard let theme = Self(rawValue: id), theme.catalogSHA256 == sha256 else { return nil }
        self = theme
    }

    private var catalogSHA256: String {
        switch self {
        case .apex: return "51d1318f15133b015d77a5d827fe8a66f47e41dc76b4795722c5140f0a38d036"
        case .moon: return "85e61af9e37b81520d8697c52a221c7a7a1e7b032e82be8805700a24cf0af51b"
        case .pocketarcade: return "bb22b3951c11e3357b90840c3226b8b8c2e074653c839f8f9eec8d5e2da5789d"
        case .lightdots: return "5ca8deb609079564708db204a676dff06658380af96d9c1fe386803948a509a7"
        case .aurorachord: return "d3fc0f3f8718c1e42a16a28b40166244bf5642023e07b07eec6c7a6f0b8a5296"
        case .chromaflux: return "b42c12f93e4b4012ab3615bcfecddd1cb2d6a56e340a5bd3ff7734841e71f9b5"
        case .coinop: return "4dd8748a21ea9fdb19dbe94768a86a240370faf671a4e1776be00be2ede61b88"
        }
    }

    var isContinuousDynamic: Bool { self == .lightdots || self == .aurorachord || self == .chromaflux }

    func draw(on canvas: NinebotThemeCanvas, powerFX: PowerFXState, reactiveFX: ReactiveThemeState,
              telemetry: NinebotThemeTelemetry) {
        switch self {
        case .apex:
            drawApexDialTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        case .moon:
            drawMoonTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        case .pocketarcade:
            drawPocketArcadeTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        case .lightdots:
            drawLightDotsTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        case .aurorachord:
            drawAuroraChordTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        case .chromaflux:
            drawChromaFluxTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        case .coinop:
            drawCoinOpTheme(canvas: canvas, powerFX: powerFX, reactiveFX: reactiveFX, s: telemetry)
        }
    }
}

enum StoreThemeDrawing {
    case native(NativeStoreTheme)
    #if canImport(DashXThemeRuntime)
    case hot(HotThemeSelection)
    #endif
    case vector(id: String, digest: String, theme: DownloadedVectorTheme)

    var hasNavigation: Bool {
        switch self {
        case .native: return true
        #if canImport(DashXThemeRuntime)
        case .hot(let theme): return theme.installed.manifest.capabilities.navigation
        #endif
        case .vector(_, _, let theme): return theme.navigation
        }
    }
}

extension DownloadedThemeStore.Installed {
    private var nativeTheme: NativeStoreTheme? { NativeStoreTheme(id: id, sha256: sha256) }
    var isAnimated: Bool {
        #if canImport(DashXThemeRuntime)
        if let hot { return hot.installed.manifest.capabilities.continuousDynamic }
        #endif
        return id == "starport-sentinel" || (nativeTheme?.isContinuousDynamic ?? bundle.isAnimated)
    }
    var hasNavigation: Bool { referenceDrawing?.hasNavigation ?? bundle.hasNavigation }

    var usesVehicleGear: Bool {
        #if canImport(DashXThemeRuntime)
        if let hot { return hot.installed.manifest.capabilities.usesGear }
        #endif
        return id == "gearshift" || id == "papaya720" || id == "dom"
    }

    var readsDisplayStatus: Bool {
        #if canImport(DashXThemeRuntime)
        guard let manifest = hot?.installed.manifest else { return false }
        // RIDE DASH can run in GPS mode and consumes DIS lock state when available.
        return manifest.capabilities.requiresNinebotBLE || manifest.id == "ride_dash_eva"
        #else
        return false
        #endif
    }

    var allowsWallpaper: Bool {
        #if canImport(DashXThemeRuntime)
        if let hot { return hot.installed.manifest.capabilities.customWallpaper }
        #endif
        return id != "puremap"
    }

    var customNitro: Bool {
        #if canImport(DashXThemeRuntime)
        return hot?.compoundsNitro == true
        #else
        return false
        #endif
    }

    var referenceDrawing: StoreThemeDrawing? {
        #if canImport(DashXThemeRuntime)
        if let hot { return .hot(hot) }
        #endif
        if let nativeTheme { return .native(nativeTheme) }
        if let vector = bundle.vector { return .vector(id: id, digest: sha256, theme: vector) }
        return nil
    }
}

extension DownloadedTheme {
    func draw(on canvas: DashCanvas, snapshot: TelemetrySnapshot, showsNavigation: Bool) {
        let panel = RidePanel(c: canvas, s: snapshot)
        let background = rgb(backgroundColor)
        let red = Double((backgroundColor >> 16) & 255)
        let green = Double((backgroundColor >> 8) & 255)
        let blue = Double(backgroundColor & 255)
        let light = canvas.wallpaper == nil && 0.2126 * red + 0.7152 * green + 0.0722 * blue >= 148

        canvas.background(background)
        DashCanvas.drawNOSBackground(in: canvas.ctx, screen: canvas.screen, phase: snapshot.centerNOSPhase,
                                     intensity: snapshot.nosGlowIntensity, strength: snapshot.nosEffectStrength,
                                     light: light, tint: canvas.nitroTint)
        canvas.ctx.saveGState()
        canvas.ctx.scaleBy(x: canvas.size.width / 848, y: canvas.size.height / 480)
        for layer in layers {
            layer.draw(on: panel, light: light, showsNavigation: showsNavigation)
        }
        canvas.ctx.restoreGState()
        if let phase = snapshot.centerNOSPhase {
            canvas.drawNOSCenterWaveUnderVehicleOverlays(screen: canvas.screen, phase: phase,
                                                         strength: snapshot.nosEffectStrength, light: light)
        }
    }
}

private extension DownloadedTheme.Layer {
    func draw(on panel: RidePanel, light: Bool, showsNavigation: Bool) {
        let context = panel.c.ctx
        let ink = rgb(color)
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: frame)
        context.setAlpha(opacity)
        switch kind {
        case .rect:
            panel.c.fill(frame, color: ink)
        case .ellipse:
            context.setFillColor(ink.cgColor)
            context.fillEllipse(in: frame)
        case .arc:
            drawArc(on: panel, color: ink)
        case .pulse:
            let phase = ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: period) / period
            let scale = 0.75 + 0.25 * phase
            let width = min(CGFloat(stroke), min(frame.width, frame.height) / 2)
            let ellipse = frame.insetBy(dx: (frame.width * (1 - scale) + width) / 2,
                                        dy: (frame.height * (1 - scale) + width) / 2)
            context.setAlpha(opacity * (1 - phase) * (1 - phase))
            context.setStrokeColor(ink.cgColor)
            context.setLineWidth(width)
            context.strokeEllipse(in: ellipse)
        case .text:
            drawText(text ?? "", on: panel, color: ink)
        case .value:
            if let key {
                drawText(key.display(on: panel), on: panel, color: ink)
            }
        case .tires:
            guard panel.s.stockVehicle.tires.hasSamples else { return }
            panel.drawTireReadings(in: frame, light: light)
        case .nos:
            drawNOS(on: panel, color: ink)
        case .navigation:
            if showsNavigation, let guidance = panel.c.guidance {
                panel.drawNavigationMap(guidance, in: frame)
            }
        }
    }

    func drawText(_ value: String, on panel: RidePanel, color: UIColor, verticalRoom: CGFloat? = nil) {
        let available = verticalRoom ?? frame.height
        let height = min(available, CGFloat(size))
        let alignment: NSTextAlignment
        switch align {
        case .left: alignment = .left
        case .center: alignment = .center
        case .right: alignment = .right
        }
        panel.type(value, frame.minX, frame.minY + (available - height) / 2,
                   frame.width, height, color, alignment)
    }

    func drawArc(on panel: RidePanel, color: UIColor) {
        let context = panel.c.ctx
        let width = min(CGFloat(stroke), min(frame.width, frame.height) / 2)
        let box = frame.insetBy(dx: width / 2, dy: width / 2)
        let transform = CGAffineTransform(a: box.width / 2, b: 0, c: 0, d: box.height / 2,
                                          tx: box.midX, ty: box.midY)
        let fraction: Double
        switch key {
        case .speed: fraction = min(1, max(0, panel.s.speedKph / Double(panel.top)))
        case .battery: fraction = min(1, max(0, Double(panel.s.batteryPercent ?? 0) / 100))
        default: fraction = 1
        }
        let startAngle = start * .pi / 180
        let sweepAngle = sweep * .pi / 180
        context.setLineWidth(width)
        context.setLineCap(.round)
        func paint(fraction: Double, ink: UIColor) {
            guard fraction > 0 else { return }
            let path = CGMutablePath()
            if sweep == 360 && fraction == 1 {
                path.addEllipse(in: box)
            } else {
                path.addArc(center: .zero, radius: 1, startAngle: startAngle,
                            endAngle: startAngle + sweepAngle * fraction, clockwise: false, transform: transform)
            }
            context.addPath(path)
            context.setStrokeColor(ink.cgColor)
            context.strokePath()
        }
        if key != nil { paint(fraction: 1, ink: color.withAlphaComponent(0.22)) }
        paint(fraction: fraction, ink: color)
    }

    func drawNOS(on panel: RidePanel, color: UIColor) {
        guard let remaining = panel.s.stockVehicle.nosPercent else { return }
        let percent = min(100, max(0, remaining))
        let accent = panel.s.stockVehicle.nosReleaseStartedAt == nil ? color : rgb(0xff6a89)
        let lineHeight = min(CGFloat(stroke), frame.height * 0.16)
        drawText("NOS \(percent)%", on: panel, color: accent, verticalRoom: frame.height - 2 * lineHeight)
        let track = CGRect(x: frame.minX, y: frame.maxY - lineHeight, width: frame.width, height: lineHeight)
        panel.c.fill(track, color: accent.withAlphaComponent(0.28))
        let fill = CGRect(x: track.minX, y: track.minY, width: track.width * CGFloat(percent) / 100, height: lineHeight)
        panel.c.fill(fill, color: accent)
    }
}

private extension DownloadedTheme.Layer.Key {
    func display(on panel: RidePanel) -> String {
        switch self {
        case .speed: return panel.speed
        case .speedUnit: return "km/h"
        case .power:
            guard let watts = panel.meter.watts else {
                return String(format: "%+.2f G", panel.s.longitudinalG)
            }
            let power = splitPowerValue(watts, percentage: panel.s.powerPercentDisplay, compact: false)
            return "\(power.value) \(power.unit)"
        case .duration: return panel.time
        case .distance: return "\(panel.trip) km"
        case .battery: return panel.charge
        case .maxSpeed: return "\(panel.peak) km/h"
        case .averageSpeed: return "\(panel.mean) km/h"
        case .range: return panel.range
        case .voltage: return panel.s.batteryVoltage.map { String(format: "%.1f V", $0) } ?? "—"
        case .heading: return panel.heading
        }
    }
}

// Adapted from the NinebotDash vector themes (zyfzsi, 2de45ec), 2026-12-08.
// SPDX-License-Identifier: GPL-3.0-only
func drawVectorThemeAtmosphere(id: String, canvas: NinebotThemeCanvas, context: DashThemeContext) {
    guard id == "asuka" || id == "gearshift" else { return }
    canvas.save()
    defer { canvas.restore() }
    canvas.scale(sx: context.screen.width / 848, sy: context.screen.height / 480)
    if id == "asuka" {
        drawAsukaAtmosphere(canvas: canvas, context: context)
    } else {
        drawGearshiftCurtain(canvas: canvas, context: context)
    }
}

func drawVectorThemeAnimation(id: String, canvas: NinebotThemeCanvas, context: DashThemeContext, darkMap: Bool) {
    switch id {
    case "puremap":
        let start = 18.0, end = 269.0, zero = 89.0
        let fx = context.fx
        let blue = darkMap ? rgba(78, 184, 255) : rgba(30, 116, 255)
        let speedEnd = start + (end - start) * fx.speedFrac
        if speedEnd > start + 0.25 {
            canvas.drawLine(x1: start, y1: 210, x2: speedEnd, y2: 210, color: blue, width: 2.7)
        }
        let recovery = fx.loadRegenFrac > 0.015
        let amount = recovery ? fx.loadRegenFrac : fx.loadOutFrac
        let x = recovery ? zero - (zero - start) * amount : zero + (end - zero) * amount
        let loadColor = recovery ? rgba(36, 200, 144) : mixColor(blue, rgba(255, 123, 68), fx.redlineGlow)
        if abs(x - zero) > 0.25 {
            canvas.drawLine(x1: zero, y1: 372, x2: x, y2: 372, color: loadColor, width: 2.7)
            canvas.fillCircle(cx: x, cy: 372, radius: 2.4, color: loadColor)
        }
        canvas.drawLine(x1: zero, y1: 369, x2: zero, y2: 375,
                        color: darkMap ? rgba(210, 231, 250, 0.55) : rgba(42, 60, 79, 0.45), width: 1.1)
        if !recovery && fx.loadHoldFrac > 0.04 {
            let peak = zero + (end - zero) * fx.loadHoldFrac
            canvas.fillCircle(cx: peak, cy: 372, radius: 2.2, color: rgba(255, 164, 65))
        }
    case "asuka":
        let fx = context.fx
        let regen = fx.loadRegenFrac
        if regen > 0.015 {
            canvas.drawArc(cx: 151, cy: 243, radius: 126, startDeg: 214 - 68 * regen, endDeg: 214,
                           color: rgba(100, 240, 151, 0.9), lineWidth: 3, cap: .round)
        }
        let phase = context.fx.ambientPhase * 2 * Double.pi
        let wave = DashPath()
        for index in 0...48 {
            let k = Double(index) / 48
            let amplitude = 3 + 5 * max(fx.loadOutFrac, regen)
            let y = 349 + sin(k * 19 - phase) * amplitude * sin(k * Double.pi)
            if index == 0 { wave.moveTo(77, y) } else { wave.lineTo(77 + 104 * k, y) }
        }
        canvas.strokePath(path: wave, color: regen > 0.015 ? rgba(107, 235, 165, 0.73) : rgba(255, 172, 103, 0.76),
                          lineWidth: 1.45, cap: .round, join: .round)
    case "gearshift":
        let elapsed = context.fx.vectorGearTransitionElapsed
        guard elapsed >= 0, elapsed < 1.18, let gear = context.fx.vectorActiveGearRaw else { return }
        let phase = elapsed / 1.18
        let strength = min(1, phase * 10) * pow(1 - phase, 1.3)
        let tint = vectorGearColor(gear)
        let sign = gear >= (context.fx.vectorPreviousGearRaw ?? gear) ? 1.0 : -1.0
        let label = gearshiftMode(gear)?.short ?? "G\(gear)"
        for echo in 1...2 {
            let shift = Double(echo) * 38 * phase
            canvas.drawText(text: label, x: 307 + sign * shift, y: 172, size: 100 + 42 * phase,
                            weight: .heavy, color: withAlpha(tint, strength * 0.38 / Double(echo)),
                            align: .center, monoDigits: false)
        }
        canvas.drawText(text: label, x: 307, y: 170, size: 113 + 32 * phase, weight: .heavy,
                        color: rgba(255, 248, 235, strength), align: .center, monoDigits: false,
                        glowColor: withAlpha(tint, strength * 0.8))
    default:
        break
    }
}

private func drawAsukaAtmosphere(canvas: NinebotThemeCanvas, context: DashThemeContext) {
    let time = context.now.truncatingRemainder(dividingBy: 120)
    let load = max(context.fx.loadOutFrac, context.fx.speedFrac * 0.75)
    let pulse = 0.5 + 0.5 * sin(time * 3.8)
    let amber = rgba(255, 127, 55)
    for ring in 0..<2 {
        let radius = (ring == 0 ? 184 : 168) + 3 * sin(time * 2.4 + Double(ring) * 1.4)
        let octagon = DashPath()
        for edge in 0..<8 {
            let angle = (Double(edge) + 0.5) * Double.pi / 4
            let x = 422 + cos(angle) * radius, y = 227 + sin(angle) * radius
            if edge == 0 { octagon.moveTo(x, y) } else { octagon.lineTo(x, y) }
        }
        octagon.close()
        canvas.strokePath(path: octagon, color: withAlpha(amber, 0.12 + 0.27 * pulse + 0.22 * load),
                          lineWidth: 7 + 5 * load, cap: .round, join: .round)
    }
    for index in 0..<15 {
        let key = Double(index)
        let travel = (time * (22 + Double(index % 5) * 5) + key * 49).truncatingRemainder(dividingBy: 360)
        let opacity = min(travel / 32, (360 - travel) / 55, 1) * (0.18 + load * 0.43)
        let x = 230 + Double((index * 137) % 416) + 14 * sin(time * 2 + key)
        let y = 421 - travel
        let ink = withAlpha(index % 3 == 0 ? rgba(255, 221, 136) : amber, opacity)
        canvas.drawLine(x1: x, y1: y, x2: x + 3, y2: y + 5 + 8 * load, color: ink, width: 1.35)
        canvas.fillCircle(cx: x, cy: y, radius: 1.25 + load, color: ink)
        if index % 3 == 0 {
            canvas.drawRadialGlow(cx: x, cy: y + 4, radius: 14 + 12 * load,
                                  innerColor: withAlpha(amber, 0.22 * opacity), outerColor: withAlpha(amber, 0))
        }
    }
}

private func drawGearshiftCurtain(canvas: NinebotThemeCanvas, context: DashThemeContext) {
    let gear = context.fx.vectorActiveGearRaw
    let tint = vectorGearColor(gear ?? 3)
    let time = context.now.truncatingRemainder(dividingBy: 60)
    for line in 0..<2 {
        let wave = DashPath()
        for index in 0...32 {
            let x = Double(index) * 26.5
            let y = 345 + Double(line) * 12 + sin(x / 99 - time * 1.45 + Double(line) * 0.7) * 5
            if index == 0 { wave.moveTo(x, y) } else { wave.lineTo(x, y) }
        }
        canvas.strokePath(path: wave, color: withAlpha(tint, 0.14), lineWidth: 1.4, cap: .round, join: .round)
    }
    let elapsed = context.fx.vectorGearTransitionElapsed
    guard gear != nil, elapsed >= 0, elapsed < 1.18 else { return }
    let progress = elapsed / 1.18
    let strength = min(1, progress * 11) * (1 - progress)
    let previous = vectorGearColor(context.fx.vectorPreviousGearRaw ?? 3)
    let glow = mixColor(previous, tint, min(1, progress * 2.5))
    let middle = 424.0
    for side in [-1.0, 1.0] {
        let x = middle + side * (28 + 464 * progress)
        let ribbon = DashPath()
        ribbon.moveTo(x - 63, 0)
        ribbon.lineTo(x + 29, 0)
        ribbon.lineTo(x + 134, 480)
        ribbon.lineTo(x + 35, 480)
        ribbon.close()
        canvas.save()
        canvas.clipPath(path: ribbon)
        canvas.fillLinearGradient(rect: DashRect(x: 0, y: 0, width: 848, height: 480),
                                  x1: x - 30, y1: 0, x2: x + 100, y2: 0,
                                  colors: [withAlpha(glow, 0), withAlpha(glow, strength * 0.52), withAlpha(glow, 0)],
                                  locations: [0, 0.6, 1])
        canvas.restore()
    }
}

private func vectorGearColor(_ value: Int) -> DashColor {
    gearshiftMode(value)?.accent ?? rgba(173, 155, 150)
}

func gearshiftMode(_ value: Int) -> (short: String, title: String, accent: DashColor, slot: Int)? {
    switch value {
    case 0: return ("A", "ASSIST", rgba(87, 172, 234), 0)
    case 1: return ("E", "ECO", rgba(90, 231, 173), 1)
    case 2: return ("D", "DRIVE", rgba(84, 185, 255), 2)
    case 3: return ("S", "SPORT", rgba(253, 74, 41), 3)
    case 4: return ("4", "TURBO", rgba(248, 38, 102), 3)
    case 5: return ("X1", "CUSTOM X1", rgba(246, 150, 47), 4)
    case 6: return ("X2", "CUSTOM X2", rgba(202, 121, 255), 5)
    default: return nil
    }
}
