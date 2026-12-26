package app.ninebot.dash

import android.content.Context
import android.net.Uri
import android.util.AtomicFile
import android.util.JsonReader
import android.util.JsonToken
import app.ninebot.dash.hotruntime.core.hottheme.HotThemeQuota
import app.ninebot.dash.hotruntime.core.hottheme.InstalledHotTheme
import app.ninebot.dash.hotruntime.core.hottheme.SafeZipExtractor
import app.ninebot.dash.hotruntime.core.hottheme.ThemeRegistryEntry
import com.zyfzsi.ninebotdash.renderer.DashColor
import com.zyfzsi.ninebotdash.renderer.DashPath
import com.zyfzsi.ninebotdash.renderer.DashRect
import com.zyfzsi.ninebotdash.renderer.DashTextAlign
import com.zyfzsi.ninebotdash.renderer.generated.DOMBootStyle
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.URI
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.time.LocalDate
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/** Installs dashboard themes and persists the selected renderer. */
internal class ThemeStore private constructor(private val context: Context) {
    data class Entry @JvmOverloads constructor(
        val id: String, val title: String, val subtitle: String, val sha256: String, val schema: Int = 1,
        val packageSha256: String? = null, val packagePath: String? = null
    ) {
        fun isSameVersion(other: Entry) = id == other.id && sha256 == other.sha256 && schema == other.schema &&
            title == other.title && subtitle == other.subtitle
    }
    data class Catalog(val entries: List<Entry>, val online: Boolean)
    data class Installed(val entry: Entry, val theme: Theme) {
        val nativeRendererId = entry.id.takeIf { NATIVE_DIGESTS[it] == entry.sha256 }
    }
    data class Attribution(val author: String, val authorUrl: String, val sourceUrl: String, val modified: String)
    data class Theme(
        val background: DashColor, val layers: List<Layer>, val attribution: Attribution?,
        val vector: VectorStoreTheme? = null,
        val hot: HotTheme? = null
    ) {
        val hasNavigation = hot?.record?.manifest?.capabilities?.navigation
            ?: vector?.navigation ?: layers.any { it.kind == Kind.NAVIGATION }
        val usesGear = hot?.record?.manifest?.capabilities?.usesGear == true
        // RIDE DASH can use the vehicle's parked state when BLE is available.
        val usesVehiclePowerStatus = hot?.record?.manifest?.let { manifest ->
            manifest.capabilities.requiresNinebotBLE || manifest.id == "ride_dash_eva"
        } == true
        val isAnimated = hot != null || vector?.schema == 3 || layers.any { it.kind == Kind.PULSE }
    }
    enum class Kind { RECT, ELLIPSE, ARC, PULSE, TEXT, VALUE, TIRES, NOS, NAVIGATION }
    data class Layer(
        val kind: Kind, val rect: DashRect, val color: DashColor, val key: String?,
        val size: Double, val stroke: Double, val start: Double, val sweep: Double, val period: Double,
        val align: DashTextAlign, val text: String?
    )

    data class HotTheme(val record: InstalledHotTheme, val library: HotThemeLibrary)
    private val hotThemes by lazy { HotThemeLibrary(context) }

    @Synchronized fun importHotFile(uri: Uri, subpath: String?): Installed {
        val archive = context.contentResolver.openInputStream(uri)?.use { readLimited(it, HotThemeQuota.MAX_ZIP_BYTES) }
            ?: throw IOException("无法读取主题文件")
        val files = SafeZipExtractor.extractFiles(archive)
        if (subpath == null && isVectorPackage(files)) return installVectorArchive(archive)
        return cacheHot(hotThemes.installOffline(files, subpath))
    }

    @Synchronized fun importHotLink(link: String, subpath: String?): Installed {
        val downloaded = hotThemes.downloadLink(link, subpath)
        if (downloaded.subpath.isEmpty() && isVectorPackage(downloaded.files)) {
            return installVectorArchive(downloaded.archiveBytes ?: throw IOException("请使用 .ndtheme 主题包链接"))
        }
        return cacheHot(hotThemes.installLink(downloaded))
    }

    fun cachedHotCatalog(): List<ThemeRegistryEntry> = hotThemes.cachedCatalog()

    fun refreshHotCatalog(): List<ThemeRegistryEntry> = hotThemes.refreshCatalog()

    fun installHotRegistry(entry: ThemeRegistryEntry): Installed = cacheHot(hotThemes.installRegistry(entry))

    fun checkHotUpdates() = hotThemes.checkUpdates()

    fun hasHotUpdate(id: String): Boolean = id.startsWith("hot.") && hotThemes.hasUpdate(id)

    fun updateHot(expected: Installed): Installed? {
        val id = expected.entry.id
        if (find(id) !== expected) return null
        return hotThemes.update(id)?.let(::cacheHot)
    }

    private fun cacheHot(record: InstalledHotTheme): Installed = asInstalled(record).also {
        installed[record.installId] = Cached(it)
    }

    private fun asInstalled(record: InstalledHotTheme): Installed {
        val manifest = record.manifest
        return Installed(
            Entry(record.installId, manifest.name, manifest.subtitle, record.sourceSha256),
            Theme(DashColor(0.0, 0.0, 0.0), emptyList(), null, hot = HotTheme(record, hotThemes))
        )
    }

    private val directory = File(context.filesDir, "dashboard-theme-store-android-v1")
    private val catalogFile = File(directory, "index-hot.json")
    private val installed = ConcurrentHashMap<String, Cached>()
    private val fileIO = Any()
    private val selectionLock = Any()
    private val preferences = context.getSharedPreferences("dash", Context.MODE_PRIVATE)
    private data class Cached(val value: Installed?)
    val worker = Executors.newSingleThreadExecutor { Thread(it, "DashThemeStore") }
    val catalogWorker = Executors.newSingleThreadExecutor { Thread(it, "DashThemeCatalog") }

    fun localCatalog(): Catalog {
        val entries = readCatalog(catalogFile)
            ?: runCatching { parseHotCatalog(readAsset("index.json", MAX_CATALOG_BYTES)) }.getOrNull()
        return Catalog(entries.orEmpty(), false)
    }

    private fun readCatalog(file: File): List<Entry>? = runCatching {
        parseHotCatalog(read(file, MAX_CATALOG_BYTES)).takeIf { it.isNotEmpty() }
    }.getOrNull()

    fun refresh(): Catalog = try {
        val data = ThemeResources.download("$ROOT/index.json", MAX_CATALOG_BYTES)
        val entries = parseHotCatalog(data)
        if (entries.isNotEmpty()) write(catalogFile, data)
        Catalog(entries, true)
    } catch (_: Exception) {
        localCatalog()
    }

    private fun install(entry: Entry): Installed {
        val packageSha = entry.packageSha256?.takeIf(SHA256::matches) ?: invalid()
        val objectPath = entry.packagePath?.takeIf { it == "objects/$packageSha.ndtheme" } ?: invalid()
        fun verifiedArchive(bytes: ByteArray): Pair<ByteArray, Installed> {
            if (!verifiedHash(bytes, packageSha)) throw IOException("主题压缩包校验失败")
            return parseVectorArchive(bytes).also { (_, parsed) ->
                if (!parsed.entry.isSameVersion(entry)) throw IOException("主题与目录信息不一致")
            }
        }
        val bundled = runCatching { verifiedArchive(readAsset(objectPath, MAX_VECTOR_ARCHIVE_BYTES)) }.getOrNull()
        val (drawing, parsed) = bundled ?: verifiedArchive(ThemeResources.download("$ROOT/$objectPath", MAX_VECTOR_ARCHIVE_BYTES))
        return saveVectorTheme(drawing, parsed)
    }

    private fun installVectorArchive(archive: ByteArray): Installed {
        val (drawing, parsed) = parseVectorArchive(archive)
        return saveVectorTheme(drawing, parsed)
    }

    private fun saveVectorTheme(drawing: ByteArray, parsed: Installed): Installed {
        val entry = parsed.entry
        write(themeFile(entry.id), entry.sha256.toByteArray(Charsets.US_ASCII) + drawing)
        installed[entry.id] = Cached(parsed)
        return parsed
    }

    @Synchronized fun download(entry: Entry): Installed? {
        val existing = find(entry.id)
        return if (existing == null) install(entry) else existing.takeIf { it.entry.isSameVersion(entry) }
    }

    @Synchronized fun update(expected: Installed, latest: Entry): Boolean {
        if (expected.entry.id != latest.id || find(latest.id) !== expected) return false
        install(latest)
        return true
    }

    @Synchronized fun delete(expected: Installed): Boolean {
        val id = expected.entry.id
        if (find(id) !== expected) return false
        if (expected.theme.hot != null) {
            hotThemes.store.uninstall(id)
            synchronized(selectionLock) {
                installed.remove(id)
                if (preferences.getString(SELECTION, null) == id) preferences.edit().remove(SELECTION).apply()
            }
            return true
        }
        val file = themeFile(id)
        synchronized(fileIO) {
            AtomicFile(file).delete()
            if (file.exists() || File(file.path + ".bak").exists() || File(file.path + ".new").exists()) {
                throw IOException("无法删除主题")
            }
        }
        synchronized(selectionLock) {
            installed[id] = Cached(null)
            if (preferences.getString(SELECTION, null) == id) preferences.edit().remove(SELECTION).apply()
        }
        return true
    }

    fun select(id: String): Boolean = synchronized(selectionLock) {
        if (find(id) == null) return false
        preferences.edit().putString(SELECTION, id).apply()
        true
    }

    fun find(id: String): Installed? {
        if (id.startsWith("hot.")) {
            val record = hotThemes.store.installedTheme(id) ?: return null
            return installed.compute(id) { _, existing ->
                if (existing?.value?.theme?.hot?.record === record) existing else Cached(asInstalled(record))
            }?.value
        }
        if (!validId(id)) return null
        return installed.computeIfAbsent(id) {
            val theme = runCatching {
                val data = read(themeFile(id), VectorStoreTheme.MAX_PACKAGE_BYTES + SHA_LENGTH)
                if (data.size <= SHA_LENGTH) throw IOException("主题文件不完整")
                val hash = String(data, 0, SHA_LENGTH, Charsets.US_ASCII)
                parseInstalled(data.copyOfRange(SHA_LENGTH, data.size), hash).takeIf { it.entry.id == id }
            }.getOrNull()
            Cached(theme)
        }.value
    }

    fun installedEntries(): List<Entry> = directory.list().orEmpty()
        .asSequence()
        .filter { it.endsWith(".theme") }
        .mapNotNull { find(it.removeSuffix(".theme"))?.entry }
        .plus(hotThemes.store.installedThemes().asSequence().mapNotNull { find(it.installId)?.entry })
        .sortedBy { it.title }
        .toList()

    private fun themeFile(id: String) = File(directory, "$id.theme")

    private fun readAsset(path: String, maxSize: Int): ByteArray =
        context.assets.open("$ASSETS/$path").use { readLimited(it, maxSize) }

    private fun read(file: File, maxSize: Int): ByteArray = synchronized(fileIO) {
        AtomicFile(file).openRead().use { readLimited(it, maxSize) }
    }

    private fun write(file: File, bytes: ByteArray) = synchronized(fileIO) {
        if (!directory.isDirectory && !directory.mkdirs() && !directory.isDirectory) {
            throw IOException("无法保存主题")
        }
        val atomic = AtomicFile(file)
        val output = atomic.startWrite()
        try {
            output.write(bytes)
            atomic.finishWrite(output)
        } catch (error: IOException) {
            atomic.failWrite(output)
            throw error
        }
    }

    companion object {
        const val SELECTION = "theme.storeId"
        const val PREFIX = "store:"
        private const val ASSETS = "theme-store/hot"
        private const val ROOT =
            "https://raw.githubusercontent.com/huajiaoshu520/NinebotDashX/refs/heads/main/" + ASSETS
        private const val VECTOR_PACKAGE_KIND = "dashx-vector"
        private const val MAX_VECTOR_ARCHIVE_BYTES = 3 * 1024 * 1024
        private const val MAX_MANIFEST_BYTES = 16 * 1024
        private const val MAX_THEME_BYTES = 64 * 1024
        private const val MAX_CATALOG_BYTES = 64 * 1024
        private const val MAX_SCHEMA = 3
        private const val SHA_LENGTH = 64
        private val SHA256 = Regex("[a-f0-9]{64}")
        private val ID = Regex("[a-z][a-z0-9-]{0,47}")
        private val RGB = Regex("#[0-9a-fA-F]{6}")
        private val DATE = Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")
        private val VALUES = setOf(
            "speed", "speedUnit", "power", "duration", "distance", "battery",
            "maxSpeed", "averageSpeed", "range", "voltage", "heading"
        )
        private val ARC_KEYS = setOf("speed", "battery")
        private val KINDS = Kind.entries.associateBy { it.name.lowercase() }

        // These store object versions have their full upstream drawing routines compiled in.
        private val NATIVE_DIGESTS = mapOf(
            "apex" to "51d1318f15133b015d77a5d827fe8a66f47e41dc76b4795722c5140f0a38d036",
            "coinop" to "4dd8748a21ea9fdb19dbe94768a86a240370faf671a4e1776be00be2ede61b88",
            "aurorachord" to "d3fc0f3f8718c1e42a16a28b40166244bf5642023e07b07eec6c7a6f0b8a5296",
            "chromaflux" to "b42c12f93e4b4012ab3615bcfecddd1cb2d6a56e340a5bd3ff7734841e71f9b5",
            "lightdots" to "5ca8deb609079564708db204a676dff06658380af96d9c1fe386803948a509a7",
            "moon" to "85e61af9e37b81520d8697c52a221c7a7a1e7b032e82be8805700a24cf0af51b",
            "pocketarcade" to "bb22b3951c11e3357b90840c3226b8b8c2e074653c839f8f9eec8d5e2da5789d"
        )


        @Volatile private var instance: ThemeStore? = null

        @JvmStatic fun get(context: Context): ThemeStore = instance ?: synchronized(this) {
            instance ?: ThemeStore(context.applicationContext).also { instance = it }
        }

        private fun validId(id: String) = ID.matches(id)

        private fun readLimited(input: InputStream, maxSize: Int): ByteArray {
            val buffer = ByteArray(8192)
            val data = ByteArrayOutputStream()
            while (true) {
                val count = input.read(buffer, 0, minOf(buffer.size, maxSize + 1 - data.size()))
                if (count < 0) return data.toByteArray()
                if (data.size() + count > maxSize) throw IOException("主题文件太大")
                data.write(buffer, 0, count)
            }
        }

        internal fun parseCatalog(bytes: ByteArray): List<Entry> = parseCatalogVersion(bytes, null)

        internal fun parseHotCatalog(bytes: ByteArray): List<Entry> =
            parse(decodeText(bytes, MAX_CATALOG_BYTES)) { reader ->
                var schema: Int? = null
                var entries: List<Pair<Entry, List<String>>>? = null
                reader.fields { name ->
                    when (name) {
                        "schema" -> schema = reader.schemaNumber()
                        "themes" -> entries = reader.array(256) { readEntry(reader, archive = true) }
                        else -> reader.skipValue()
                    }
                }
                if (schema != 1) invalid()
                val catalog = entries ?: invalid()
                val keys = HashSet<Pair<String, String>>()
                catalog.forEach { (entry, platforms) ->
                    platforms.forEach { platform -> if (!keys.add(entry.id to platform)) invalid() }
                }
                catalog.filter { "android" in it.second }.map { it.first }
            }

        private fun parseCatalogVersion(bytes: ByteArray, expected: Int?): List<Entry> =
            parse(decodeText(bytes, MAX_CATALOG_BYTES)) { reader ->
                var schema: Int? = null
                var entries: List<Pair<Entry, List<String>>>? = null
                reader.fields { name ->
                    when (name) {
                        "schema" -> schema = reader.schemaNumber()
                        "themes" -> entries = reader.array(256) { readEntry(reader) }
                        else -> reader.skipValue()
                    }
                }
                val catalog = entries ?: invalid()
                val version = schema ?: invalid()
                if ((expected != null && expected != version)
                    || catalog.any { it.first.schema > version }
                    || catalog.map { it.first.id }.toSet().size != catalog.size) invalid()
                catalog.filter { "android" in it.second }.map { it.first }
            }

        private fun readEntry(reader: JsonReader, archive: Boolean = false): Pair<Entry, List<String>> {
            var id: String? = null
            var title: String? = null
            var subtitle: String? = null
            var platforms: List<String>? = null
            var hash: String? = null
            var schema: Int? = null
            var kind: String? = null
            var packageSha: String? = null
            var packagePath: String? = null
            reader.fields { name ->
                when (name) {
                    "id" -> id = reader.string(48).takeIf(::validId) ?: invalid()
                    "title" -> title = reader.string(40).takeIf(String::isNotEmpty) ?: invalid()
                    "subtitle" -> subtitle = reader.string(100)
                    "platforms" -> platforms = reader.array(2) {
                        reader.string(7).takeIf { it == "android" || it == "ios" } ?: invalid()
                    }
                    "sha256" -> hash = reader.string(SHA_LENGTH).takeIf(SHA256::matches) ?: invalid()
                    "schema" -> schema = reader.schemaNumber(minimum = if (archive) 1 else 2)
                    "kind" -> kind = reader.string(16)
                    "packageSha256" -> packageSha = reader.string(SHA_LENGTH).takeIf(SHA256::matches) ?: invalid()
                    "packagePath" -> packagePath = reader.string(80)
                    else -> reader.skipValue()
                }
            }
            val supported = platforms ?: invalid()
            if (supported.isEmpty() || supported.toSet().size != supported.size) invalid()
            if (archive && (kind != VECTOR_PACKAGE_KIND || schema == null || packageSha == null ||
                    packagePath != "objects/$packageSha.ndtheme")) invalid()
            return Entry(id ?: invalid(), title ?: invalid(), subtitle ?: invalid(), hash ?: invalid(),
                schema ?: 1, packageSha, packagePath) to supported
        }

        private fun isVectorPackage(files: Map<String, ByteArray>): Boolean {
            val manifest = files["theme.json"] ?: return false
            return runCatching {
                parse(decodeText(manifest, MAX_MANIFEST_BYTES)) { reader ->
                    var kind: String? = null
                    reader.fields { name ->
                        if (name == "kind") kind = reader.string(16) else reader.skipValue()
                    }
                    kind == VECTOR_PACKAGE_KIND
                }
            }.getOrDefault(false)
        }

        internal fun parseVectorArchive(archive: ByteArray): Pair<ByteArray, Installed> {
            val files = SafeZipExtractor.extractFiles(archive, maxArchiveBytes = MAX_VECTOR_ARCHIVE_BYTES,
                maxTotalExtractedBytes = VectorStoreTheme.MAX_PACKAGE_BYTES + MAX_MANIFEST_BYTES,
                maxFileCount = 2, expectedPaths = setOf("theme.json", "drawing.json"))
            val manifest = parse(decodeText(files.getValue("theme.json"), MAX_MANIFEST_BYTES)) { reader ->
                var schemaVersion: Int? = null
                var kind: String? = null
                var id: String? = null
                var title: String? = null
                var subtitle: String? = null
                var schema: Int? = null
                var hash: String? = null
                reader.fields { name ->
                    when (name) {
                        "schemaVersion" -> schemaVersion = reader.schemaNumber()
                        "kind" -> kind = reader.string(16)
                        "id" -> id = reader.string(48).takeIf(::validId) ?: invalid()
                        "title" -> title = reader.string(40).takeIf(String::isNotEmpty) ?: invalid()
                        "subtitle" -> subtitle = reader.string(100)
                        "vectorSchema" -> schema = reader.schemaNumber()
                        "sha256" -> hash = reader.string(SHA_LENGTH).takeIf(SHA256::matches) ?: invalid()
                        else -> reader.skipValue()
                    }
                }
                if (schemaVersion != 1 || kind != VECTOR_PACKAGE_KIND) invalid()
                Entry(id ?: invalid(), title ?: invalid(), subtitle ?: invalid(), hash ?: invalid(), schema ?: invalid())
            }
            val drawing = files.getValue("drawing.json")
            val installed = parseInstalled(drawing, manifest.sha256)
            if (!installed.entry.isSameVersion(manifest)) throw IOException("主题与清单信息不一致")
            return drawing to installed
        }

        internal fun parseInstalled(bytes: ByteArray, hash: String): Installed {
            val text = decodeText(bytes, VectorStoreTheme.MAX_PACKAGE_BYTES)
            if (!verifiedHash(bytes, hash)) throw IOException("主题校验失败")
            val schema = schemaOf(text)
            if (schema == 1 && bytes.size > MAX_THEME_BYTES) invalid()
            return parse(text) { reader ->
                var id: String? = null
                var title: String? = null
                var subtitle: String? = null
                var background: DashColor? = null
                var layers: List<Layer>? = null
                var attribution: Attribution? = null
                var paths: List<DashPath>? = null
                var vectorBackground: List<VectorStoreTheme.Op>? = null
                var vectorLayers: List<VectorStoreTheme.Op>? = null
                var navigation: Boolean? = null
                var navigationFrame: DashRect? = null
                var domBoot: DOMBootStyle? = null
                reader.fields { name ->
                    when (name) {
                        "schema" -> if (reader.schemaNumber() != schema) invalid()
                        "id" -> id = reader.string(48).takeIf(::validId) ?: invalid()
                        "title" -> title = reader.string(40).takeIf(String::isNotEmpty) ?: invalid()
                        "subtitle" -> subtitle = reader.string(100)
                        "attribution" -> attribution = readAttribution(reader)
                        "background" -> if (schema == 1) background = reader.color()
                            else vectorBackground = VectorStoreTheme.readOps(reader)
                        "layers" -> if (schema == 1) layers = reader.array(64) { readLayer(reader) }
                            else vectorLayers = VectorStoreTheme.readOps(reader)
                        "paths" -> if (schema >= 2) paths = VectorStoreTheme.readPaths(reader, schema) else reader.skipValue()
                        "navigation" -> if (schema >= 2) {
                            if (reader.peek() != JsonToken.BOOLEAN) invalid()
                            navigation = reader.nextBoolean()
                        } else reader.skipValue()
                        "navigationFrame" -> if (schema == 3) {
                            navigationFrame = VectorStoreTheme.readNavigationFrame(reader)
                        } else reader.skipValue()
                        "domBoot" -> if (schema == 3) {
                            domBoot = VectorStoreTheme.readDOMBoot(reader)
                        } else invalid()
                        else -> reader.skipValue()
                    }
                }
                if (domBoot != null && id != "dom") invalid()
                val theme = if (schema == 1) {
                    val content = layers ?: invalid()
                    if (content.none { it.kind == Kind.VALUE && it.key == "speed" }) invalid()
                    Theme(background ?: invalid(), content, attribution)
                } else {
                    val vector = VectorStoreTheme.validated(
                        paths ?: invalid(), vectorBackground ?: invalid(), vectorLayers ?: invalid(),
                        navigation ?: invalid(), schema, navigationFrame, domBoot
                    )
                    Theme(DashColor(0.0, 0.0, 0.0), emptyList(), attribution ?: invalid(), vector)
                }
                Installed(Entry(id ?: invalid(), title ?: invalid(), subtitle ?: invalid(), hash, schema), theme)
            }
        }

        // The catalog generator orders fields by name, so layers can precede the schema key.
        private fun schemaOf(text: String): Int = JsonReader(text.reader()).use { reader ->
            reader.beginObject()
            while (reader.hasNext()) {
                if (reader.nextName() == "schema") return reader.schemaNumber()
                reader.skipValue()
            }
            invalid()
        }

        private fun JsonReader.schemaNumber(minimum: Int = 1): Int {
            val value = number(minimum.toDouble(), MAX_SCHEMA.toDouble())
            return value.toInt().takeIf { it.toDouble() == value } ?: invalid()
        }

        private fun readAttribution(reader: JsonReader): Attribution {
            var author: String? = null
            var authorUrl: String? = null
            var sourceUrl: String? = null
            var modified: String? = null
            reader.fields { name ->
                when (name) {
                    "author" -> author = reader.string(120).takeIf {
                        it.isNotBlank() && it.none(Char::isISOControl)
                    } ?: invalid()
                    "authorUrl" -> authorUrl = reader.githubUrl()
                    "sourceUrl" -> sourceUrl = reader.githubUrl()
                    "modified" -> modified = reader.string(10).takeIf {
                        DATE.matches(it) && runCatching { LocalDate.parse(it).year > 0 }.getOrDefault(false)
                    } ?: invalid()
                    else -> reader.skipValue()
                }
            }
            return Attribution(author ?: invalid(), authorUrl ?: invalid(), sourceUrl ?: invalid(), modified ?: invalid())
        }

        private fun readLayer(reader: JsonReader): Layer {
            var kind: Kind? = null
            var rect: DashRect? = null
            var color: DashColor? = null
            var key: String? = null
            var size = 20.0
            var opacity = 1.0
            var stroke = 4.0
            var start = 135.0
            var sweep = 270.0
            var period = 1.6
            var align = DashTextAlign.CENTER
            var text: String? = null
            reader.fields { name ->
                when (name) {
                    "kind" -> kind = KINDS[reader.string(10)] ?: invalid()
                    "rect" -> rect = reader.rect()
                    "color" -> color = reader.color()
                    "key" -> key = reader.string(20)
                    "size" -> size = reader.number(8.0, 160.0)
                    "opacity" -> opacity = reader.number(0.0, 1.0)
                    "stroke" -> stroke = reader.number(1.0, 32.0)
                    "start" -> start = reader.number(-360.0, 360.0)
                    "sweep" -> sweep = reader.number(1.0, 360.0)
                    "period" -> period = reader.number(0.75, 8.0)
                    "align" -> align = when (reader.string(6)) {
                        "left" -> DashTextAlign.LEFT
                        "center" -> DashTextAlign.CENTER
                        "right" -> DashTextAlign.RIGHT
                        else -> invalid()
                    }
                    "text" -> text = reader.string(80)
                    else -> reader.skipValue()
                }
            }
            val type = kind ?: invalid()
            if (type == Kind.TEXT && text == null) invalid()
            if (type == Kind.VALUE && key !in VALUES) invalid()
            if (type == Kind.ARC && key != null && key !in ARC_KEYS) invalid()
            if (type != Kind.VALUE && type != Kind.ARC && key != null) invalid()
            return Layer(type, rect ?: invalid(), (color ?: invalid()).copy(a = opacity), key,
                size, stroke, start, sweep, period, align, text)
        }

        private fun JsonReader.rect(): DashRect {
            beginArray()
            val x = number(0.0, 848.0)
            val y = number(0.0, 480.0)
            val w = number(0.0, 848.0 - x)
            val h = number(0.0, 480.0 - y)
            if (w <= 0 || h <= 0) invalid()
            endArray()
            return DashRect(x, y, w, h)
        }

        private fun JsonReader.githubUrl(): String {
            val raw = string(300)
            val parsed = runCatching { URI(raw) }.getOrNull() ?: invalid()
            if (parsed.scheme != "https" || !parsed.rawAuthority.equals("github.com", ignoreCase = true)) invalid()
            return raw
        }

        private fun JsonReader.color(): DashColor {
            val hex = string(7).takeIf(RGB::matches) ?: invalid()
            val rgb = hex.substring(1).toInt(16)
            return DashColor((rgb shr 16).toDouble(), (rgb shr 8 and 255).toDouble(), (rgb and 255).toDouble())
        }

        private fun JsonReader.string(max: Int): String {
            if (peek() != JsonToken.STRING) invalid()
            val value = nextString()
            if (value.codePointCount(0, value.length) > max) invalid()
            return value
        }

        private fun JsonReader.number(low: Double, high: Double): Double {
            if (peek() != JsonToken.NUMBER) invalid()
            val value = nextDouble()
            if (!value.isFinite() || value !in low..high) invalid()
            return value
        }

        private inline fun JsonReader.fields(readValue: (String) -> Unit) {
            val names = HashSet<String>()
            beginObject()
            while (hasNext()) {
                val name = nextName()
                if (!names.add(name)) invalid()
                readValue(name)
            }
            endObject()
        }

        private inline fun <T> JsonReader.array(max: Int, readValue: () -> T): List<T> {
            val items = ArrayList<T>()
            beginArray()
            while (hasNext()) {
                if (items.size >= max) invalid()
                items.add(readValue())
            }
            endArray()
            return items
        }

        private fun decodeText(bytes: ByteArray, limit: Int): String {
            if (bytes.size > limit) invalid()
            return Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString()
        }

        private inline fun <T> parse(text: String, decode: (JsonReader) -> T): T =
            JsonReader(text.reader()).use { reader ->
                val decoded = decode(reader)
                if (reader.peek() != JsonToken.END_DOCUMENT) invalid()
                decoded
            }

        private fun verifiedHash(bytes: ByteArray, hash: String): Boolean {
            if (!SHA256.matches(hash)) return false
            val expected = ByteArray(32) { hash.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
            return MessageDigest.isEqual(expected, MessageDigest.getInstance("SHA-256").digest(bytes))
        }

        private fun invalid(): Nothing = throw IOException("主题格式不兼容")
    }
}
