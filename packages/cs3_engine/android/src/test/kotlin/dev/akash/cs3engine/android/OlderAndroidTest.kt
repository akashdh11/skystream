package dev.akash.cs3engine.android

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Base64
import java.util.Locale
import java.util.zip.Adler32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotEquals
import older.java.time.DateTimeException as OlderDateTimeException
import older.java.time.Instant as OlderInstant
import older.java.time.LocalDate as OlderDate
import older.java.time.ZoneId as OlderZone
import older.java.time.format.DateTimeFormatter as OlderFormatter
import older.java.util.Base64 as OlderBase64

@RunWith(RobolectricTestRunner::class)
class OlderAndroidTest {
    @get:Rule
    val folder = TemporaryFolder()

    /** A DEX by its head alone: its mark, sums that fit nothing, and something for them to be made of. */
    private fun dex(version: String) = "dex\n$version\u0000".toByteArray() + ByteArray(24) { 1 } + ByteArray(200) { it.toByte() }

    private fun extension(vararg entries: Pair<String, ByteArray>): File {
        val file = folder.newFile()
        ZipOutputStream(file.outputStream()).use { zip ->
            for ((name, bytes) in entries) { zip.putNextEntry(ZipEntry(name)); zip.write(bytes); zip.closeEntry() }
        }
        file.setReadOnly()
        return file
    }

    private fun read(file: File) = ZipFile(file).use { zip -> zip.entries().asSequence().associate { it.name to zip.getInputStream(it).readBytes() } }
    private fun copies() = File(folder.root, "copies")

    @Test
    fun `a code file made for Android 8 is told as Android 7's, with its sums made anew and all else as it was`() {
        val rest = "{\"name\":\"A\"}".toByteArray()
        val file = extension("manifest.json" to rest, "classes.dex" to dex("038"), "classes2.dex" to dex("035"))
        val code = OlderAndroid.code(file, copies())
        assertNotEquals(file, code)
        val had = read(code)
        assertEquals(setOf("manifest.json", "classes.dex", "classes2.dex"), had.keys)
        assertContentEquals(rest, had["manifest.json"])
        assertContentEquals(dex("035"), had["classes2.dex"])
        val made = had.getValue("classes.dex")
        assertEquals("037", String(made, 4, 3))
        assertContentEquals(MessageDigest.getInstance("SHA-1").digest(made.copyOfRange(32, made.size)), made.copyOfRange(12, 32))
        val sum = Adler32().apply { update(made, 12, made.size - 12) }.value.toInt()
        assertEquals(sum, ByteBuffer.wrap(made).order(ByteOrder.LITTLE_ENDIAN).getInt(8))
        assertContentEquals(dex("038").copyOfRange(32, made.size), made.copyOfRange(32, made.size))
    }

    @Test
    fun `a copy from an earlier run is gone at the next start`() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val left = File(context.codeCacheDir, "extensions/1f-Removed.cs3").apply { parentFile!!.mkdirs(); writeText("code") }
        OlderAndroid(context)
        assertEquals(false, left.exists())
    }

    @Test
    fun `an extension that Android 7 reads runs from its own file`() {
        val old = extension("classes.dex" to dex("035"), "classes2.dex" to dex("037"))
        assertEquals(old, OlderAndroid.code(old, copies()))
        assertEquals(false, copies().exists())
    }

    @Test
    fun `a file that is no archive stays for the loader to refuse`() {
        val file = folder.newFile().apply { writeText("no archive") }
        assertEquals(file, OlderAndroid.code(file, copies()))
    }

    @Test
    fun `two extensions of one name keep a copy each, and one loaded again leaves the copy in use alone`() {
        val a = File(folder.newFolder(), "One.cs3").also { extension("classes.dex" to dex("038")).copyTo(it) }
        val b = File(folder.newFolder(), "One.cs3").also { extension("classes.dex" to dex("039")).copyTo(it) }
        val first = OlderAndroid.code(a, copies())
        val open = first.inputStream()
        val before = first.readBytes()
        assertNotEquals(first, OlderAndroid.code(b, copies()))
        assertEquals(first, OlderAndroid.code(a, copies()))
        assertContentEquals(before, open.use { it.readBytes() })
        assertEquals(2, copies().list()!!.size)
    }

    @Test
    fun `the file with Java's newer classes is made of the sources beside it`() {
        val root = File("../older_java")
        val sum = MessageDigest.getInstance("SHA-256")
        root.walkTopDown().filter { it.extension == "java" }.map { it.relativeTo(root).path }.sorted().forEach { sum.update(File(root, it).readBytes()) }
        val made = ZipFile("src/main/assets/older_java.jar").use { zip -> zip.getInputStream(zip.getEntry("sources")).readBytes().decodeToString().trim() }
        assertEquals(sum.digest().joinToString("") { "%02x".format(it) }, made, "run tool/build_older_java.sh")
    }

    @Test
    fun `Base64 reads and writes as Java's own`() {
        val all = ByteArray(256) { it.toByte() }
        for (length in listOf(0, 1, 2, 3, 57, 58, 256)) {
            val bytes = all.copyOf(length)
            for ((java, ours) in listOf(Base64.getEncoder() to OlderBase64.getEncoder(), Base64.getUrlEncoder() to OlderBase64.getUrlEncoder())) {
                assertEquals(java.encodeToString(bytes), ours.encodeToString(bytes))
                assertContentEquals(java.withoutPadding().encode(bytes), ours.withoutPadding().encode(bytes))
            }
            for (text in listOf(Base64.getEncoder().encodeToString(bytes), Base64.getEncoder().withoutPadding().encodeToString(bytes))) {
                assertContentEquals(bytes, OlderBase64.getDecoder().decode(text))
                assertContentEquals(bytes, OlderBase64.getUrlDecoder().decode(text.replace('+', '-').replace('/', '_')))
            }
            assertContentEquals(bytes, OlderBase64.getMimeDecoder().decode(Base64.getMimeEncoder().encode(bytes)))
        }
    }

    @Test
    fun `Base64 refuses what Java's own refuses`() {
        for (text in listOf("c2t5\n", "c2 t5", "-_-_", "c", "c2=5", "c2t5=")) {
            assertFailsWith<IllegalArgumentException>(text) { Base64.getDecoder().decode(text) }
            assertFailsWith<IllegalArgumentException>(text) { OlderBase64.getDecoder().decode(text) }
        }
        assertFailsWith<IllegalArgumentException> { OlderBase64.getUrlDecoder().decode("+/+/") }
    }

    @Test
    fun `dates count and read as Java's own`() {
        for (day in listOf(0L, -1L, 20_450L, 19_782L, 11_016L, -141_428L, -700_000L)) {
            val java = LocalDate.ofEpochDay(day)
            val ours = OlderDate.ofEpochDay(day)
            assertEquals(java.toString(), ours.toString())
            assertEquals(listOf(java.year, java.monthValue, java.dayOfMonth), listOf(ours.year, ours.monthValue, ours.dayOfMonth))
            for (n in listOf(1L, 30L, 366L)) assertEquals(java.minusDays(n).toString(), ours.minusDays(n).toString())
            for (n in listOf(1L, 4L, 13L)) {
                assertEquals(java.minusYears(n).toString(), ours.minusYears(n).toString())
                assertEquals(java.plusMonths(n).toString(), ours.plusMonths(n).toString())
            }
            assertEquals(day, OlderDate.of(java.year, java.monthValue, java.dayOfMonth).toEpochDay())
            assertEquals(java.format(DateTimeFormatter.ISO_DATE), ours.format(OlderFormatter.ISO_DATE))
        }
        assertEquals(LocalDate.now().toString(), OlderDate.now().toString())
        assertFailsWith<OlderDateTimeException> { OlderDate.of(2025, 2, 29) }
    }

    @Test
    fun `a moment is written as Java's own writes it, in its zone`() {
        for (zone in listOf("Asia/Kolkata", "America/New_York", "UTC")) for (millis in listOf(0L, 1_766_900_000_123L, -86_400_001L)) {
            val java = Instant.ofEpochMilli(millis)
            val ours = OlderInstant.ofEpochMilli(millis)
            assertEquals(java.atZone(ZoneId.of(zone)).year, ours.atZone(OlderZone.of(zone)).year)
            for (pattern in listOf("dd/MM/yyyy HH:mm:ss", "uuuu-MM-dd'T'HH:mm:ss.SSSXXX", "EEE, d MMM yyyy", "h:mm a", "yyyyMMdd")) {
                assertEquals(
                    DateTimeFormatter.ofPattern(pattern, Locale.US).withZone(ZoneId.of(zone)).format(java),
                    OlderFormatter.ofPattern(pattern, Locale.US).withZone(OlderZone.of(zone)).format(ours), "$pattern $zone",
                )
            }
        }
        assertEquals(Instant.ofEpochSecond(1_766_900_000).toString(), OlderInstant.ofEpochSecond(1_766_900_000).toString())
        assertEquals(ZoneId.systemDefault().id, OlderZone.systemDefault().id)
        assertFailsWith<OlderDateTimeException> { OlderFormatter.ofPattern("yyyy").format(OlderInstant.now()) }
        assertFailsWith<OlderDateTimeException> { OlderDate.now().format(OlderFormatter.ofPattern("HH:mm")) }
        assertFailsWith<IllegalArgumentException> { OlderFormatter.ofPattern("yyyy-MM-dd n") }
    }
}
