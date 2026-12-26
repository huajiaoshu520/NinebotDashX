package app.ninebot.dash

import android.content.Context
import app.ninebot.dash.hotruntime.core.hottheme.DownloadedHotThemeFiles
import app.ninebot.dash.hotruntime.core.hottheme.GitAccelerationConfig
import app.ninebot.dash.hotruntime.core.hottheme.GitAccelerator
import app.ninebot.dash.hotruntime.core.hottheme.GitImportResult
import app.ninebot.dash.hotruntime.core.hottheme.GitRepoLocator
import app.ninebot.dash.hotruntime.core.hottheme.HotThemeNaming
import app.ninebot.dash.hotruntime.core.hottheme.HotThemePackageException
import app.ninebot.dash.hotruntime.core.hottheme.HotThemePackageParser
import app.ninebot.dash.hotruntime.core.hottheme.HotThemeSourceKind
import app.ninebot.dash.hotruntime.core.hottheme.InstalledHotTheme
import app.ninebot.dash.hotruntime.core.hottheme.ThemeRegistryClient
import app.ninebot.dash.hotruntime.core.hottheme.ThemeRegistryEntry
import app.ninebot.dash.hotruntime.renderer.hottheme.AndroidHotThemeStore
import java.io.File
import java.io.IOException

internal class HotThemeLibrary(private val context: Context) {
    val store = AndroidHotThemeStore(context)
    private val registry = ThemeRegistryClient(
        accelerator = GitAccelerator(GitAccelerationConfig(
            registryRepo = "huajiaoshu520/NinebotDashX",
            registryBranch = "main"
        )),
        cacheDirectory = File(context.cacheDir, "dash-theme-registry")
    )
    private val updates = LinkedHashMap<String, ThemeRegistryEntry>()

    fun installOffline(files: Map<String, ByteArray>, subpath: String?): InstalledHotTheme {
        val choices = HotThemePackageParser.parseMonorepoIndex(files)
        if (subpath == null && choices != null && choices.size > 1) {
            throw HotThemePackageException("请选择要导入的主题", choices)
        }
        val selected = subpath ?: choices?.singleOrNull()?.takeUnless { "theme.json" in files }
        return store.installFromFileMap(files, HotThemeSourceKind.ZIP, subpath = selected)
    }

    fun downloadLink(link: String, subpath: String?): DownloadedHotThemeFiles = when (val result = registry.importFromUrl(link, subpath)) {
        is GitImportResult.Package -> result.downloaded
        is GitImportResult.MonorepoSelection -> throw HotThemePackageException("请选择要导入的主题", result.subpaths)
    }

    fun installLink(files: DownloadedHotThemeFiles): InstalledHotTheme = install(files)

    fun cachedCatalog(): List<ThemeRegistryEntry> = registry.loadCachedIndex()?.themes.orEmpty().filter(::validEntry)

    fun refreshCatalog(): List<ThemeRegistryEntry> {
        val result = registry.fetchRegistryIndex()
        val catalog = result.index.themes.filter(::validEntry)
        checkUpdates(useCachedRegistry = true)
        return catalog
    }

    fun installRegistry(entry: ThemeRegistryEntry): InstalledHotTheme {
        if (!validEntry(entry)) throw IOException("主题目录条目无效")
        return install(registry.downloadTheme(entry))
    }

    private fun validEntry(entry: ThemeRegistryEntry): Boolean =
        HotThemeNaming.isValidShortThemeId(entry.id) &&
            !HotThemeNaming.isReservedBuiltinId(entry.id) &&
            installIdPattern.matches(entry.installId) && entry.installId.substringAfterLast('.') == entry.id &&
            isRuntimeCompatible(entry)

    private fun isRuntimeCompatible(entry: ThemeRegistryEntry): Boolean {
        if (ThemeRegistryClient.isAppVersionCompatible(entry.minAppVersion, RUNTIME_VERSION)) return true
        // The released 1.1.0 script has passed on this runtime despite its upstream 1.7.1 requirement.
        return entry.minAppVersion?.trim() == "1.7.1" && entry.id == "sixstars_alive" && entry.version == "1.1.0" &&
            entry.entryFile == "SixStarsAliveTheme.swift" &&
            entry.files.singleOrNull { it.path == entry.entryFile }?.sha256 == SIX_STARS_ALIVE_1_1_SOURCE_SHA256
    }

    private fun install(files: DownloadedHotThemeFiles, replacing: String? = null): InstalledHotTheme {
        val selected = files.subpath.ifBlank {
            HotThemePackageParser.parseMonorepoIndex(files.files)?.singleOrNull()
                ?.takeUnless { "theme.json" in files.files }.orEmpty()
        }
        val parsed = HotThemePackageParser.parse(files.files, selected)
        val installId = replacing ?: files.overrideInstallId
        if (installId != null && installId.substringAfterLast('.') != parsed.manifest.id) {
            throw IOException("主题包与安装记录不匹配")
        }
        val installed = store.installParsedPackage(
            parsed = parsed,
            sourceKind = files.sourceKind,
            sourceUrl = files.sourceUrl,
            ownerSlug = files.ownerSlug,
            subpath = files.originSubpath.ifBlank { selected },
            sourceRef = files.sourceRef,
            commitSha = files.commitSha,
            overrideInstallId = installId
        )
        synchronized(updates) { updates.remove(installed.installId) }
        return installed
    }

    fun checkUpdates(useCachedRegistry: Boolean = false) {
        val available = registry.checkInstalledThemeUpdates(store.installedThemes(), useCachedRegistry = useCachedRegistry)
            .filterValues(::validEntry)
        synchronized(updates) {
            updates.clear()
            updates.putAll(available)
        }
    }

    fun hasUpdate(id: String): Boolean = synchronized(updates) { updates.containsKey(id) }

    fun update(id: String): InstalledHotTheme? {
        val entry = synchronized(updates) { updates[id] } ?: return null
        val current = store.installedTheme(id) ?: return null
        val downloaded = if (current.sourceKind == HotThemeSourceKind.REGISTRY || entry.files.isNotEmpty() || entry.commitSha.isNotEmpty()) {
            registry.downloadTheme(entry)
        } else {
            val link = current.sourceUrl ?: throw IOException("主题没有更新地址")
            val source = GitRepoLocator.parse(link).copy(ref = entry.ref).withSubpath(entry.subpath)
            (registry.importFromSource(source) as? GitImportResult.Package)?.downloaded
                ?: throw IOException("主题仓库结构已变更，请重新选择")
        }
        return install(downloaded, id)
    }

    companion object {
        private const val RUNTIME_VERSION = "1.7.0"
        private const val SIX_STARS_ALIVE_1_1_SOURCE_SHA256 =
            "3987e204b567bbd451855ac6e9bd3f0254aebaa8b83bcea8968976f802883086"
        private val installIdPattern = Regex("hot\\.[a-z0-9_-]{1,24}\\.[a-z][a-z0-9_]{1,31}")
    }
}
