package dev.akash.skyplayer.cs3

import dev.akash.skyplayer.tracks.languageTagOf
import java.nio.charset.Charset
import org.mozilla.universalchardet.UniversalDetector

private val WINDOWS_1251: Charset = Charset.forName("windows-1251")

/** The commonest of the old encodings. It has a letter for nearly every byte. */
private val WINDOWS_1252: Charset = Charset.forName("windows-1252")

/** What the detector gets to see, from shortly before the first letter that isn't ASCII. */
private const val ENOUGH = 128 * 1024

/**
 * A subtitle file's text, by CloudStream's rules (GPL-3.0, `CustomSubtitleDecoderFactory.kt:198-228`,
 * `getStr`); FORK.md says what differs. [charset] is the one that somebody named, for all files perhaps: one with
 * a mark knows better. Without it, or where nobody knows that name, the file itself has to tell. Where that is hard,
 * the [language] helps that its source gives for it.
 */
internal fun textOf(bytes: ByteArray, charset: String?, language: String? = null): String =
    String(bytes, byMark(bytes) ?: charset?.let(::charsetNamed) ?: byZeros(bytes) ?: byLetters(bytes, language))

private fun charsetNamed(name: String): Charset? = runCatching { Charset.forName(name.trim()) }.getOrNull()

/** The byte order mark. */
internal fun byMark(bytes: ByteArray): Charset? {
    fun at(place: Int) = bytes.getOrElse(place) { 0 }.toInt() and 0xff
    return when {
        at(0) == 0xef && at(1) == 0xbb && at(2) == 0xbf -> Charsets.UTF_8
        at(0) == 0xff && at(1) == 0xfe -> Charsets.UTF_16LE
        at(0) == 0xfe && at(1) == 0xff -> Charsets.UTF_16BE
        else -> null
    }
}

/** The digits of the times have a zero beside them in UTF-16. */
private fun byZeros(bytes: ByteArray): Charset? {
    val zeros = Zeros(bytes, bytes.size)
    return when {
        !zeros.areInEverySecond || maxOf(zeros.even, zeros.odd) <= zeros.size / 8 -> null
        zeros.odd > zeros.even -> Charsets.UTF_16LE
        else -> Charsets.UTF_16BE
    }
}

/** The zeros in the first [size] bytes of a file, 1024 at most, by whether their place is even or odd. */
internal class Zeros(bytes: ByteArray, size: Int) {
    val size = minOf(size, 1024)
    val even = (0 until this.size step 2).count { bytes[it] == 0.toByte() }
    val odd = (1 until this.size step 2).count { bytes[it] == 0.toByte() }

    /** As in UTF-16. A few may stand in the other places: 一, the commonest sign in Chinese, is U+4E00. */
    val areInEverySecond get() = minOf(even, odd) * 4 <= maxOf(even, odd)
}

/** The old encoding of a language that the detector doesn't know. It takes Arabic for Cyrillic, and Polish for French. */
private fun byLanguage(said: String?): Charset? {
    val name = when (languageTagOf(said)?.substringBefore('-')) {
        "ar", "fa", "ur" -> "windows-1256"
        "tr" -> "windows-1254"
        "pl", "cs", "sk", "hu", "ro", "hr", "sl", "bs" -> "windows-1250"
        "et", "lv", "lt" -> "windows-1257"
        "vi" -> "windows-1258"
        else -> return null
    }
    return charsetNamed(name)
}

private val GREEK = listOf("windows-1253", "ISO-8859-7")

/** The detector doesn't tell the two apart. They differ in Ά: in the second it is what is ¶ in the first, which nobody writes. */
private fun greek(bytes: ByteArray): String = GREEK[if (bytes.any { it == 0xb6.toByte() }) 1 else 0]

private fun byLetters(bytes: ByteArray, language: String?): Charset {
    val first = bytes.indexOfFirst { it < 0 }
    if (first < 0 || isUtf8(bytes, first)) return Charsets.UTF_8
    byLanguage(language)?.let { return it }
    val from = maxOf(0, first - 64)
    val detector = UniversalDetector()
    detector.handleData(bytes, from, minOf(bytes.size - from, ENOUGH))
    detector.dataEnd()
    val guess = detector.detectedCharset ?: return WINDOWS_1252
    // A short Russian file looks the same to it in both, and nobody writes the other.
    if (guess.equals("MACCYRILLIC", ignoreCase = true)) return WINDOWS_1251
    if (GREEK.any { guess.equals(it, ignoreCase = true) }) return charsetNamed(greek(bytes)) ?: WINDOWS_1252
    return charsetNamed(guess) ?: WINDOWS_1252
}

/**
 * Whether what isn't ASCII is UTF-8. A few broken letters in many good ones don't count: files are cut
 * off in the middle of one, and tools have cut lines there. In no other encoding are nine of ten good.
 */
private fun isUtf8(bytes: ByteArray, first: Int): Boolean {
    var good = 0
    var bad = 0
    var i = first
    while (i < bytes.size) {
        val lead = bytes[i++].toInt() and 0xff
        if (lead < 0x80) continue
        val more = when (lead) {
            in 0xc2..0xdf -> 1
            in 0xe0..0xef -> 2
            in 0xf0..0xf4 -> 3
            else -> -1
        }
        var found = 0
        while (found < more && i < bytes.size && bytes[i].toInt() and 0xc0 == 0x80) {
            i++
            found++
        }
        when {
            found == more -> good++
            // The file ends here, and says nothing about this letter.
            i < bytes.size || more < 0 -> bad++
        }
    }
    return good >= bad * 10
}
