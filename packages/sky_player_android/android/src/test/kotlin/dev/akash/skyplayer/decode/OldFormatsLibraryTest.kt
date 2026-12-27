package dev.akash.skyplayer.decode

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The libraries in jniLibs are built by hand, with tool/old_formats/build.sh. These look at what is there: that it is
 * what the recipe made last, and that it is as a library has to be that reads films from strangers.
 */
class OldFormatsLibraryTest {
    private val jniLibs = File("src/main/jniLibs")
    private val recipe = File("../tool/old_formats")
    private val info = File(recipe, "BUILD-INFO.txt").readLines()

    /** The ABIs that the app is released for, and the number that ELF has for each. */
    private val machines = mapOf("arm64-v8a" to 183, "armeabi-v7a" to 40, "x86_64" to 62)

    private fun sumOf(bytes: ByteArray) =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    private fun eachLibrary(check: (abi: String, library: Elf) -> Unit) {
        for (abi in machines.keys) check(abi, Elf(File(jniLibs, "$abi/$NAME").readBytes()))
    }

    @Test
    fun `there is one for each ABI of the app and nothing else`() {
        val there = jniLibs.walk().filter { it.isFile && !it.isHidden }.map { it.relativeTo(jniLibs).path }.toSet()
        assertEquals(machines.keys.map { "$it/$NAME" }.toSet(), there)
        eachLibrary { abi, library -> assertEquals(abi, machines[abi], library.machine) }
    }

    @Test
    fun `they are the ones that the recipe has made`() {
        val made = info.mapNotNull { LINE.matchEntire(it)?.destructured }
            .associate { (bytes, sum, name) -> name to (bytes.toLong() to sum) }
        assertEquals(machines.keys.map { "$it/$NAME" }.toSet(), made.keys)
        for ((name, told) in made) {
            val bytes = File(jniLibs, name).readBytes()
            assertEquals(name, told, bytes.size.toLong() to sumOf(bytes))
        }
    }

    @Test
    fun `the recipe and our code are still what made them, else build again`() {
        val from = info.mapNotNull { SOURCE.matchEntire(it)?.destructured }.associate { (sum, name) -> name to sum }
        assertEquals(setOf("build.sh", "exports.map", "old_formats.h", "decoder.c", "deinterlace.c", "paint.c", "sound.c", "jni.c"), from.keys)
        assertEquals(from, from.keys.associateWith { sumOf(File(recipe, it).readBytes()) })
    }

    /** NextLib's FFmpeg is in the same process. A name that both have could lead from one into the other. */
    @Test
    fun `nobody sees anything of them but what Kotlin calls`() = eachLibrary { abi, library ->
        val seen = library.exported
        assertTrue("$abi: $seen", "JNI_OnLoad" in seen && seen.any { it.startsWith(JAVA) })
        assertEquals(abi, emptyList<String>(), seen.filterNot { it == "JNI_OnLoad" || it.startsWith(JAVA) })
        // Nor do they take FFmpeg's from another library.
        assertEquals(abi, setOf("libandroid.so", "libdl.so", "libm.so", "libc.so"), library.needed)
        assertEquals(abi, emptyList<String>(), library.missing.filter { it.startsWith("av") || it.startsWith("ff_") })
    }

    @Test
    fun `they load where memory comes in pages of 16 KB`() = eachLibrary { abi, library ->
        val loads = library.segments.filter { it.type == Elf.LOAD }
        assertTrue(abi, loads.isNotEmpty())
        for (load in loads) {
            assertTrue("$abi: aligned to ${load.align}", load.align >= PAGE && load.align % PAGE == 0L)
            assertEquals(abi, load.address % load.align, load.offset % load.align)
        }
    }

    @Test
    fun `a broken film finds nothing in them to write to or to run`() = eachLibrary { abi, library ->
        val writable = library.segments.filter { it.type == Elf.LOAD && it.canWrite }
        assertFalse("$abi: code that can be written", writable.any { it.canRun })
        val stack = library.segments.single { it.type == Elf.STACK }
        assertFalse("$abi: a stack that can run", stack.canRun)
        assertTrue("$abi: no RELRO", library.segments.any { it.type == Elf.RELRO })
        assertTrue("$abi: not all bound at the start", library.isBoundAtStart)
        assertFalse("$abi: code that is changed while it loads", library.changesItsCode)
        assertTrue("$abi: no guard on the stack", "__stack_chk_fail" in library.missing)
    }

    private companion object {
        const val NAME = "libskyold.so"
        const val JAVA = "Java_dev_akash_skyplayer_"
        const val PAGE = 16L * 1024
        val LINE = Regex("(\\d+) ([0-9a-f]{64}) (\\S+)")
        val SOURCE = Regex("([0-9a-f]{64}) [ *](\\S+)")
    }
}

/** As much of a library's ELF file as these tests ask for. */
private class Elf(bytes: ByteArray) {
    class Segment(val type: Int, flags: Int, val offset: Long, val address: Long, val size: Long, val align: Long) {
        val canRun = flags and 1 != 0
        val canWrite = flags and 2 != 0
    }

    private val file = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
    private val is64 = bytes[4].toInt() == 2
    private val word = if (is64) 8 else 4

    init {
        require(file.getInt(0) == 0x464c457f) { "not an ELF file" }
    }

    /** An address or a size, which are as long as the processor's words. */
    private fun word(at: Int): Long = if (is64) file.getLong(at) else file.getInt(at).toLong() and 0xffffffffL
    private fun short(at: Int): Int = file.getShort(at).toInt() and 0xffff

    val machine = short(18)

    val segments: List<Segment> = run {
        val from = word(if (is64) 32 else 28).toInt()
        val size = short(if (is64) 54 else 42)
        List(short(if (is64) 56 else 44)) { from + it * size }.map { at ->
            if (is64) {
                Segment(file.getInt(at), file.getInt(at + 4), word(at + 8), word(at + 16), word(at + 32), word(at + 48))
            } else {
                Segment(file.getInt(at), file.getInt(at + 24), word(at + 4), word(at + 8), word(at + 16), word(at + 28))
            }
        }
    }

    private fun offsetOf(address: Long): Int {
        val load = segments.first { it.type == LOAD && address in it.address..<it.address + it.size }
        return (address - load.address + load.offset).toInt()
    }

    /** What the library tells the one that loads it: pairs of a kind and a value. */
    private val dynamic: List<Pair<Long, Long>> = run {
        val from = segments.single { it.type == DYNAMIC }.offset.toInt()
        generateSequence(from) { it + 2 * word }.map { word(it) to word(it + word) }.takeWhile { it.first != 0L }.toList()
    }

    private fun told(kind: Long) = dynamic.firstOrNull { it.first == kind }?.second

    private fun text(at: Long): String {
        val from = offsetOf(told(STRINGS)!!) + at.toInt()
        val end = (from..<file.limit()).first { file.get(it).toInt() == 0 }
        return String(file.array(), from, end - from, Charsets.US_ASCII)
    }

    val needed = dynamic.filter { it.first == NEEDED }.map { text(it.second) }.toSet()
    val isBoundAtStart = (told(FLAGS) ?: 0) and 8 != 0L || (told(FLAGS_1) ?: 0) and 1 != 0L
    val changesItsCode = told(TEXT_RELOCATIONS) != null || (told(FLAGS) ?: 0) and 4 != 0L

    /** The names that go in or out: each with whether it is defined here. */
    private val symbols: List<Pair<String, Boolean>> = run {
        val from = offsetOf(told(SYMBOLS)!!)
        val size = if (is64) 24 else 16
        // Nothing tells how many there are, but the linker puts their names right behind them, or their versions.
        val end = listOfNotNull(told(STRINGS), told(VERSIONS), told(HASH), told(GNU_HASH)).map(::offsetOf).filter { it > from }.min()
        (from + size..end - size step size).map { at -> text(file.getInt(at).toLong()) to (short(at + if (is64) 6 else 14) != 0) }
    }

    val exported = symbols.filter { it.second }.map { it.first }.toSet()
    val missing = symbols.filterNot { it.second }.map { it.first }.toSet()

    companion object {
        const val LOAD = 1
        const val DYNAMIC = 2
        const val STACK = 0x6474e551
        const val RELRO = 0x6474e552

        const val NEEDED = 1L
        const val HASH = 4L
        const val STRINGS = 5L
        const val SYMBOLS = 6L
        const val TEXT_RELOCATIONS = 22L
        const val FLAGS = 30L
        const val GNU_HASH = 0x6ffffef5L
        const val VERSIONS = 0x6ffffff0L
        const val FLAGS_1 = 0x6ffffffbL
    }
}
