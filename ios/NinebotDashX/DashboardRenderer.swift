import CoreGraphics
import Foundation
import UIKit
#if canImport(DashXThemeRuntime)
import CryptoKit
import DashXThemeRuntime
#endif

/// Renders 848x480 dashboard frames into CVPixelBuffers for the H.264 encoder,
/// and exposes the latest rendered UIImage for the in-app preview.
// Render targets and contexts belong to each call. The shared Core Video pool is thread-safe.
final class DashboardRenderer: @unchecked Sendable {
    static let width = 848
    static let height = 480

    let model: DashboardScreenModel
    let screenProfile: DashScreenProfile
    private let pixelBufferPool: CVPixelBufferPool?
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private let referenceThemes = NinebotThemeRenderer()

    init(model: DashboardScreenModel = .five, fullScreenLayout: Bool = false) {
        self.model = model
        screenProfile = model.screenProfile(usingTopRightSpace: fullScreenLayout)
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: model.width,
            kCVPixelBufferHeightKey as String: model.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, attrs as CFDictionary, &pool)
        pixelBufferPool = pool
    }

    func makePixelBuffer() -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        guard let pool = pixelBufferPool else { return nil }
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        return status == kCVReturnSuccess ? buffer : nil
    }

    /// Draw into the supplied video frame and optionally copy the phone preview.
    @discardableResult
    func render(snapshot: TelemetrySnapshot, theme: DashboardTheme, into pixelBuffer: CVPixelBuffer,
                wallpaper: UIImage? = nil, style: ThemeStyle = ThemeStyle(), guidance: GuidanceFrame? = nil,
                showsNavigation: Bool = true, capturePreview: ((UIImage?) -> Void)? = nil,
                captureStatusLuminance: ((Int) -> Void)? = nil, downloaded: DownloadedThemeStore.Installed? = nil) -> Bool {
        guard CVPixelBufferLockBaseAddress(pixelBuffer, []) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return false }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard let ctx = CGContext(data: base, width: model.width, height: model.height,
                                  bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                  space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
        // flip: CG origin is bottom-left in this memory layout; flip so y grows downward
        ctx.translateBy(x: 0, y: CGFloat(model.height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: model.width, height: model.height))
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        let canvas = DashCanvas(ctx: ctx, size: CGSize(width: model.width, height: model.height), wallpaper: theme == .mechaCockpit && downloaded == nil ? nil : wallpaper)
        canvas.screen = screenProfile
        canvas.guidance = guidance
        canvas.themeStyle = style
        draw(theme, downloaded: downloaded, on: canvas, snapshot: snapshot, showsNavigation: showsNavigation)
        capturePreview?(image(from: pixelBuffer, base: base))
        captureStatusLuminance?(statusLuminance(base: base, bytesPerRow: bytesPerRow))
        return true
    }

    // Sample the video under the physical instrument's status row, using BGRA pixel order.
    private func statusLuminance(base: UnsafeRawPointer, bytesPerRow: Int) -> Int {
        var sum = 0
        var count = 0
        for y in stride(from: 8, through: 32, by: 8) {
            let row = base.advanced(by: y * bytesPerRow)
            for x in stride(from: 20, through: 252, by: 16) {
                let pixel = row.advanced(by: x * 4)
                let b = Int(pixel.load(fromByteOffset: 0, as: UInt8.self))
                let g = Int(pixel.load(fromByteOffset: 1, as: UInt8.self))
                let r = Int(pixel.load(fromByteOffset: 2, as: UInt8.self))
                sum += (54 * r + 183 * g + 19 * b) >> 8
                count += 1
            }
        }
        return sum / count
    }

    func previewFrame(from buffer: CVPixelBuffer) -> UIImage? {
        guard CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        return image(from: buffer, base: base)
    }

    /// Give the image its own bytes so the video buffer can be changed or recycled.
    private func image(from buffer: CVPixelBuffer, base: UnsafeMutableRawPointer) -> UIImage? {
        let row = CVPixelBufferGetBytesPerRow(buffer), h = CVPixelBufferGetHeight(buffer)
        guard let provider = CGDataProvider(data: Data(bytes: base, count: row * h) as CFData),
              let image = CGImage(width: CVPixelBufferGetWidth(buffer), height: h, bitsPerComponent: 8,
                bitsPerPixel: 32, bytesPerRow: row, space: colorSpace,
                bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Preview image for the phone UI (rendered independently at lower cadence).
    func renderPreviewImage(snapshot: TelemetrySnapshot, theme: DashboardTheme, wallpaper: UIImage? = nil,
                            style: ThemeStyle = ThemeStyle(), guidance: GuidanceFrame? = nil,
                            showsNavigation: Bool = true, downloaded: DownloadedThemeStore.Installed? = nil) -> UIImage? {
        let size = CGSize(width: model.width, height: model.height)
        let wallpaper = theme == .mechaCockpit && downloaded == nil ? nil : wallpaper
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        if wallpaper != nil || (theme == .warpTunnel && downloaded == nil) {
            format.preferredRange = .standard
        }
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let canvas = DashCanvas(ctx: ctx.cgContext, size: size, wallpaper: wallpaper)
            canvas.screen = screenProfile
            canvas.guidance = guidance
            canvas.themeStyle = style
            draw(theme, downloaded: downloaded, on: canvas, snapshot: snapshot, showsNavigation: showsNavigation)
        }
        return image
    }

    private func draw(_ theme: DashboardTheme, downloaded: DownloadedThemeStore.Installed?, on canvas: DashCanvas,
                      snapshot: TelemetrySnapshot, showsNavigation: Bool) {
        canvas.nitroTint = snapshot.nitroPalette.map {
            DashCanvas.nitroColor($0, phase: snapshot.timestamp.timeIntervalSinceReferenceDate * 0.22)
        }
        #if canImport(DashXThemeRuntime)
        let renderedTheme = downloaded ?? Self.builtInThemeSelection(for: theme)
        #else
        let renderedTheme = downloaded
        #endif
        let storeDrawing = renderedTheme?.referenceDrawing
        let customNitro = !snapshot.nitroStrobeOnly && renderedTheme?.customNitro == true
        var snapshot = snapshot
        #if canImport(DashXThemeRuntime)
        var hotCenterGlow: (phase: Double, light: Bool)?
        if case .hot(let hot)? = storeDrawing {
            // Flux themes do not paint the legacy wave beneath their HUD.
            if !customNitro, let phase = snapshot.centerNOSPhase {
                hotCenterGlow = (phase, hot.installed.manifest.isLightAppearance)
            }
            snapshot.centerNOSPhase = nil
        }
        #endif
        if customNitro {
            snapshot.nosGlowIntensity = 0
        }
        if !customNitro, !snapshot.nitroStrobeOnly,
           let elapsed = snapshot.nitroWarpElapsed, elapsed >= 0.72, snapshot.nitroWarpFade >= 1 {
            canvas.drawNitroWarp(snapshot)
            return
        }
        defer {
            #if canImport(DashXThemeRuntime)
            if let glow = hotCenterGlow {
                canvas.drawNOSCenterWave(phase: glow.phase, strength: snapshot.nosEffectStrength, light: glow.light)
            }
            #endif
            if !customNitro { canvas.drawNitroWarp(snapshot) }
        }
        if let renderedTheme, storeDrawing == nil {
            renderedTheme.bundle.draw(on: canvas, snapshot: snapshot, showsNavigation: showsNavigation)
        } else {
            theme.draw(on: canvas, snapshot: snapshot, showsNavigation: showsNavigation,
                       reference: referenceThemes, storeDrawing: storeDrawing)
        }
    }

    #if canImport(DashXThemeRuntime)
    private static let builtInUpdates = BuiltInThemeUpdates(
        directory: .applicationSupportDirectory.appendingPathComponent("BuiltInThemeUpdates", isDirectory: true)
    ) { theme in
        bundledTheme(for: theme)?.hot?.installed.manifest.version
    }

    private static func builtInThemeSelection(for theme: DashboardTheme) -> DownloadedThemeStore.Installed? {
        builtInUpdates.selection(for: theme) ?? bundledTheme(for: theme)
    }

    private static func bundledTheme(for theme: DashboardTheme) -> DownloadedThemeStore.Installed? {
        return nil
    }

    static func updateBuiltInTheme(from url: URL) async throws -> BuiltInThemeUpdates.Result {
        try await builtInUpdates.update(from: url)
    }

    static func builtInUpdateRevision(for theme: DashboardTheme) -> String? {
        builtInUpdates.selection(for: theme)?.hot?.installed.manifest.version
    }
    #endif

    static func builtInAllowsWallpaper(_ theme: DashboardTheme) -> Bool {
        guard theme != .mechaCockpit else { return false }
        #if canImport(DashXThemeRuntime)
        return builtInUpdates.selection(for: theme)?.allowsWallpaper ?? true
        #else
        return true
        #endif
    }

    static func prepareBundledEVACockpit() {
    }

}

#if canImport(DashXThemeRuntime)
private extension HotThemeSelection {
    func prepareAssets() {
        guard let preparedImages else { return }
        for path in installed.manifest.assets {
            autoreleasepool {
                let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
                _ = preparedImages.image("__hot__/\(installed.installId)/\(name)", from: store)
            }
        }
    }
}

private extension DashboardTheme {
    var updatePackageID: String? {
        switch self {
        case .sport: return "dashx_cyber"
        case .trackpro: return "dashx_track"
        case .daylight: return "dashx_daylight"
        case .bmwSport: return "dashx_motosport"
        case .hyperdrive: return "dashx_hyper"
        case .firefly: return "dashx_firefly"
        case .blade: return "dashx_blade"
        case .kinetik: return "dashx_kinetik"
        case .virtualCockpit: return "dashx_cockpit"
        case .navHUD: return "dashx_navhud"
        case .warpTunnel: return "dashx_warp"
        case .mechaCockpit: return Self.exposesEVA ? "dashx_mecha_cockpit_local" : nil
        }
    }
}

final class BuiltInThemeUpdates: @unchecked Sendable {
    struct Result {
        let theme: DashboardTheme
        let version: String
        let updated: Bool
    }

    private enum UpdateError: LocalizedError {
        case invalidLink, downloadFailed, tooLarge, wrongTheme, incompatible

        var errorDescription: String? {
            switch self {
            case .invalidLink: return "请输入主题更新包的 HTTPS 下载链接。"
            case .downloadFailed: return "主题更新包下载失败。"
            case .tooLarge: return "主题更新包超过 12 MB。"
            case .wrongTheme: return "此更新包没有对应的内置主题。"
            case .incompatible: return "主题更新包与当前仪表绘制能力不兼容。"
            }
        }
    }

    private let directory: URL
    private let indexURL: URL
    private let bundledVersion: @Sendable (DashboardTheme) -> String?
    private let queue = DispatchQueue(label: "dash.builtin-theme-updates", qos: .utility)
    private let lock = NSLock()
    private var revisions: [String: String]
    private var installed: [DashboardTheme: DownloadedThemeStore.Installed] = [:]

    init(directory: URL, bundledVersion: @escaping @Sendable (DashboardTheme) -> String?) {
        self.directory = directory
        self.indexURL = directory.appendingPathComponent("active.json")
        self.bundledVersion = bundledVersion
        revisions = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: indexURL))) ?? [:]
        for theme in DashboardTheme.allCases {
            guard let id = theme.updatePackageID, let revision = revisions[id],
                  revision.utf8.count == 64, revision.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
            else { continue }
            let store = revisionStore(revision)
            let installID = HotThemeNaming.makeInstallId(ownerSlug: "dashx_builtin", shortId: id)
            guard let record = store.installedTheme(for: installID), record.manifest.id == id,
                  isCompatible(record.manifest, with: theme), isNewerThanBundle(record.manifest.version, for: theme),
                  store.executable(for: installID) != nil else { continue }
            installed[theme] = Self.selection(record, store: store, theme: theme)
        }
    }

    func selection(for theme: DashboardTheme) -> DownloadedThemeStore.Installed? {
        lock.withLock { installed[theme] }
    }

    private func isNewerThanBundle(_ version: String, for theme: DashboardTheme) -> Bool {
        guard let parsed = AppSemanticVersion.parse(version) else { return false }
        guard let bundled = bundledVersion(theme).flatMap(AppSemanticVersion.parse) else { return true }
        return parsed > bundled
    }

    func update(from url: URL) async throws -> Result {
        let remoteData = url.isFileURL ? nil : try await Self.download(url)
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let data = try remoteData ?? Self.readFile(url)
                    continuation.resume(returning: try self.install(data))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func install(_ data: Data) throws -> Result {
        let package = try HotThemePackageParser.parse(files: SafeZipExtractor.extractFiles(from: data))
        let manifest = package.manifest
        guard let theme = DashboardTheme.allCases.first(where: { $0.updatePackageID == manifest.id })
        else { throw UpdateError.wrongTheme }
        guard isCompatible(manifest, with: theme), let next = AppSemanticVersion.parse(manifest.version)
        else { throw UpdateError.incompatible }
        let currentVersion = selection(for: theme)?.hot?.installed.manifest.version ?? bundledVersion(theme)
        if let currentVersion, let current = AppSemanticVersion.parse(currentVersion), next <= current {
            return Result(theme: theme, version: currentVersion, updated: false)
        }

        // Each revision has its own files, so a frame already rendering can finish using its old assets.
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let store = revisionStore(hash)
        let record = try store.installParsedPackage(package, sourceKind: .zip, ownerSlug: "dashx_builtin", validateNitro: true)
        let selection = Self.selection(record, store: store, theme: theme)
        selection.hot?.prepareAssets()
        var nextRevisions = revisions
        nextRevisions[manifest.id] = hash
        try JSONEncoder().encode(nextRevisions).write(to: indexURL, options: .atomic)
        revisions = nextRevisions
        lock.withLock { installed[theme] = selection }
        return Result(theme: theme, version: manifest.version, updated: true)
    }

    private func isCompatible(_ manifest: HotThemeManifest, with theme: DashboardTheme) -> Bool {
        let brands = manifest.brands.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let screens = manifest.screens.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        return ThemeRegistryClient.isAppVersionCompatible(minAppVersion: manifest.minAppVersion, currentAppVersion: "1.7.0")
            && (brands.isEmpty || brands.contains("all") || brands.contains(DashboardBrand.ninebot.rawValue))
            && (screens.isEmpty || screens.contains("all")
                || DashboardScreenModel.allCases.allSatisfy { screens.contains($0.screenProfile.id) })
            && (theme != .mechaCockpit || manifest.nitroEntry != nil)
    }

    private func revisionStore(_ hash: String) -> HotThemeStore {
        HotThemeStore(baseDirectory: directory.appendingPathComponent("revisions/\(hash)", isDirectory: true))
    }

    private static func selection(_ record: InstalledHotTheme, store: HotThemeStore,
                                  theme: DashboardTheme) -> DownloadedThemeStore.Installed {
        .init(bundle: DownloadedTheme(hot: record), sha256: record.sourceSha256,
              hot: HotThemeSelection(installed: record, store: store,
                                     preparedImages: theme == .mechaCockpit ? HotThemePreparedImages() : nil))
    }

    private static func readFile(_ url: URL) throws -> Data {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: HotThemeQuota.maxZipBytes + 1) ?? Data()
        guard data.count <= HotThemeQuota.maxZipBytes else { throw UpdateError.tooLarge }
        return data
    }

    private static func download(_ url: URL) async throws -> Data {
        guard url.scheme?.lowercased() == "https", url.host != nil, url.user == nil, url.password == nil
        else { throw UpdateError.invalidLink }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme?.lowercased() == "https" else { throw UpdateError.downloadFailed }
        guard http.expectedContentLength <= HotThemeQuota.maxZipBytes else { throw UpdateError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < HotThemeQuota.maxZipBytes else { throw UpdateError.tooLarge }
            data.append(byte)
        }
        return data
    }
}
#endif
