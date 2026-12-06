import CoreText
import UIKit

enum DashboardTheme: String, CaseIterable, Identifiable {
    case sport, trackpro, daylight, bmwSport, hyperdrive, firefly, blade, kinetik, virtualCockpit, navHUD, warpTunnel, mechaCockpit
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
    var isContinuousDynamic: Bool { self == .warpTunnel || self == .mechaCockpit }

    static let mechaNavigationViewport = CGRect(x: 680, y: 271, width: 145, height: 130)
    static let mechaTireReadingsFrame = CGRect(x: 325, y: 455, width: 309, height: 15)
    static let fireflyTireReadingsFrame = CGRect(x: 20, y: 373, width: 184, height: 39)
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
        if reservesStatusRow {
            let inset = CGFloat(canvas.screen.topInset)
            canvas.ctx.saveGState()
            canvas.fill(CGRect(x: 0, y: 0, width: canvas.size.width, height: inset), color: .black)
            canvas.ctx.clip(to: CGRect(x: 0, y: inset, width: canvas.size.width, height: canvas.size.height - inset))
        }
        defer { if reservesStatusRow { canvas.ctx.restoreGState() } }
        let panel = RidePanel(c: canvas, s: snapshot)
        let guidance = canvas.guidance ?? GuidanceFrame()
        let allowsNavigation = storeDrawing?.hasNavigation ?? (self == .navHUD || guidance.car || guidance.active)
        let mountsNavigation = showsNavigation && allowsNavigation
        if storeDrawing == nil && self == .mechaCockpit {
            canvas.ctx.saveGState()
            defer { canvas.ctx.restoreGState() }
            canvas.ctx.scaleBy(x: canvas.size.width / 848, y: canvas.size.height / 480)
            let legacy = DashCanvas(ctx: canvas.ctx, size: CGSize(width: 848, height: 480), wallpaper: canvas.wallpaper)
            legacy.guidance = canvas.guidance
            legacy.themeStyle = canvas.themeStyle
            let panel = RidePanel(c: legacy, s: snapshot)
            panel.mechaCockpit(navigation: mountsNavigation ? guidance : nil)
            return
        }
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
            panel.firefly(showsNavigation: mountsNavigation)
            if mountsNavigation {
                panel.drawNavigationMap(guidance, in: Self.fireflyNavigationViewport)
            }
            if snapshot.stockVehicle.tires.hasSamples {
                panel.drawTireReadings(in: Self.fireflyTireReadingsFrame, light: false)
            }
            return
        }

        reference.draw(self, on: canvas, snapshot: snapshot, showsNavigation: mountsNavigation,
                       storeDrawing: storeDrawing) { viewport in
            guard mountsNavigation else { return }
            let useFighterCarViewport = storeDrawing == nil && self == .navHUD && guidance.car
            panel.drawNavigationMap(guidance, in: useFighterCarViewport ? GuidanceFrame.mapRect : viewport,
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
        let wheels = [("F", tires.frontPressureBar, tires.frontTemperatureC),
                      ("R", tires.rearPressureBar, tires.rearTemperatureC)]
        let scale = min(frame.width / 184, frame.height / 39)
        let halfWidth = 92 * scale
        let groupWidth = 82 * scale
        let pressureY = frame.midY - 16 * scale
        let temperatureY = frame.midY + 2 * scale
        for (index, (label, pressure, temperature)) in wheels.enumerated() {
            let x = frame.midX + CGFloat(index - 1) * halfWidth + (halfWidth - groupWidth) / 2
            let pressureText = pressure.map { String(format: "%.1f", $0) } ?? "—"
            let temperatureText = temperature.map { String(format: "%.0f", $0) } ?? "—"
            let level = StockTires.alertLevel(pressureBar: pressure, temperatureC: temperature)
            let temperatureLevel = StockTires.alertLevel(pressureBar: nil, temperatureC: temperature)
            let alertInk = tireAlertInk(level, normal: numberInk, light: light)
            let temperatureInk = tireAlertInk(temperatureLevel, normal: numberInk, light: light)
            type(label, x, frame.midY - 8 * scale, 16 * scale, 16 * scale, numberInk, .center, weight: .black)
            if level > 0 { dot(x + 8 * scale, frame.midY + 13 * scale, 2.5 * scale, alertInk) }
            type(pressureText, x + 18 * scale, pressureY, 38 * scale, 16 * scale,
                 pressure == nil ? numberInk : alertInk, .right, weight: .black)
            type("bar", x + 59 * scale, pressureY + 6 * scale, 23 * scale, 10 * scale, unitInk)
            type(temperatureText, x + 18 * scale, temperatureY, 38 * scale, 14 * scale,
                 temperatureInk, .right, weight: .heavy)
            type("°C", x + 59 * scale, temperatureY + 4 * scale, 23 * scale, 10 * scale, unitInk)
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
    func chart(_ frame: CGRect,_ ink: UIColor) {
        let points = s.speedHistory.suffix(36)
        for i in 0...2 {
            let y = frame.minY+CGFloat(i)*frame.height/2
            c.ctx.saveGState(); c.ctx.setLineDash(phase:0,lengths:[4,5])
            stroke([(frame.minX,y),(frame.maxX,y)],muted.withAlphaComponent(0.22)); c.ctx.restoreGState()
        }
        guard points.count > 1 else { return }
        let p = points.enumerated().map { index, speed -> (CGFloat, CGFloat) in
            let fraction = CGFloat(min(1, max(0, speed / Double(top))))
            let x = frame.maxX - CGFloat(points.count - 1 - index) * frame.width / 35
            return (x, frame.maxY - fraction * frame.height)
        }
        if let a = p.first, let b = p.last {
            gradient(path(p+[(b.0,frame.maxY),(a.0,frame.maxY)]),CGPoint(x:0,y:frame.minY),CGPoint(x:0,y:frame.maxY),[ink.withAlphaComponent(0.3),ink.withAlphaComponent(0.02)])
            stroke(p,ink,2.6); dot(b.0,b.1,4,.white)
        }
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
        let parts = splitPowerValue(watts, percentage: s.powerPercentDisplay, compact: false)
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
        var r:CGFloat=0,g:CGFloat=0,bl:CGFloat=0,r2:CGFloat=0,g2:CGFloat=0,b2:CGFloat=0
        a.getRed(&r,green:&g,blue:&bl,alpha:nil); b.getRed(&r2,green:&g2,blue:&b2,alpha:nil)
        return UIColor(red:r+(r2-r)*t,green:g+(g2-g)*t,blue:bl+(b2-bl)*t,alpha:1)
    }
}

private extension RidePanel {

    func drawFireflyNOS(center: CGPoint, dialRadius: CGFloat) {
        guard let value = s.stockVehicle.nosPercent else { return }
        let percent = min(100, max(0, value))
        let accent = rgb(s.stockVehicle.nosReleaseStartedAt == nil ? 0xcca5ff : 0xff6a89)
        let radius = dialRadius + 19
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

    func dial(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat,_ start: UIColor,_ end: UIColor, innerPower: Bool = false) {
        let extent: CGFloat = innerPower ? 138 : 122
        let first = -extent, span = extent*2, count = 54, step = span/CGFloat(count)
        arc(x,y,r+12,first,extent,start.withAlphaComponent(0.20),1.4)
        for i in 0..<count {
            let f = CGFloat(i)/CGFloat(count), a = first+CGFloat(i)*step
            let tint = mix(start,end,min(1,f*1.7))
            let active = f < fraction
            let ink = active ? tint : (i > 44 && innerPower ? red.withAlphaComponent(0.20) : rgb(0x1f2833))
            arc(x,y,r,a+0.65,a+step-0.65,ink,innerPower ? 18 : 15)
        }
        for m in SpeedometerScale.marks(upTo:top,intervals:8) {
            let f = CGFloat(m)/CGFloat(top), a = first+f*span
            stroke([pos(x,y,r-7,a),pos(x,y,r-19,a)], f <= fraction ? .white : muted.withAlphaComponent(0.4),2)
            let q = pos(x,y,r-39,a)
            type("\(m)",q.0-17,q.1-5,34,11,f <= fraction ? .white : muted.withAlphaComponent(0.61),.center)
        }
        if fraction > 0 {
            let pt = pos(x,y,r,first+fraction*span)
            c.ctx.saveGState();c.ctx.setShadow(offset:.zero,blur:10,color:end.cgColor); dot(pt.0,pt.1,5.5,.white);c.ctx.restoreGState()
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

    func drawFireflyArtwork(compact: Bool) {
        c.ctx.saveGState()
        if compact {
            // Move the character below the map, clear of the vehicle's upper-right overlay.
            let artworkTop = DashboardTheme.fireflyNavigationViewport.maxY + 2
            c.ctx.clip(to: CGRect(x: 320, y: artworkTop, width: 296, height: 413 - artworkTop))
            c.ctx.translateBy(x: 141, y: 139)
            c.ctx.scaleBy(x: 0.74, y: 0.74)
        }
        c.ctx.clip(to:CGRect(x:270,y:48,width:346,height:365))
        c.ctx.beginTransparencyLayer(auxiliaryInfo:nil)
        let breath=sin(phase*1.8),sway=sin(phase*0.9)
        Self.layers["sam_wing_l"]?.draw(in:CGRect(x:267+sway*2,y:52,width:199,height:222),blendMode:.normal,alpha:0.70)
        Self.layers["sam_wing_r"]?.draw(in:CGRect(x:427-sway*2,y:84,width:206,height:138),blendMode:.normal,alpha:0.65)
        Self.layers["sam_core"]?.draw(in:CGRect(x:330,y:83,width:213,height:120),blendMode:.screen,alpha:0.25)
        let frame=CGRect(x:351+sway*1.3,y:129+breath*1.1,width:249,height:339)
        Self.layers["hair_back"]?.draw(in:frame.offsetBy(dx:sway*1.2,dy:0))
        Self.layers["body"]?.draw(in:frame)
        let blink=phase.truncatingRemainder(dividingBy:4.1)
        let eye=blink<0.08 ? "head_closed" : blink<0.16 || blink>4.03 ? "head_half" : "head_open"
        Self.layers[eye]?.draw(in:frame)
        c.ctx.setBlendMode(.destinationIn)
        let mask = CGPath(rect:CGRect(x:270,y:48,width:346,height:365),transform:nil)
        gradient(mask,CGPoint(x:578,y:0),CGPoint(x:616,y:0),[.white,.clear])
        gradient(mask,CGPoint(x:0,y:334),CGPoint(x:0,y:415),[.white,UIColor.white.withAlphaComponent(0.55)])
        if compact {
            gradient(mask, CGPoint(x: 0, y: 168), CGPoint(x: 0, y: 195), [.clear, .white])
        }
        c.ctx.endTransparencyLayer()
        c.ctx.restoreGState()
    }

    func firefly(showsNavigation: Bool) {
        let mint=rgb(0x78f4dc),edge=rgb(0x347265)
        c.background(rgb(0x081519))
        DashCanvas.drawNOSBackground(in: c.ctx, screen: .fiveInch, phase: s.centerNOSPhase,
                                     intensity: s.nosGlowIntensity, strength: s.nosEffectStrength)
        drawFireflyArtwork(compact: showsNavigation)
        Self.layers["hsr_logo"]?.draw(in:CGRect(x:17,y:49,width:145,height:81))
        live(showsNavigation ? 200 : 484,54,pill:122)
        let dialCenter = CGPoint(x:184,y:258)
        let dialRadius: CGFloat = 136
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
        type("电量",630,287,75,11,muted);type("续航",742,287,77,11,muted,.right)
        type(charge,630,307,79,17);type(range,714,307,106,17,mint,.right)
        for i in 0..<10 { rect(630+19.3*CGFloat(i),330,17,8,CGFloat(i)<ceil(CGFloat(s.batteryPercent ?? 0)/10) ? mint : rgb(0x233132)) }
        chart(CGRect(x:630,y:351,width:190,height:36),mint)
        for (left,right) in [(CGFloat(16),CGFloat(607)),(616,834)] {
            let strip=path([(left+10,414),(right,414),(right-10,466),(left,466)])
            c.fillPath(strip,color:rgb(0x0a181b).withAlphaComponent(0.78))
            drawFireflyNOSInside(strip)
            c.strokePath(strip,color:edge,width:1.5)
        }
        let values=[("里程",trip,UIColor.white),("计时",time,mint),("极速",peak,rgb(0xf9d06e)),("均速",mean,mint)]
        for (i,v) in values.enumerated() {
            let x=CGFloat([34,175,315,455][i]);type(v.0,x,424,71,10,muted);type(v.1,x,442,128,16,v.2)
        }
        type("峰值输出",633,424,85,10,muted);type(peakPower,633,442,90,15,orange)
        type("最大回收",731,424,85,10,muted,.right);type(regen,729,442,87,15,green,.right)
    }

}

private enum MechaArtwork {
    static let cruising = UIImage(named: "mecha_cruising")
    static let boosting = UIImage(named: "mecha_boosting")
    static let blink = UIImage(named: "mecha_blink")
}

private extension RidePanel {
    func mechaCockpit(navigation: GuidanceFrame?) {
        let bounds = CGRect(x: 0, y: 0, width: 848, height: 480)
        let activeFor = s.nitroWarpElapsed.map { min(1, $0 / 0.16) } ?? 0
        let transition = activeFor * activeFor * (3 - 2 * activeFor) * s.nitroWarpFade
        let blend = CGFloat(transition)
        let accent = mix(rgb(0xffa462), rgb(0xffcf52), blend)

        c.background(rgb(0x080c13))
        if c.wallpaper == nil {
            drawMechaArtwork(MechaArtwork.cruising, in: bounds)
            if blend < 1 {
                drawMechaBlink(in: bounds)
                drawMechaIdleLights(opacity: 1 - blend)
                drawMechaHairGlints(opacity: 1 - blend)
            }
        }
        if transition > 0 {
            c.ctx.saveGState()
            c.ctx.setAlpha(CGFloat(transition))
            c.ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            c.fill(bounds, color: rgb(0x15070c))
            let elapsed = s.nitroWarpElapsed ?? 0
            let zoom = max(1, 1.03 + 0.04 * CGFloat(sin(elapsed * 3)))
            drawMechaArtwork(MechaArtwork.boosting, in: bounds, zoom: zoom)
            drawMechaBoostLight(elapsed: CGFloat(elapsed), bounds: bounds, zoom: zoom)
            c.ctx.endTransparencyLayer()
            c.ctx.restoreGState()
        }

        if s.nitroWarpElapsed != nil && s.nitroWarpFade > 0 {
            drawMechaBoostSpeed()
            return
        }

        // Keep telemetry below the factory status row and away from the upper-right OEM card.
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
        let powerY = CGFloat(311)
        let plotY = CGFloat(346)
        let hudBottom = plotY + 60
        let powerCard = path([(249, powerY-10), (538, powerY-10), (552, powerY+4), (552, hudBottom-10),
                              (542, hudBottom), (233, hudBottom), (233, powerY+6)])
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
        type(power, 320, powerY, 118, 20, powerInk, .center, glow: .black)
        if meter.watts != nil || s.peakPowerWatts > 0 {
            rect(446, powerY-1, 94, 21, rgb(0x3a2521), 3)
            type("峰值 " + String(format: "%.0f W", s.peakPowerWatts), 449, powerY+4, 88, 11,
                 rgb(0xffcf7e), .center)
        }

        let plot = CGRect(x: 245, y: plotY, width: 298, height: 41)
        rect(plot.minX, plot.minY, plot.width, plot.height, rgb(0x080b12), 2)
        if meter.watts != nil {
            drawMechaPowerTrace(in: plot, opacity: 1)
        }
        for segment in 0..<20 where meter.watts == nil {
            let fill = min(1, max(0, level * 20 - Double(segment)))
            let x = 250 + CGFloat(segment) * 14.3
            poly([(x,plotY+17), (x+4,plotY+7), (x+15,plotY+7), (x+11,plotY+17)],
                 mix(rgb(0x303544), powerInk, CGFloat(fill)))
        }
        c.ctx.restoreGState()
        if let navigation {
            drawNavigationMap(navigation, in: DashboardTheme.mechaNavigationViewport)
        }
        if navigation == nil, let battery = s.batteryPercent {
            drawMechaBatteryCard(battery, top: powerY - 10, accent: accent)
        }
        drawMechaStatusPlate()
        drawMechaRideTiles(showsBattery: navigation != nil)
        drawMechaTireStrip()
    }

    func drawMechaBoostSpeed() {
        type(speed, 238, 251, 372, 82, rgb(0xfffaf0), .center, glow: .black)
        type("km/h", 339, 342, 170, 17, rgb(0xffdf91), .center, glow: .black)
        rect(268, 374, 312, 23, rgb(0x120b15).withAlphaComponent(0.92), 4)
        for index in 0..<20 {
            let x = 273 + CGFloat(index) * 15
            let fill = min(1, max(0, fraction * 20 - CGFloat(index)))
            let ink = mix(rgb(0x302937), heat(at: CGFloat(index) / 19), fill)
            poly([(x,391), (x+4,380), (x+17,380), (x+13,391)], ink)
        }
    }

    func drawMechaRideTiles(showsBattery: Bool) {
        rect(321, 410, 319, 62, rgb(0x080b12))
        let lowerDeck = CGRect(x: 321, y: 411, width: 319, height: 61)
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
            let x = 325 + CGFloat(index) * 78
            let tile = CGRect(x: x, y: 414, width: 75, height: 36)
            c.roundedRect(tile, radius: 3, fill: rgb(0x151821))
            c.roundedRectStroke(tile, radius: 3, color: stat.2.withAlphaComponent(0.37), width: 1)
            type(stat.0, x+4, 419, 67, 9, muted, .center)
            rect(x+5, 414, 65, 1.5, stat.2.withAlphaComponent(0.68), 0.75)
            type(stat.1, x+4, 432, 67, 12, stat.2, .center)
        }
    }

    func drawMechaTireStrip() {
        let frame = DashboardTheme.mechaTireReadingsFrame
        c.fill(frame, color: rgb(0x080b12))
        c.roundedRect(frame, radius: 4, fill: rgb(0x34251b))
        c.roundedRectStroke(frame, radius: 4, color: rgb(0x997345), width: 1)
        for edge in [332.0, 612.0] {
            for mark in 0..<3 {
                let x = edge + CGFloat(mark) * 5
                poly([(x,468), (x+4,457), (x+7,457), (x+3,468)], rgb(0xf0b650))
            }
        }
        let tires = s.stockVehicle.tires
        guard tires.hasSamples else {
            type("胎压  —", 353, 458, 251, 9, muted, .center)
            return
        }
        let wheels = [("前", tires.frontPressureBar, tires.frontTemperatureC),
                      ("后", tires.rearPressureBar, tires.rearTemperatureC)]
        let normal = rgb(0xffe0ac)
        for (index, wheel) in wheels.enumerated() {
            let x = 365 + CGFloat(index) * 121
            let pressure = wheel.1.map { String(format: "%.1f bar", $0) } ?? "—"
            let temp = wheel.2.map { String(format: "%.0f°C", $0) } ?? "—"
            let alert = StockTires.alertLevel(pressureBar: wheel.1, temperatureC: wheel.2)
            let tempAlert = StockTires.alertLevel(pressureBar: nil, temperatureC: wheel.2)
            type(wheel.0, x, 458, 12, 9, muted)
            type(pressure, x+15, 458, 50, 9, tireAlertInk(alert, normal: normal, light: false))
            type(temp, x+69, 458, 36, 9, tireAlertInk(tempAlert, normal: normal, light: false))
        }
        rect(478, 458, 1, 9, rgb(0x996b4b))
    }

    func drawMechaBatteryCard(_ battery: Int, top: CGFloat, accent: UIColor) {
        let outline = path([(663,top), (815,top), (833,top+14), (833,455), (817,472),
                            (649,472), (649,top+15)])
        c.fillPath(outline, color: rgb(0x0b101b).withAlphaComponent(0.94))
        c.strokePath(outline, color: accent.withAlphaComponent(0.83), width: 1.5)
        poly([(663,top), (815,top), (833,top+14), (833,top+27), (649,top+27), (649,top+15)], rgb(0xac2927))
        type("动力电量", 661, top+8, 105, 13, rgb(0xffefdf))
        for mark in 0..<4 {
            let x = 786 + CGFloat(mark) * 9
            poly([(x,top+24), (x+6,top+4), (x+10,top+4), (x+4,top+24)], rgb(0xffa64a))
        }
        let ink = battery <= 15 ? red : green
        type("\(battery)%", 659, top+34, 157, min(47, 379-top-34), ink)
        rect(659, 384, 163, 21, rgb(0x131820), 3)
        for segment in 0..<8 {
            let x = 663 + CGFloat(segment) * 19.6
            let part = min(1, max(0, Double(battery) * 0.08 - Double(segment)))
            poly([(x,400), (x+5,388), (x+20,388), (x+15,400)],
                 mix(rgb(0x29313a), ink, CGFloat(part)))
        }
        rect(660, 416, 161, 1, rgb(0x8c6553))
        type("剩余续航", 660, 438, 66, 12, muted)
        type(range, 729, 433, 91, 21, .white, .right)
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

    func drawMechaBoostLight(elapsed: CGFloat, bounds: CGRect, zoom: CGFloat) {
        let ctx = c.ctx
        let strength = CGFloat(min(2, max(0, s.nosEffectStrength)))
        let ignition = max(0, 1 - elapsed / 0.34)
        let pulse = 0.5 + 0.5 * sin(elapsed * .pi * 3)
        let energy = min(1, strength * (0.71 + 0.29 * pulse + 0.55 * ignition))
        let hotRed = rgb(0xff3023)
        let gold = rgb(0xffc658)

        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: bounds)
        for side: CGFloat in [-1, 1] {
            let edgeX = bounds.midX + side * (280 + 65 * min(1, elapsed / 0.3))
            let focus = CGPoint(x: edgeX, y: 174)
            if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [hotRed.withAlphaComponent(0.58 * energy).cgColor,
                                              hotRed.withAlphaComponent(0).cgColor] as CFArray, locations: nil) {
                ctx.drawRadialGradient(glow, startCenter: focus, startRadius: 0,
                                       endCenter: focus, endRadius: 225, options: [])
            }
            for index in 0..<18 {
                let phase = (elapsed / (0.66 + CGFloat(index % 5) * 0.12)
                             + CGFloat(index) * 0.375 + side * 0.021 + 1)
                    .truncatingRemainder(dividingBy: 1)
                let life = sin(phase * .pi) * energy
                let offset = 162 + 282 * phase
                let slope = CGFloat(index % 9) * 0.19 - 0.68
                let x = bounds.midX + side * offset
                let y = 178 + slope * offset + 14 * sin(phase * .pi)
                let size = (7 + CGFloat(index % 4) * 4) * (0.64 + phase * 0.7)
                let rise = sin(phase * .pi * 2 + CGFloat(index)) * size * 0.52
                let tip = (x + side * size * 1.3, y + rise)
                let shard = path([(x-side*size,y-size*0.17), (x,y-size*0.62),
                                  tip, (x+side*size*0.21,y+size*0.49)])
                c.fillPath(shard, color: hotRed.withAlphaComponent(0.73 * life))
                c.strokePath(shard, color: gold.withAlphaComponent(0.94 * life), width: 1.2)
                stroke([(x, y-size*0.62), tip], rgb(0xffecb9).withAlphaComponent(life), 1.1)
            }
        }

        let eyeY = bounds.midY + (154 - bounds.midY) * zoom
        let eyeGlow = rgb(0xff161d)
        let whiteHot = rgb(0xffe2d6)
        for side: CGFloat in [-1, 1] {
            let x = bounds.midX + side * 25 * zoom
            let endX = x + side * (185 + 47 * ignition)
            if let beam = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [eyeGlow.withAlphaComponent(0.9 * energy).cgColor,
                                              eyeGlow.withAlphaComponent(0).cgColor] as CFArray, locations: nil) {
                ctx.saveGState()
                ctx.addPath(path([(x,eyeY-4), (endX,eyeY), (x,eyeY+4)]))
                ctx.clip()
                ctx.drawLinearGradient(beam, start: CGPoint(x: x, y: eyeY),
                                       end: CGPoint(x: endX, y: eyeY), options: [])
                ctx.restoreGState()
            }
            for row in 0..<2 {
                let center = CGPoint(x: x, y: eyeY + CGFloat(row) * 23 * zoom)
                let colors = [whiteHot.withAlphaComponent(energy).cgColor,
                              eyeGlow.withAlphaComponent(0.77 * energy).cgColor,
                              eyeGlow.withAlphaComponent(0).cgColor] as CFArray
                if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                         locations: [0, 0.32, 1]) {
                    ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0,
                                           endCenter: center, endRadius: 16 + 8 * pulse, options: [])
                }
                stroke([(x-side*5,center.y+2), (x+side*5,center.y-2)],
                       whiteHot.withAlphaComponent(energy), 2.4)
            }
        }
        ctx.setShadow(offset: .zero, blur: 8, color: gold.withAlphaComponent(energy).cgColor)
        for ring in 0..<2 {
            let radius = (123 + 13 * CGFloat(ring) + 5 * ignition) * zoom
            let glowArc = CGMutablePath()
            for step in 0...30 {
                let angle = (.pi + CGFloat(step) * .pi / 30)
                let point = CGPoint(x: 424 + radius*cos(angle), y: bounds.midY + (83 - bounds.midY)*zoom + radius*0.59*sin(angle))
                if step == 0 { glowArc.move(to: point) } else { glowArc.addLine(to: point) }
            }
            c.strokePath(glowArc, color: gold.withAlphaComponent(energy * (ring == 0 ? 0.72 : 0.46)),
                         width: ring == 0 ? 2.6 : 1.4)
        }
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

    func drawMechaArtwork(_ image: UIImage?, in bounds: CGRect, zoom: CGFloat = 1) {
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height) * max(1, zoom)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let rect = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                          width: size.width, height: size.height)
        c.ctx.saveGState()
        c.ctx.clip(to: bounds)
        image.draw(in: rect)
        c.ctx.restoreGState()
    }
}
