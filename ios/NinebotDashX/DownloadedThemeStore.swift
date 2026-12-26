import CryptoKit
import Foundation
import SwiftUI
#if canImport(DashXThemeRuntime)
import DashXThemeRuntime
#endif

struct DownloadedThemeEntry: Decodable, Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let platforms: [String]
    let sha256: String
    let schema: Int
    let kind: String
    let packageSha256: String
    let packagePath: String
}

struct DownloadedTheme: Decodable, Sendable {
    struct Layer: Decodable, Sendable {
        enum Kind: String, Decodable, Sendable {
            case rect, ellipse, arc, pulse, text, value, tires, nos, navigation
        }

        enum Key: String, Decodable, Sendable {
            case speed, speedUnit, power, duration, distance, battery
            case maxSpeed, averageSpeed, range, voltage, heading
        }

        enum Alignment: String, Decodable, Sendable {
            case left, center, right
        }

        private enum CodingKeys: String, CodingKey {
            case kind, rect, color, key, size, opacity, stroke, start, sweep, period, align, text
        }

        let kind: Kind
        let frame: CGRect
        let color: Int
        let key: Key?
        let size: Double
        let opacity: Double
        let stroke: Double
        let start: Double
        let sweep: Double
        let period: Double
        let align: Alignment
        let text: String?

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            kind = try fields.decode(Kind.self, forKey: .kind)
            let rect = try fields.decode([Double].self, forKey: .rect)
            guard rect.count == 4, rect.allSatisfy(\.isFinite),
                  rect[0] >= 0, rect[1] >= 0, rect[2] > 0, rect[3] > 0,
                  rect[0] + rect[2] <= 848, rect[1] + rect[3] <= 480 else {
                throw ThemeStoreError.invalid
            }
            frame = CGRect(x: rect[0], y: rect[1], width: rect[2], height: rect[3])
            color = try DownloadedTheme.color(fields.decode(String.self, forKey: .color))
            key = try Self.optional(Key.self, .key, fields)
            size = try Self.optional(Double.self, .size, fields) ?? 20
            opacity = try Self.optional(Double.self, .opacity, fields) ?? 1
            stroke = try Self.optional(Double.self, .stroke, fields) ?? 4
            start = try Self.optional(Double.self, .start, fields) ?? 135
            sweep = try Self.optional(Double.self, .sweep, fields) ?? 270
            period = try Self.optional(Double.self, .period, fields) ?? 1.6
            align = try Self.optional(Alignment.self, .align, fields) ?? .center
            text = try Self.optional(String.self, .text, fields)
            guard (8...160).contains(size), (0...1).contains(opacity), (1...32).contains(stroke),
                  (-360...360).contains(start), (1...360).contains(sweep), (0.75...8).contains(period),
                  (text?.unicodeScalars.count ?? 0) <= 80,
                  kind != .text || text != nil,
                  kind != .value || key != nil,
                  kind != .arc || key == nil || key == .speed || key == .battery,
                  kind == .value || kind == .arc || key == nil else {
                throw ThemeStoreError.invalid
            }
        }

        private static func optional<T: Decodable>(_ type: T.Type, _ key: CodingKeys,
                                                     _ fields: KeyedDecodingContainer<CodingKeys>) throws -> T? {
            try fields.contains(key) ? fields.decode(type, forKey: key) : nil
        }
    }

    struct Attribution: Decodable, Sendable {
        let author: String
        let authorUrl: String
        let sourceUrl: String
        let modified: String

        var isValid: Bool {
            guard (1...120).contains(author.unicodeScalars.count),
                  !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  author.rangeOfCharacter(from: .controlCharacters) == nil,
                  modified.utf8.count == 10,
                  modified.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#, options: .regularExpression) != nil else { return false }
            let parts = modified.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, parts[0] >= 1 else { return false }
            let calendar = Calendar(identifier: .gregorian)
            let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
            guard let date = calendar.date(from: components) else { return false }
            let normalized = calendar.dateComponents([.year, .month, .day], from: date)
            return normalized.year == components.year && normalized.month == components.month
                && normalized.day == components.day
                && [authorUrl, sourceUrl].allSatisfy(Self.isGitHubURL)
        }

        private static func isGitHubURL(_ raw: String) -> Bool {
            let disallowed = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
            guard (1...300).contains(raw.unicodeScalars.count),
                  raw.rangeOfCharacter(from: disallowed) == nil,
                  let parts = URLComponents(string: raw), parts.scheme == "https", parts.host?.lowercased() == "github.com",
                  parts.port == nil, parts.user == nil, parts.password == nil, parts.url != nil else { return false }
            return true
        }
    }

    let schema: Int
    let id: String
    let title: String
    let subtitle: String
    let backgroundColor: Int
    let layers: [Layer]
    let vector: DownloadedVectorTheme?
    let attribution: Attribution?

    private enum CodingKeys: String, CodingKey { case schema, id, title, subtitle, background, layers, attribution, domBoot }

    var hasNavigation: Bool { vector?.navigation ?? layers.contains { $0.kind == .navigation } }
    var isAnimated: Bool {
        vector?.isAnimated == true || vector?.usesFullMap(id: id) == true
            || (vector != nil && (id == "studio4580012345" || id == "papaya720" || id == "dom")) || layers.contains { $0.kind == .pulse }
    }

    #if canImport(DashXThemeRuntime)
    init(hot: InstalledHotTheme) {
        schema = 0
        id = hot.installId
        title = hot.manifest.name
        subtitle = hot.manifest.subtitle
        backgroundColor = 0
        layers = []
        vector = nil
        attribution = nil
    }
    #endif

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        schema = try fields.decode(Int.self, forKey: .schema)
        id = try fields.decode(String.self, forKey: .id)
        title = try fields.decode(String.self, forKey: .title)
        subtitle = try fields.decode(String.self, forKey: .subtitle)
        guard Self.validMetadata(id: id, title: title, subtitle: subtitle) else { throw ThemeStoreError.invalid }
        switch schema {
        case 1:
            guard !fields.contains(.domBoot) else { throw ThemeStoreError.invalid }
            attribution = try fields.decodeIfPresent(Attribution.self, forKey: .attribution)
            backgroundColor = try Self.color(fields.decode(String.self, forKey: .background))
            var rawLayers = try fields.nestedUnkeyedContainer(forKey: .layers)
            guard let count = rawLayers.count, (1...64).contains(count) else { throw ThemeStoreError.invalid }
            var layers: [Layer] = []
            while !rawLayers.isAtEnd { layers.append(try rawLayers.decode(Layer.self)) }
            guard layers.contains(where: { $0.kind == .value && $0.key == .speed }) else {
                throw ThemeStoreError.invalid
            }
            self.layers = layers
            vector = nil
        case 2, 3:
            attribution = try fields.decode(Attribution.self, forKey: .attribution)
            backgroundColor = 0
            layers = []
            vector = try DownloadedVectorTheme(from: decoder)
        default:
            throw ThemeStoreError.invalid
        }
        guard attribution?.isValid != false else { throw ThemeStoreError.invalid }
    }

    static func decode(_ bytes: Data) throws -> Self {
        try JSONDecoder().decode(Self.self, from: bytes)
    }

    static func validMetadata(id: String, title: String, subtitle: String) -> Bool {
        let chars = id.utf8
        return (1...48).contains(chars.count) && chars.first.map { (97...122).contains($0) } == true
            && chars.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
            && (1...40).contains(title.unicodeScalars.count) && subtitle.unicodeScalars.count <= 100
    }

    static func isHex(_ bytes: some Collection<UInt8>, caseSensitive: Bool) -> Bool {
        bytes.allSatisfy { (48...57).contains($0) || (97...102).contains($0) || (!caseSensitive && (65...70).contains($0)) }
    }

    private static func color(_ rgb: String) throws -> Int {
        let bytes = rgb.utf8
        guard bytes.count == 7, bytes.first == 35, isHex(bytes.dropFirst(), caseSensitive: false),
              let value = Int(rgb.dropFirst(), radix: 16) else { throw ThemeStoreError.invalid }
        return value
    }
}

enum ThemeStoreError: LocalizedError {
    case invalid, response, tooLarge

    var errorDescription: String? {
        switch self {
        case .invalid: return "主题包格式或校验不符。"
        case .response: return "主题服务器未返回有效文件。"
        case .tooLarge: return "主题文件超过大小限制。"
        }
    }
}

@MainActor
final class DownloadedThemeStore: ObservableObject {
    struct Installed: Identifiable, Sendable {
        let bundle: DownloadedTheme
        let sha256: String
        #if canImport(DashXThemeRuntime)
        var hot: HotThemeSelection? = nil
        #endif
        var id: String { bundle.id }
    }

    private struct Catalog: Decodable {
        let schema: Int
        let themes: [DownloadedThemeEntry]
    }

    private static let catalogDirectory = URL(string: "https://raw.githubusercontent.com/huajiaoshu520/NinebotDashX/refs/heads/main/theme-store/hot/")!
    private static let catalogSchema = 1
    private nonisolated static let maxPackageBytes = 3 * 1024 * 1024
    private nonisolated static let maxIndexBytes = 64 * 1024
    private nonisolated static let maxVectorBytes = 2 * 1024 * 1024
    private static let digestLength = 64
    private let directory: URL
    private let seedDirectory: URL?
    private let seedEntries: [DownloadedThemeEntry]
    @Published private(set) var entries: [DownloadedThemeEntry] = []
    @Published private(set) var installed: [String: Installed] = [:]
    @Published private(set) var isRefreshing = false
    @Published private(set) var installingID: String?
    @Published private(set) var status: String?

    private var vectorUpdates: [DownloadedThemeEntry] {
        entries.filter { entry in
            installed[entry.id].map { $0.sha256 != entry.sha256 } ?? false
        }
    }

    struct AvailableUpdate: Identifiable {
        let id: String
        let title: String
    }

    var availableUpdates: [AvailableUpdate] {
        var result = vectorUpdates.map { AvailableUpdate(id: $0.id, title: $0.title) }
        #if canImport(DashXThemeRuntime)
        result += hotUpdates.map { AvailableUpdate(id: $0.key, title: $0.value.name) }
        #endif
        return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    #if canImport(DashXThemeRuntime)
    let hotStore = HotThemeStore()
    let hotClient = ThemeRegistryClient(accelerator: GitAccelerator(config: GitAccelerationConfig(
        registryRepo: "huajiaoshu520/NinebotDashX",
        registryBranch: "main"
    )))
    @Published private(set) var hotCatalog: [ThemeRegistryEntry] = []
    @Published private(set) var hotUpdates: [String: ThemeRegistryEntry] = [:]
    @Published private(set) var hotStatus: String?
    @Published private(set) var hotBusy = false
    @Published private(set) var hotDownload: HotDownload?
    @Published private(set) var hotDownloadMessage: String?
    private var hotDownloadTask: Task<DownloadedHotThemeFiles, Error>?
    private var hotUpdateChecked = false

    struct HotDownload {
        enum Phase { case downloading, cancelling, installing }

        let id: String
        let title: String
        let total: Int
        var completed = 0
        var phase = Phase.downloading
    }
    #endif

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("DownloadedDashboardThemes", isDirectory: true),
         seedDirectory: URL? = Bundle.main.resourceURL?.appendingPathComponent("ThemeSeed", isDirectory: true)) {
        self.directory = directory
        self.seedDirectory = seedDirectory
        seedEntries = seedDirectory.flatMap { try? Self.read($0.appendingPathComponent("index.json")) }
            .flatMap { try? Self.decodeCatalog($0) } ?? []
        let cached = (try? Self.read(Self.cachedCatalog(directory))).flatMap { try? Self.decodeCatalog($0) } ?? []
        entries = includingSeed(cached)

        let objects = directory.appendingPathComponent("installed", isDirectory: true)
        let urls = (try? FileManager.default.contentsOfDirectory(at: objects,
                    includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        var installed: [String: Installed] = [:]
        for url in urls where url.pathExtension == "json" {
            guard let archive = try? Self.read(url, maximum: Self.maxVectorBytes + Self.digestLength),
                  archive.count > Self.digestLength else { continue }
            let data = Data(archive.dropFirst(Self.digestLength))
            let digest = Self.digest(data)
            guard archive.prefix(Self.digestLength).elementsEqual(digest.utf8),
                  let bundle = try? DownloadedTheme.decode(data), data.count <= Self.maxObjectBytes(bundle.schema),
                  url.deletingPathExtension().lastPathComponent == bundle.id else { continue }
            installed[bundle.id] = Installed(bundle: bundle, sha256: digest)
        }
        self.installed = installed
        #if canImport(DashXThemeRuntime)
        for item in hotStore.installedThemes() { self.addHot(item) }
        #endif
    }

    func refresh() async {
        guard !isRefreshing, installingID == nil else { return }
        status = nil
        do {
            try await refreshCatalog()
        } catch {
            if !Task.isCancelled { status = "主题目录更新失败，可重试或使用现有主题。" }
        }
    }

    @discardableResult
    func install(_ entry: DownloadedThemeEntry) async -> Bool {
        #if canImport(DashXThemeRuntime)
        guard !hotBusy else { return false }
        #endif
        guard installingID == nil else { return false }
        installingID = entry.id
        status = nil
        defer { installingID = nil }

        do {
            try await installArchive(entry)
            return true
        } catch {
            if !Task.isCancelled { status = "无法下载「\(entry.title)」，请重试。" }
            return false
        }
    }

    func update(_ id: String) async -> Bool {
        #if canImport(DashXThemeRuntime)
        if installed[id]?.hot != nil { return await updateHot(id) }
        guard !hotBusy else { return false }
        #endif
        guard installingID == nil, !isRefreshing, let current = installed[id] else { return false }
        installingID = id
        status = nil
        defer { installingID = nil }

        do {
            do {
                try await refreshCatalog()
            } catch {
                guard !Task.isCancelled, let entry = entries.first(where: { $0.id == id }),
                      entry.sha256 != current.sha256, seedPackage(for: entry) != nil else { throw error }
            }
            guard let entry = entries.first(where: { $0.id == id }) else {
                status = "「\(current.bundle.title)」已从主题目录下架。"
                return false
            }
            guard current.sha256 != entry.sha256 else {
                status = "「\(current.bundle.title)」已是最新版。"
                return false
            }
            try await installArchive(entry)
            status = "已更新「\(entry.title)」。"
            return true
        } catch {
            if !Task.isCancelled { status = "无法更新「\(current.bundle.title)」，请重试。" }
            return false
        }
    }

    func delete(_ id: String) -> Bool {
        guard installingID == nil, let current = installed[id] else { return false }
        #if canImport(DashXThemeRuntime)
        guard !hotBusy else { return false }
        if current.hot != nil {
            hotStore.uninstall(installId: id)
            installed.removeValue(forKey: id)
            hotUpdates.removeValue(forKey: id)
            hotStatus = "已删除「\(current.bundle.title)」。"
            return true
        }
        #endif
        do {
            try FileManager.default.removeItem(at: archiveURL(for: id))
        } catch CocoaError.fileNoSuchFile {
            // The archive is already gone. Clear the in-memory install too.
        } catch {
            status = "无法删除「\(current.bundle.title)」，请重试。"
            return false
        }
        installed.removeValue(forKey: id)
        status = "已删除「\(current.bundle.title)」。"
        return true
    }

    #if canImport(DashXThemeRuntime)
    func refreshHotCatalog() async {
        do {
            let result = try await hotClient.fetchRegistryIndex(forceRefresh: true)
            hotCatalog = result.index.themes.filter(Self.canLoadHotTheme)
        } catch {
            if !Task.isCancelled { hotStatus = "热加载目录暂时无法刷新。" }
        }
    }

    func refreshMarket() async {
        await refresh()
        await refreshHotCatalog()
        await checkHotUpdates(force: true)
    }

    func checkMarketUpdatesAtLaunch() async {
        guard !hotUpdateChecked else { return }
        if !installed.isEmpty { await refresh() }
        await checkHotUpdates()
    }

    private func checkHotUpdates(force: Bool = false) async {
        guard force || !hotUpdateChecked else { return }
        hotUpdateChecked = true
        let updates = await hotClient.checkInstalledThemeUpdates(installed: hotStore.installedThemes())
        if Task.isCancelled { hotUpdateChecked = false; return }
        hotUpdates = updates.filter { installed[$0.key]?.hot != nil && Self.canLoadHotTheme($0.value) }
    }

    private static func canLoadHotTheme(_ entry: ThemeRegistryEntry) -> Bool {
        ThemeRegistryClient.supportsThemeRuntime(minAppVersion: entry.minAppVersion, id: entry.id, version: entry.version,
                                                sourceSHA256: entry.files.first { $0.path == entry.entryFile }?.sha256)
    }

    func importHotFile(_ url: URL, subpath: String? = nil) async -> HotImportResult {
        guard !hotBusy, installingID == nil else { return .none }
        hotBusy = true
        hotStatus = nil
        defer { hotBusy = false }
        do {
            let storage = hotStore
            let result = try await Task.detached(priority: .userInitiated) { () throws -> HotImportWork in
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Self.read(url, maximum: HotThemeQuota.maxZipBytes)
                let files = try SafeZipExtractor.extractFiles(from: data)
                if subpath == nil, let package = try Self.convertedTheme(files, archiveBytes: data.count) {
                    return .converted(package)
                }
                var selected = subpath
                if selected == nil, let choices = HotThemePackageParser.parseMonorepoIndex(from: files) {
                    if choices.count > 1 { return HotImportWork.choices(choices) }
                    selected = choices.first
                }
                return try .installed(storage.installFromFileMap(files, sourceKind: .zip,
                                                                 ownerSlug: "local", subpath: selected))
            }.value
            return try acceptHot(result)
        } catch {
            hotStatus = error.localizedDescription
            return .none
        }
    }

    func importHotURL(_ text: String, subpath: String? = nil) async -> HotImportResult {
        guard !hotBusy, installingID == nil else { return .none }
        hotBusy = true
        hotStatus = nil
        defer { hotBusy = false }
        do {
            switch try await hotClient.importFromURL(text, selectedSubpath: subpath) {
            case .monorepoSelection(_, _, let choices): return .choices(choices)
            case .package(let files):
                if let package = try await Task.detached(priority: .userInitiated, operation: {
                    try Self.convertedTheme(files.files, archiveBytes: files.archiveByteCount)
                }).value {
                    return try acceptHot(.converted(package))
                }
                return try acceptHot(.installed(await installHotFiles(files)))
            }
        } catch {
            hotStatus = error.localizedDescription
            return .none
        }
    }

    func installHot(_ entry: ThemeRegistryEntry) async -> String? {
        guard !hotBusy, installingID == nil else { return nil }
        hotBusy = true
        installingID = entry.installId
        hotStatus = nil
        hotDownloadMessage = nil
        defer {
            installingID = nil
            hotBusy = false
        }
        do {
            let item = try await downloadAndInstallHot(entry)
            _ = try acceptHot(.installed(item))
            return item.installId
        } catch is CancellationError {
            hotDownloadMessage = "已取消「\(entry.name)」的下载。"
            return nil
        } catch {
            hotDownloadMessage = "「\(entry.name)」下载或安装失败。\(error.localizedDescription)"
            return nil
        }
    }

    func cancelHotDownload() {
        guard let task = hotDownloadTask, hotDownload?.phase == .downloading else { return }
        hotDownload?.phase = .cancelling
        task.cancel()
    }

    func dismissHotDownloadMessage() {
        hotDownloadMessage = nil
    }

    func installAvailableUpdates() async -> [String] {
        guard !hotBusy, installingID == nil else { return [] }
        hotBusy = true
        hotDownloadMessage = nil
        defer { hotBusy = false }
        var updated: [String] = []
        let converted = vectorUpdates
        let upstream = hotUpdates.values.sorted { $0.installId < $1.installId }
        for entry in converted where !Task.isCancelled {
            if (try? await installArchive(entry)) != nil { updated.append(entry.id) }
        }
        for entry in upstream where !Task.isCancelled {
            do {
                let item = try await downloadAndInstallHot(entry)
                _ = try? acceptHot(.installed(item))
                updated.append(item.installId)
            } catch is CancellationError {
                hotDownloadMessage = "已取消更新。已完成 \(updated.count) 款。"
                return updated
            } catch {
                continue
            }
        }
        let failed = converted.count + upstream.count - updated.count
        hotStatus = failed == 0 ? "已更新 \(updated.count) 款主题。" : "已更新 \(updated.count) 款，\(failed) 款仍待更新。"
        return updated
    }

    private func downloadAndInstallHot(_ entry: ThemeRegistryEntry) async throws -> InstalledHotTheme {
        hotDownload = HotDownload(id: entry.installId, title: entry.name, total: max(1, entry.files.count))
        let client = hotClient
        let task = Task {
            try await client.downloadTheme(from: entry, onProgress: { [weak self] completed, _ in
                await self?.reportHotDownloadProgress(completed)
            })
        }
        hotDownloadTask = task
        defer {
            hotDownloadTask = nil
            hotDownload = nil
        }
        let files = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
        try Task.checkCancellation()
        guard !task.isCancelled else { throw CancellationError() }
        hotDownload?.phase = .installing
        return try await installHotFiles(files)
    }

    private func reportHotDownloadProgress(_ completed: Int) {
        guard let state = hotDownload, state.phase == .downloading, completed > state.completed else { return }
        hotDownload?.completed = completed
    }

    private func installHotFiles(_ files: DownloadedHotThemeFiles) async throws -> InstalledHotTheme {
        let storage = hotStore
        return try await Task.detached(priority: .userInitiated) {
            try storage.installFromFileMap(files.files, sourceKind: files.sourceKind, sourceURL: files.sourceURL,
                                           ownerSlug: files.ownerSlug, subpath: files.subpath,
                                           originSubpath: files.originSubpath, sourceRef: files.sourceRef,
                                           commitSha: files.commitSha, overrideInstallId: files.overrideInstallId)
        }.value
    }

    private func acceptHot(_ result: HotImportWork) throws -> HotImportResult {
        switch result {
        case .choices(let choices): return .choices(choices)
        case .converted(let package):
            try saveConverted(package)
            hotStatus = "已安装「\(package.bundle.title)」。"
            return .installed(package.bundle.id)
        case .installed(let item):
            addHot(item)
            hotUpdates.removeValue(forKey: item.installId)
            hotStatus = "已安装「\(item.manifest.name)」。"
            return .installed(item.installId)
        }
    }

    private func addHot(_ item: InstalledHotTheme) {
        var entry = Installed(bundle: DownloadedTheme(hot: item), sha256: item.sourceSha256)
        entry.hot = HotThemeSelection(installed: item, store: hotStore)
        installed[item.installId] = entry
    }

    private func updateHot(_ id: String) async -> Bool {
        guard !hotBusy, let item = installed[id]?.hot?.installed else { return false }
        if hotUpdates[id] == nil { await checkHotUpdates(force: true) }
        if let entry = hotUpdates[id] { return await installHot(entry) != nil }
        hotStatus = item.sourceKind == .zip || item.sourceKind == .directory
            ? "请导入新版离线主题包。" : "暂未找到「\(item.manifest.name)」的更新。"
        return false
    }

    enum HotImportResult {
        case installed(String), choices([String]), none
    }

    private enum HotImportWork: Sendable {
        case installed(InstalledHotTheme), converted(ConvertedThemePackage), choices([String])
    }
    #endif

    private func archiveURL(for id: String) -> URL {
        directory.appendingPathComponent("installed", isDirectory: true).appendingPathComponent("\(id).json")
    }

    private func refreshCatalog() async throws {
        isRefreshing = true
        defer { isRefreshing = false }
        let url = Self.catalogDirectory.appendingPathComponent("index.json")
            .appending(queryItems: [URLQueryItem(name: "refresh", value: UUID().uuidString)])
        let data = try await Self.fetch(url, maximum: Self.maxIndexBytes)
        let updated = try Self.decodeCatalog(data)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: Self.cachedCatalog(directory), options: .atomic)
        entries = includingSeed(updated)
    }

    private func includingSeed(_ online: [DownloadedThemeEntry]) -> [DownloadedThemeEntry] {
        let onlineIDs = Set(online.map(\.id))
        return online + seedEntries.filter { !onlineIDs.contains($0.id) }
    }

    private func seedPackage(for entry: DownloadedThemeEntry) -> URL? {
        guard seedEntries.contains(where: {
            $0.id == entry.id && $0.packageSha256 == entry.packageSha256
        }) else { return nil }
        return seedDirectory?.appendingPathComponent(entry.packagePath)
    }

    private static func cachedCatalog(_ directory: URL) -> URL {
        directory.appendingPathComponent("index-hot.json")
    }

    private nonisolated static func maxObjectBytes(_ schema: Int) -> Int {
        schema >= 2 ? maxVectorBytes : maxIndexBytes
    }

    private func installArchive(_ entry: DownloadedThemeEntry) async throws {
        #if canImport(DashXThemeRuntime)
        let bytes: Data
        if let local = seedPackage(for: entry) {
            bytes = try Self.read(local, maximum: Self.maxPackageBytes)
        } else {
            let url = Self.catalogDirectory.appendingPathComponent(entry.packagePath)
            bytes = try await Self.fetch(url, maximum: Self.maxPackageBytes)
        }
        let package = try await Task.detached(priority: .userInitiated) {
            guard Self.digest(bytes) == entry.packageSha256 else { throw ThemeStoreError.invalid }
            let files = try SafeZipExtractor.extractFiles(from: bytes, maxArchiveBytes: Self.maxPackageBytes,
                                                          maxTotalExtractedBytes: Self.maxVectorBytes + Self.maxIndexBytes,
                                                          maxFileCount: 2)
            guard let converted = try Self.convertedTheme(files, archiveBytes: bytes.count),
                  converted.sha256 == entry.sha256, converted.bundle.schema == entry.schema,
                  converted.bundle.id == entry.id, converted.bundle.title == entry.title,
                  converted.bundle.subtitle == entry.subtitle else { throw ThemeStoreError.invalid }
            return converted
        }.value
        try saveConverted(package)
        #else
        throw ThemeStoreError.invalid
        #endif
    }

    #if canImport(DashXThemeRuntime)
    private struct ConvertedThemeManifest: Decodable {
        let schemaVersion: Int
        let kind: String
        let id: String
        let title: String
        let subtitle: String
        let vectorSchema: Int
        let sha256: String
    }

    private struct ConvertedThemePackage: Sendable {
        let original: Data
        let bundle: DownloadedTheme
        let sha256: String
    }

    private nonisolated static func convertedTheme(_ files: [String: Data], archiveBytes: Int?) throws -> ConvertedThemePackage? {
        guard let manifestData = files["theme.json"], manifestData.count <= maxIndexBytes,
              let header = try? JSONSerialization.jsonObject(with: manifestData) as? [String: Any],
              header["kind"] as? String == "dashx-vector" else { return nil }
        guard files.count == 2, let archiveBytes, archiveBytes <= maxPackageBytes,
              let original = files["drawing.json"],
              let manifest = try? JSONDecoder().decode(ConvertedThemeManifest.self, from: manifestData),
              manifest.schemaVersion == 1, (1...3).contains(manifest.vectorSchema),
              original.count <= maxObjectBytes(manifest.vectorSchema), isDigest(manifest.sha256),
              digest(original) == manifest.sha256 else { throw ThemeStoreError.invalid }
        let bundle = try DownloadedTheme.decode(original)
        guard bundle.schema == manifest.vectorSchema, bundle.id == manifest.id,
              bundle.title == manifest.title, bundle.subtitle == manifest.subtitle else { throw ThemeStoreError.invalid }
        return ConvertedThemePackage(original: original, bundle: bundle, sha256: manifest.sha256)
    }

    private func saveConverted(_ package: ConvertedThemePackage) throws {
        let bundle = package.bundle
        let url = archiveURL(for: bundle.id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data(package.sha256.utf8)
        data.append(package.original)
        try data.write(to: url, options: .atomic)
        installed[bundle.id] = Installed(bundle: bundle, sha256: package.sha256)
    }
    #endif

    private static func decodeCatalog(_ bytes: Data) throws -> [DownloadedThemeEntry] {
        let catalog = try JSONDecoder().decode(Catalog.self, from: bytes)
        var platformIDs = Set<String>()
        guard catalog.schema == catalogSchema, catalog.themes.count <= 256,
              catalog.themes.allSatisfy({ entry in
                  DownloadedTheme.validMetadata(id: entry.id, title: entry.title, subtitle: entry.subtitle)
                      && entry.kind == "dashx-vector" && (1...3).contains(entry.schema)
                      && isDigest(entry.sha256) && isDigest(entry.packageSha256)
                      && entry.packagePath == "objects/\(entry.packageSha256).ndtheme"
                      && !entry.platforms.isEmpty && Set(entry.platforms).count == entry.platforms.count
                      && entry.platforms.allSatisfy { $0 == "ios" || $0 == "android" }
                      && entry.platforms.allSatisfy { platform in
                          platformIDs.insert("\(platform)/\(entry.id)").inserted
                      }
              }) else { throw ThemeStoreError.invalid }
        return catalog.themes.filter { $0.platforms.contains("ios") }
    }

    private nonisolated static func isDigest(_ text: String) -> Bool {
        text.utf8.count == 64 && DownloadedTheme.isHex(text.utf8, caseSensitive: true)
    }

    private nonisolated static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func read(_ url: URL, maximum: Int = maxIndexBytes) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: maximum + 1), data.count <= maximum else {
            throw ThemeStoreError.tooLarge
        }
        return data
    }

    private nonisolated static func fetch(_ url: URL, maximum: Int) async throws -> Data {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url == url else { throw ThemeStoreError.response }
        guard http.statusCode == 200, http.expectedContentLength <= maximum else { throw ThemeStoreError.response }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maximum else { throw ThemeStoreError.tooLarge }
            data.append(byte)
        }
        return data
    }
}
