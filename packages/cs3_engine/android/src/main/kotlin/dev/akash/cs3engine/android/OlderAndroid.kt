package dev.akash.cs3engine.android

import android.content.Context
import dalvik.system.PathClassLoader
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.zip.Adler32
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipException
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/**
 * Extensions on Android 7. One in ten is built for Android 8 and later: some in a newer edition of the code file (DEX 038),
 * which Android 7 refuses unread, though none of them uses what that edition added (method handles); some with classes of
 * Java that came with Android 8, `java.util.Base64` and `java.time`.
 */
internal class OlderAndroid(private val context: Context) {
    /** Made anew at each load, so none outlives the app's run: nor the one of an extension that is gone by then. */
    private val copies = File(context.codeCacheDir, "extensions").apply { deleteRecursively() }

    /** An extension's own loader, for the .cs3 [file]. */
    fun loader(file: File): ClassLoader = PathClassLoader(code(file, copies).absolutePath, classes)

    /** The app's loader with the classes that Android 8 brought, as far as extensions use them (older_java/, tool/build_older_java.sh). */
    private val classes: ClassLoader by lazy {
        val jar = File(copies.apply { mkdirs() }, "older_java.jar")
        jar.delete()
        context.assets.open("older_java.jar").use { from -> jar.outputStream().use(from::copyTo) }
        PathClassLoader(jar.absolutePath, context.classLoader)
    }

    companion object {
        /** Android 7's newest edition of the code file. */
        private const val NEWEST = 37
        private val CODE = Regex("""classes\d*\.dex""")

        /** What Android 7 can load of [file]: itself, or where its edition is too new, a copy in [copies] that says Android 7's. */
        fun code(file: File, copies: File): File {
            try {
                ZipFile(file).use { zip ->
                    val entries = zip.entries().toList()
                    if (entries.none { CODE.matches(it.name) && zip.edition(it) > NEWEST }) return file
                    copies.mkdirs()
                    // By its whole path: two repositories may each have an extension of one name.
                    val copy = File(copies, "${Integer.toHexString(file.absolutePath.hashCode())}-${file.name}")
                    // Written beside it and then renamed: a copy that a loaded extension still reads from stays whole.
                    val made = File(copies, "${copy.name}.new")
                    made.delete()
                    ZipOutputStream(made.outputStream().buffered()).use { out ->
                        out.setMethod(ZipOutputStream.STORED)
                        for (entry in entries) {
                            val bytes = zip.getInputStream(entry).use { it.readBytes() }
                            if (CODE.matches(entry.name) && zip.edition(entry) > NEWEST) relabel(bytes)
                            out.putNextEntry(ZipEntry(entry.name).apply {
                                size = bytes.size.toLong()
                                crc = CRC32().apply { update(bytes) }.value
                            })
                            out.write(bytes)
                            out.closeEntry()
                        }
                    }
                    check(made.renameTo(copy)) { "no copy for Android 7 at $copy" }
                    return copy
                }
            } catch (_: ZipException) {
                return file
            }
        }

        /** The edition that the code file [entry] says it is: the digits after "dex\n". */
        private fun ZipFile.edition(entry: ZipEntry): Int {
            val head = ByteArray(8)
            getInputStream(entry).use { from ->
                var at = 0
                while (at < head.size) {
                    val n = from.read(head, at, head.size - at)
                    if (n < 0) return 0
                    at += n
                }
            }
            val words = String(head, Charsets.ISO_8859_1)
            return if (words.startsWith("dex\n")) words.substring(4, 7).toIntOrNull() ?: 0 else 0
        }

        /** Makes [dex] say [NEWEST], and both sums at its head anew: over all behind the first, and over all behind both. */
        private fun relabel(dex: ByteArray) {
            "0$NEWEST".toByteArray().copyInto(dex, 4)
            MessageDigest.getInstance("SHA-1").apply { update(dex, 32, dex.size - 32) }.digest().copyInto(dex, 12)
            val sum = Adler32().apply { update(dex, 12, dex.size - 12) }.value.toInt()
            ByteBuffer.wrap(dex).order(ByteOrder.LITTLE_ENDIAN).putInt(8, sum)
        }
    }
}
