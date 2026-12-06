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

    let buffer = renderer.makePixelBuffer()!
    precondition(renderer.render(snapshot: snapshot, theme: .sport, into: buffer))
    precondition(CVPixelBufferGetWidth(buffer) == model.width && CVPixelBufferGetHeight(buffer) == model.height)
}
print("Rendered \(DashboardTheme.allCases.count) built-in and \(themes.count) store themes at each screen size")
