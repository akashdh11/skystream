package dev.akash.cs3engine

import com.lagradost.cloudstream3.APIHolder
import com.lagradost.cloudstream3.MainActivityEvents
import com.lagradost.cloudstream3.plugins.BasePlugin
import java.io.File
import java.util.concurrent.Callable
import kotlin.test.Test
import kotlin.test.assertEquals
import twin.TwinCaller
import twin.TwinCarrier
import twin.TwinHelper
import twin.TwinInside
import twin.TwinPlugin

/** Whose code a stack passed through, when two extensions have classes of the same names. */
class PluginOwnerTest {
    private val twins = Twins()
    private val registry = twins.registry

    private fun load(name: String, vararg more: Class<*>) = twins.load(name, TwinPlugin::class.java, *more)

    /** An error out of [plugin]'s own code. */
    private fun errorOf(plugin: LoadedPlugin) = (plugin.plugin as Callable<*>).call() as Throwable

    @Test
    fun `the one that is loaded, not one that was unloaded and is still in memory`() {
        val loaded = load("loaded")
        // Several, because the order in which a map gives its class loaders follows no rule.
        val gone = List(8) { load("gone").also(registry::unload) }
        assertEquals(loaded.file, registry.pluginIn(errorOf(loaded)))
        // A thread of an unloaded one may still run: with nothing loaded, the last of them.
        registry.unload(loaded)
        assertEquals(gone.last().file, registry.pluginIn(errorOf(loaded)))
        assertEquals(8, gone.count { registry.pluginOf(it.plugin.javaClass) == it.file })
    }

    @Test
    fun `of two that are loaded, the last`() {
        val loaded = List(8) { load("twin") }
        assertEquals(loaded.last().file, registry.pluginIn(errorOf(loaded.last())))
        loaded.forEach(registry::unload)
    }

    @Test
    fun `of two that are loaded, the one at work goes before the last, but not one that is gone`() {
        val (first, second, last) = List(3) { load("twin") }
        val atWork = { file: File -> if (file == second.file) 0 else 1 }
        assertEquals(second.file, registry.pluginIn(errorOf(last), atWork))
        registry.unload(second)
        assertEquals(last.file, registry.pluginIn(errorOf(last), atWork))
        listOf(first, last).forEach(registry::unload)
    }

    @Test
    fun `what a plugin loads itself is the plugin's, whatever parent it named, and goes with it`() {
        val other = load("other")
        val before = APIHolder.allProviders.size
        Carrying.inside = { plugin -> twins.carry(plugin, TwinInside::class.java) }
        val carrier = twins.load("carrier", TwinCarrier::class.java)
        val inside = carrier.providers.single()
        assertEquals("Inside", inside.name)
        assertEquals(carrier.file.absolutePath, inside.sourcePlugin)
        assertEquals(carrier.file, registry.pluginOf(inside.javaClass))
        assertEquals(carrier.file, registry.pluginIn((inside as Callable<*>).call() as Throwable))
        assertEquals(1, MainActivityEvents.afterRepositoryLoadedEvent.size)
        registry.unload(other)
        assertEquals(before + 1, APIHolder.allProviders.size)
        registry.unload(carrier)
        assertEquals(before, APIHolder.allProviders.size)
        assertEquals(0, MainActivityEvents.afterRepositoryLoadedEvent.size)
    }

    @Test
    fun `a helper that two have is the one's whose own class called it`() {
        val first = load("first", TwinHelper::class.java, TwinCaller::class.java)
        val last = load("last", TwinHelper::class.java)
        val caller = first.plugin.javaClass.classLoader!!.loadClass(TwinCaller::class.java.name)
        val error = (caller.getDeclaredConstructor().newInstance() as Callable<*>).call() as Throwable
        assertEquals(TwinHelper::class.java.name, error.stackTrace.first().className)
        assertEquals(first.file, registry.pluginIn(error))
        listOf(first, last).forEach(registry::unload)
    }
}

/** How a [TwinCarrier] gets the class it carries inside: the host's, so that every extension's has the same one. */
object Carrying {
    lateinit var inside: (BasePlugin) -> Class<*>
}
