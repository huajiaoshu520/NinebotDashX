// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// Modified for NinebotDashX on 2026-12-10.
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package app.ninebot.dash.hotruntime.renderer.hottheme

import android.content.Context
import app.ninebot.dash.hotruntime.core.hottheme.*
import app.ninebot.dash.hotruntime.core.telemetry.DashboardTheme
import app.ninebot.dash.hotruntime.core.telemetry.TelemetrySnapshot
import app.ninebot.dash.hotruntime.renderer.*
import app.ninebot.dash.hotruntime.renderer.generated.PowerFXState
import app.ninebot.dash.hotruntime.renderer.generated.ReactiveThemeState
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.UUID

/**
 * Thread-safe sandbox storage and in-memory [FluxModuleInstance] cache for Android hot-loaded themes.
 */
class AndroidHotThemeStore(private val baseDir: File) {
    constructor(context: Context) : this(File(context.applicationContext.filesDir, "hot_themes"))

    private val lock = Any()
    private val indexFile = File(baseDir, "installed_index.json")
    private val installedMap = LinkedHashMap<String, InstalledHotTheme>()
    private val runtimeInstances = HashMap<String, FluxModuleInstance>()
    private val lastErrors = HashMap<String, String>()
    private val assetFileCache = HashMap<String, Map<String, File>>()

    var onChange: ((String) -> Unit)? = null

    init {
        baseDir.mkdirs()
        loadIndexFromDisk()
    }

    fun installedThemes(): List<InstalledHotTheme> = synchronized(lock) {
        installedMap.values.toList()
    }

    fun installedTheme(installId: String): InstalledHotTheme? = synchronized(lock) {
        installedMap[installId]
    }

    fun isInstalled(installId: String): Boolean = synchronized(lock) {
        installedMap.containsKey(installId)
    }

    fun descriptorFor(selection: ThemeSelection): AnyThemeDescriptor = when (selection) {
        is ThemeSelection.Builtin -> AnyThemeDescriptor.fromBuiltin(selection.theme)
        is ThemeSelection.Hot -> installedTheme(selection.installId)
            ?.let { AnyThemeDescriptor.fromHot(it) }
            ?: AnyThemeDescriptor.fromBuiltin(DashboardTheme.CYBER_SPORT)
    }

    fun allDescriptors(updateVersions: Map<String, String> = emptyMap()): List<AnyThemeDescriptor> {
        val list = ArrayList<AnyThemeDescriptor>()
        DashboardTheme.entries.forEach { list.add(AnyThemeDescriptor.fromBuiltin(it)) }
        for (item in installedThemes()) {
            val upd = updateVersions[item.installId]
            list.add(AnyThemeDescriptor.fromHot(item, hasUpdate = upd != null, availableUpdateVersion = upd))
        }
        return list
    }

    fun lastRuntimeError(installId: String): String? = synchronized(lock) { lastErrors[installId] }

    fun recordRuntimeError(installId: String, message: String?) {
        synchronized(lock) {
            if (message.isNullOrEmpty()) lastErrors.remove(installId) else lastErrors[installId] = message
        }
    }

    fun previewFile(installId: String): File? = synchronized(lock) {
        if (!installedMap.containsKey(installId)) return@synchronized null
        val dir = themeDir(installId)
        for (ext in listOf("jpg", "jpeg", "png", "webp")) {
            val f = File(dir, "preview.$ext")
            if (f.isFile && f.length() > 0L) return@synchronized f
        }
        null
    }

    fun resolveAssetFile(scopedKey: String): File? {
        val prefix = "__hot__/"
        if (!scopedKey.startsWith(prefix)) return null
        val rest = scopedKey.removePrefix(prefix)
        val slash = rest.indexOf('/')
        if (slash <= 0 || slash >= rest.length - 1) return null
        val installId = rest.substring(0, slash)
        val spriteName = rest.substring(slash + 1)
        if (spriteName.contains("..") || spriteName.contains('/') || spriteName.contains('\\')) return null

        return synchronized(lock) {
            if (!installedMap.containsKey(installId)) return null
            val assets = assetFileCache.getOrPut(installId) {
                File(themeDir(installId), "assets").listFiles().orEmpty()
                    .filter { it.isFile && it.extension.lowercase() in HotThemeQuota.ALLOWED_IMAGE_EXTENSIONS }
                    .associateBy { it.nameWithoutExtension }
            }
            assets[spriteName]
        }
    }

    fun executable(installId: String): FluxModuleInstance? {
        val (record, source) = synchronized(lock) {
            runtimeInstances[installId]?.let { return it }
            val record = installedMap[installId] ?: return null
            val source = runCatching { File(themeDir(installId), "theme.swift").readText(Charsets.UTF_8) }
                .getOrElse {
                    lastErrors[installId] = "无法读取主题源码文件"
                    return null
                }
            record to source
        }
        return try {
            val prog = FluxCompiler.compile(source, record.manifest.entry, record.manifest.nitroEntry)
            val inst = FluxRuntime.instantiate(prog)
            synchronized(lock) {
                if (installedMap[installId] !== record) return runtimeInstances[installId]
                lastErrors.remove(installId)
                runtimeInstances.getOrPut(installId) { inst }
            }
        } catch (t: Throwable) {
            synchronized(lock) {
                if (installedMap[installId] === record) {
                    lastErrors[installId] = t.message ?: t.javaClass.simpleName
                }
                runtimeInstances[installId]
            }
        }
    }

    fun installFromZipData(
        zipData: ByteArray,
        sourceKind: HotThemeSourceKind = HotThemeSourceKind.ZIP,
        sourceUrl: String? = null,
        ownerSlug: String? = null,
        subpath: String? = null,
        sourceRef: String? = null,
        commitSha: String? = null,
        overrideInstallId: String? = null,
        allowReservedIdsForTesting: Boolean = false
    ): InstalledHotTheme {
        val files = SafeZipExtractor.extractFiles(zipData)
        return installFromFileMap(
            files = files,
            sourceKind = sourceKind,
            sourceUrl = sourceUrl,
            ownerSlug = ownerSlug,
            subpath = subpath,
            sourceRef = sourceRef,
            commitSha = commitSha,
            overrideInstallId = overrideInstallId,
            allowReservedIdsForTesting = allowReservedIdsForTesting
        )
    }

    fun installFromFileMap(
        files: Map<String, ByteArray>,
        sourceKind: HotThemeSourceKind,
        sourceUrl: String? = null,
        ownerSlug: String? = null,
        subpath: String? = null,
        originSubpath: String? = null,
        sourceRef: String? = null,
        commitSha: String? = null,
        overrideInstallId: String? = null,
        allowReservedIdsForTesting: Boolean = false
    ): InstalledHotTheme {
        val parsed = HotThemePackageParser.parse(files, subpath, allowReservedIdsForTesting)
        return installParsedPackage(
            parsed = parsed,
            sourceKind = sourceKind,
            sourceUrl = sourceUrl,
            ownerSlug = ownerSlug,
            subpath = originSubpath ?: subpath,
            sourceRef = sourceRef,
            commitSha = commitSha,
            overrideInstallId = overrideInstallId
        )
    }

    @Synchronized fun installParsedPackage(
        parsed: ParsedHotThemePackage,
        sourceKind: HotThemeSourceKind,
        sourceUrl: String? = null,
        ownerSlug: String? = null,
        subpath: String? = null,
        sourceRef: String? = null,
        commitSha: String? = null,
        overrideInstallId: String? = null
    ): InstalledHotTheme {
        val manifest = parsed.manifest
        val installId = overrideInstallId?.takeUnless { it.isEmpty() } ?: HotThemeNaming.makeInstallId(ownerSlug, manifest.id)
        require(validInstallId(installId, manifest.id)) { "无效的主题安装 ID" }

        val program = FluxCompiler.compile(parsed.swiftSource, manifest.entry, manifest.nitroEntry)
        val instance = FluxRuntime.instantiate(program)
        val smokeErr = FluxRuntime.renderTheme(
            instance = instance,
            installId = installId,
            canvas = NoOpDashCanvas(),
            powerFX = PowerFXState(),
            reactiveFX = ReactiveThemeState(),
            snapshot = TelemetrySnapshot(speedKmh = 45.0, vehiclePowerWatts = 1200.0, vehicleBatteryPercent = 80, bleConnected = true)
        )
        if (smokeErr != null) throw smokeErr

        val record = InstalledHotTheme(
            installId = installId,
            manifest = manifest,
            sourceKind = sourceKind,
            sourceUrl = sourceUrl,
            sourceSubpath = subpath,
            sourceRef = sourceRef,
            commitSha = commitSha,
            sourceSha256 = program.sourceSha256,
            installedAtEpochSec = System.currentTimeMillis() / 1000.0,
            packageByteSize = parsed.totalPackageBytes
        )
        val stagingDir = File(baseDir, ".stage_${UUID.randomUUID()}")
        val targetDir = themeDir(installId)
        val backupDir = File(baseDir, ".previous_${UUID.randomUUID()}")
        Files.createDirectory(stagingDir.toPath())
        try {
            File(stagingDir, "theme.json").writeText(MiniJson.stringify(manifest.toJsonMap()), Charsets.UTF_8)
            File(stagingDir, "theme.swift").writeText(parsed.swiftSource, Charsets.UTF_8)
            parsed.previewData?.let { prev ->
                val ext = ImageHeaderInspector.inspect(prev)?.format ?: "jpg"
                File(stagingDir, "preview.$ext").writeBytes(prev)
            }
            if (parsed.assets.isNotEmpty()) {
                val assetsDir = File(stagingDir, "assets").apply { mkdirs() }
                for ((spriteKey, asset) in parsed.assets) {
                    val ext = asset.relativePath.substringAfterLast('.', "png").lowercase()
                    val safeExt = if (ext in HotThemeQuota.ALLOWED_IMAGE_EXTENSIONS) ext else "png"
                    File(assetsDir, "$spriteKey.$safeExt").writeBytes(asset.data)
                }
            }

            synchronized(lock) {
                val updated = LinkedHashMap(installedMap).apply { put(installId, record) }
                val hasPrevious = targetDir.exists()
                if (hasPrevious) moveAtomically(targetDir, backupDir)
                var replaced = false
                try {
                    moveAtomically(stagingDir, targetDir)
                    replaced = true
                    saveIndex(updated.values)
                } catch (error: Exception) {
                    if (replaced) restoreMove(targetDir, stagingDir, error)
                    if (hasPrevious) restoreMove(backupDir, targetDir, error)
                    throw error
                }
                installedMap[installId] = record
                runtimeInstances[installId] = instance
                assetFileCache.remove(installId)
                lastErrors.remove(installId)
            }
            backupDir.deleteRecursively()
        } finally {
            stagingDir.deleteRecursively()
        }
        onChange?.invoke(installId)
        return record
    }

    @Synchronized fun uninstall(installId: String) {
        val backupDir = File(baseDir, ".removed_${UUID.randomUUID()}")
        synchronized(lock) {
            if (!installedMap.containsKey(installId)) return
            val updated = LinkedHashMap(installedMap).apply { remove(installId) }
            val targetDir = themeDir(installId)
            val hadFiles = targetDir.exists()
            if (hadFiles) moveAtomically(targetDir, backupDir)
            try {
                saveIndex(updated.values)
            } catch (error: Exception) {
                if (hadFiles) restoreMove(backupDir, targetDir, error)
                throw error
            }
            installedMap.remove(installId)
            runtimeInstances.remove(installId)
            assetFileCache.remove(installId)
            lastErrors.remove(installId)
        }
        backupDir.deleteRecursively()
        onChange?.invoke(installId)
    }

    private fun themeDir(installId: String): File = File(baseDir, installId)

    private fun validInstallId(installId: String, shortId: String): Boolean =
        installIdPattern.matches(installId) && installId.substringAfterLast('.') == shortId

    @Suppress("UNCHECKED_CAST")
    private fun loadIndexFromDisk() {
        if (!indexFile.isFile) return
        val parsed = runCatching { MiniJson.parse(indexFile.readText(Charsets.UTF_8)) as? List<*> }.getOrNull() ?: return
        synchronized(lock) {
            installedMap.clear()
            for (raw in parsed) {
                val obj = raw as? Map<String, Any?> ?: continue
                val installId = obj["installId"] as? String ?: continue
                val mObj = obj["manifest"] as? Map<String, Any?> ?: continue
                val manifest = runCatching {
                    HotThemePackageParser.parseThemeJson(MiniJson.stringify(mObj).toByteArray(Charsets.UTF_8))
                }.getOrNull() ?: continue
                if (!validInstallId(installId, manifest.id)) continue
                if (!File(themeDir(installId), "theme.swift").isFile) continue
                val rec = InstalledHotTheme(
                    installId = installId,
                    manifest = manifest,
                    sourceKind = HotThemeSourceKind.fromRaw(obj["sourceKind"] as? String),
                    sourceUrl = obj["sourceUrl"] as? String,
                    sourceSubpath = obj["sourceSubpath"] as? String,
                    sourceRef = obj["sourceRef"] as? String,
                    commitSha = obj["commitSha"] as? String,
                    sourceSha256 = (obj["sourceSha256"] as? String).orEmpty(),
                    installedAtEpochSec = (obj["installedAtEpochSec"] as? Number)?.toDouble() ?: 0.0,
                    packageByteSize = (obj["packageByteSize"] as? Number)?.toInt() ?: 0
                )
                installedMap[installId] = rec
            }
        }
    }

    private fun saveIndex(records: Collection<InstalledHotTheme>) {
        val list = records.map { it.toJsonMap() }
        val tmp = File(baseDir, ".index_${UUID.randomUUID()}")
        try {
            FileOutputStream(tmp).use { output ->
                output.write(MiniJson.stringify(list).toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
            moveAtomically(tmp, indexFile)
        } finally {
            tmp.delete()
        }
    }

    private fun moveAtomically(source: File, target: File) {
        Files.move(source.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
    }

    private fun restoreMove(source: File, target: File, error: Exception) {
        try {
            moveAtomically(source, target)
        } catch (rollback: Exception) {
            error.addSuppressed(rollback)
        }
    }

    private companion object {
        val installIdPattern = Regex("hot\\.[a-z0-9_-]{1,24}\\.[a-z][a-z0-9_]{1,31}")
    }

    private class NoOpDashCanvas : DashCanvas {
        override val screen: DashScreenProfile = DashScreenProfile.FIVE_INCH
        override fun save() {}
        override fun restore() {}
        override fun translate(dx: Double, dy: Double) {}
        override fun scale(sx: Double, sy: Double) {}
        override fun clipRect(rect: DashRect) {}
        override fun clipPath(path: DashPath, evenOdd: Boolean) {}
        override fun clipStrokedPath(path: DashPath, lineWidth: Double, cap: DashLineCap, join: DashLineJoin) {}
        override fun clipOutKeepouts() {}
        override fun setShadow(blur: Double, color: DashColor) {}
        override fun clearShadow() {}
        override fun fillRect(rect: DashRect, color: DashColor) {}
        override fun fillPath(path: DashPath, color: DashColor) {}
        override fun strokePath(path: DashPath, color: DashColor, lineWidth: Double, cap: DashLineCap, join: DashLineJoin, dash: List<Double>?) {}
        override fun fillCircle(cx: Double, cy: Double, radius: Double, color: DashColor) {}
        override fun drawLine(x1: Double, y1: Double, x2: Double, y2: Double, color: DashColor, width: Double, cap: DashLineCap) {}
        override fun drawArc(cx: Double, cy: Double, radius: Double, startDeg: Double, endDeg: Double, color: DashColor, lineWidth: Double, cap: DashLineCap) {}
        override fun drawPill(rect: DashRect, fill: DashColor, stroke: DashColor, radius: Double) {}
        override fun drawSolidCard(rect: DashRect, fill: DashColor, stroke: DashColor, radius: Double) {}
        override fun drawGlassCard(rect: DashRect) {}
        override fun fillLinearGradient(rect: DashRect, x1: Double, y1: Double, x2: Double, y2: Double, colors: List<DashColor>, locations: List<Double>?) {}
        override fun drawRadialGlow(cx: Double, cy: Double, radius: Double, innerColor: DashColor, outerColor: DashColor) {}
        override fun drawRadialGradient(cx: Double, cy: Double, radius: Double, colors: List<DashColor>, locations: List<Double>) {}
        override fun drawText(text: String, x: Double, y: Double, size: Double, weight: DashFontWeight, color: DashColor, align: DashTextAlign, monoDigits: Boolean, glowColor: DashColor?, skew: Double, kern: Double, strokeColor: DashColor?, strokeWidthPercent: Double) {}
        override fun drawGradientText(text: String, x: Double, y: Double, size: Double, colors: List<DashColor>, glowColor: DashColor, skew: Double, align: DashTextAlign, kern: Double, horizontal: Boolean) {}
        override fun drawImage(name: String, cx: Double, cy: Double, width: Double, height: Double, anchorX: Double, anchorY: Double, rotationDeg: Double, scaleX: Double, scaleY: Double, alpha: Double, additive: Boolean) {}
    }
}
