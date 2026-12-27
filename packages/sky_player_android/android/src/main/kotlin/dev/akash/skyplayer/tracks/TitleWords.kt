package dev.akash.skyplayer.tracks

/**
 * What a track's title says about it. Most files have no mark for a commentary or for the
 * subtitles of the foreign parts, only a title that calls them so.
 *
 * A film may be called like that itself, and release groups put its name into every title. So
 * [film], the name it is opened under, is taken out of the title first.
 */
internal class TitleWords(title: String?, film: String?) {
    /** The words between single spaces, and one at either end. */
    private val words = without(wordsOf(film), wordsOf(title)).joinToString(" ", " ", " ")

    /** It tells the blind what there is to see. */
    val isDescription by lazy { DESCRIPTION.containsMatchIn(words) || DESCRIPTION_LETTERS.containsMatchIn(words) }
    val isCommentary by lazy { !isDescription && COMMENTARY.containsMatchIn(words) }

    /** Only what is said and written in another language than the film's. */
    val isForced by lazy { FORCED.containsMatchIn(words) }
    val isForHearingImpaired by lazy { HEARING.containsMatchIn(words) || HEARING_LETTERS.containsMatchIn(words) }

    private companion object {
        val NO_WORD = Regex("[^\\p{L}\\p{M}\\p{N}]+")

        fun wordsOf(text: String?) =
            normal(text?.take(MOST).orEmpty()).split(NO_WORD).filter(String::isNotEmpty)

        /** Longer than any title that says something. */
        const val MOST = 500

        fun without(name: List<String>, title: List<String>): List<String> {
            if (name.isEmpty()) return title
            val at = title.windowed(name.size).indexOfFirst { part ->
                part.indices.all { part[it].equals(name[it], ignoreCase = true) }
            }
            return if (at < 0) title else title.take(at) + title.drop(at + name.size)
        }

        /** Any of the [words], and in scripts without spaces any of the [parts]. */
        fun saying(words: String, parts: String) = Regex(" (?:$words) |$parts", RegexOption.IGNORE_CASE)

        val COMMENTARY = saying(
            "\\p{L}*[ck]omm?ent(?:a|aa|á|ai)[rř]\\p{L}*|comments|comment[oi]|kommentti\\p{L}*|" +
                "\\p{L}*комментари\\p{L}*|\\p{L}*коментар\\p{L}*",
            "コメンタリ|评论|評論|코멘터리",
        )
        val DESCRIPTION = saying(
            "descriptive|described|descriptions?|audio ?des[ck]r[iy]\\p{L}*|hörfilm\\p{L}*|synst?olk\\p{L}*|" +
                "тифло\\p{L}*|(?:visually|vision) impaired|sehbehindert\\p{L}*|malvoyants?",
            "解説放送|音声解説|口述影像|화면해설",
        )

        // "Ad" is a word, AD isn't. Nor are the others.
        val DESCRIPTION_LETTERS = Regex(" (?:AD|DVS) ")
        val HEARING_LETTERS = Regex(" (?:SDH|sdh|CC|cc|HOH|HoH) |\\S HI ")

        val FORCED = saying(
            "(?<! non | not | no )(?:forced|forcée?s?|for[zcç]ad[oa]s?|forzat[oi]|geforceerd\\p{L}*|wymuszon\\p{L}*|" +
                "форсирован\\p{L}*|signs|foreign (?:parts?|only|dialogue))",
            "强制|強制|강제",
        )
        val HEARING = saying(
            "hearing impaired|hard of hearing|deaf|(?:closed )?captions|malentendants?|sourds|sordos|surdos|" +
                "non udenti|hörgeschädigt\\p{L}*|gehörlose?n?|slechthorend\\p{L}*|niesłysząc\\p{L}*|" +
                "слабослышащ\\p{L}*|глухи\\p{L}*",
            "聴覚障害|字幕ガイド|听障|聽障|청각장애",
        )
    }
}
