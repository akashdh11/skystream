package dev.akash.skyplayer.tracks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TitleWordsTest {
    private fun words(title: String?, film: String? = null) = TitleWords(title, film)

    private fun assertAll(titles: List<String>, what: (TitleWords) -> Boolean) =
        assertEquals(emptyList<String>(), titles.filterNot { what(words(it)) })

    private fun assertNone(titles: List<String?>, what: (TitleWords) -> Boolean) =
        assertEquals(emptyList<String>(), titles.filter { what(words(it)) })

    @Test
    fun `a commentary says so, in many languages`() {
        assertAll(
            listOf(
                "Commentary", "Director's Commentary", "Audio commentary by the cast", "Director's comments",
                "English (commentary) 2.0", "Commentaries", "Kommentar des Regisseurs", "Audiokommentar",
                "Comentario del director", "Comentários do diretor", "Commentaire audio", "Commento del regista",
                "Komentarz", "Komentář režiséra", "Комментарии режиссёра", "オーディオコメンタリー", "导演评论", "코멘터리",
            ),
        ) { it.isCommentary }
    }

    @Test
    fun `a sound for the blind says so too`() {
        assertAll(
            listOf(
                "Descriptive Audio", "Audio Description", "English (AD)", "Audio described",
                "Audiodeskription", "Hörfilm", "Audiodescripción", "Audiodescrição", "Audiodescription",
            ),
        ) { it.isDescription }
    }

    @Test
    fun `other titles are the film itself`() {
        val film = listOf(
            null, "", "English", "Surround 5.1", "Director's Cut", "Stereo", "Dub", "Commander", "Comment te dire adieu",
            "Headphone mix", "Ad Astra", "Original", "Theatrical",
        )
        assertNone(film) { it.isCommentary }
        assertNone(film) { it.isDescription }
    }

    @Test
    fun `a film may be called that`() {
        assertFalse(words("The Commentary 5.1", film = "The Commentary").isCommentary)
        assertFalse(words("the.commentary.2021.1080p", film = "The Commentary").isCommentary)
        assertTrue(words("The Commentary - Director's commentary", film = "The Commentary").isCommentary)
        assertTrue(words("Director's commentary", film = "The Commentary").isCommentary)
        assertFalse(words("Signs (2002) English", film = "Signs").isForced)
        assertTrue("a word of the name alone is no name", words("Commentary", film = "The Commentary").isCommentary)
    }

    @Test
    fun `a subtitle says that it is for the foreign parts only`() {
        assertAll(
            listOf(
                "Forced", "English (Forced)", "English [forced]", "Forcés", "Forzados", "Forçadas", "Forzati",
                "Signs & Songs", "Signs/Songs", "Форсированные",
            ),
        ) { it.isForced }
        assertNone(
            listOf(null, "English", "Full", "Non-Forced", "English (non forced)", "Not forced", "Reinforced", "Songs of the Earth"),
        ) { it.isForced }
    }

    @Test
    fun `a subtitle says that it is for the hearing impaired`() {
        assertAll(
            listOf(
                "SDH", "English [SDH]", "English (CC)", "English CC", "Hearing impaired",
                "Pour sourds et malentendants", "Deutsch für Hörgeschädigte", "Для слабослышащих",
            ),
        ) { it.isForHearingImpaired }
        assertNone(listOf(null, "English", "Accents", "Hindi", "Captain")) { it.isForHearingImpaired }
    }
}
