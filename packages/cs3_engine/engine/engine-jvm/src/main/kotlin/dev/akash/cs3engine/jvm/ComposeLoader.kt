package dev.akash.cs3engine.jvm

import java.io.File
import java.io.IOException
import java.net.URLClassLoader
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.ZipFile

/**
 * Compose, for the extensions that draw their settings screen with it (the module compose-screens): one for all of
 * them, between the engine's classes and each extension's loader, made when the first asks for it. Its jars have a
 * folder of their own, so that an engine without such an extension opens none of them.
 */
internal class ComposeLoader(jars: List<File>, parent: ClassLoader) :
    URLClassLoader(jars.map { it.toURI().toURL() }.toTypedArray(), parent) {

    /** The class [name], or null for one that these jars don't have. */
    fun find(name: String): Class<*>? = try {
        loadClass(name)
    } catch (e: ClassNotFoundException) {
        null
    }

    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        // What is here is never the parent's: it would make up an empty class for a name of AndroidX's.
        if (OWN.none { name.startsWith(it) }) return super.loadClass(name, resolve)
        return synchronized(getClassLoadingLock(name)) { findLoadedClass(name) ?: findClass(name) }
    }

    companion object {
        /** An extension that names this one draws a screen with Compose. Many others name a mark of its compiler's. */
        private const val SCREEN = "androidx/compose/ui/platform/ComposeView"

        /** What an extension gets from here; and what these jars bring for themselves. */
        private val GIVEN = listOf("androidx.compose.", "androidx.activity.compose.")
        private val OWN = GIVEN + listOf("androidx.collection.", "dev.akash.cs3engine.compose.")

        fun gives(className: String): Boolean = GIVEN.any { className.startsWith(it) }

        /** The jars beside the engine's own ones, or none: an engine that runs from its classes. */
        fun jars(): List<File> = try {
            val engine = File(ComposeLoader::class.java.protectionDomain.codeSource.location.toURI())
            File(engine.parentFile, "compose").listFiles { file -> file.name.endsWith(".jar") }.orEmpty().sorted()
        } catch (e: Exception) {
            emptyList()
        }

        /** Whether the code in [files], extensions or DEX files, has a screen drawn with Compose, and not a Compose of its own. */
        fun isFor(files: List<File>): Boolean = files.any { file ->
            try {
                anyDex(file) { names(it, "L$SCREEN;") }
            } catch (e: IOException) {
                false
            } catch (e: RuntimeException) {
                false // No DEX file that Android would read.
            }
        }

        private fun anyDex(file: File, test: (ByteArray) -> Boolean): Boolean {
            val isZip = file.inputStream().use { it.read() == 'P'.code }
            if (!isZip) return test(file.readBytes())
            return ZipFile(file).use { zip ->
                zip.entries().asSequence().filter { it.name.endsWith(".dex") }.any { entry -> test(zip.getInputStream(entry).use { it.readBytes() }) }
            }
        }

        /** Whether [text] (ASCII) is one of the strings of [dex], which are sorted: a few are looked at, not all. */
        internal fun names(dex: ByteArray, text: String): Boolean {
            val header = ByteBuffer.wrap(dex).order(ByteOrder.LITTLE_ENDIAN)
            val ids = header.getInt(0x3C)
            var low = 0
            var high = header.getInt(0x38) - 1
            while (low <= high) {
                val middle = (low + high) ushr 1
                val order = compare(dex, header.getInt(ids + 4 * middle), text)
                if (order == 0) return true
                if (order < 0) low = middle + 1 else high = middle - 1
            }
            return false
        }

        private fun compare(dex: ByteArray, string: Int, text: String): Int {
            var at = string
            while (dex[at++] < 0) Unit // Its length, seven bits a byte.
            for (letter in text) {
                val byte = dex[at++].toInt() and 0xFF
                // 0 ends a string; one inside it is written as C0 80, and still sorts first.
                val found = if (byte == 0xC0) 0 else byte
                if (found != letter.code) return found - letter.code
            }
            return dex[at].toInt() and 0xFF
        }
    }
}
