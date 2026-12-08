import UIKit


struct GuidanceFrame {
    var mapMode = NavigationMapMode.flat
    var simple: Bool { mapMode == .simple }
    var arrived = false, near = false, offRoute = false
    var arrow = "↑", road = "", next = 0.0, remaining = 0.0, eta: Date?
    var center = MapPoint(0,0), bearing = 0.0, line = [MapPoint]()
    var headingUp = true
    var darkFullMap = false
    var travelHeading: Double?
    var mapCameraDegrees = 0.0
    var travelAngle: CGFloat { travelHeading.map { $0 * .pi / 180 } ?? bearing }
    var mapAngle: CGFloat { headingUp ? travelAngle : 0 }
    var car = false
    var carPlay = false
    var carImage: UIImage?, carPin: CGPoint?
    var carNotice = ""
    var carImageCaption: String?
    static let mapRect = CGRect(x: 12, y: 49, width: 218, height: 216)
    var baiduMap = false
    var image: UIImage?, imageCenter: MapPoint?, accuracy: Double?
    var active = false, bicycle = false
    var minutes: Int? { eta.map { max(0,Int(ceil($0.timeIntervalSinceNow/60))) } }
    var turn: String {
        ["←":"左转","→":"右转","↖":"向左前方","↗":"向右前方","↙":"向左后方","↘":"向右后方","↶":"掉头"][arrow] ?? "直行"
    }
    static func preview(mode: NavigationMapMode, elapsed:Double = 0) -> Self {
        var f = Self()
        f.active = true; f.mapMode = mode; f.arrow = "←"; f.next = 150
        f.road = "望京街"; f.remaining = 2900; f.eta = Date().addingTimeInterval(480)
        f.center = MapPoint(116.4,39.9)
        f.line = [f.center,MapPoint(116.4,39.90135),MapPoint(116.398,39.90135)]
        if elapsed > 0 {
            let phase = elapsed.truncatingRemainder(dividingBy:90)
            f.next = 10 * max(1,ceil((360-phase*3.9)/10))
            f.remaining = 2900 + f.next
            f.eta = Date().addingTimeInterval(ceil(f.remaining/360)*60)
            f.line[1] = MapPoint(f.center.lon, f.center.lat+f.next/111_320)
            f.line[2] = MapPoint(f.center.lon-0.002,f.line[1].lat)
        }
        return f
    }
}

extension RidePanel {
    func drawNavigationMap(_ frame: GuidanceFrame, in viewport: CGRect, fullMap: Bool = false) {
        let source = GuidanceFrame.mapRect
        guard viewport.width > 0, viewport.height > 0 else { return }
        let scale = min(viewport.width / source.width, viewport.height / source.height)
        let ctx = c.ctx
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: viewport)
        if fullMap {
            if frame.car { drawCarMap(frame, in: viewport, fullMap: true) }
            else { navMap(frame, viewport: viewport, fullMap: true) }
            return
        }
        ctx.translateBy(x: viewport.midX, y: viewport.midY)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -source.midX, y: -source.midY)
        if frame.car { drawCarMap(frame) }
        else { navMap(frame) }
    }

    private func drawCarMap(_ f: GuidanceFrame, in box: CGRect = GuidanceFrame.mapRect, fullMap: Bool = false) {
        let ctx = c.ctx
        ctx.saveGState()
        ctx.addPath(UIBezierPath(roundedRect: box, cornerRadius: fullMap ? 0 : 8).cgPath); ctx.clip()
        ctx.setFillColor(rgb(fullMap && !f.carPlay && !f.darkFullMap ? 0xf0eee7 : 0x0c151d).cgColor); ctx.fill(box)
        if let image = f.carImage {
            let content = fullMap && f.carPlay
                ? CGRect(x: box.minX + box.width * 0.32, y: box.minY, width: box.width * 0.68, height: box.height)
                : box
            let sx = content.width / image.size.width, sy = content.height / image.size.height
            let scale = fullMap && !f.carPlay ? max(sx, sy) : min(sx, sy)
            let w = image.size.width * scale, h = image.size.height * scale
            let fit = CGRect(x: content.midX - w/2, y: content.midY - h/2, width: w, height: h)
            image.draw(in: fit)
            if let caption = f.carImageCaption {
                rect(box.minX, box.maxY - 20, box.width, 20, UIColor.black.withAlphaComponent(0.8))
                type(caption, box.minX + 5, box.maxY - 18, box.width - 10, 13, .white, .center)
            }
            if let pin = f.carPin {
                let x = fit.minX + pin.x * fit.width, y = fit.minY + pin.y * fit.height
                let point = CGPoint(x: x, y: y)
                let headingAngle = f.travelHeading.map { CGFloat(($0 - f.mapCameraDegrees) * .pi / 180) }
                if fullMap {
                    drawFullMapPositionHalo(at: point, angle: headingAngle, scale: max(0.72, box.width / 848),
                                            color: rgb(0x1677ff))
                }
                positionMarker(at: point, angle: headingAngle)
                if f.simple && !fullMap {
                    rect(box.minX,box.minY,box.width,40,UIColor.black.withAlphaComponent(0.78))
                    type("自由巡航",box.minX+8,box.minY+7,110,23,.white)
                    type(heading,box.midX+5,box.minY+12,90,16,aqua,.right)
                }
            }
        } else {
            type(f.carNotice, box.minX + 5, box.midY - 9, box.width - 10, 16, muted, .center)
        }
        ctx.restoreGState()
    }

    private func positionMarker(at point: CGPoint, angle: CGFloat?) {
        guard let angle else { dot(point.x,point.y,6.5,.white); dot(point.x,point.y,4.5,aqua); return }
        let ctx = c.ctx
        ctx.saveGState(); ctx.translateBy(x:point.x,y:point.y); ctx.rotate(by:angle)
        poly([(0,-10),(-9,10),(0,6),(9,10)],aqua)
        poly([(0,-5),(-5,6),(0,3),(5,6)],.white)
        ctx.restoreGState()
    }

    private func turnArrow(_ glyph:String,x:CGFloat,y:CGFloat,scale:CGFloat,large:Bool) {
        if glyph != "←" && glyph != "→" {
            type(glyph,x,y,32*scale,38*scale,aqua,.center,glow:large ? aqua.withAlphaComponent(0.6):nil)
            return
        }
        let ctx = c.ctx
        ctx.saveGState(); ctx.translateBy(x:x,y:y); ctx.scaleBy(x:scale,y:scale)
        if glyph == "→" { ctx.translateBy(x:32,y:0); ctx.scaleBy(x:-1,y:1) }
        let turn = path([(27,36),(27,14),(3,14),(14,3)],close:false)
        let head = path([(3,14),(14,25)],close:false)
        ctx.setLineJoin(.round)
        if large { ctx.setShadow(offset:.zero,blur:5,color:aqua.cgColor) }
        for shape in [turn,head] {
            if large { c.strokePath(shape,color:rgb(0x10515a),width:8,cap:.round) }
            c.strokePath(shape,color:aqua,width:4.5,cap:.round)
        }
        ctx.restoreGState()
    }
    // Approximate a pitched ground plane in horizontal strips on the CPU.
    // Tile geometry and the route use the same transform; labels stay upright.
    private func drawGround(in viewport: CGRect, pitched: Bool, anchor: CGPoint, bearing: CGFloat, draw: () -> Void) {
        let ctx = c.ctx
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: anchor.x, y: anchor.y)
        guard pitched else { ctx.rotate(by: -bearing); draw(); return }
        let box = viewport.offsetBy(dx: -anchor.x, dy: -anchor.y)
        let depth = 440 * viewport.height / GuidanceFrame.mapRect.height
        let bands = 16
        for i in 0..<bands {
            let top = box.minY + box.height * CGFloat(i) / CGFloat(bands)
            let bottom = box.minY + box.height * CGFloat(i+1) / CGFloat(bands)
            let a = top / (0.72 + top / depth), b = bottom / (0.72 + bottom / depth)
            let sy = (bottom - top) / (b - a), sx = 1 / (1 - (a + b) / (2 * depth))
            ctx.saveGState()
            ctx.clip(to: CGRect(x: box.minX, y: top, width: box.width, height: bottom-top))
            ctx.translateBy(x: 0, y: top-a*sy)
            ctx.scaleBy(x: sx, y: sy)
            ctx.rotate(by: -bearing)
            draw()
            ctx.restoreGState()
        }
    }

    private func fullMapChevrons(_ points: [CGPoint]) -> CGPath {
        let chevrons = CGMutablePath()
        let step: CGFloat = 22
        var offset = phase.truncatingRemainder(dividingBy: 1.6) / 1.6 * step
        for (start, end) in zip(points, points.dropFirst()) {
            let length = hypot(end.x - start.x, end.y - start.y)
            guard length > 0.01 else { continue }
            let dx = (end.x - start.x) / length
            let dy = (end.y - start.y) / length
            let visibleDistance = min(length, max(0, hypot(start.x, start.y) + 1000))
            if abs(start.x) > 1000 || abs(start.y) > 1000 {
                let approach = max(0, hypot(start.x, start.y) - 1500)
                offset += max(0, floor((approach - offset) / step)) * step
            }
            while offset < visibleDistance {
                let x = start.x + dx * offset
                let y = start.y + dy * offset
                if abs(x) <= 1000 && abs(y) <= 1000 {
                    chevrons.move(to: CGPoint(x: x - dx * 2 - dy * 2, y: y - dy * 2 + dx * 2))
                    chevrons.addLine(to: CGPoint(x: x + dx, y: y + dy))
                    chevrons.addLine(to: CGPoint(x: x - dx * 2 + dy * 2, y: y - dy * 2 - dx * 2))
                }
                offset += step
            }
            offset = (offset - length).truncatingRemainder(dividingBy: step)
            if offset < 0 { offset += step }
        }
        return chevrons
    }

    private func drawFullMapPositionHalo(at center: CGPoint, angle: CGFloat?, scale: CGFloat, color: UIColor) {
        if let angle {
            let context = c.ctx
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: angle)
            let cone = path([(0, 0), (-30 * scale, -77 * scale), (30 * scale, -77 * scale)])
            gradient(cone, .zero, CGPoint(x: 0, y: -77 * scale), [color.withAlphaComponent(0.25), color.withAlphaComponent(0)])
            context.restoreGState()
        }

        let pulse = phase.truncatingRemainder(dividingBy: 2.8) / 2.8
        dot(center.x, center.y, 32 * scale, color.withAlphaComponent(0.14))
        arc(center.x, center.y, (25 + 19 * pulse) * scale, 0, 360,
            color.withAlphaComponent(0.42 * (1 - pulse)), 1.5 * scale)
    }

    private func navMap(_ f: GuidanceFrame, viewport: CGRect = GuidanceFrame.mapRect, fullMap: Bool = false) {
        let ctx = c.ctx
        ctx.saveGState(); ctx.clip(to:viewport); defer { ctx.restoreGState() }
        let center = fullMap ? CGPoint(x: viewport.minX + viewport.width * 0.58, y: viewport.minY + viewport.height * 0.6895)
                             : CGPoint(x: 117, y: 205)
        if fullMap || !f.simple || !f.active {
            let angle = f.mapAngle
            let scale = max(0.15,cos(f.center.lat * .pi/180)*(f.baiduMap ? 1 : 1.19432857)) * (fullMap ? 2 : 1)
            func xy(_ p:MapPoint)->CGPoint { let d = p.offset(from:f.center); return .init(x:d.east/scale,y:-d.north/scale) }
            let points = f.line.map(xy)
            let route = CGMutablePath()
            if let first = points.first {
                route.move(to: first)
                for point in points.dropFirst() { route.addLine(to: point) }
            }
            let chevrons = fullMap && f.active ? fullMapChevrons(points) : nil
            drawGround(in: viewport, pitched: f.mapMode == .perspective, anchor: center, bearing: angle) {
                if fullMap {
                    let coverScale = max(viewport.width / 848, CGFloat(c.size.height) / 480)
                    let targetMpp = s.speedKph >= 35 ? 2.1 : 1.6
                    let zoom = 1.48 * coverScale * min(2.2, max(0.65, scale / targetMpp))
                    ctx.scaleBy(x: zoom, y: zoom)
                }
                if let image = f.image, let origin = f.imageCenter, origin.meters(to:f.center)<170 {
                    let p = xy(origin), width = image.size.width, height = image.size.height
                    image.draw(in: CGRect(x: p.x - width / 2, y: p.y - height / 2, width: width, height: height))
                } else if !fullMap {
                    for r:CGFloat in [44,85] { arc(0,0,r,298,422,rgb(0x103945),1.5) }
                    stroke([(-100,0),(100,0)],rgb(0x103945)); stroke([(0,-150),(0,90)],rgb(0x103945))
                }
                c.strokePath(route,color:aqua.withAlphaComponent(0.40),width:8,cap:.round)
                c.strokePath(route,color:aqua,width:4,cap:.round)
                if let chevrons {
                    c.strokePath(chevrons, color: .white.withAlphaComponent(0.94), width: 1, cap: .round)
                } else {
                    c.strokePath(route, color: .white, width: 1, cap: .round)
                }
            }
            if f.baiduMap, f.image != nil, let origin = f.imageCenter, origin.meters(to:f.center)<170 {
                type("© 百度地图", fullMap ? viewport.maxX - 112 : 16, fullMap ? viewport.maxY - 20 : 222, 100, 10, muted)
            }
            if fullMap {
                let scale = max(0.72, 1.48 * max(viewport.width / 848, CGFloat(c.size.height) / 480) * 0.82)
                let x = center.x, y = center.y, blue = rgb(0x1677ff)
                drawFullMapPositionHalo(at: center, angle: f.travelAngle - angle, scale: scale, color: blue)
                dot(x, y + 2 * scale, 16.5 * scale, rgb(0x0e1a2e).withAlphaComponent(0.20))
                dot(x, y, 15.5 * scale, .white)
                ctx.saveGState()
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: f.travelAngle - angle)
                poly([(0,-10.2 * scale),(7.6 * scale,7.2 * scale),(0,3.4 * scale),(-7.6 * scale,7.2 * scale)], blue)
                ctx.restoreGState()
                let compass = CGPoint(x: viewport.maxX - 40 * scale, y: viewport.minY + viewport.height * 0.829)
                dot(compass.x, compass.y, 13 * scale, .white)
                type("N", compass.x - 6 * scale, compass.y - 25 * scale, 12 * scale, 10 * scale, rgb(0xe04450), .center)
                ctx.saveGState()
                ctx.translateBy(x: compass.x, y: compass.y)
                ctx.rotate(by: -angle)
                poly([(0,-8 * scale),(-2.6 * scale,0),(2.6 * scale,0)], rgb(0xe04450))
                poly([(0,7 * scale),(-2.6 * scale,0),(2.6 * scale,0)], muted)
                ctx.restoreGState()
                return
            }
            positionMarker(at:center, angle:f.travelAngle-angle)
            let north = angle
            type("N",center.x-6-70*sin(north),center.y-6-70*cos(north),13,10,rgb(0xff6576),.center)
        }
        if fullMap { return }
        let shade = UIColor.black.withAlphaComponent(0.93)
        gradient(CGPath(rect:.init(x:12,y:49,width:218,height:92),transform:nil),.init(x:0,y:53),.init(x:0,y:140),[shade,.clear])
        gradient(CGPath(rect:.init(x:12,y:227,width:218,height:38),transform:nil),.init(x:0,y:227),.init(x:0,y:262),[.clear,shade])
        rect(17,49,29,2,aqua.withAlphaComponent(0.65)); rect(189,49,29,2,aqua.withAlphaComponent(0.65))
        let distance = f.next < 1000 ? "\(Int(f.next.rounded()))米" : String(format:"%.1f公里",f.next/1000)
        let title = !f.active ? "自由巡航" : f.arrived ? "已到达终点" : f.near ? "即将到达" : f.offRoute ? "偏航重算" : distance
        let road = f.road.contains(f.turn) ? f.road : [f.turn,f.road].filter { !$0.isEmpty }.joined(separator:" ")
        let arrow = f.active ? f.arrow : "↑"
        if f.simple && f.active {
            turnArrow(f.offRoute ? "…" : arrow,x:77,y:68,scale:2.1,large:true)
            type(title,18,164,194,36,.white,.center)
            rect(71,213,89,1,rgb(0x24515b))
            type(String(format:"余 %.1fkm",f.remaining/1000),17,231,196,21,aqua,.center)
            return
        } else {
            turnArrow(arrow,x:14,y:67,scale:1,large:false)
            type(title,59,60,156,27,.white)
            let shortRoad = road.count > 9 ? String(road.prefix(8))+"…" : road
            type(f.active ? shortRoad : "航向 "+heading,59,97,149,16,.white)
        }
        type(f.active ? String(format:"余 %.1fkm",f.remaining/1000) : f.bicycle ? "自行车模式":"电动车模式",16,248,108,12,muted)
        let eta = f.minutes.map { $0<60 ? "约\($0)分":"约\($0/60)时\($0%60)分" } ?? ""
        type(f.active ? eta : "待设导航",129,248,89,12,f.active ? aqua:muted,.right)
    }
}
