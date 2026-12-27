package dev.akash.skyplayer.tracks

import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage.AUDIO
import dev.akash.skyplayer.pigeon.TrackTypeMessage.TEXT
import dev.akash.skyplayer.pigeon.TrackTypeMessage.VIDEO
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LabelsTest {
    @Test
    fun `a file's own words are shown as they are`() {
        for (title in listOf("English DD+ 5.1", "Director's Commentary", "日本語", "Signs & Songs [Group]", "Track of the cat", "S.W.A.T. 5.1", "DTS-HD MA 7.1")) {
            assertEquals(title, ownWords(title))
        }
        assertEquals("one line of it", "English SDH", ownWords("  English\n\tSDH "))
    }

    @Test
    fun `words that say nothing are none`() {
        val nothing = listOf(
            null, "", " ", "null", "NULL", "undefined", "und", "Unknown", "none", "default", "n/a", "Track 1", "track", "audio",
            "audio_0", "Audio 1", "Subtitle 3", "subtitles", "#2", "3", "SoundHandler", "SubtitleHandler", "-", "[ ]",
        )
        for (title in nothing) assertNull("\"$title\"", ownWords(title))
    }

    @Test
    fun `an address is never shown`() {
        val expected = listOf(
            "https://subs.example/film.en.srt?token=1" to null,
            "www.example.com" to null,
            "Example.net" to null,
            "[www.example.com] Hindi DD5.1" to "Hindi DD5.1",
            "Hindi DD5.1 - www.example.com" to "Hindi DD5.1",
            "English | Example.org | 5.1" to "English | 5.1",
            "rtmp://10.0.0.1/live English" to "English",
        )
        for ((title, words) in expected) assertEquals("\"$title\"", words, ownWords(title))
    }

    @Test
    fun `a title without an end is cut`() {
        assertEquals(200, ownWords("a".repeat(100_000))!!.length)
    }

    @Test
    fun `a picture is known by its height, else by its bitrate`() {
        assertEquals("1080p", pictureLabel(height = 1080, bitrate = 5_000_000))
        assertEquals("5.0 Mbit/s", pictureLabel(height = null, bitrate = 5_000_000))
        assertEquals("800 kbit/s", pictureLabel(height = null, bitrate = 800_000))
        assertNull(pictureLabel(height = null, bitrate = null))
    }

    private fun track(
        type: TrackTypeMessage,
        label: String,
        frameRate: Double? = null,
        bitrate: Long? = null,
        codec: String? = null,
    ) = TrackMessage(
        type = type,
        id = "",
        label = label,
        flags = emptyList(),
        selected = false,
        frameRate = frameRate,
        bitrate = bitrate,
        codec = codec,
    )

    private fun labels(vararg tracks: TrackMessage) = toldApart(tracks.toList()).map { it.label }

    @Test
    fun `sounds and subtitles of one name are counted`() {
        assertEquals(
            listOf("English", "English 2", "Hindi", "English 3"),
            labels(track(AUDIO, "English"), track(AUDIO, "English"), track(AUDIO, "Hindi"), track(AUDIO, "English")),
        )
        assertEquals(
            "a number that is taken is passed over",
            listOf("English", "English 3", "English 2"),
            labels(track(TEXT, "English"), track(TEXT, "English"), track(TEXT, "English 2")),
        )
        assertEquals(
            "a sound and a subtitle are in two menus",
            listOf("English", "English"),
            labels(track(AUDIO, "English"), track(TEXT, "English")),
        )
    }

    @Test
    fun `qualities of one height are told apart by what they differ in`() {
        assertEquals(
            listOf("720p", "1080p30", "1080p60"),
            labels(track(VIDEO, "720p", 30.0), track(VIDEO, "1080p", 29.97, 5_000_000), track(VIDEO, "1080p", 59.94, 8_000_000)),
        )
        assertEquals(
            listOf("1080p 5.0 Mbit/s", "1080p 8.0 Mbit/s"),
            labels(track(VIDEO, "1080p", 30.0, 5_000_000), track(VIDEO, "1080p", 30.0, 8_000_000)),
        )
        assertEquals(
            listOf("1080p H264", "1080p HEVC"),
            labels(track(VIDEO, "1080p", codec = "h264"), track(VIDEO, "1080p", codec = "hevc")),
        )
        assertEquals(
            listOf("1080p", "1080p 2"),
            labels(track(VIDEO, "1080p", codec = "h264"), track(VIDEO, "1080p", codec = "h264")),
        )
    }
}
