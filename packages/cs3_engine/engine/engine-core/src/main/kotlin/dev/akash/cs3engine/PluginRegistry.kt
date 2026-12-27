package dev.akash.cs3engine

import android.content.Context
import android.content.res.Resources
import com.lagradost.cloudstream3.APIHolder
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.plugins.BasePlugin
import com.lagradost.cloudstream3.plugins.Plugin
import com.lagradost.cloudstream3.plugins.PluginManager
import com.lagradost.cloudstream3.utils.Event
import com.lagradost.cloudstream3.utils.extractorApis
import dev.akash.cs3engine.ui.ExtensionUi
import java.io.File
import java.util.WeakHashMap
import java.util.concurrent.atomic.AtomicLong
import java.util.zip.ZipFile

/** How one platform makes a .cs3's classes loadable. */
interface PluginLoader {
    /**
     * Work done before a plugin loads, outside the engine's load lock so that plugins can do it
     * side by side: on desktop and iOS, converting its DEX code. [prepare] picks up the result.
     */
    fun convert(file: File) {}

    fun prepare(file: File): PreparedPlugin

    /**
     * The resources of [file], for a plugin whose manifest asks for them (`requiresResources`): its own
     * layouts, strings and drawables. [classLoader] is the plugin's, for the views its layouts name. Null
     * where the platform has none.
     */
    fun resources(file: File, classLoader: ClassLoader): Resources? = null

    /**
     * The class loaders still in memory of code that the plugin under [classLoader] loaded itself. Those that name no
     * parent of the plugin's can't be told on Android, where they are the system's.
     */
    fun carried(classLoader: ClassLoader): List<ClassLoader> = emptyList()

    /** Drops what the platform's stand-ins still hold of an unloaded plugin's [classLoader], and of what it [carried]. */
    fun forget(classLoader: ClassLoader) {}
}

/** [notes] carries platform details worth reporting, e.g. dex2jar conversion stats. */
class PreparedPlugin(val classLoader: ClassLoader, val notes: Map<String, Any?> = emptyMap())

class LoadedPlugin(
    val file: File,
    /** Identifies the file version that was loaded; see [PluginRegistry.fingerprint]. */
    val fingerprint: String,
    val manifest: BasePlugin.Manifest,
    val plugin: BasePlugin,
    val providers: List<MainAPI>,
    /** Link extractors it registered, which other plugins' links can come through. */
    val extractors: Int,
    val notes: Map<String, Any?>,
) {
    /** Its [providers] by the names they loaded with, which the app knows them by: an extension can rename one later. */
    val named: Map<String, MainAPI> =
        providers.mapNotNull { api -> runCatching { api.name }.getOrNull()?.let { it to api } }.toMap()
}

/** Loads and unloads plugins the way CloudStream's PluginManager does, on any platform. */
class PluginRegistry(private val loader: PluginLoader, private val context: () -> Context) {
    /** Whose a class loader is, its load's place in the order loads began, and whether that load was taken back. */
    private class Owner(val file: File, val order: Long, @Volatile var gone: Boolean = false)

    // Every plugin class loader still in memory, with its owner: an unloaded plugin's threads may
    // still be running.
    private val classLoaders = WeakHashMap<ClassLoader, Owner>()

    /** The engine's own class loader, and those above it. */
    private val ours = generateSequence(javaClass.classLoader) { it.parent }.toSet()

    /**
     * The plugin whose code [error] passed through, if any: a crash on one of its threads. A stack names its classes
     * and not their loaders, and two plugins can have classes of the same names: a helper that both took along, or all
     * of them, in an extension and its fork. So the frames below decide between those that have the first one. Where
     * they don't, one that is loaded goes before one that was unloaded and is still in memory, then the one with the
     * lowest [rank] (the copy that is at work: [ExtensionUi.rank]), and then the one loaded last.
     */
    fun pluginIn(error: Throwable, rank: (File) -> Int = { 0 }): File? {
        // Sorted inside: an unload in the middle would change the order that is being made. Ranked once each, for the
        // same reason.
        var owners = synchronized(classLoaders) {
            val ranks = classLoaders.values.associate { it.file to rank(it.file) }
            classLoaders.entries.map { it.key to it.value }
                .sortedWith(compareBy({ it.second.gone }, { ranks[it.second.file] }, { -it.second.order }))
        }
        var found = false
        val seen = HashSet<Throwable>()
        var next: Throwable? = error
        while (next != null && seen.add(next)) {
            for (frame in next.stackTrace) {
                val name = frame.className
                if (HOST_PACKAGES.any { name.startsWith(it) }) continue
                val having = owners.filter { (own, _) -> has(own, name) || loader.carried(own).any { has(it, name) } }
                if (having.isEmpty()) continue
                if (having.size == 1) return having.single().second.file
                owners = having
                found = true
            }
            next = next.cause
        }
        return if (found) owners.first().second.file else null
    }

    /** Whether [loader] itself has the class [name]. */
    private fun has(loader: ClassLoader, name: String) =
        runCatching { Class.forName(name, false, loader).classLoader }.getOrNull() === loader

    /** The plugin whose class loader loaded [type], or a loader under it: code a plugin loads itself is the plugin's. */
    fun pluginOf(type: Class<*>): File? {
        val own = type.classLoader ?: return null
        return synchronized(classLoaders) {
            val owner = generateSequence(own) { it.parent }.firstNotNullOfOrNull { classLoaders[it] }
            // Its own code may have named another parent.
            (owner ?: classLoaders.entries.firstOrNull { own in loader.carried(it.key) }?.value)?.file
        }
    }

    /** Whether [part], something registered, is code of the plugin under [classLoader], or code it loaded itself. */
    private fun isOf(classLoader: ClassLoader, part: Any): Boolean {
        val own = part.javaClass.classLoader ?: return false
        // Not the engine's own classes, should a platform load a plugin with them.
        if (classLoader in ours) return false
        return generateSequence(own) { it.parent }.any { it === classLoader } || own in loader.carried(classLoader)
    }

    /** Plugin updates are re-downloaded to the same path, so the path alone is not a version. */
    fun fingerprint(file: File): String = "${file.length()}:${file.lastModified()}"

    /** See [PluginLoader.convert]. */
    fun convert(file: File) = loader.convert(file)

    /**
     * [url] is where the plugin was downloaded from, if known; plugins can look it up. What the load registers is told
     * from what another load of the same file registers (one the engine gave up on, finishing late: Ruling 2F-20).
     */
    fun load(file: File, url: String?): LoadedPlugin {
        val order = loads.incrementAndGet()
        val fingerprint = fingerprint(file)
        // Read from the .cs3 itself: class-loader lookups would search the host classpath first.
        val manifest = ZipFile(file).use { zip ->
            val entry = zip.getEntry("manifest.json") ?: error("${file.name} has no manifest.json")
            zip.getInputStream(entry).use { Json.mapper.readValue(it, BasePlugin.Manifest::class.java) }
        }
        val className = manifest.pluginClassName ?: error("${file.name}: manifest.json has no pluginClassName")
        val prepared = loader.prepare(file)
        synchronized(classLoaders) { classLoaders[prepared.classLoader] = Owner(file, order) }
        var made: BasePlugin? = null
        try {
            val pluginClass = try {
                prepared.classLoader.loadClass(className)
            } catch (e: ClassNotFoundException) {
                if (prepared.notes["incomplete"] != true) throw e
                throw IllegalStateException("${file.name}: its code was only partly converted ${prepared.notes}", e)
            }
            val plugin = pluginClass.getDeclaredConstructor().newInstance() as BasePlugin
            made = plugin
            // A copy of the path of its own, equal to it everywhere: what the plugin registers carries this very string
            // (CloudStream's registerMainAPI and registerExtractorAPI copy filename into sourcePlugin), so it is told
            // from another load's of the same file.
            plugin.filename = String(file.absolutePath.toCharArray())
            // Registered first: plugins look themselves up in PluginManager while loading.
            PluginManager.onLoaded(file, manifest.name ?: file.nameWithoutExtension, manifest.version ?: 0, plugin, url, order)
            // As CloudStream's PluginManager: the plugin's own resources, before it loads.
            if (manifest.requiresResources && plugin is Plugin) plugin.resources = loader.resources(file, prepared.classLoader)
            if (plugin is Plugin) plugin.load(context()) else plugin.load()
            // What plugins that it carries inside registered is its own too: they name no file.
            val providers = APIHolder.allProviders.filter { it.sourcePlugin === plugin.filename || isOf(prepared.classLoader, it) }.toList()
            for (api in providers) if (api.sourcePlugin == null) api.sourcePlugin = plugin.filename
            val extractors = extractorApis.withLock {
                extractorApis.count { it.sourcePlugin === plugin.filename || isOf(prepared.classLoader, it) }
            }
            return LoadedPlugin(file, fingerprint, manifest, plugin, providers, extractors, prepared.notes)
        } catch (t: Throwable) {
            // Whatever it registered before failing goes, and its classes with it; another load's of the file stays.
            forget(file, prepared.classLoader, made, wholeFile = false)
            throw t
        }
    }

    /** Removes everything [loaded]'s file registered, mirroring PluginManager.unloadPlugin: the file's plugin goes. */
    fun unload(loaded: LoadedPlugin) {
        runCatching { loaded.plugin.beforeUnload() }
        forget(loaded.file, loaded.plugin.javaClass.classLoader!!, loaded.plugin, wholeFile = true)
    }

    /**
     * Removes what [loaded] registered, and nothing else: a load the engine gave up on that finished late, which another
     * load of the same file may have replaced by now (Ruling 2F-20). Its plugin's beforeUnload is the caller's to run
     * first: plugin code, which may block, so it stays outside the lock the caller holds for this (Ruling 2F-22).
     */
    fun discard(loaded: LoadedPlugin) {
        forget(loaded.file, loaded.plugin.javaClass.classLoader!!, loaded.plugin, wholeFile = false)
    }

    /**
     * Removes what was registered from [file]: with [wholeFile], everything that names it, else only what [plugin]
     * registered (its own copy of the path is in each: see [load]), which is nothing without one. Each load has a
     * class loader of its own on every platform, so what's kept by class loader is [plugin]'s alone, and what plugins
     * registered that it carries inside is told by theirs.
     */
    private fun forget(file: File, classLoader: ClassLoader, plugin: BasePlugin?, wholeFile: Boolean) {
        val path = file.absolutePath
        val owner = plugin?.filename
        val registered: (String?, Any) -> Boolean = { source, part ->
            (if (wholeFile) source == path else owner != null && source === owner) || isOf(classLoader, part)
        }
        synchronized(classLoaders) { classLoaders[classLoader]?.gone = true }
        if (plugin != null) PluginManager.onUnloaded(file, plugin)
        APIHolder.apis.filter { registered(it.sourcePlugin, it) }.forEach { APIHolder.removePluginMapping(it) }
        APIHolder.allProviders.withLock { APIHolder.allProviders.removeAll { registered(it.sourcePlugin, it) } }
        extractorApis.withLock { extractorApis.removeAll { registered(it.sourcePlugin, it) } }
        // Listeners it left on app-wide events and preferences would keep its classes in memory.
        (loader.carried(classLoader) + classLoader).forEach { Event.removeObserversFrom(it) }
        loader.forget(classLoader)
        JacksonCaches.clear(com.lagradost.cloudstream3.mapper)
        // Desktop and iOS class loaders hold the converted jar open (a locked file on Windows).
        (classLoader as? java.io.Closeable)?.close()
    }

    private companion object {
        /** Each load's place in the order loads began, for PluginManager (Ruling 2F-20). */
        val loads = AtomicLong()

        /** Frames from these are never plugin code, which saves class lookups. */
        val HOST_PACKAGES = listOf(
            "java.", "javax.", "jdk.", "sun.", "kotlin.", "kotlinx.", "android.", "androidx.", "com.android.",
            "dalvik.", "libcore.", "okhttp3.", "okio.", "com.fasterxml.", "org.jsoup.", "io.flutter.",
            "dev.akash.cs3engine.", "com.lagradost.nicehttp.",
        )
    }
}
