package dev.akash.cs3engine

import android.content.Context
import com.lagradost.cloudstream3.plugins.BasePlugin
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/** Loads the extensions of the package `twin` through a [registry], each with classes of its own, as a .cs3's are. */
internal class Twins {
    /** Defines [own] itself, as each plugin's class loader does. */
    private class OwnLoader(private val own: Set<String>) : ClassLoader(Twins::class.java.classLoader) {
        override fun loadClass(name: String, resolve: Boolean): Class<*> {
            if (name !in own) {
                if (name.startsWith("twin.")) throw ClassNotFoundException(name)
                return super.loadClass(name, resolve)
            }
            findLoadedClass(name)?.let { return it }
            val code = getResourceAsStream(name.replace('.', '/') + ".class")!!.use { it.readBytes() }
            return defineClass(name, code, 0, code.size)
        }
    }

    /** The classes the next plugin brings along. */
    private var own = emptySet<String>()

    /** The loaders of code that a plugin loaded itself, by the plugin's; it named the engine's as their parent. */
    private val inside = HashMap<ClassLoader, List<ClassLoader>>()

    val registry = PluginRegistry(object : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(OwnLoader(own))

        override fun carried(classLoader: ClassLoader) = inside[classLoader].orEmpty()
    }) { Context() }

    /** Loads [type] as code that [plugin] loads itself. */
    fun <T> carry(plugin: BasePlugin, type: Class<T>): Class<*> {
        val loader = OwnLoader(setOf(type.name))
        inside.merge(plugin.javaClass.classLoader, listOf(loader)) { old, new -> old + new }
        return loader.loadClass(type.name)
    }

    /** Loads [plugin] as an extension of [name], which takes [more] along. */
    fun load(name: String, plugin: Class<*>, vararg more: Class<*>): LoadedPlugin {
        own = (more.asList() + plugin).mapTo(HashSet()) { it.name }
        val file = File.createTempFile(name, ".cs3").apply { deleteOnExit() }
        ZipOutputStream(file.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("manifest.json"))
            zip.write("""{"name":"$name","pluginClassName":"${plugin.name}","version":1}""".toByteArray())
            zip.closeEntry()
        }
        return registry.load(file, null)
    }
}
