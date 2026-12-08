import CoreText
import UIKit

enum DashboardTheme: String, CaseIterable, Identifiable {
    case sport, trackpro, daylight, bmwSport, hyperdrive, firefly, blade, kinetik, virtualCockpit, navHUD, warpTunnel
    var id: String { rawValue }
    private var labels: (String, String) {
        switch self {
        case .navHUD: return ("战机导航", "路线地图 · 大箭头")
        case .sport: return ("运动霓虹", "霓虹圆弧")
        case .trackpro: return ("赛道遥测", "赛道转速条")
        case .daylight: return ("极简高亮", "强光白底")
        case .bmwSport: return ("宝马运动", "宝马 TFT 运动")
        case .hyperdrive: return ("超维引擎", "曲速反应堆")
        case .firefly: return ("流萤·萨姆", "Live2D 萨姆")
        case .blade: return ("锋线竞速", "折线功率条")
        case .kinetik: return ("动能竞速", "中置功率环")
        case .virtualCockpit: return ("超跑座舱", "金属红针表盘")
        case .warpTunnel: return ("曲速穿梭", "3D 曲速隧道 · 等离子推进")
        }
    }
    var title: String { labels.0 }
    var subtitle: String { labels.1 }
    var isContinuousDynamic: Bool { self == .warpTunnel || self == .firefly }

    static let fireflyTireReadingsFrame = CGRect(x: 628, y: 421, width: 194, height: 40)
    static let fireflyNavigationViewport = CGRect(x: 346, y: 49, width: 214, height: 212)

    func draw(on canvas: DashCanvas, snapshot: TelemetrySnapshot,
              showsNavigation: Bool, reference: NinebotThemeRenderer, storeDrawing: StoreThemeDrawing? = nil) {
        let reservesStatusRow: Bool
        let fullMap: Bool
        if case .vector(let id, _, let theme)? = storeDrawing {
            fullMap = theme.usesFullMap(id: id)
            reservesStatusRow = theme.schema == 3 && !fullMap
        } else {
            reservesStatusRow = false
            fullMap = false
        }
        let panel = RidePanel(c: canvas, s: snapshot)
        let guidance = canvas.guidance ?? GuidanceFrame()
        let allowsNavigation = storeDrawing?.hasNavigation ?? (self == .navHUD || guidance.car || guidance.active)
        let mountsNavigation = showsNavigation && allowsNavigation
        defer {
            if !reservesStatusRow, let phase = snapshot.centerNOSPhase {
                canvas.drawNOSCenterWaveUnderVehicleOverlays(screen: canvas.screen, phase: phase,
                                                             strength: snapshot.nosEffectStrength,
                                                             light: storeDrawing == nil && self == .daylight)
            }
        }
        if storeDrawing == nil && self == .firefly {
            canvas.ctx.saveGState()
            defer { canvas.ctx.restoreGState() }
            canvas.ctx.scaleBy(x: canvas.size.width / 848, y: canvas.size.height / 480)
            let legacy = DashCanvas(ctx: canvas.ctx, size: CGSize(width: 848, height: 480), wallpaper: canvas.wallpaper)
            legacy.guidance = canvas.guidance
            legacy.themeStyle = canvas.themeStyle
            let panel = RidePanel(c: legacy, s: snapshot)
            panel.firefly(showsNavigation: mountsNavigation, motion: reference.fireflyMotion(for: panel))
            if mountsNavigation {
                panel.drawNavigationMap(guidance, in: Self.fireflyNavigationViewport)
            }
            if snapshot.stockVehicle.tires.hasSamples {
                panel.drawFireflyTires(in: Self.fireflyTireReadingsFrame)
            }
            return
        }

        reference.draw(self, on: canvas, snapshot: snapshot, showsNavigation: mountsNavigation,
                       storeDrawing: storeDrawing) { viewport, visibleGuidance in
            let useFighterCarViewport = storeDrawing == nil && self == .navHUD && visibleGuidance.car
            panel.drawNavigationMap(visibleGuidance, in: useFighterCarViewport ? GuidanceFrame.mapRect : viewport,
                                    fullMap: fullMap)
        }
    }

}

func rgb(_ value: Int) -> UIColor {
    UIColor(red: CGFloat((value >> 16) & 255)/255, green: CGFloat((value >> 8) & 255)/255,
            blue: CGFloat(value & 255)/255, alpha: 1)
}

struct RidePanel {
    let c: DashCanvas
    let s: TelemetrySnapshot
    let meter: MotorPowerGauge
    init(c: DashCanvas, s: TelemetrySnapshot) {
        self.c = c
        self.s = s
        self.meter = MotorPowerGauge(s)
    }
    let muted = rgb(0xa7b4cb), aqua = rgb(0x0bd3f0), green = rgb(0x30e694)
    let orange = rgb(0xffa63d), magenta = rgb(0xf13561), red = rgb(0xff243a)
    let lime = rgb(0x94e531), gold = rgb(0xffbf29)
    var top: Int { SpeedometerScale.maximum(for: s.dialLimit) }
    var fraction: CGFloat { min(1,max(0, s.speedKph / Double(top))) }
    var speed: String { String(format: "%.0f", s.speedKph) }
    var trip: String { String(format: "%.2f", s.displayedTripDistanceKm) }
    var peak: String { String(format: "%.1f", s.maxSpeedKph) }
    var mean: String { String(format: "%.1f", s.avgSpeedKph) }
    var charge: String { s.batteryPercent.map { "\($0)%" } ?? "—" }
    var range: String { StockVehicleReadings.rangeText(s.vehicleRangeKm) }
    var peakPower: String { s.peakPowerWatts > 0 || s.vehiclePowerWatts != nil ? formatPower(s.peakPowerWatts) : "—" }
    var regen: String { s.peakRegenWatts > 0 || s.vehiclePowerWatts != nil ? formatPower(-abs(s.peakRegenWatts)) : "—" }
    var heading: String {
        guard s.hasGPSFix || s.isSimulated else { return "—" }
        let d = (Int(s.headingDegrees.rounded()) % 360 + 360) % 360
        return "\(["N","NE","E","SE","S","SW","W","NW"][((d+22)/45)%8]) \(d)°"
    }
    var source: String { s.isSimulated ? "模拟骑行" : s.speedSource.rawValue }
    var drive: String { meter.level.chineseName }
    var driveInk: UIColor {
        switch meter.level {
        case .unavailable, .idle: return muted
        case .recovery: return green
        case .eco: return rgb(0xb7e897)
        case .sport: return gold
        case .boost: return rgb(0xff7832)
        case .maximum: return rgb(0xff3882)
        }
    }

    func heat(at fraction: CGFloat) -> UIColor {
        let t = min(1,max(0,fraction))*4
        if t < 1 { return mix(aqua,rgb(0xa8eaa4),t) }
        if t < 2 { return mix(rgb(0xa8eaa4),gold,t-1) }
        if t < 3 { return mix(gold,rgb(0xff693a),t-2) }
        return mix(rgb(0xff693a),rgb(0xff337d),t-3)
    }
    var time: String {
        let t = Int(max(0, s.displayedTripDurationSec))
        return t < 3600 ? String(format: "%02d:%02d",t/60,t%60) : String(format: "%d:%02d:%02d",t/3600,t/60%60,t%60)
    }
    var phase: CGFloat { s.timestamp.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) }
    func formatPower(_ p: Double) -> String {
        let text = MotorPowerGauge.display(p)
        return text.number+" "+text.unit
    }

    func drawTireReadings(in frame: CGRect, light: Bool) {
        let tires = s.stockVehicle.tires
        let numberInk = light ? rgb(0x101521) : rgb(0xf3f8ff)
        let unitInk = light ? rgb(0x303e55) : rgb(0xc6d4e7)
        let ctx = c.ctx
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: frame)
        if c.wallpaper != nil {
            let shadow = (light ? UIColor.white : .black).withAlphaComponent(0.85)
            ctx.setShadow(offset: .zero, blur: 2, color: shadow.cgColor)
        }
        let stacked = frame.width < 182 && frame.height >= 38
        let wheelWidth = stacked ? frame.width : frame.width / 2
        let rowHeight = stacked ? frame.height / 2 : frame.height
        let scale = min(1, wheelWidth / 90, rowHeight / 17)
        for (index, (tag, pressure, temperature)) in [
            ("F", tires.frontPressureBar, tires.frontTemperatureC),
            ("R", tires.rearPressureBar, tires.rearTemperatureC)
        ].enumerated() {
            let x = frame.minX + (stacked ? 0 : CGFloat(index) * wheelWidth)
            let y = frame.minY + (stacked ? CGFloat(index) * rowHeight : 0) + rowHeight / 2
            let level = StockTires.alertLevel(pressureBar: pressure, temperatureC: temperature)
            let tempLevel = StockTires.alertLevel(pressureBar: nil, temperatureC: temperature)
            let alert = tireAlertInk(level, normal: aqua, light: light)
            let pText = pressure.map { String(format: "%.1f", $0) } ?? "—"
            let tText = temperature.map { String(format: "%.0f°C", $0) } ?? "—°C"
            dot(x + 3 * scale, y, 2.4 * scale, alert)
            type(tag, x + 9 * scale, y - 5 * scale, 12 * scale, 10 * scale, level > 0 ? alert : unitInk)
            type(pText, x + 22 * scale, y - 7 * scale, 31 * scale, 14 * scale,
                 tireAlertInk(level, normal: numberInk, light: light), weight: .black)
            let tempX = stacked ? frame.maxX - 37 * scale : x + 56 * scale
            type(tText, tempX, y - 5 * scale, 35 * scale, 10 * scale,
                 tireAlertInk(tempLevel, normal: unitInk, light: light), stacked ? .right : .left)
        }
    }

    private func tireAlertInk(_ level: Int, normal: UIColor, light: Bool) -> UIColor {
        switch level {
        case 2: return rgb(light ? 0xb31729 : 0xff6576)
        case 1: return rgb(light ? 0xa94b00 : 0xffbc58)
        default: return normal
        }
    }

    // Place glyph ink within the design-space rectangle. This keeps the km/h unit
    // independent of digit count and avoids clipping long signed watt readings.
    func type(_ text: String,_ x: CGFloat,_ y: CGFloat,_ width: CGFloat,_ height: CGFloat,
              _ color: UIColor = .white,_ align: NSTextAlignment = .left,
              italic: Bool = false, weight: UIFont.Weight = .heavy, glow: UIColor? = nil, outline: Bool = false) {
        guard width > 0, height > 0, !text.isEmpty else { return }
        let slot = c.themeStyle.slots?["\(Int(floor(x + 0.5))),\(Int(floor(y + 0.5)))"]
        let x = x + CGFloat(slot?.dx ?? 0), y = y + CGFloat(slot?.dy ?? 0)
        let color = slot?.color.flatMap { Int($0, radix: 16) }.map(rgb) ?? color
        if text == "—" {
            let w = min(width, height * 1.05)
            let dx = align == .right ? width-w : align == .center ? (width-w)/2 : 0
            rect(x+dx,y+height*0.47,w,max(1,height*0.08),color)
            return
        }
        let font = UIFont.systemFont(ofSize: height, weight: weight)
        var attrs: [NSAttributedString.Key: Any] = [.font:font,.foregroundColor:color]
        if outline {
            attrs[.strokeWidth] = 4
            attrs[.strokeColor] = color
        }
        let attributed = NSAttributedString(string:text, attributes:attrs)
        let line = CTLineCreateWithAttributedString(attributed)
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard ink.width > 0, ink.height > 0 else { return }
        let shear: CGFloat = italic ? 0.17 : 0
        let bounds = ink.applying(CGAffineTransform(a:1,b:0,c:shear,d:1,tx:0,ty:0))
        let scale = min(height/bounds.height, width/bounds.width)
        let rendered = bounds.width * scale
        let left = x + (align == .center ? (width-rendered)/2 : align == .right ? width-rendered : 0)
        let ctx = c.ctx
        let textTop = y + (height - ink.height * scale) / 2
        let rasterSize = height * scale
        var adaptive: WallpaperTextContrast.Style?
        if let wallpaperText = c.wallpaperText, !outline {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
                let fill = rgba(red * 255, green * 255, blue * 255, alpha)
                adaptive = wallpaperText.style(for: fill, size: rasterSize,
                                               in: CGRect(x: left, y: textTop, width: rendered, height: ink.height * scale))
            }
        }
        let fillLine: CTLine
        if let fill = adaptive?.fill {
            attrs[.foregroundColor] = UIColor(red: fill.r / 255, green: fill.g / 255, blue: fill.b / 255, alpha: fill.a)
            fillLine = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        } else {
            fillLine = line
        }
        ctx.saveGState()
        ctx.translateBy(x: left - bounds.minX * scale, y: textTop + ink.maxY * scale)
        ctx.scaleBy(x:scale,y:-scale)
        ctx.concatenate(CGAffineTransform(a:1,b:0,c:shear,d:1,tx:0,ty:0))
        ctx.textMatrix = .identity
        if let adaptive {
            let edge = adaptive.edge
            attrs[.strokeWidth] = adaptive.width / rasterSize * 100
            attrs[.strokeColor] = UIColor(red: edge.r / 255, green: edge.g / 255, blue: edge.b / 255, alpha: edge.a)
            ctx.textPosition = .zero
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs)), ctx)
        }
        if let glow { ctx.setShadow(offset:.zero,blur:9,color:glow.cgColor) }
        ctx.textPosition = .zero
        CTLineDraw(fillLine,ctx)
        ctx.restoreGState()
    }
    func rect(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ color: UIColor,_ radius: CGFloat = 0) {
        guard w > 0, h > 0 else { return }
        c.roundedRect(CGRect(x:x,y:y,width:w,height:h),radius:radius,fill:color)
    }
    func card(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ fill: UIColor,_ edge: UIColor,_ r: CGFloat = 14) {
        let frame = CGRect(x:x,y:y,width:w,height:h)
        c.roundedRect(frame,radius:r,fill:fill.withAlphaComponent(c.wallpaper == nil ? 1 : 0.76))
        c.roundedRectStroke(frame,radius:r,color:edge,width:1.3)
    }
    func path(_ points: [(CGFloat,CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let first = points.first else { return p }
        p.move(to:CGPoint(x:first.0,y:first.1))
        for v in points.dropFirst() { p.addLine(to:CGPoint(x:v.0,y:v.1)) }
        if close { p.closeSubpath() }
        return p
    }
    func poly(_ pts: [(CGFloat,CGFloat)],_ color: UIColor) { c.fillPath(path(pts),color:color) }
    func stroke(_ pts: [(CGFloat,CGFloat)],_ color: UIColor,_ w: CGFloat = 1) { c.strokePath(path(pts,close:false),color:color,width:w) }
    func gradient(_ shape: CGPath,_ start: CGPoint,_ end: CGPoint,_ colors: [UIColor]) {
        let ctx = c.ctx
        guard let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),colors:colors.map(\.cgColor) as CFArray,locations:nil) else { return }
        ctx.saveGState(); ctx.addPath(shape); ctx.clip()
        ctx.drawLinearGradient(grad,start:start,end:end,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation]); ctx.restoreGState()
    }
    func pos(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat,_ degrees: CGFloat) -> (CGFloat,CGFloat) {
        let a = (degrees - 90) * .pi / 180
        return (x+r*cos(a),y+r*sin(a))
    }
    func arc(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat,_ a: CGFloat,_ b: CGFloat,_ color: UIColor,_ w: CGFloat) {
        c.arc(center:CGPoint(x:x,y:y),radius:r,startDeg:a,endDeg:b,color:color,width:w)
    }
    func dot(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat,_ color: UIColor) { rect(x-r,y-r,r*2,r*2,color,r) }
    func live(_ x: CGFloat,_ y: CGFloat, heading showHeading: Bool = false, light: Bool = false, pill width: CGFloat = 0) {
        let textInk: UIColor = light ? rgb(0x142031) : .white
        if width > 0 { card(x,y,width,25,light ? rgb(0xf3f5f9) : rgb(0x121b25),light ? rgb(0xd4dbe4) : rgb(0x34464f),13) }
        let px = x + (width > 0 ? 15 : 4)
        dot(px,y+12,4,s.isSimulated ? aqua : s.bleConnected ? lime : muted)
        type(source,px+10,y+6,95,12,textInk)
        if showHeading { type(heading,x+width-100,y+6,86,12,light ? .darkGray : muted,.right) }
    }
    func chart(_ frame: CGRect, _ ink: UIColor) {
        let history = s.speedHistory.suffix(60).filter { $0.isFinite }
        let points = history.count >= 2 ? history : [0, s.speedKph]
        let peak = max(Double(top), (points.max() ?? 0) * 1.05)
        func y(_ value: Double) -> CGFloat {
            frame.maxY - CGFloat(min(1, max(0, value / peak))) * frame.height
        }
        let samples = points.enumerated().map { index, speed in
            CGPoint(x: frame.minX + CGFloat(index) * frame.width / CGFloat(points.count - 1), y: y(speed))
        }
        c.ctx.saveGState()
        c.ctx.setLineDash(phase: 0, lengths: [4, 4])
        stroke([(frame.minX, y(s.avgSpeedKph)), (frame.maxX, y(s.avgSpeedKph))], ink.withAlphaComponent(0.28), 1.4)
        c.ctx.restoreGState()

        let trace = CGMutablePath()
        let first = samples[0]
        let last = samples[samples.count - 1]
        trace.move(to: first)
        for (previous, current) in zip(samples, samples.dropFirst()) {
            trace.addQuadCurve(to: CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2),
                               control: previous)
        }
        trace.addLine(to: last)
        guard let area = trace.mutableCopy() else { return }
        area.addLine(to: CGPoint(x: last.x, y: frame.maxY))
        area.addLine(to: CGPoint(x: first.x, y: frame.maxY))
        area.closeSubpath()
        gradient(area, CGPoint(x: 0, y: frame.minY), CGPoint(x: 0, y: frame.maxY),
                 [ink.withAlphaComponent(0.34), ink.withAlphaComponent(0)])
        c.strokePath(trace, color: ink.withAlphaComponent(0.35), width: 6)
        let edge = trace.copy(strokingWithWidth: 2.6, lineCap: .round, lineJoin: .round, miterLimit: 1)
        gradient(edge, CGPoint(x: first.x, y: 0), CGPoint(x: last.x, y: 0), [ink, gold])
        for (radius, opacity) in [(7.0, 0.12), (5.0, 0.32)] {
            dot(last.x, last.y, radius, gold.withAlphaComponent(opacity))
        }
        dot(last.x, last.y, 2.6, .white)
    }

    func segmentedPowerArc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat,
                           start: CGFloat, zero: CGFloat, end: CGFloat, count: Int, width: CGFloat) {
        let output = meter.output
        let gap: CGFloat = 0.45
        let step = (end-start)/CGFloat(count)
        let tip = zero+output*(end-zero)
        let recoveryTip = zero-meter.recovery*(zero-start)
        // The white dash follows short-term peak output even after the live reading drops.
        for i in 0..<count {
            let a = start+CGFloat(i)*step
            let center = a+step/2
            let positive = center >= zero
            let part = min(1,max(0,(center-zero)/(end-zero)))
            let lit = positive ? output > 0 && a < tip : meter.recovery > 0 && a+step > recoveryTip
            let ink = positive ? heat(at:part) : green
            let ctx = c.ctx
            ctx.saveGState()
            if lit, positive, part > 0.40 {
                let shimmer = meter.level == .maximum ? 0.10*sin(phase*6*CGFloat.pi) : 0
                ctx.setShadow(offset:.zero,blur:3+7*part,color:ink.withAlphaComponent(0.40+0.35*part+shimmer).cgColor)
            }
            arc(x,y,r,a+gap,a+step-gap,lit ? ink : rgb(0x22252c),width)
            ctx.restoreGState()
        }
        if meter.hold > output+0.012 {
            let angle = zero+meter.hold*(end-zero)
            arc(x,y,r,angle-1.7,angle+1.7,.white,width)
        }
        stroke([pos(x,y,r-width*0.9,zero),pos(x,y,r+width*0.65,zero)],muted,1.8)
    }

    /// Keep units on the baseline in a smaller face, as on the five-inch display.
    func inlinePower(_ x: CGFloat,_ y: CGFloat,_ width: CGFloat,_ height: CGFloat,
                     align: NSTextAlignment, color: UIColor) {
        guard let watts = meter.watts else { type("—",x,y,width,height,muted,align); return }
        let parts = splitPowerValue(watts, percentage: s.powerPercentDisplay)
        let text = (number: parts.value, unit: parts.unit)
        let unitHeight = height*0.52
        func glyphWidth(_ string: String,_ size: CGFloat) -> CGFloat {
            let font = UIFont.systemFont(ofSize:size,weight:.heavy)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string:string,attributes:[.font:font]))
            let bounds = CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
            return bounds.width*size/max(1,bounds.height)
        }
        let numberWidth = glyphWidth(text.number,height)
        let unitWidth = glyphWidth(text.unit,unitHeight)
        let scale = min(1,width/(numberWidth+unitWidth+4))
        let w = (numberWidth+unitWidth+4)*scale
        let left = x+(align == .right ? width-w : (width-w)/2)
        type(text.number,left,y,numberWidth*scale,height,color,.left)
        type(text.unit,left+(numberWidth+4)*scale,y+height-unitHeight,unitWidth*scale,unitHeight,driveInk)
    }
    func mix(_ a:UIColor,_ b:UIColor,_ t:CGFloat)->UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, blue2: CGFloat = 0, alpha2: CGFloat = 0
        a.getRed(&r, green: &g, blue: &blue, alpha: &alpha)
        b.getRed(&r2, green: &g2, blue: &blue2, alpha: &alpha2)
        return UIColor(red: r + (r2 - r) * t, green: g + (g2 - g) * t,
                       blue: blue + (blue2 - blue) * t, alpha: alpha + (alpha2 - alpha) * t)
    }
}

// Adapted from NinebotDash FireflyTheme.swift (zyfzsi, 2de45ec), 2026-12-08.
struct FireflyMotion {
    private var previous: Date?
    private(set) var energy: CGFloat = 0
    private(set) var time: CGFloat = 1.2
    private(set) var wing: CGFloat = 0.8
    private(set) var breath: CGFloat = 0.6
    private(set) var hair: CGFloat = 0.5
    private(set) var wind: CGFloat = 0
    private(set) var lean: CGFloat = 0
    private(set) var flight: CGFloat = 95

    mutating func update(stamp: Date, speed: CGFloat, output: CGFloat, g: CGFloat) {
        let target = min(1, max(speed * 0.85, output * 1.05))
        let targetWind = min(1, speed * 0.92 + output * 0.25)
        let targetLean = abs(g) < 0.03 ? 0 : min(1, max(-1, g))
        let dt = previous.map { stamp.timeIntervalSince($0) } ?? 2
        guard dt != 0 else { return }
        previous = stamp
        guard dt > 0, dt < 2 else {
            energy = target
            wind = targetWind
            lean = targetLean
            return
        }
        energy += (target - energy) * (1 - exp(-dt / (target >= energy ? 0.16 : 0.34)))
        wind += (targetWind - wind) * (1 - exp(-dt / 0.24))
        lean += (targetLean - lean) * (1 - exp(-dt / 0.22))
        time += dt
        wing += dt * (1.15 + 0.55 * energy)
        breath += dt * (1.45 + 0.40 * energy)
        hair += dt * (1.35 + 1.65 * wind)
        flight += dt * (16 + 24 * energy)
    }
}

private extension RidePanel {

    func drawFireflyNOS(center: CGPoint, dialRadius: CGFloat) {
        guard let value = s.stockVehicle.nosPercent else { return }
        let percent = min(100, max(0, value))
        let accent = rgb(s.stockVehicle.nosReleaseStartedAt == nil ? 0xcca5ff : 0xff6a89)
        let radius = dialRadius + 25
        // The upper-left segment passes under the theme's logo.
        drawNOSProgress(start: -133, end: 133, gap: -37 ... -6, percent: percent) { from, to, filled in
            arc(center.x, center.y, radius, from, to, filled ? accent : accent.withAlphaComponent(0.28), 3.2)
        }
        type("NOS \(percent)%", center.x + 46, center.y + 119, 78, 11, accent, .center)
    }

    func drawFireflyNOSInside(_ panel: CGPath) {
        guard s.centerNOSPhase == nil, s.nosGlowIntensity > 0 else { return }
        c.ctx.saveGState()
        defer { c.ctx.restoreGState() }
        c.ctx.addPath(panel)
        c.ctx.clip()
        DashCanvas.drawNOSAmbient(in: c.ctx, screen: .fiveInch, intensity: s.nosGlowIntensity,
                                   strength: s.nosEffectStrength)
    }

    func fireflyGlow(x: CGFloat, y: CGFloat, radius: CGFloat, color: UIColor, alpha: CGFloat) {
        guard let glow = CGGradient(colorsSpace: nil,
                                     colors: [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(0).cgColor] as CFArray,
                                     locations: [0, 1]) else { return }
        let point = CGPoint(x: x, y: y)
        c.ctx.drawRadialGradient(glow, startCenter: point, startRadius: 0, endCenter: point,
                                 endRadius: radius, options: [])
    }

    func fireflyBackdrop() {
        let bounds = CGPath(rect: CGRect(x: 0, y: 0, width: 848, height: 480), transform: nil)
        gradient(bounds, .zero, CGPoint(x: 848, y: 480),
                 [rgb(0x050e12), rgb(0x071618), rgb(0x040b10)])
        let mint = rgb(0x39efbd)
        fireflyGlow(x: 468, y: 236, radius: 290 + 55 * meter.output, color: mint,
                    alpha: 0.16 + 0.13 * meter.output)
        fireflyGlow(x: 184, y: 260, radius: 220, color: mint, alpha: 0.10 + 0.11 * fraction)
    }

    func drawFireflyParticles(foreground: Bool) {
        let energy = min(1, max(fraction * 0.85, meter.output * 1.05))
        let wind = min(1, fraction * 0.92 + meter.output * 0.25)
        let distance = CGFloat(s.displayedTripDistanceKm) * 1100
        for index in foreground ? 16..<26 : 0..<16 {
            let seedX = CGFloat(hashUnit(index, 17))
            let seedY = CGFloat(hashUnit(index, 31))
            let rate = 0.65 + 0.70 * CGFloat(hashUnit(index, 47))
            let travel = (seedY * 476 + (140 + phase * 26 + distance) * rate).truncatingRemainder(dividingBy: 476)
            let y = 478 - travel
            let x = 18 + seedX * 812 + sin(phase * (0.75 + 0.45 * rate) + seedX * 12) * (12 + 8 * rate)
                - wind * 20 * travel / 476
            let dx = (x - 470) / 62, dy = (y - 232) / 66
            let faceClear = foreground ? min(1, max(0, (dx * dx + dy * dy - 0.85) / 0.65)) : 1
            let fade = min(1, max(0, (478 - y) / 42)) * min(1, max(0, (y - 4) / 38))
            let twinkle = 0.62 + 0.38 * sin(phase * (1.6 + rate * 1.2) + CGFloat(index) * 1.7)
            let alpha = fade * faceClear * twinkle * (0.48 + 0.40 * energy) * (foreground ? 1 : 0.72)
            guard alpha >= 0.02 else { continue }
            let color = index % 3 == 0 ? rgb(0xffe89e) : rgb(0x56ecbb)
            let core = (1.5 + 1.8 * CGFloat(hashUnit(index, 61))) * (foreground ? 1.05 : 0.85)
            fireflyGlow(x: x, y: y, radius: core * (4 + 1.5 * energy), color: color, alpha: alpha * 0.68)
            if fraction > 0.18 {
                let tail = (5 + 22 * fraction) * rate
                c.strokePath(path([(x, y), (x + tail * 0.50, y + tail * 0.82)], close: false),
                             color: color.withAlphaComponent(alpha * 0.46), width: core * 0.95, cap: .round)
            }
            dot(x, y, core, UIColor.white.withAlphaComponent(min(1, alpha * 1.25)))
        }
    }

    func dial(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat,_ start: UIColor,_ end: UIColor, innerPower: Bool = false) {
        let extent: CGFloat = innerPower ? 138 : 122
        let first = -extent, span = extent * 2, count = innerPower ? 48 : 54, step = span / CGFloat(count)
        arc(x, y, r + 16, first, extent, start.withAlphaComponent(0.24), 1.8)
        if innerPower {
            for angle in [first, first + span / 3, first + span * 2 / 3, extent] {
                arc(x, y, r + 16, angle - 4.5, angle + 4.5, start.withAlphaComponent(0.88), 3.2)
            }
            let spin = CGFloat(s.displayedTripDistanceKm * 10000).truncatingRemainder(dividingBy: 360)
            for index in 0..<12 {
                let angle = CGFloat(index) * 30 + spin
                arc(x, y, 87, angle, angle + 12, start.withAlphaComponent(0.30), 2.6)
            }
        }
        for i in 0..<count {
            let f = CGFloat(i)/CGFloat(count), a = first+CGFloat(i)*step
            let tint = mix(start,end,min(1,f*1.7))
            let fill = min(1, max(0, fraction * CGFloat(count) - CGFloat(i)))
            let track = f > 0.875 && innerPower ? red.withAlphaComponent(0.18) : rgb(0x1a2931)
            if fill > 0 && innerPower {
                arc(x, y, r, a + 0.85, a + step - 0.85, tint.withAlphaComponent(0.17 * fill), 25)
            }
            arc(x, y, r, a + 0.85, a + step - 0.85, mix(track, tint, fill), innerPower ? 16 : 15)
        }
        for m in SpeedometerScale.marks(upTo:top,intervals:8) {
            let f = CGFloat(m)/CGFloat(top), a = first+f*span
            stroke([pos(x,y,r-7,a),pos(x,y,r-19,a)], f <= fraction ? .white : muted.withAlphaComponent(0.4),2)
            let q = pos(x,y,r-39,a)
            type("\(m)",q.0-17,q.1-5,34,11,f <= fraction ? .white : muted.withAlphaComponent(0.61),.center)
        }
        if fraction > 0 {
            let pt = pos(x,y,r,first+fraction*span)
            fireflyGlow(x: pt.0, y: pt.1, radius: 26, color: end, alpha: 0.81)
            dot(pt.0, pt.1, 5.5, .white)
        }
        if innerPower {
            segmentedPowerArc(x,y,r*0.565,start:first,zero:first+span*0.14,end:extent,count:38,width:8)
        }
    }


    static let layers: [String: UIImage] = {
        let names=["hair_back","body","head_open","head_half","head_closed","hsr_logo","sam_core","sam_wing_l","sam_wing_r"]
        return Dictionary(uniqueKeysWithValues:names.compactMap { name in
            UIImage(named:"firefly_"+name).map { (name,$0) }
        })
    }()

    func drawFireflyArtwork(compact: Bool, motion: FireflyMotion) {
        c.ctx.saveGState()
        if compact {
            // Move the character below the map, clear of the vehicle's upper-right overlay.
            let artworkTop = DashboardTheme.fireflyNavigationViewport.maxY + 2
            c.ctx.clip(to: CGRect(x: 320, y: artworkTop, width: 296, height: 413 - artworkTop))
            c.ctx.translateBy(x: 141, y: 139)
            c.ctx.scaleBy(x: 0.74, y: 0.74)
        }
        c.ctx.clip(to: CGRect(x: 266, y: 40, width: 364, height: 416))
        func sprite(_ name: String, center: CGPoint, size: CGSize, anchor: CGPoint,
                    angle: CGFloat = 0, alpha: CGFloat = 1) {
            guard let image = Self.layers[name] else { return }
            c.ctx.saveGState()
            c.ctx.translateBy(x: center.x, y: center.y)
            c.ctx.rotate(by: angle * .pi / 180)
            image.draw(in: CGRect(x: -size.width * anchor.x, y: -size.height * anchor.y,
                                  width: size.width, height: size.height), blendMode: .normal, alpha: alpha)
            c.ctx.restoreGState()
        }

        let energy = motion.energy
        let breath = sin(motion.breath)
        let sway = sin(motion.wing)
        let wind = motion.wind
        let lean = motion.lean
        let hoverX = 452 - 4.5 * lean, hoverY = 138 + 3 * sway
        let armor = 0.56 + 0.05 * energy
        let wing = armor * (1 + 0.05 * energy + 0.014 * sway)
        let flare = 1 + 5.5 * energy + sway * (1.2 + 1.1 * energy)
        let opacity = 0.36 + 0.56 * energy
        sprite("sam_wing_l", center: CGPoint(x: hoverX - 26 * armor, y: hoverY + 14 * armor),
               size: CGSize(width: 280 * wing, height: 312 * wing), anchor: CGPoint(x: 0.86, y: 0.64),
               angle: -flare, alpha: opacity)
        sprite("sam_wing_r", center: CGPoint(x: hoverX + 20 * armor, y: hoverY + 12 * armor),
               size: CGSize(width: 360 * wing, height: 242 * wing), anchor: CGPoint(x: 0.22, y: 0.62),
               angle: flare, alpha: opacity)
        sprite("sam_core", center: CGPoint(x: hoverX, y: hoverY + 12 * armor),
               size: CGSize(width: 320 * armor, height: 180 * armor), anchor: CGPoint(x: 0.5, y: 0.52),
               angle: -lean * 0.9, alpha: opacity)

        let visor = CGPoint(x: hoverX - 7 * armor, y: hoverY + 8 * armor)
        fireflyGlow(x: visor.x, y: visor.y, radius: 12 + 29 * energy,
                    color: rgb(0xcfff9e), alpha: (0.20 + 0.52 * energy) * (0.90 + 0.10 * sway))

        let character = CGSize(width: 376 * 0.675, height: 512 * 0.675)
        let center = 186.0 / 376.0
        let waist = 366.0 / 512.0, neck = 206.0 / 512.0, hair = 136.0 / 512.0
        let torso = CGPoint(x: 470 + 2.4 * lean, y: 296 - 1.5 * breath + (waist - 0.5) * character.height)
        let bodyAngle = -lean + breath * 0.25
        let headAngle = bodyAngle + sin(motion.time * 0.55) * 0.45
        func joint(_ anchor: CGPoint, distance: CGFloat, angle: CGFloat) -> CGPoint {
            let radians = angle * .pi / 180
            return CGPoint(x: anchor.x + sin(radians) * distance, y: anchor.y - cos(radians) * distance)
        }
        let headCenter = joint(torso, distance: (waist - neck) * character.height, angle: bodyAngle)
        let hairCenter = joint(headCenter, distance: (neck - hair) * character.height, angle: headAngle)
        fireflyGlow(x: hairCenter.x, y: hairCenter.y, radius: 108 + 22 * energy, color: rgb(0x56ecbb),
                    alpha: 0.14 + 0.22 * energy)
        sprite("hair_back", center: hairCenter, size: character, anchor: CGPoint(x: center, y: hair),
               angle: headAngle + 1.6 * wind + sin(motion.hair) * (0.65 + 1.55 * wind))
        sprite("body", center: torso, size: character, anchor: CGPoint(x: center, y: waist), angle: bodyAngle)
        let cycle = motion.time.truncatingRemainder(dividingBy: 12.1)
        let blink = [CGFloat(0.18), 3.93, 8.44, 8.77, 11.46]
            .map { abs(cycle - $0) }.min() ?? 1
        let eyes = blink < 0.055 ? "head_closed" : (blink < 0.115 ? "head_half" : "head_open")
        sprite(eyes, center: headCenter, size: character, anchor: CGPoint(x: center, y: neck), angle: headAngle)
        let brooch = joint(torso, distance: (waist - 260.0 / 512.0) * character.height, angle: bodyAngle)
        fireflyGlow(x: brooch.x + 1.35, y: brooch.y, radius: 16 + 24 * energy,
                    color: rgb(0xc8ffc1), alpha: 0.26 + 0.46 * energy)
        c.ctx.restoreGState()
    }

    func drawFireflyTires(in frame: CGRect) {
        let tires = s.stockVehicle.tires
        let labelInk = rgb(0xb9e2d3)
        for (index, wheel) in [
            ("F", tires.frontPressureBar, tires.frontTemperatureC),
            ("R", tires.rearPressureBar, tires.rearTemperatureC)
        ].enumerated() {
            let x = frame.minX + CGFloat(index) * frame.width / 2
            let level = StockTires.alertLevel(pressureBar: wheel.1, temperatureC: wheel.2)
            let temperatureLevel = StockTires.alertLevel(pressureBar: nil, temperatureC: wheel.2)
            let ink = tireAlertInk(level, normal: rgb(0x78f4dc), light: false)
            let pressure = wheel.1.map { String(format: "%.1f", $0) } ?? "—"
            let temperature = wheel.2.map { String(format: "%.0f°C", $0) } ?? "—°C"
            dot(x + 3, frame.midY, 2.4, ink)
            type(wheel.0, x + 9, frame.midY - 5, 10, 10, labelInk)
            type(pressure, x + 22, frame.midY - 7, 31, 14,
                 tireAlertInk(level, normal: .white, light: false), weight: .black)
            type(temperature, x + 59, frame.midY - 5, 35, 10,
                 tireAlertInk(temperatureLevel, normal: labelInk, light: false))
        }
    }

    func drawFireflyCombustion(_ motion: FireflyMotion, foreground: Bool) {
        let energy = motion.energy
        let emerald = rgb(0x56ecbb)
        let warm = rgb(0xffb368)
        if !foreground {
            let center = CGPoint(x: 468, y: 248)
            let radius = 128 + 6 * energy
            let angle = motion.time * 3.5 * .pi / 180
            let corners = (0..<6).map { index in
                let direction = angle + CGFloat(index) * .pi / 3
                return (center.x + cos(direction) * radius, center.y + sin(direction) * radius)
            }
            c.ctx.saveGState()
            c.ctx.setLineDash(phase: 0, lengths: [14, 10])
            c.strokePath(path(corners), color: emerald.withAlphaComponent(0.14 + 0.16 * energy),
                         width: 1.8, cap: .round)
            c.ctx.restoreGState()
            arc(center.x, center.y, radius + 14, 115, 245, emerald.withAlphaComponent(0.16 + 0.18 * energy), 1.8)
            guard energy >= 0.08 else { return }
            for index in 0..<3 {
                let offset = CGFloat(index) * 28
                let pulse = motion.wing + CGFloat(index) * 1.1
                let ribbon = CGMutablePath()
                ribbon.move(to: CGPoint(x: 342 + offset * 0.7, y: 408))
                ribbon.addQuadCurve(to: CGPoint(x: 568 - offset * 0.5, y: 148 + offset * 0.9 + cos(pulse) * 8),
                                    control: CGPoint(x: 410 + sin(motion.wing * 0.9) * 10 + sin(pulse) * 12,
                                                     y: 290 - offset * 0.5))
                let color = index == 2 ? warm : emerald
                let alpha = (0.07 + 0.18 * energy) * (1 - CGFloat(index) * 0.18)
                c.strokePath(ribbon, color: color.withAlphaComponent(alpha),
                             width: 8 + 6 * energy - CGFloat(index) * 2, cap: .round)
            }
            return
        }
        for index in 0..<8 {
            let seed = CGFloat(hashUnit(index, 103))
            let rate = 0.72 + 0.56 * CGFloat(hashUnit(index, 149))
            let yTravel = (CGFloat(hashUnit(index, 131)) * 448 + motion.flight * rate).truncatingRemainder(dividingBy: 448)
            let y = 456 - yTravel
            let drift = sin(motion.time * 1.15 + seed * 10) * 16 - motion.wind * yTravel / 28
            let x = 290 + seed * 480 + drift
            let face = hypot((x - 470) / 56, (y - 236) / 62)
            let alpha = min(1, yTravel / 42, (y - 6) / 42, max(0, (face - 0.92) * 3))
            let length = 10 + 10 * CGFloat(hashUnit(index, 163)) + 5 * energy
            c.ctx.saveGState()
            c.ctx.translateBy(x: x, y: y)
            c.ctx.rotate(by: -0.75 + sin(motion.time * 1.4 + CGFloat(index)) * 0.25)
            let feather = CGMutablePath()
            feather.move(to: CGPoint(x: -length / 2, y: 0))
            feather.addQuadCurve(to: CGPoint(x: length / 2, y: 0), control: CGPoint(x: 0, y: length * 0.27))
            feather.addQuadCurve(to: CGPoint(x: -length / 2, y: 0), control: CGPoint(x: 0, y: -length * 0.27))
            c.fillPath(feather, color: (index % 3 == 0 ? warm : emerald).withAlphaComponent(alpha * (0.16 + 0.42 * energy)))
            c.ctx.restoreGState()
        }
        let flare = min(1, max((energy - 0.72) / 0.28, (fraction - 0.84) / 0.08, 0))
        guard flare > 0 else { return }
        let ember = (fraction > 0.9 ? rgb(0xff3c58) : warm).withAlphaComponent(flare * (0.23 + 0.07 * sin(motion.time * 7.23)))
        for (rect, start, end) in [
            (CGRect(x: 0, y: 0, width: 58, height: 480), CGPoint.zero, CGPoint(x: 58, y: 0)),
            (CGRect(x: 790, y: 0, width: 58, height: 480), CGPoint(x: 848, y: 0), CGPoint(x: 790, y: 0)),
            (CGRect(x: 0, y: 0, width: 848, height: 42), CGPoint.zero, CGPoint(x: 0, y: 42)),
            (CGRect(x: 0, y: 434, width: 848, height: 46), CGPoint(x: 0, y: 480), CGPoint(x: 0, y: 434)),
        ] {
            gradient(CGPath(rect: rect, transform: nil), start, end, [ember, ember.withAlphaComponent(0)])
        }
    }

    func firefly(showsNavigation: Bool, motion: FireflyMotion) {
        let mint=rgb(0x78f4dc),edge=rgb(0x347265)
        fireflyBackdrop()
        drawFireflyCombustion(motion, foreground: false)
        drawFireflyParticles(foreground: false)
        DashCanvas.drawNOSBackground(in: c.ctx, screen: .fiveInch, phase: s.centerNOSPhase,
                                     intensity: s.nosGlowIntensity, strength: s.nosEffectStrength)
        drawFireflyArtwork(compact: showsNavigation, motion: motion)
        drawFireflyCombustion(motion, foreground: true)
        drawFireflyParticles(foreground: true)
        Self.layers["hsr_logo"]?.draw(in:CGRect(x:17,y:49,width:145,height:81))
        live(showsNavigation ? 200 : 484,54,pill:122)
        let dialCenter = CGPoint(x:184,y:258)
        let dialRadius: CGFloat = 134
        dial(dialCenter.x,dialCenter.y,dialRadius,mint,rgb(0xd6ef9d),innerPower:true)
        drawFireflyNOS(center: dialCenter, dialRadius: dialRadius)
        type(speed,88,209,189,81,rgb(0xf5ffea),.center,italic:true,weight:.black,glow:mint.withAlphaComponent(0.8))
        type("K M / H",127,299,113,11,mint,.center)
        if meter.watts != nil {
            inlinePower(115,333,137,21,align:.center,color:meter.level == .recovery ? green : .white)
            type(drive,131,362,106,11,driveInk,.center)
        } else {
            type(String(format: "%+.2f G", s.longitudinalG),115,333,137,21,.white,.center)
            type("纵向加速度",131,362,106,11,muted,.center)
        }
        let pane=path([(616,286),(628,274),(834,274),(834,390),(822,402),(616,402)])
        c.fillPath(pane,color:rgb(0x0b1b1c).withAlphaComponent(0.83))
        drawFireflyNOSInside(pane)
        c.strokePath(pane,color:edge,width:1.6)
        let voltage = s.batteryVoltage.map { String(format: "%.1fV", $0) }
        type("电量", 630, 286, 75, 12, muted)
        type(voltage == nil ? "续航" : "电压", 742, 286, 78, 12, muted, .right)
        type(charge, 630, 305, 79, 20)
        type(voltage ?? range, 714, 305, 106, 19, mint, .right)
        let cells = CGFloat(s.batteryPercent ?? 0) / 10
        for i in 0..<10 {
            let fill = min(1, max(0, cells - CGFloat(i)))
            rect(630 + 19.1 * CGFloat(i), 331, 16.1, 7.5,
                 fill > 0.05 ? mint.withAlphaComponent(0.25 + 0.75 * fill) : rgb(0x233132))
        }
        chart(CGRect(x: 630, y: 348, width: 190, height: 44), mint)
        for (left,right) in [(CGFloat(16),CGFloat(607)),(616,834)] {
            let strip=path([(left+10,414),(right,414),(right-10,466),(left,466)])
            c.fillPath(strip,color:rgb(0x0a181b).withAlphaComponent(0.78))
            drawFireflyNOSInside(strip)
            c.strokePath(strip,color:edge,width:1.5)
        }
        let values = [("里程", trip, "km", UIColor.white), ("计时", time, "", mint),
                      ("极速", peak, "km/h", gold), ("均速", mean, "km/h", mint)]
        let cellWidth: CGFloat = 140.75
        for (index, item) in values.enumerated() {
            let x = 34 + CGFloat(index) * cellWidth
            type(item.0, x, 422, 71, 11, muted)
            type(item.1, x, 440, 118, 19, item.3)
            type(item.2, x + cellWidth - 64, 422, 46, 10, muted, .right)
            if index > 0 { stroke([(x - 9, 425), (x - 9, 455)], mint.withAlphaComponent(0.18), 1.5) }
        }
        guard !s.stockVehicle.tires.hasSamples else { return }
        type("峰值输出",633,424,85,10,muted);type(peakPower,633,442,90,15,orange)
        type("最大回收",731,424,85,10,muted,.right);type(regen,729,442,87,15,green,.right)
    }

}
