package dev.akash.cs3engine.jvm

import android.content.res.Resources
import dev.akash.cs3engine.PluginLoader
import dev.akash.cs3engine.PreparedPlugin
import dev.akash.cs3engine.stubs.DexLoading
import dev.akash.cs3engine.stubs.FilePreferences
import java.io.File
import java.util.Collections
import java.util.WeakHashMap
import java.util.concurrent.ConcurrentHashMap

/** Desktop and iOS: DEX → JVM classes, then a per-plugin class loader over the result. */
class JvmPluginLoader(private val cacheDir: File, private val composeJars: () -> List<File> = ComposeLoader::jars) : PluginLoader {
    // Conversions done ahead of loading, by file version, for prepare to pick up: looking one
    // up again means hashing the file.
    private val converted = ConcurrentHashMap<String, Dex2Jar.Result>()

    // The framework classes extensions mention, made once for all of them (see FrameworkClassLoader).
    private val framework = FrameworkClassLoader(javaClass.classLoader)

    // Compose for the extensions with a screen drawn with it, made once for all of them (see ComposeLoader).
    private val compose by lazy { composeJars().takeIf { it.isNotEmpty() }?.let { ComposeLoader(it, framework) } }

    // The loaders of code that extensions loaded themselves, for as long as something uses them.
    private val carried = Collections.synchronizedSet(Collections.newSetFromMap(WeakHashMap<PluginClassLoader, Boolean>()))

    init {
        val ownCode = OwnCode()
        DexLoading.install(ownCode)
        // Each is marked as it is used: the others are those of extensions that are gone, or have changed since.
        val unused = System.currentTimeMillis() - 30L * 24 * 60 * 60 * 1000
        ownCode.folder().listFiles { file -> file.lastModified() < unused }?.forEach { it.delete() }
    }

    /**
     * Code an extension loads itself: converted as an extension is, under the loader it names. One that names the
     * app's, or none, gets the framework classes as every extension does. What it is given in memory is kept beside
     * the conversions, not among them: Dex2Jar prunes what it doesn't know there.
     */
    private inner class OwnCode : DexLoading.Loader {
        private val ours = generateSequence(javaClass.classLoader) { it.parent }.toSet()

        override fun load(dex: List<File>, parent: ClassLoader?): ClassLoader {
            val conversions = dex.map { Dex2Jar.convert(it, cacheDir) }
            val under = if (parent == null || parent in ours) framework else parent
            return PluginClassLoader(conversions.map { it.jar }, dex, under, conversions.flatMapTo(HashSet()) { it.interfaces }, ::compose, carrier() ?: under)
                .also { carried += it }
        }

        /** The loader of the extension's code that asks for this. */
        private fun carrier(): ClassLoader? = StackWalker.getInstance(StackWalker.Option.RETAIN_CLASS_REFERENCE).walk { frames ->
            frames.map { it.declaringClass.classLoader }.filter { it is PluginClassLoader }.findFirst().orElse(null)
        }

        override fun folder() = File(cacheDir.absoluteFile.parentFile, "dex-loaded")
    }

    override fun convert(file: File) {
        // Loads of one file at once: keep the result of the one that converted it, for its notes.
        converted.merge(version(file), Dex2Jar.convert(file, cacheDir)) { old, new -> if (old.cached) new else old }
    }

    /** The .cs3's resources.arsc and compiled XML, read by the stand-ins (the spec's "Resources"). */
    override fun resources(file: File, classLoader: ClassLoader): Resources = Resources.of(file, classLoader)

    override fun prepare(file: File): PreparedPlugin {
        val conversion = converted.remove(version(file)) ?: Dex2Jar.convert(file, cacheDir)
        return PreparedPlugin(PluginClassLoader(conversion.jar, file, framework, conversion.interfaces, ::compose), conversion.notes())
    }

    override fun carried(classLoader: ClassLoader): List<ClassLoader> = synchronized(carried) { carried.toList() }.filter { loader ->
        loader !== classLoader && generateSequence<ClassLoader>(loader) { (it as? PluginClassLoader)?.carrier ?: it.parent }.any { it === classLoader }
    }

    override fun forget(classLoader: ClassLoader) {
        val own = carried(classLoader)
        (own + classLoader).forEach(FilePreferences::removeListenersFrom)
        own.forEach { (it as PluginClassLoader).close() }
    }

    private fun version(file: File) = "${file.absolutePath}:${file.length()}:${file.lastModified()}"
}
