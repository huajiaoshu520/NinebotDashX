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
    }

    if let fullMap = themes.first(where: { $0.id == "puremap" }) {
        checkMapCoverage(fullMap, model: model, snapshot: snapshot)
    }

    let buffer = renderer.makePixelBuffer()!
    precondition(renderer.render(snapshot: snapshot, theme: .sport, into: buffer))
    precondition(CVPixelBufferGetWidth(buffer) == model.width && CVPixelBufferGetHeight(buffer) == model.height)
}
print("Rendered \(DashboardTheme.allCases.count) built-in and \(themes.count) store themes at each screen size")
