package dev.akash.skyplayer.cs3

import java.nio.charset.Charset
import org.junit.Assert.assertEquals
import org.junit.Test
import org.mozilla.universalchardet.UniversalDetector

class SubtitleCharsetTest {
    private fun String.of(charset: String) = toByteArray(Charset.forName(charset))

    @Test
    fun `what was named counts, whatever the bytes look like`() {
        assertEquals("مرحبا", textOf("مرحبا".of("windows-1256"), "windows-1256"))
        assertEquals("Привіт", textOf("Привіт".of("windows-1251"), " CP1251 "))
        // The bytes are good UTF-8 too.
        assertEquals("Ð¯", textOf("Я".of("UTF-8"), "ISO-8859-1").replace("\u00AF", "¯"))
    }

    @Test
    fun `a name that nobody knows is as good as none`() {
        for (name in listOf("", "auto", "windows 1251!", "x-user-defined-99")) {
            assertEquals(name, "Grüße", textOf("Grüße".of("UTF-8"), name))
        }
    }

    @Test
    fun `a byte order mark tells the encoding, and is no text`() {
        for (charset in listOf("UTF-8", "UTF-16LE", "UTF-16BE")) {
            assertEquals(charset, "Grüße, 世界", textOf("\uFEFFGrüße, 世界".of(charset), null).trimStart('\uFEFF'))
        }
    }

    @Test
    fun `UTF-16 without a mark is seen by its zeros`() {
        for (charset in listOf("UTF-16LE", "UTF-16BE")) {
            // The low byte of 一, 最, 言 and of the wide blank is a zero, too.
            for (line in listOf("Grüße, Привет", "一个最好的　语言，一言为定")) {
                val text = "1\r\n00:00:01,000 --> 00:00:02,000\r\n$line\r\n"
                assertEquals(charset, text, textOf(text.of(charset), null))
            }
        }
    }

    @Test
    fun `good UTF-8 is never taken for anything else`() {
        for (text in listOf("é", "Я", "naïve café", "世界", "\uD83D\uDE00 e\u0301 \u200Fשלום\u200F", "plain")) {
            assertEquals(text, textOf(text.of("UTF-8"), null))
        }
    }

    @Test
    fun `a file cut off within a letter, or with a broken one, stays UTF-8`() {
        val text = "Всё это уже было, и не один раз, поверьте мне. ".repeat(4).of("UTF-8")
        assertEquals("Всё это", textOf(text.copyOf(text.size - 2), null).take(7))
        text[20] = 0x20
        assertEquals("Всё это", textOf(text, null).take(7))
    }

    @Test
    fun `old Russian files are read, also those the detector takes for a Macintosh's`() {
        val long = "Это русская реплика, я тебя вижу. Где ты был вчера вечером? Почему не позвонил?"
        assertEquals(long, textOf(long.of("windows-1251"), null))
        for (short in listOf("Сколько это стоит?", "Открой дверь.", "Русский субтитр номер один")) {
            val bytes = short.of("windows-1251")
            val detector = UniversalDetector().apply { handleData(bytes, 0, bytes.size) }
            detector.dataEnd()
            assertEquals("MACCYRILLIC", detector.detectedCharset)
            assertEquals(short, textOf(bytes, null))
        }
    }

    @Test
    fun `other old files are told apart as CloudStream does`() {
        val texts = mapOf(
            "GB18030" to "我们明天早上八点在车站见面，然后一起去北京。你觉得怎么样？",
            "Shift_JIS" to "明日の朝八時に駅で会いましょう。それから一緒に行きます。",
            "EUC-KR" to "내일 아침 여덟 시에 역에서 만나요. 그리고 같이 갑시다.",
            "windows-1252" to "Où étais-tu hier soir ? J’ai essayé de t’appeler à la maison, près du château.",
        )
        for ((charset, text) in texts) assertEquals(charset, text, textOf(text.of(charset), null))
    }

    @Test
    fun `old Greek files keep their capital letters with an accent`() {
        val text = "Άννα, πού ήσουν χθες το βράδυ; Δεν μπορώ να το πιστέψω. Όλα θα πάνε καλά."
        for (charset in listOf("windows-1253", "ISO-8859-7")) assertEquals(charset, text, textOf(text.of(charset), null))
        val quoted = "$text Είπε “ναι” και έφυγε."
        assertEquals(quoted, textOf(quoted.of("windows-1253"), null))
    }

    @Test
    fun `the language tells where the detector can't`() {
        val texts = listOf(
            Triple("Arabic", "windows-1256", "أين كنت الليلة الماضية؟ لا أصدق أن هذا قد حدث."),
            Triple("fa", "windows-1256", "لطفا بشين و همه چيز رو بهم بگو."),
            Triple("tur", "windows-1254", "Lütfen otur ve bana her şeyi anlat. İyi geceler."),
            Triple("pl", "windows-1250", "Gdzie byłeś wczoraj wieczorem? Nie mogę w to uwierzyć."),
            Triple("cs-CZ", "windows-1250", "Nemůžu tomu uvěřit, že se to stalo."),
            Triple("lt", "windows-1257", "Kur tu buvai vakar vakare? Ačiū, ašarą šluostė žmogus."),
        )
        for ((language, charset, text) in texts) {
            assertEquals(language, text, textOf(text.of(charset), null, language))
            assertEquals("$language, in UTF-8", text, textOf(text.of("UTF-8"), null, language))
        }
        val russian = "Это русская реплика, я тебя вижу. Где ты был вчера вечером?"
        for (language in listOf("ru", "sr", null, "?")) assertEquals(russian, textOf(russian.of("windows-1251"), null, language))
    }

    @Test
    fun `a mark counts for more than a setting for all files`() {
        for (charset in listOf("UTF-8", "UTF-16LE")) {
            assertEquals("Grüße, 世界", textOf("\uFEFFGrüße, 世界".of(charset), "windows-1256").trimStart('\uFEFF'))
        }
    }

    @Test
    fun `nothing at all is read as nothing`() = assertEquals("", textOf(ByteArray(0), null))
}
