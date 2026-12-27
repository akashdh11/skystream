package dev.akash.skyplayer.tracks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LanguagesTest {
    /** One line for each: what a source says, and the tag it stands for. */
    private fun assertTags(vararg expected: Pair<String?, String?>) {
        val wrong = expected.mapNotNull { (said, tag) ->
            languageTagOf(said).takeIf { it != tag }?.let { "\"$said\" is $it, not $tag" }
                ?: "\"$said\" is nothing, not $tag".takeIf { tag != null && languageTagOf(said) == null }
        }
        assertEquals(emptyList<String>(), wrong)
    }

    @Test
    fun `a language is the same however a source writes it`() = assertTags(
        "en" to "en",
        "eng" to "en",
        "EN" to "en",
        " English " to "en",
        "ger" to "de",
        "deu" to "de",
        "Deutsch" to "de",
        "por" to "pt",
        "Português" to "pt",
        "fre" to "fr",
        "Français" to "fr",
        "日本語" to "ja",
        "हिन्दी" to "hi",
        "tiếng Việt" to "vi",
        // Retired codes, which old files still have.
        "iw" to "he",
        "in" to "id",
        "tl" to "fil",
        "scc" to "sr",
    )

    @Test
    fun `a region stays, and so does a script`() = assertTags(
        "en-US" to "en-US",
        "eng_us" to "en-US",
        "pt_BR" to "pt-BR",
        "por-br" to "pt-BR",
        "es-419" to "es-419",
        "zh-hant" to "zh-Hant",
        "zho-Hant-TW" to "zh-Hant-TW",
        "sr-Latn" to "sr-Latn",
        "zh-yue" to "yue",
        "zh-cmn-Hans" to "zh-Hans",
        // OpenSubtitles' own codes.
        "pob" to "pt-BR",
        "spl" to "es-419",
        "zht" to "zh-Hant",
    )

    @Test
    fun `extensions say it in words`() = assertTags(
        "English" to "en",
        "English (US)" to "en-US",
        "British English" to "en-GB",
        "Português (Brasil)" to "pt-BR",
        "Brazilian Portuguese" to "pt-BR",
        "Portuguese - Portugal" to "pt-PT",
        "Português [PT-BR]" to "pt-BR",
        "Spanish (Latin America)" to "es-419",
        "Español (España)" to "es-ES",
        "Chinese (Traditional)" to "zh-Hant",
        "Simplified Chinese" to "zh-Hans",
        "French (Canadian)" to "fr-CA",
        "Serbian (Latin)" to "sr-Latn",
        "Norwegian Bokmål" to "nb",
        "English 2" to "en",
        "Portuguese (PT)" to "pt-PT",
        "PT - Português" to "pt",
        "Español [ES-MX]" to "es-MX",
        "Mandarin" to "zh",
        "Cantonese" to "yue",
    )

    @Test
    fun `nothing is no language`() = assertTags(
        null to null,
        "" to null,
        "  " to null,
        "und" to null,
        "zxx" to null,
        "mul" to null,
        "null" to null,
        "Unknown" to null,
        "Surround 5.1" to null,
    )

    @Test
    fun `a language that isn't in the table stays as it is`() = assertTags(
        "cy" to "cy",
        "cym" to "cy",
        "haw" to "haw",
        "CY_gb" to "cy-GB",
    )

    @Test
    fun `a track without a declared language may name it in its title`() {
        val expected = listOf(
            "Hindi DD 5.1" to "hi",
            "ಕನ್ನಡ" to "kn",
            "eng" to "en",
            "Tam 5.1" to "ta",
            "Hin - AAC" to "hi",
            "[Tel] DD+ 5.1" to "te",
            "Latino" to "es-419",
            "Castellano 5.1" to "es-ES",
            // Words before they are codes.
            "Ben 2.0" to null,
            "Fin" to null,
            "Fra Diavolo" to null,
            // Codecs are no languages, whatever their length.
            "DTS" to null,
            "AAC" to null,
            "Stereo" to null,
            null to null,
        )
        for ((title, tag) in expected) {
            assertEquals("\"$title\"", tag, languageOf(declared = null, title = title))
            assertEquals("\"$title\"", tag, languageOf(declared = "und", title = title))
        }
    }

    @Test
    fun `what a source declares goes before its title, which may add the region`() {
        assertEquals("en", languageOf("eng", "Hindi"))
        assertEquals("pt-BR", languageOf("por", "Brazilian Portuguese"))
        assertEquals("pt-BR", languageOf("por", "Brazilian"))
        assertEquals("es-419", languageOf("spa", "Latin American"))
        assertEquals("es-ES", languageOf("spa", "European Spanish [Forced]"))
        assertEquals("zh-Hant", languageOf("chi", "Traditional"))
        assertEquals("zh-Hans", languageOf("chi", "简体中文"))
        assertEquals("fr-CA", languageOf("fre", "VFQ AC3 5.1"))
        assertEquals("a region of its own stays", "pt-PT", languageOf("pt-PT", "Brazilian"))
        assertEquals("another language's region", "en", languageOf("eng", "Latin"))
        assertEquals("a film called that", "en", languageOf("eng", "Us 2019"))
    }

    /** What matches what, best first. A row ends with what is no match at all. */
    @Test
    fun `the wished region goes before no region, and that before another one`() {
        val rows = listOf(
            // Who names no region takes any: then the file's own order and marks decide.
            "pt" to listOf(setOf("pt", "pt-BR", "pt-PT")),
            // `por` beside one from Portugal is most likely the Brazilian one.
            "pt-BR" to listOf(setOf("pt-BR"), setOf(), setOf("pt"), setOf("pt-PT")),
            "en-US" to listOf(setOf("en-US"), setOf(), setOf("en"), setOf("en-GB", "en-AU")),
            // Latin America is one, whichever country of it is named.
            "es-MX" to listOf(setOf("es-MX"), setOf("es-419", "es-AR"), setOf("es"), setOf("es-ES")),
            "es-419" to listOf(setOf("es-419"), setOf("es-MX", "es-AR"), setOf("es"), setOf("es-ES")),
            "es-ES" to listOf(setOf("es-ES"), setOf(), setOf("es"), setOf("es-419", "es-MX")),
            // Chinese goes by its script, whichever way that is said.
            "zh-TW" to listOf(setOf("zh-TW"), setOf("zh-Hant", "zh-HK", "zh-Hant-TW"), setOf("zh"), setOf("zh-Hans", "zh-CN")),
            "zh-Hans" to listOf(setOf("zh-Hans"), setOf("zh-CN", "zh-SG"), setOf("zh"), setOf("zh-TW", "yue")),
            // Hong Kong's films have both sounds, and "Chinese" alone means the other one.
            "zh" to listOf(setOf("zh", "zh-Hans", "zh-TW"), setOf(), setOf(), setOf("yue")),
            "yue" to listOf(setOf("yue"), setOf(), setOf("zh"), setOf("zh-Hans")),
            // Norwegian has two written forms, and most sources only say Norwegian.
            "no" to listOf(setOf("no", "nb", "nn")),
            "nb" to listOf(setOf("nb"), setOf(), setOf("no"), setOf("nn")),
            "cy" to listOf(setOf("cy", "cy-GB")),
        )
        for ((wished, byDistance) in rows) {
            byDistance.forEachIndexed { distance, tracks ->
                for (track in tracks) {
                    assertEquals("$track for $wished", distance, distance(wished, track))
                }
            }
        }
    }

    @Test
    fun `related languages are still other ones`() {
        for ((wished, track) in listOf("id" to "ms", "hr" to "sr", "bs" to "hr", "es" to "ca", "pt" to "es")) {
            assertNull("$track for $wished", distance(wished, track))
            assertNull("$wished for $track", distance(track, wished))
        }
    }

    @Test
    fun `a language has a name to show`() {
        assertEquals("English", languageName("en"))
        assertEquals("Portuguese (Brazil)", languageName("pt-BR"))
        assertEquals("Spanish (Latin America)", languageName("es-419"))
        assertEquals("Chinese (Traditional)", languageName("zh-Hant"))
        assertEquals("Serbian (Latin)", languageName("sr-Latn"))
        assertEquals("not in the table", "Welsh", languageName("cy"))
        assertEquals("known to nobody", "qqx", languageName("qqx"))
    }
}
