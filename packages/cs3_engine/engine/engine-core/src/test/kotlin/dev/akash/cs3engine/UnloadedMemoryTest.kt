package dev.akash.cs3engine

import java.io.File
import java.lang.ref.WeakReference
import java.net.URLClassLoader
import java.util.concurrent.Callable
import kotlin.concurrent.thread
import kotlin.test.Test
import kotlin.test.assertEquals
import twin.TwinPart
import twin.TwinReader
import twin.TwinTitle

/**
 * An unloaded extension leaves the memory, on Android too. A device that keeps few loaded loads most of them anew with
 * each search, and Kotlin's reflection kept every class it had looked at: some 4 MB more with each search over twenty.
 *
 * Kotlin's reflection keeps them for good only where there is no `java.lang.ClassValue`: on Android before 14, and in
 * every release for Android, whose shrinking takes it out. So each test runs twice: as the desktops and iOS have it,
 * and with that class hidden.
 */
class UnloadedMemoryTest {
    @Test
    fun `an unloaded extension that read JSON can be collected`() {
        for ((where, probe) in probes(UnloadedProbe::class.java)) assertEquals("collected", probe.call(), where)
    }

    @Test
    fun `an answer that another extension is in the middle of reading comes whole while one is unloaded`() {
        for ((where, probe) in probes(MidwayProbe::class.java)) assertEquals(WHOLE.toString(), probe.call(), where)
    }

    private fun probes(type: Class<out Callable<String>>) = listOf(
        "as on the desktops" to type.getDeclaredConstructor().newInstance(),
        "as on Android" to AndroidLike().loadClass(type.name).getDeclaredConstructor().newInstance() as Callable<*>,
    )

    /** Loads everything but Java itself anew, and has no `ClassValue`. */
    private class AndroidLike : URLClassLoader(
        System.getProperty("java.class.path").split(File.pathSeparator).map { File(it).toURI().toURL() }.toTypedArray(),
        getPlatformClassLoader(),
    ) {
        override fun loadClass(name: String, resolve: Boolean): Class<*> {
            if (name == "java.lang.ClassValue") throw ClassNotFoundException(name)
            return super.loadClass(name, resolve)
        }
    }
}

/** What [TwinReader] reads, before and after. */
private val WHOLE = List(2) { "TwinTitle(title=one, parts=[TwinPart(number=1, name=part), TwinPart(number=2, name=part)], note=none)" }

private fun Twins.reader(name: String) = load(name, TwinReader::class.java, TwinTitle::class.java, TwinPart::class.java)

private fun LoadedPlugin.read() = (plugin as Callable<*>).call() as String

/** Tells a test when [TwinPart] is made: the host's, so that every extension's has the same one. */
object Midway {
    @Volatile
    var onPart: (Int) -> Unit = {}

    fun reached(number: Int) = onPart(number)
}

/** Loads an extension, has it read, unloads it, and says whether it goes. */
internal class UnloadedProbe : Callable<String> {
    override fun call(): String {
        val gone = unloaded()
        repeat(50) {
            System.gc()
            if (gone.get() == null) return "collected"
            Thread.sleep(20)
        }
        return "still in memory"
    }

    /** In a frame of its own, which keeps nothing of it. */
    private fun unloaded(): WeakReference<ClassLoader> {
        val twins = Twins()
        val reader = twins.reader("reader")
        reader.read()
        twins.registry.unload(reader)
        return WeakReference(reader.plugin.javaClass.classLoader)
    }
}

/** Unloads one extension after the first part of what another reads, and has that one read again afterwards. */
internal class MidwayProbe : Callable<String> {
    override fun call(): String {
        val twins = Twins()
        val (reader, other) = twins.reader("reader") to twins.reader("other")
        other.read()
        var unloads = 0
        Midway.onPart = { number ->
            if (number == 1 && unloads++ == 0) thread { twins.registry.unload(other) }.join()
        }
        try {
            val answers = listOf(reader.read(), reader.read())
            check(unloads == 2) { "the other one went in the middle of the first answer" }
            return answers.toString()
        } finally {
            Midway.onPart = {}
            twins.registry.unload(reader)
        }
    }
}
