package dev.akash.skyplayer.tracks

import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage.AUTO
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage.FORCED_ONLY
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage.OFF
import dev.akash.skyplayer.pigeon.TrackFlagMessage
import dev.akash.skyplayer.pigeon.TrackFlagMessage.COMMENTARY
import dev.akash.skyplayer.pigeon.TrackFlagMessage.EXTERNAL
import dev.akash.skyplayer.pigeon.TrackFlagMessage.FORCED
import dev.akash.skyplayer.pigeon.TrackFlagMessage.HEARING_IMPAIRED
import dev.akash.skyplayer.pigeon.TrackFlagMessage.IS_DEFAULT
import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import org.junit.Assert.assertEquals
import org.junit.Test

/** The wishes of an open, from what these tests are about. */
internal fun wishes(
    sound: List<String> = emptyList(),
    text: List<String> = emptyList(),
    subtitles: SubtitleSelectionMessage = AUTO,
    avoidCommentary: Boolean = true,
    maxHeight: Long? = null,
) = TrackPreferencesMessage(sound, text, subtitles, avoidCommentary, maxHeight)

class TrackPickTest {
    private var count = 0

    /** A track, by its name in the test. */
    private fun track(
        name: String,
        language: String?,
        vararg flags: TrackFlagMessage,
        isSure: Boolean = true,
        isDescription: Boolean = false,
    ) = SourceTrack(
        told = TrackMessage(
            type = TrackTypeMessage.AUDIO,
            id = name,
            label = name,
            flags = flags.toList(),
            selected = false,
            language = language,
        ),
        group = if (EXTERNAL in flags) SourceTrack.NONE else count++,
        index = if (EXTERNAL in flags) SourceTrack.NONE else 0,
        isSure = isSure,
        isDescription = isDescription,
    )

    // The sounds of `flags.mkv`.
    private val remark = track("commentary", "en", COMMENTARY)
    private val english = track("english", "en", IS_DEFAULT)
    private val japanese = track("japanese", "ja")
    private val flags = listOf(remark, english, japanese)

    private fun sound(sounds: List<SourceTrack>, vararg languages: String, avoidCommentary: Boolean = true) =
        pickSound(sounds, wishes(sound = languages.toList(), avoidCommentary = avoidCommentary))?.id

    @Test
    fun `the sound is in the first wished language that is there`() {
        assertEquals("english", sound(flags, "en"))
        assertEquals("japanese", sound(flags, "ja", "en"))
        assertEquals("japanese", sound(flags, "de", "ja"))
        assertEquals("however it is written", "japanese", sound(flags, "jpn"))
        assertEquals("japanese", sound(flags, "Japanese"))
    }

    @Test
    fun `without a wished language it is the one marked as the default, else the first`() {
        assertEquals("english", sound(flags, "de"))
        assertEquals("english", sound(flags))
        assertEquals("japanese", sound(listOf(japanese, track("other", "en"))))
        assertEquals("a wish that says nothing", "english", sound(flags, "und", ""))
        assertEquals(null, sound(emptyList(), "en"))
    }

    @Test
    fun `a commentary is passed over where there is another`() {
        assertEquals("english", sound(listOf(remark, english), "en"))
        assertEquals("the first is one", "japanese", sound(listOf(remark, japanese)))
        assertEquals("also where the default mark is on it", "japanese", sound(listOf(track("c", "en", COMMENTARY, IS_DEFAULT), japanese)))
        assertEquals("all there is", "commentary", sound(listOf(remark), "en"))
        assertEquals("all there is", "commentary", sound(listOf(remark, track("c2", "ja", COMMENTARY)), "de"))
    }

    /** "Passed over where there is another", and the other needn't be in the same language. */
    @Test
    fun `a film whose only sound in the wished language is a commentary goes on in its own`() {
        assertEquals("japanese", sound(listOf(remark, japanese), "en"))
    }

    @Test
    fun `who doesn't mind a commentary still gets the default one of the language`() {
        assertEquals("english", sound(flags, "en", avoidCommentary = false))
        assertEquals("commentary", sound(listOf(remark, japanese), "en", avoidCommentary = false))
    }

    @Test
    fun `a sound for the blind is passed over like a commentary`() {
        val description = track("description", "en", IS_DEFAULT, isDescription = true)
        assertEquals("english", sound(listOf(description, english), "en"))
        assertEquals("description", sound(listOf(description), "en"))
    }

    @Test
    fun `the nearest region goes first, then what surely plays, then the default, then the first`() {
        val portugal = track("portugal", "pt-PT", IS_DEFAULT)
        val somewhere = track("somewhere", "pt")
        val brazil = track("brazil", "pt-BR")
        assertEquals("brazil", sound(listOf(portugal, somewhere, brazil), "pt-BR"))
        assertEquals("somewhere", sound(listOf(portugal, somewhere), "pt-BR"))
        assertEquals("portugal", sound(listOf(portugal, english), "pt-BR"))
        assertEquals("no region wished", "portugal", sound(listOf(brazil, somewhere, portugal), "pt"))

        val big = track("big", "en", IS_DEFAULT, isSure = false)
        assertEquals("small", sound(listOf(big, track("small", "en")), "en"))
        assertEquals("the language goes before", "big", sound(listOf(big, japanese), "en"))
        assertEquals("first", sound(listOf(track("first", "en"), track("second", "en")), "en"))
    }

    // The subtitles of `flags.mkv`.
    private val englishForced = track("forced", "en", FORCED)
    private val englishFull = track("full", "en")
    private val spanish = track("spanish", "es", IS_DEFAULT)
    private val texts = listOf(englishForced, englishFull, spanish)

    private fun text(
        texts: List<SourceTrack>,
        vararg languages: String,
        subtitles: SubtitleSelectionMessage = AUTO,
        sound: SourceTrack? = english,
    ) = pickSubtitle(texts, sound, wishes(text = languages.toList(), subtitles = subtitles))?.id

    @Test
    fun `subtitles are in the first wished language, a full one before a forced one`() {
        assertEquals("full", text(texts, "en"))
        assertEquals("spanish", text(texts, "es", "en"))
        assertEquals("full", text(texts, "fr", "en"))
        assertEquals("forced", text(listOf(englishForced, spanish), "en"))
    }

    @Test
    fun `a full one in a later language goes before a forced one in the first`() {
        assertEquals("spanish", text(listOf(englishForced, spanish), "en", "es"))
        assertEquals("spanish", text(listOf(spanish, englishForced), "en", "es"))
        assertEquals("nobody else is there", "forced", text(listOf(englishForced, spanish), "en", "fr"))
    }

    @Test
    fun `else the one that the stream marks as its default, else none`() {
        assertEquals("spanish", text(texts, "fr"))
        assertEquals("spanish", text(texts))
        assertEquals(null, text(listOf(englishForced, englishFull), "fr"))
        assertEquals(null, text(emptyList(), "en"))
    }

    @Test
    fun `the first of two is the first, also for the hearing impaired`() {
        assertEquals("sdh", text(listOf(track("sdh", "en", HEARING_IMPAIRED), englishFull), "en"))
        assertEquals("full", text(listOf(englishFull, track("sdh", "en", HEARING_IMPAIRED)), "en"))
    }

    @Test
    fun `all of a language is better than its nearest region with the foreign parts only`() {
        val brazilForced = track("brazil forced", "pt-BR", FORCED)
        val portugal = track("portugal", "pt-PT")
        val brazil = track("brazil", "pt-BR")
        assertEquals("portugal", text(listOf(brazilForced, portugal), "pt-BR"))
        assertEquals("brazil", text(listOf(brazilForced, portugal, brazil), "pt-BR"))
    }

    @Test
    fun `subtitles of a commentary are passed over too`() {
        val remarks = track("remarks", "en", COMMENTARY)
        assertEquals("full", text(listOf(remarks, englishFull), "en"))
        assertEquals("where there is another", "spanish", text(listOf(remarks, spanish), "en"))
    }

    @Test
    fun `files beside the stream are chosen from like its own, and come after them`() {
        val file = track("file", "en", EXTERNAL)
        assertEquals("file", text(listOf(spanish, file), "en"))
        assertEquals("full", text(listOf(englishFull, file), "en"))
        assertEquals("a full one first", "file", text(listOf(englishForced, file), "en"))
        assertEquals(
            "the nearer region first",
            "brazil",
            text(listOf(track("portugal", "pt-PT"), track("brazil", "pt-BR", EXTERNAL)), "pt-BR"),
        )
    }

    @Test
    fun `none are none`() {
        assertEquals(null, text(texts, "en", subtitles = OFF))
    }

    @Test
    fun `the foreign parts only, in the language of the sound`() {
        fun forced(sound: SourceTrack?, texts: List<SourceTrack> = this.texts) =
            text(texts, "es", subtitles = FORCED_ONLY, sound = sound)
        assertEquals("forced", forced(english))
        assertEquals(null, forced(japanese))
        assertEquals("no sound", null, forced(null))
        assertEquals("a full one won't do", null, forced(track("spanish sound", "es")))

        val brazil = track("brazil", "pt-BR", FORCED)
        val portugal = track("portugal", "pt-PT", FORCED)
        assertEquals("brazil", forced(track("sound", "pt-BR"), listOf(portugal, brazil)))
        assertEquals("portugal", forced(track("sound", "pt-BR"), listOf(portugal)))

        val nameless = track("nameless", null, FORCED)
        assertEquals("neither says its language", "nameless", forced(track("sound", null), listOf(englishForced, nameless)))
        assertEquals("one of them does", null, forced(track("sound", null), listOf(englishForced)))
        assertEquals("one of them does", null, forced(english, listOf(nameless)))
    }
}
