#if canImport(DashXThemeRuntime)
import CoreGraphics
import DashXThemeRuntime
import UIKit

/// Adapts a sandboxed theme to DashX's existing instruments and wallpaper renderer.
final class HotThemeCanvas: DashXThemeRuntime.DashCanvas {
    private let target: NinebotThemeCanvas
    private let frame: DashCanvas
    private let image: (String) -> UIImage?
    let screen: DashXThemeRuntime.DashScreenProfile

    init(target: NinebotThemeCanvas, frame: DashCanvas, image: @escaping (String) -> UIImage?) {
        self.target = target
        self.frame = frame
        self.image = image
        let model = target.screen
        let size = DashboardScreenSize(rawValue: model.id)
        screen = DashXThemeRuntime.DashScreenProfile(
            id: model.id, displayName: model.displayName, width: model.width, height: model.height,
            physicalInches: model.physicalInches, topInset: model.topInset, bottomInset: model.bottomInset,
            leftInset: model.leftInset, rightInset: model.rightInset,
            floatingAnchor: DashXThemeRuntime.KeepoutAnchor(rawValue: model.floatingAnchor.rawValue) ?? .none,
            floatingKeepout: model.floatingKeepout.map(Self.runtimeRect),
            extraKeepouts: model.extraKeepouts.map(Self.runtimeRect), brand: .ninebot, screenSize: size)
    }

    private static func runtimeRect(_ r: DashRect) -> RuntimeRect {
        RuntimeRect(x: r.x, y: r.y, width: r.width, height: r.height)
    }

    private func rect(_ r: RuntimeRect) -> DashRect {
        DashRect(x: r.x, y: r.y, width: r.width, height: r.height)
    }

    private func color(_ c: RuntimeColor) -> DashColor {
        DashColor(r: c.r, g: c.g, b: c.b, a: c.a)
    }

    private func path(_ source: RuntimePath) -> DashPath {
        let path = DashPath()
        for op in source.ops {
            switch op {
            case .moveTo(let x, let y): path.moveTo(x, y)
            case .lineTo(let x, let y): path.lineTo(x, y)
            case .quadTo(let cpx, let cpy, let x, let y): path.quadTo(cpx, cpy, x, y)
            case .addRect(let r): path.addRect(rect(r))
            case .addRoundedRect(let r, let radius): path.addRoundedRect(rect(r), radius)
            case .close: path.close()
            }
        }
        return path
    }

    private func cap(_ value: RuntimeCap) -> DashLineCap { DashLineCap(rawValue: value.rawValue) ?? .butt }
    private func join(_ value: RuntimeJoin) -> DashLineJoin { DashLineJoin(rawValue: value.rawValue) ?? .miter }
    private func align(_ value: RuntimeAlign) -> DashTextAlign { DashTextAlign(rawValue: value.rawValue) ?? .left }

    func save() { target.save() }
    func restore() { target.restore() }
    func translate(dx: Double, dy: Double) { target.translate(dx: dx, dy: dy) }
    func scale(sx: Double, sy: Double) { target.scale(sx: sx, sy: sy) }
    func clipRect(rect r: RuntimeRect) { target.clipRect(rect: rect(r)) }
    func clipPath(path p: RuntimePath, evenOdd: Bool) { target.clipPath(path: path(p), evenOdd: evenOdd) }
    func clipStrokedPath(path p: RuntimePath, lineWidth: Double, cap c: RuntimeCap, join j: RuntimeJoin) {
        target.clipStrokedPath(path: path(p), lineWidth: lineWidth, cap: cap(c), join: join(j))
    }
    func clipOutKeepouts() { target.clipOutKeepouts() }
    func clipOutNinebotKeepouts() { target.clipOutNinebotKeepouts() }
    func setShadow(blur: Double, color c: RuntimeColor) { target.setShadow(blur: blur, color: color(c)) }
    func clearShadow() { target.clearShadow() }
    func fillRect(rect r: RuntimeRect, color c: RuntimeColor) { target.fillRect(rect: rect(r), color: color(c)) }
    func fillPath(path p: RuntimePath, color c: RuntimeColor) { target.fillPath(path: path(p), color: color(c)) }
    func strokePath(path p: RuntimePath, color c: RuntimeColor, lineWidth: Double,
                    cap a: RuntimeCap, join j: RuntimeJoin, dash: [Double]?) {
        target.strokePath(path: path(p), color: color(c), lineWidth: lineWidth, cap: cap(a), join: join(j), dash: dash)
    }
    func fillCircle(cx: Double, cy: Double, radius: Double, color c: RuntimeColor) {
        target.fillCircle(cx: cx, cy: cy, radius: radius, color: color(c))
    }
    func drawLine(x1: Double, y1: Double, x2: Double, y2: Double, color c: RuntimeColor, width: Double, cap a: RuntimeCap) {
        target.drawLine(x1: x1, y1: y1, x2: x2, y2: y2, color: color(c), width: width, cap: cap(a))
    }
    func drawArc(cx: Double, cy: Double, radius: Double, startDeg: Double, endDeg: Double,
                 color c: RuntimeColor, lineWidth: Double, cap a: RuntimeCap) {
        target.drawArc(cx: cx, cy: cy, radius: radius, startDeg: startDeg, endDeg: endDeg,
                       color: color(c), lineWidth: lineWidth, cap: cap(a))
    }
    func drawPill(rect r: RuntimeRect, fill: RuntimeColor, stroke: RuntimeColor, radius: Double) {
        target.drawPill(rect: rect(r), fill: color(fill), stroke: color(stroke), radius: radius)
    }
    func drawSolidCard(rect r: RuntimeRect, fill: RuntimeColor, stroke: RuntimeColor, radius: Double) {
        target.drawSolidCard(rect: rect(r), fill: color(fill), stroke: color(stroke), radius: radius)
    }
    func drawGlassCard(rect r: RuntimeRect) { target.drawGlassCard(rect: rect(r)) }
    func fillLinearGradient(rect r: RuntimeRect, x1: Double, y1: Double, x2: Double, y2: Double,
                            colors: [RuntimeColor], locations: [Double]?) {
        target.fillLinearGradient(rect: rect(r), x1: x1, y1: y1, x2: x2, y2: y2,
                                  colors: colors.map(color), locations: locations)
    }
    func drawRadialGlow(cx: Double, cy: Double, radius: Double, innerColor: RuntimeColor, outerColor: RuntimeColor) {
        target.drawRadialGlow(cx: cx, cy: cy, radius: radius, innerColor: color(innerColor), outerColor: color(outerColor))
    }
    func drawRadialGradient(cx: Double, cy: Double, radius: Double, colors: [RuntimeColor], locations: [Double]) {
        target.drawRadialGradient(cx: cx, cy: cy, radius: radius, colors: colors.map(color), locations: locations)
    }
    func drawText(text: String, x: Double, y: Double, size: Double, weight: DashXThemeRuntime.DashFontWeight,
                  color c: RuntimeColor, align a: RuntimeAlign, monoDigits: Bool, glowColor: RuntimeColor?,
                  skew: Double, kern: Double, strokeColor: RuntimeColor?, strokeWidthPercent: Double) {
        target.drawText(text: text, x: x, y: y, size: size, weight: DashFontWeight(rawValue: weight.rawValue) ?? .medium,
                        color: color(c), align: align(a), monoDigits: monoDigits,
                        glowColor: glowColor.map(color), skew: skew, kern: kern,
                        strokeColor: strokeColor.map(color), strokeWidthPercent: strokeWidthPercent)
    }
    func drawGradientText(text: String, x: Double, y: Double, size: Double, colors: [RuntimeColor],
                          glowColor: RuntimeColor, skew: Double, align a: RuntimeAlign, kern: Double, horizontal: Bool) {
        target.drawGradientText(text: text, x: x, y: y, size: size, colors: colors.map(color),
                                glowColor: color(glowColor), skew: skew, align: align(a), kern: kern, horizontal: horizontal)
    }

    func drawImage(name: String, cx: Double, cy: Double, width: Double, height: Double,
                   anchorX: Double, anchorY: Double, rotationDeg: Double, scaleX: Double, scaleY: Double,
                   alpha: Double, additive: Bool) {
        guard width > 0, height > 0, alpha > 0,
              [cx, cy, width, height, anchorX, anchorY, rotationDeg, scaleX, scaleY, alpha].allSatisfy(\.isFinite),
              let sprite = image(name) else { return }
        let ctx = frame.ctx
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: cx, y: cy)
        ctx.rotate(by: rotationDeg * .pi / 180)
        ctx.scaleBy(x: scaleX, y: scaleY)
        sprite.draw(in: CGRect(x: -width * anchorX, y: -height * anchorY, width: width, height: height),
                    blendMode: additive ? .plusLighter : .normal, alpha: min(1, alpha))
    }

    var hasCustomWallpaper: Bool { frame.wallpaper != nil }
    func drawCustomWallpaper(rect r: RuntimeRect) {
        let bounds = CGRect(x: r.x, y: r.y, width: r.width, height: r.height)
        guard let wallpaper = frame.wallpaper, bounds.width > 0, bounds.height > 0 else { return }
        wallpaper.draw(in: bounds)
    }

    typealias RuntimeColor = DashXThemeRuntime.DashColor
    typealias RuntimeRect = DashXThemeRuntime.DashRect
    typealias RuntimePath = DashXThemeRuntime.DashPath
    typealias RuntimeCap = DashXThemeRuntime.DashLineCap
    typealias RuntimeJoin = DashXThemeRuntime.DashLineJoin
    typealias RuntimeAlign = DashXThemeRuntime.DashTextAlign
}
#endif
