import CoreText
import UIKit

enum DashboardTheme: String, CaseIterable, Identifiable {
    case sport, trackpro, daylight, bmwSport, hyperdrive, firefly, blade, kinetik, virtualCockpit, navHUD, warpTunnel, mechaCockpit

    static let exposesEVA = false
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
        case .mechaCockpit: return ("机甲座舱", "装甲投影 · NOS 全屏")
        case .warpTunnel: return ("曲速穿梭", "3D 曲速隧道 · 等离子推进")
        }
    }
    var title: String { labels.0 }
    var subtitle: String { labels.1 }
    var isContinuousDynamic: Bool { self == .warpTunnel || self == .firefly || self == .mechaCockpit }

    static let mechaNavigationViewport = CGRect(x: 680, y: 271, width: 145, height: 130)
    static let mechaTireReadingsFrame = CGRect(x: 325, y: 455, width: 309, height: 15)
    static let fireflyTireReadingsFrame = CGRect(x: 628, y: 419, width: 194, height: 42)
    static let fireflyNavigationViewport = CGRect(x: 622, y: 303, width: 206, height: 93)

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
        if storeDrawing == nil && self == .mechaCockpit {
            canvas.ctx.saveGState()
            defer { canvas.ctx.restoreGState() }
            canvas.ctx.scaleBy(x: canvas.size.width / 848, y: canvas.size.height / 480)
            let legacy = DashCanvas(ctx: canvas.ctx, size: CGSize(width: 848, height: 480), wallpaper: canvas.wallpaper)
            legacy.screen = canvas.screen
            legacy.guidance = canvas.guidance
            legacy.themeStyle = canvas.themeStyle
            let panel = RidePanel(c: legacy, s: snapshot)
            panel.mechaCockpit(navigation: mountsNavigation ? guidance : nil)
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

private enum MechaArtwork {
    static let cruising = UIImage(named: "mecha_cruising")
    static let blink = UIImage(named: "mecha_blink")
}

private extension RidePanel {
    func mechaCockpit(navigation: GuidanceFrame?) {
        let bounds = CGRect(x: 0, y: 0, width: 848, height: 480)
        let accent = rgb(0xffa462)

        c.background(rgb(0x080c13))
        if c.wallpaper == nil {
            drawMechaArtwork(MechaArtwork.cruising, in: bounds)
            drawMechaBlink(in: bounds)
            drawMechaIdleLights(opacity: 1)
            drawMechaHairGlints(opacity: 1)
        }

        let fullScreen = c.screen.floatingAnchor == .none && navigation == nil
        let deckWidth: CGFloat = fullScreen ? 512 : 319
        let powerRight = 233 + deckWidth
        let rowShift: CGFloat = fullScreen ? -6 : 0
        c.ctx.saveGState()
        c.ctx.translateBy(x: 88, y: 0)
        let watts = meter.watts
        let percent = s.powerPercentDisplay
        let power: String
        let level: Double
        if let watts {
            power = percent.map { "\($0.text(for: watts)) W%" } ?? String(format: "%.0f W", watts)
            if let percent {
                level = min(1, abs(watts) / Double(watts < 0 ? percent.regenWatts : percent.driveWatts))
            } else {
                level = max(meter.output, meter.recovery)
            }
        } else {
            power = String(format: "%+.2f G", s.longitudinalG)
            level = min(1, abs(s.longitudinalG) / 0.65)
        }
        let powerInk = (watts ?? s.longitudinalG) < 0 ? green : accent
        let speedInk = rgb(0xfff1df)
        let hudTop = CGFloat(128)
        let speedBottom = CGFloat(242)
        let powerY = 311 + rowShift
        let plotY = 346 + rowShift
        let hudBottom = plotY + (fullScreen ? 58 : 60)
        let powerCard = path([(249, powerY-10), (powerRight-14, powerY-10), (powerRight, powerY+4), (powerRight, hudBottom-10),
                              (powerRight-10, hudBottom), (233, hudBottom), (233, powerY+6)])
        c.fillPath(powerCard, color: rgb(0x0b101b).withAlphaComponent(0.88))
        c.strokePath(powerCard, color: accent.withAlphaComponent(0.64), width: 1.3)

        let speedFrame = path([(395, hudTop+8), (445, hudTop+34), (445, speedBottom-34),
                               (395, speedBottom-8), (345, speedBottom-34), (345, hudTop+34)])
        c.fillPath(speedFrame, color: rgb(0x10131b).withAlphaComponent(0.88))
        c.strokePath(speedFrame, color: accent.withAlphaComponent(0.68), width: 1.2)
        drawMechaSpeedTrim(top: hudTop, bottom: speedBottom, accent: accent, opacity: 1)
        type(speed, 352, hudTop+30, 86, 51, speedInk, .center, glow: .black)
        type("km/h", 257, speedBottom-6, 275, 14, speedInk, .center, glow: .black)
        type("数据源 · " + source, 274, speedBottom+17, 242, 12,
             rgb(0xa4f5b7), .center, glow: .black)
        type(meter.watts == nil ? "纵向加速" : "实时功率", 247, powerY+4, 76, 11, rgb(0xffd795))
        type(power, fullScreen ? 340 : 320, powerY, fullScreen ? 128 : 118, fullScreen ? 22 : 20,
             powerInk, .center, glow: .black)
        if meter.watts != nil || s.peakPowerWatts > 0 {
            let peakWidth: CGFloat = fullScreen ? 114 : 94
            let peakX = powerRight - peakWidth - 12
            rect(peakX, powerY-1, peakWidth, 21, rgb(0x3a2521), 3)
            type("峰值 " + String(format: "%.0f W", s.peakPowerWatts), peakX+3, powerY+4, peakWidth-6, fullScreen ? 12 : 11,
                 rgb(0xffcf7e), .center)
        }

        let plot = CGRect(x: 245, y: plotY, width: deckWidth - 21, height: 41)
        rect(plot.minX, plot.minY, plot.width, plot.height, rgb(0x080b12), 2)
        if meter.watts != nil {
            drawMechaPowerTrace(in: plot, opacity: 1)
        }
        for segment in 0..<20 where meter.watts == nil {
            let fill = min(1, max(0, level * 20 - Double(segment)))
            let x = 250 + CGFloat(segment) * (plot.width - 12) / 20
            poly([(x,plotY+17), (x+4,plotY+7), (x+15,plotY+7), (x+11,plotY+17)],
                 mix(rgb(0x303544), powerInk, CGFloat(fill)))
        }
        c.ctx.restoreGState()
        if let navigation {
            drawNavigationMap(navigation, in: DashboardTheme.mechaNavigationViewport)
        }
        if navigation == nil, let battery = s.batteryPercent {
            drawMechaBatteryCard(battery, top: fullScreen ? 76 : powerY - 10, accent: accent, fullScreen: fullScreen)
        }
        drawMechaStatusPlate()
        if let percent = s.stockVehicle.nosPercent {
            let fill = min(100, max(0, percent))
            rect(34, 114, 112, 2, rgb(0x513d35), 1)
            rect(34, 114, CGFloat(fill) * 1.12, 2, accent, 1)
            type("NOS \(fill)%", 150, 109, 70, 10, accent)
        }
        drawMechaRideTiles(showsBattery: navigation != nil, fullScreen: fullScreen)
        drawMechaTireStrip(fullScreen: fullScreen)
    }

    func drawMechaRideTiles(showsBattery: Bool, fullScreen: Bool) {
        let top: CGFloat = fullScreen ? 404 : 410
        let width: CGFloat = fullScreen ? 512 : 319
        rect(321, top, width, 472 - top, rgb(0x080b12))
        let lowerDeck = CGRect(x: 321, y: top + 1, width: width, height: 471 - top)
        c.roundedRectStroke(lowerDeck, radius: 5, color: rgb(0xa25449), width: 1.2)
        let stats: [(String, String, UIColor)] = [
            ("本次里程", trip + " km", .white),
            ("本次极速", peak + " km/h", rgb(0xff6960)),
            ("本次均速", mean + " km/h", gold),
            showsBattery && s.batteryPercent != nil
                ? ("电量", charge, green)
                : ("纵向 G", String(format: "%+.2f", s.longitudinalG), green)
        ]
        for (index, stat) in stats.enumerated() {
            let stride: CGFloat = fullScreen ? 126 : 78
            let x = 325 + CGFloat(index) * stride
            let tile = CGRect(x: x, y: top + 4, width: stride - 3, height: fullScreen ? 40 : 36)
            c.roundedRect(tile, radius: 3, fill: rgb(0x151821))
            c.roundedRectStroke(tile, radius: 3, color: stat.2.withAlphaComponent(0.37), width: 1)
            type(stat.0, x+4, tile.minY+5, tile.width-8, fullScreen ? 10 : 9, muted, .center)
            rect(x+5, tile.minY, tile.width-10, 1.5, stat.2.withAlphaComponent(0.68), 0.75)
            type(stat.1, x+4, tile.minY+(fullScreen ? 20 : 18), tile.width-8, fullScreen ? 14 : 12, stat.2, .center)
        }
    }

    func drawMechaTireStrip(fullScreen: Bool) {
        let frame = fullScreen ? CGRect(x: 325, y: 452, width: 504, height: 16) : DashboardTheme.mechaTireReadingsFrame
        c.fill(frame, color: rgb(0x080b12))
        c.roundedRect(frame, radius: 4, fill: rgb(0x34251b))
        c.roundedRectStroke(frame, radius: 4, color: rgb(0x997345), width: 1)
        for edge in [332.0, fullScreen ? 802.0 : 612.0] {
            for mark in 0..<3 {
                let x = edge + CGFloat(mark) * 5
                poly([(x,468), (x+4,457), (x+7,457), (x+3,468)], rgb(0xf0b650))
            }
        }
        let tires = s.stockVehicle.tires
        guard tires.hasSamples else {
            type("胎压  —", frame.minX+28, frame.minY+3, frame.width-58, 9, muted, .center)
            return
        }
        let wheels = [("前", tires.frontPressureBar, tires.frontTemperatureC),
                      ("后", tires.rearPressureBar, tires.rearTemperatureC)]
        let normal = rgb(0xffe0ac)
        for (index, wheel) in wheels.enumerated() {
            let x: CGFloat = fullScreen ? 391 + CGFloat(index) * 231 : 365 + CGFloat(index) * 121
            let pressure = wheel.1.map { String(format: "%.1f bar", $0) } ?? "—"
            let temp = wheel.2.map { String(format: "%.0f°C", $0) } ?? "—"
            let alert = StockTires.alertLevel(pressureBar: wheel.1, temperatureC: wheel.2)
            let tempAlert = StockTires.alertLevel(pressureBar: nil, temperatureC: wheel.2)
            let font: CGFloat = fullScreen ? 11 : 9
            let y = frame.minY + 3
            type(wheel.0, x, y, 12, font, muted)
            type(pressure, x+(fullScreen ? 23 : 15), y, fullScreen ? 68 : 50, font, tireAlertInk(alert, normal: normal, light: false))
            type(temp, x+(fullScreen ? 103 : 69), y, fullScreen ? 60 : 36, font, tireAlertInk(tempAlert, normal: normal, light: false))
        }
        rect(frame.midX, frame.minY+3, 1, 9, rgb(0x996b4b))
    }

    func drawMechaBatteryCard(_ battery: Int, top: CGFloat, accent: UIColor, fullScreen: Bool) {
        let bottom: CGFloat = fullScreen ? top + 191 : 472
        let outline = path([(663,top), (815,top), (833,top+14), (833,bottom-17), (817,bottom),
                            (649,bottom), (649,top+15)])
        c.fillPath(outline, color: rgb(0x0b101b).withAlphaComponent(0.94))
        c.strokePath(outline, color: accent.withAlphaComponent(0.83), width: 1.5)
        poly([(663,top), (815,top), (833,top+14), (833,top+27), (649,top+27), (649,top+15)], rgb(0xac2927))
        type("动力电量", 661, top+8, 105, 13, rgb(0xffefdf))
        for mark in 0..<4 {
            let x = 786 + CGFloat(mark) * 9
            poly([(x,top+24), (x+6,top+4), (x+10,top+4), (x+4,top+24)], rgb(0xffa64a))
        }
        let ink = battery <= 15 ? red : green
        type("\(battery)%", 659, top+34, 157, fullScreen ? 47 : min(47, 379-top-34), ink)
        let barY: CGFloat = fullScreen ? top + 84 : 384
        rect(659, barY, 163, 21, rgb(0x131820), 3)
        for segment in 0..<8 {
            let x = 663 + CGFloat(segment) * 19.6
            let part = min(1, max(0, Double(battery) * 0.08 - Double(segment)))
            poly([(x,barY+16), (x+5,barY+4), (x+20,barY+4), (x+15,barY+16)],
                 mix(rgb(0x29313a), ink, CGFloat(part)))
        }
        let divider: CGFloat = fullScreen ? top + 114 : 416
        rect(660, divider, 161, 1, rgb(0x8c6553))
        let rangeY = divider + (fullScreen ? 12 : 17)
        type("剩余续航", 660, rangeY+5, 66, 12, muted)
        type(range, 729, rangeY, 91, 21, .white, .right)
        if fullScreen {
            type("总电压", 660, top+163, 66, 12, muted)
            let voltage = s.batteryVoltage.map { String(format: "%.1f V", $0) } ?? "—"
            type(voltage, 729, top+159, 91, 17, .white, .right)
        }
    }

    func drawMechaStatusPlate() {
        let border = path([(32,56), (207,56), (221,68), (221,99), (211,108), (24,108), (24,64)])
        c.fillPath(border, color: rgb(0x140e13).withAlphaComponent(0.95))
        c.strokePath(border, color: rgb(0xc85d55), width: 1.5)
        poly([(35,63), (106,63), (101,83), (29,83)], rgb(0xa52222))
        poly([(111,63), (118,63), (113,83), (106,83)], rgb(0xffc449))
        poly([(123,63), (130,63), (125,83), (118,83)], green)
        type("贰号机", 40, 67, 52, 12, rgb(0xffefe2))
        type(time, 134, 65, 74, 16, .white, .right)
        rect(34, 88, 176, 1, rgb(0x703d42))
        dot(39, 98, 2.5, s.bleConnected || s.hasGPSFix || s.isSimulated ? green : muted)
        type(source, 47, 93, 145, 10, rgb(0xffd795))
    }

    func drawMechaSpeedTrim(top: CGFloat, bottom: CGFloat, accent: UIColor, opacity: CGFloat) {
        let centerY = (top + bottom) / 2
        let scaleRadius: CGFloat = 85
        for side: CGFloat in [-1, 1] {
            let start: CGFloat = side > 0 ? 25 : 205
            arc(395, centerY, scaleRadius, start, start+130,
                rgb(0x513d35).withAlphaComponent(0.65 * opacity), 4)
            for tick in 0...9 {
                let angle = start + CGFloat(tick) * (130 / 9)
                let major = tick.isMultiple(of: 3)
                let first = pos(395, centerY, scaleRadius - (major ? 8 : 4), angle)
                let last = pos(395, centerY, scaleRadius, angle)
                let tickInk = major ? rgb(0xffdb8a) : rgb(0xad7960)
                stroke([first,last], tickInk.withAlphaComponent(opacity * (major ? 0.85 : 0.58)),
                       major ? 2.2 : 1.25)
            }
            let cornerX = 395 + side * 107
            let inward = cornerX - side * 12
            stroke([(inward,top+7), (cornerX,top+7), (cornerX,top+19)],
                   accent.withAlphaComponent(opacity * 0.75), 1.5)
            stroke([(inward,bottom-1), (cornerX,bottom-1), (cornerX,bottom-13)],
                   accent.withAlphaComponent(opacity * 0.75), 1.5)
        }
        let inset = path([(395,top+16), (437,top+39), (437,bottom-39),
                          (395,bottom-16), (353,bottom-39), (353,top+39)])
        c.strokePath(inset, color: rgb(0x9e5146).withAlphaComponent(0.87 * opacity), width: 1.4)
        rect(355, top-46, 80, 16, rgb(0x612829).withAlphaComponent(opacity), 5)
        type("EVA-02", 356, top-43, 78, 10, rgb(0xffe1a1).withAlphaComponent(opacity), .center)
        for direction: CGFloat in [-1, 1] {
            let x = 395 + direction * 96
            let edge = x + direction * 28
            let lamp = path([(x,top+24), (edge,top+9), (edge+direction*4,top+16), (x,top+34)])
            c.fillPath(lamp, color: rgb(0xb84436).withAlphaComponent(opacity))
            c.strokePath(lamp, color: accent.withAlphaComponent(0.85 * opacity), width: 1.5)
            stroke([(x+direction*4,top+26), (edge-direction*2,top+14)],
                   rgb(0xffe3b3).withAlphaComponent(opacity), 2.1)

            let podX = 395 + direction * 102
            let pod = path([(podX-direction*7, top+49), (podX+direction*7, top+55),
                            (podX+direction*7, top+76), (podX-direction*7, top+83)])
            c.fillPath(pod, color: rgb(0x231d20).withAlphaComponent(opacity))
            c.strokePath(pod, color: rgb(0xc76050).withAlphaComponent(opacity), width: 1.3)
            for y in [top+61, top+71] {
                rect(podX-4, y, 8, 3.5, green.withAlphaComponent(opacity), 1.2)
                rect(podX-1.5, y+0.5, 3, 2.5, rgb(0xe0ffd5).withAlphaComponent(opacity), 1)
            }
        }
        rect(366, bottom-9, 58, 19, rgb(0x9f3029).withAlphaComponent(opacity), 5)
    }

    func drawMechaPowerTrace(in bounds: CGRect, opacity: CGFloat) {
        let plot = bounds.insetBy(dx: 5, dy: 3)
        let zero = plot.minY + plot.height * 0.68
        stroke([(plot.minX, zero), (plot.maxX, zero)], muted.withAlphaComponent(0.32 * opacity))
        let outputScale = s.powerPercentDisplay.map { Double($0.driveWatts) } ?? meter.outputScale
        let regenScale = s.powerPercentDisplay.map { Double($0.regenWatts) } ?? meter.recoveryScale
        let samples = s.powerHistoryWatts.suffix(36)
        let points = samples.enumerated().map { index, watts -> (CGFloat, CGFloat) in
            let x = plot.maxX - CGFloat(samples.count - 1 - index) * plot.width / 35
            let y = watts >= 0
                ? zero - (zero-plot.minY) * min(1, watts/outputScale)
                : zero + (plot.maxY-zero) * min(1, -watts/regenScale)
            return (x, y)
        }
        if points.count > 1 {
            stroke(points, green.withAlphaComponent(0.27 * opacity), 4)
            stroke(points, rgb(0xb6fb72).withAlphaComponent(opacity), 1.5)
        }
        if let (x, y) = points.last { dot(x, y, 1.9, rgb(0xd8ffa6).withAlphaComponent(opacity)) }
    }

    func drawMechaBlink(in bounds: CGRect) {
        // Both frames share the same crop. Composite only the eyelids so the face stays still.
        guard let closed = MechaArtwork.blink else { return }
        let t = phase.truncatingRemainder(dividingBy: 4.8)
        let opacity = min(1, max(0, 1.65 - abs(t-3.02) / 0.11))
        guard opacity > 0 else { return }
        let gray = CGColorSpaceCreateDeviceGray()
        let stops: [CGFloat] = [0, 0.72, 1]
        let mask = CGGradient(colorsSpace: gray,
                              colors: [UIColor.white.cgColor, UIColor.white.cgColor, UIColor.clear.cgColor] as CFArray,
                              locations: stops)
        guard let mask else { return }
        let ctx = c.ctx
        for (x, y, rx, ry): (CGFloat, CGFloat, CGFloat, CGFloat) in
            [(6, 290, 16, 16), (74, 278, 32, 22)] {
            let patch = CGRect(x: x-rx, y: y-ry, width: 2*rx, height: 2*ry)
            ctx.saveGState()
            ctx.clip(to: patch)
            ctx.setAlpha(opacity)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            drawMechaArtwork(closed, in: bounds)
            ctx.setBlendMode(.destinationIn)
            ctx.translateBy(x: x, y: y)
            ctx.scaleBy(x: rx, y: ry)
            ctx.drawRadialGradient(mask, startCenter: .zero, startRadius: 0,
                                   endCenter: .zero, endRadius: 1, options: .drawsAfterEndLocation)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
    }

    func drawMechaIdleLights(opacity: CGFloat) {
        let t = phase
        let flashClock = t.truncatingRemainder(dividingBy: 4.8)
        let flash = max(0, 1 - abs(flashClock - 3.1) / 0.42)
        if flash > 0 {
            let eye = CGPoint(x: 374, y: 147)
            let colors = [rgb(0xc7ffad).withAlphaComponent(opacity * flash * 0.75).cgColor,
                          rgb(0x42ff72).withAlphaComponent(0).cgColor] as CFArray
            if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                c.ctx.drawRadialGradient(glow, startCenter: eye, startRadius: 0,
                                         endCenter: eye, endRadius: 42, options: [])
            }
            let amount = opacity * flash
            stroke([(328,161), (414,134)], green.withAlphaComponent(amount * 0.36), 2.8)
            stroke([(349,154), (399,139)], rgb(0xe0ffd0).withAlphaComponent(amount * 0.81), 1.3)
            stroke([(362,127), (384,167)], green.withAlphaComponent(amount * 0.54), 1.2)
        }
        for index in 0..<15 {
            let i = CGFloat(index)
            let travel = (t * (0.12 + i.truncatingRemainder(dividingBy: 3) * 0.023) + i * 0.17)
                .truncatingRemainder(dividingBy: 1)
            let x = 72 + (i * 71).truncatingRemainder(dividingBy: 438) + 52 * travel
            let y = 390 - 307 * travel
            let alpha = sin(travel * .pi) * 0.76 * opacity
            stroke([(x, y), (x + 3 + i.truncatingRemainder(dividingBy: 4), y - 4)],
                   orange.withAlphaComponent(alpha), index.isMultiple(of: 4) ? 2 : 1)
        }
    }

    func drawMechaHairGlints(opacity: CGFloat) {
        let glint = rgb(0xffd179)
        for strand in 0..<3 {
            let fraction = (phase * (0.38 + CGFloat(strand) * 0.07) + CGFloat(strand) * 0.29)
                .truncatingRemainder(dividingBy: 1)
            let shift = CGFloat(strand) * 8
            let points = (0...5).map { step -> (CGFloat, CGFloat) in
                let t = max(0, fraction - CGFloat(5-step) * 0.024)
                let x = 173 + 337 * t
                let y = 232 + 95 * sin(t * .pi * 0.82) + shift
                return (x, y)
            }
            let alpha = sin(fraction * .pi) * 0.76 * opacity
            stroke(points, orange.withAlphaComponent(alpha * 0.35), 4)
            stroke(points, glint.withAlphaComponent(alpha), 1.2)
            if let (x, y) = points.last {
                dot(x+5, y-3, 1.2, glint.withAlphaComponent(alpha * 0.86))
            }
        }
    }

    func drawMechaArtwork(_ image: UIImage?, in bounds: CGRect) {
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let rect = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                          width: size.width, height: size.height)
        c.ctx.saveGState()
        c.ctx.clip(to: bounds)
        image.draw(in: rect)
        c.ctx.restoreGState()
    }
}
