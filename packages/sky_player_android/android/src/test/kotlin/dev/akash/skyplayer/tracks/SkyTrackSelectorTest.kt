package dev.akash.skyplayer.tracks

import android.content.Context
import android.view.accessibility.CaptioningManager
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.trackselection.TrackSelector
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.test.utils.FakeMediaPeriod
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem.END_OF_STREAM_ITEM
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem.format
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem.oneByteSample
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.Part
import dev.akash.skyplayer.extract.TRACKS
import dev.akash.skyplayer.extract.element
import dev.akash.skyplayer.extract.film
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage.FORCED_ONLY
import dev.akash.skyplayer.pigeon.TrackTypeMessage.AUDIO
import dev.akash.skyplayer.pigeon.TrackTypeMessage.TEXT
import dev.akash.skyplayer.pigeon.TrackTypeMessage.VIDEO
import dev.akash.skyplayer.screen.FakeTv
import java.lang.reflect.Modifier
import java.util.Locale
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/**
 * The choice inside a real ExoPlayer, with Media3's real selector, sources and queues. On the screen
 * of a TV, because Media3 takes no quality that is larger than what the screen can show.
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w1920dp-h1080dp")
class SkyTrackSelectorTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val benches = mutableListOf<TrackBench>()

    private fun bench(
        tracks: OpenTracks,
        renderers: RenderersFactory = oneOfEach,
        change: ExoPlayer.Builder.() -> Unit = {},
    ) = TrackBench(tracks, renderers, change = change).also { benches += it }

    @After
    fun release() = benches.forEach { it.player.release() }

    /** The tracks of `flags.mkv`, by names that a test can read. */
    private val flags = source(
        picture(1080),
        sound("en", "remarks", roles = C.ROLE_FLAG_COMMENTARY),
        sound("en", "english", isDefault = true),
        sound("ja", "japanese"),
        text("en", "forced", isForced = true),
        text("en", "full"),
        text("es", "spanish", isDefault = true),
    )

    @Test
    fun `the wished tracks are the first and the only ones asked for`() {
        val source = NotingSource(flags)
        val bench = bench(OpenTracks(wishes(sound = listOf("ja"), text = listOf("en"))))
        bench.open(source)
        bench.untilReady()
        assertEquals(listOf(listOf("1080", "japanese", "full")), source.names)
        assertEquals("Dart hears of it once", 1, bench.told.size)
        assertEquals(listOf("v:0:0", "a:3:0", "t:5:0"), bench.selected)
    }

    @Test
    fun `without a wish it is the film, and what it marks`() {
        val source = NotingSource(flags)
        bench(OpenTracks(wishes())).run {
            open(source)
            untilReady()
        }
        assertEquals(listOf(listOf("1080", "english", "spanish")), source.names)
    }

    @Test
    fun `the list has the order of the file and its ids, whatever plays them`() {
        val film = source(
            picture(1080),
            sound("en", "surround", MimeTypes.AUDIO_AC3),
            sound("hi", "hindi"),
            sound("ta", "tamil", MimeTypes.AUDIO_DTS),
            sound("te", "telugu"),
        )
        val tracks = OpenTracks(wishes(sound = listOf("ta")))
        val first = bench(tracks, withFfmpeg)
        first.open(NotingSource(film))
        first.untilReady()
        val ids = listOf("v:0:0", "a:1:0", "a:2:0", "a:3:0", "a:4:0")
        assertEquals(ids, first.told.last().map { it.id })
        assertEquals(listOf("v:0:0", "a:3:0"), first.selected)
        val media3 = first.player.currentTracks.groups.map { it.getTrackFormat(0).label }
        assertNotEquals("Media3 itself has them by renderer", first.told.last().drop(1).map { it.label }, media3.drop(1))

        first.player.release()
        val second = bench(tracks, oneOfEach)
        val source = NotingSource(film)
        second.open(source)
        second.untilReady()
        assertEquals(listOf(listOf("1080", "tamil")), source.names)
        assertEquals("nothing has changed, so nothing is told", emptyList<Any>(), second.told)
        assertTrue(second.pick(AUDIO, "a:1:0"))
        second.until("the pick") { "a:1:0" in second.selected }
        assertEquals(ids, second.told.last().map { it.id })
    }

    @Test
    fun `a pick holds over a rebuild and ends with the open`() {
        val tracks = OpenTracks(wishes(sound = listOf("ja")))
        val first = bench(tracks)
        first.open(NotingSource(flags))
        first.untilReady()
        assertTrue(first.pick(AUDIO, "a:2:0"))
        assertTrue(first.pick(TEXT, "off"))
        first.until("the picks") { first.selected == listOf("v:0:0", "a:2:0") }
        first.player.release()

        val rebuilt = NotingSource(flags)
        bench(tracks).run {
            open(rebuilt)
            untilReady()
        }
        assertEquals(listOf(listOf("1080", "english")), rebuilt.names)

        val next = NotingSource(flags)
        bench(OpenTracks(wishes(sound = listOf("ja")))).run {
            open(next)
            untilReady()
        }
        assertEquals(listOf(listOf("1080", "japanese", "spanish")), next.names)
    }

    @Test
    fun `a pick holds in the next period, and where it is missing the choice is automatic`() {
        val without = source(sound("en", "english", isDefault = true), picture(1080))
        val elsewhere = source(sound("ja", "japanese"), sound("en", "english", isDefault = true), picture(1080))
        val source = NotingSource(flags, without, elsewhere)
        val bench = bench(OpenTracks(wishes(sound = listOf("en"))))
        bench.open(source)
        bench.untilReady()
        bench.pick(AUDIO, "a:3:0")
        bench.player.play()
        bench.until("the end") { bench.player.playbackState == Player.STATE_ENDED }
        fun start(period: Int) = source.asked[period].last().map { it.label ?: it.height.toString() }
        assertEquals(listOf("1080", "japanese", "spanish"), start(0))
        assertEquals(listOf("1080", "english"), start(1))
        assertEquals(listOf("1080", "japanese"), start(2))
        assertEquals("the same ids in other places", listOf("a:3:0", "v:0:0"), bench.selected)
    }

    @Test
    fun `picking, switching off and going back`() {
        val source = NotingSource(flags)
        val bench = bench(OpenTracks(wishes(sound = listOf("en"), text = listOf("en"))))
        bench.open(source)
        bench.untilReady()
        val automatic = listOf("v:0:0", "a:2:0", "t:5:0")
        assertEquals(automatic, bench.selected)
        for ((type, id, now) in listOf(
            Triple(TEXT, "t:4:0", listOf("v:0:0", "a:2:0", "t:4:0")),
            Triple(TEXT, "off", listOf("v:0:0", "a:2:0")),
            Triple(TEXT, "auto", automatic),
            Triple(AUDIO, "a:1:0", listOf("v:0:0", "a:1:0", "t:5:0")),
            Triple(AUDIO, "off", listOf("v:0:0", "t:5:0")),
            Triple(AUDIO, "auto", automatic),
            Triple(VIDEO, "off", listOf("a:2:0", "t:5:0")),
            Triple(VIDEO, "auto", automatic),
        )) {
            assertTrue(id, bench.pick(type, id))
            bench.until("$type $id") { bench.selected == now }
        }
        val asked = source.names.size
        for ((type, id) in listOf(TEXT to "t:9:0", AUDIO to "t:4:0", AUDIO to "", TEXT to "x:0", VIDEO to "nonsense")) {
            assertFalse("$type $id", bench.pick(type, id))
        }
        bench.pick(TEXT, "t:6:0")
        bench.until("the next pick") { "t:6:0" in bench.selected }
        assertEquals("what isn't there changes nothing", asked + 1, source.names.size)
    }

    @Test
    fun `forced subtitles follow the sound until the viewer picks some`() {
        val film = source(
            picture(1080),
            sound("en", "english"),
            sound("fr", "french"),
            text("en", "for english", isForced = true),
            text("fr", "for french", isForced = true),
            text("fr", "all"),
        )
        val bench = bench(OpenTracks(wishes(sound = listOf("en"), subtitles = FORCED_ONLY)))
        bench.open(NotingSource(film))
        bench.untilReady()
        assertEquals(listOf("v:0:0", "a:1:0", "t:3:0"), bench.selected)
        bench.pick(AUDIO, "a:2:0")
        bench.until("the other sound") { bench.selected == listOf("v:0:0", "a:2:0", "t:4:0") }
        bench.pick(TEXT, "t:5:0")
        bench.until("the picked one") { bench.selected == listOf("v:0:0", "a:2:0", "t:5:0") }
        bench.pick(AUDIO, "a:1:0")
        bench.until("the first sound") { bench.selected == listOf("v:0:0", "a:1:0", "t:5:0") }
    }

    private val ladder = listOf(
        picture(1080, 6_000_000, id = "0"),
        picture(360, 800_000, id = "1"),
        picture(720, 3_000_000, id = "2"),
    )

    @Test
    fun `with automatic quality the one on the screen is selected, and each change is told once`() {
        val (_, small, middle) = ladder
        // The line gets worse and then better again: down to the smallest, and up in two steps.
        val changing = FakeMediaPeriod.TrackDataFactory { best, _ ->
            listOf(
                oneByteSample(0, C.BUFFER_FLAG_KEY_FRAME),
                format(small),
                oneByteSample(2_000_000, C.BUFFER_FLAG_KEY_FRAME),
                format(middle),
                oneByteSample(4_000_000, C.BUFFER_FLAG_KEY_FRAME),
                format(best),
                oneByteSample(6_000_000, C.BUFFER_FLAG_KEY_FRAME),
                END_OF_STREAM_ITEM,
            )
        }
        val source = NotingSource(source(ladder), data = changing)
        val bench = bench(OpenTracks(wishes()))
        bench.open(source)
        bench.player.play()
        bench.until("the end") { bench.player.playbackState == Player.STATE_ENDED }
        assertEquals("Media3 may take any", setOf("1080", "720", "360"), source.names.single().toSet())
        val all = listOf(listOf(), listOf("v:0:0"), listOf("v:0:1"), listOf("v:0:2"), listOf("v:0:0"))
        val told = bench.told.map { list -> list.filter { it.selected }.map { it.id } }
        // The renderer reads the first two qualities in one go. If that is over before the player
        // tells of its tracks, the list says at once that the second one plays.
        assertTrue("$told", told.size >= 3)
        assertEquals("first the list, then what plays of it", all.takeLast(told.size), told)
    }

    @Test
    fun `automatic quality stays under the limit, and a pick may go over it`() {
        // Only the tallest names its frame rate, and for Media3 that goes before a size limit.
        val rungs = listOf(picture(1080, 6_000_000, frameRate = 25f), picture(720, 3_000_000), picture(480, 1_000_000))
        val source = NotingSource(source(rungs, sound("en")))
        val bench = bench(OpenTracks(wishes(maxHeight = 720)))
        bench.open(source)
        bench.untilReady()
        assertEquals(setOf("720", "480", "en"), source.names.single().toSet())
        bench.pick(VIDEO, "v:0:0")
        bench.until("the pick") { source.names.last().toSet() == setOf("1080", "en") }
        bench.pick(VIDEO, "auto")
        bench.until("the way back") { source.names.last().toSet() == setOf("720", "480", "en") }

        val tall = NotingSource(source(listOf(picture(2160, 9_000_000), picture(1080, 6_000_000))))
        bench(OpenTracks(wishes(maxHeight = 720))).run {
            open(tall)
            untilReady()
        }
        assertEquals("all are taller", listOf(listOf("1080")), tall.names)
    }

    @Test
    fun `a TV with 4K gets 4K though its menus are drawn in 1080 lines`() {
        val tv = FakeTv(60f, other = 3840 to 2160)
        val rungs = listOf(picture(2160, 16_000_000), picture(1080, 6_000_000), picture(720, 3_000_000))
        fun offered() = NotingSource(source(rungs)).also {
            bench(OpenTracks(wishes())).run {
                open(it)
                untilReady()
            }
        }.names.single().toSet()
        assertEquals("on a display of 1080 lines", setOf("1080", "720"), offered())
        tv.switchToOtherSize()
        assertEquals("the menus stay", 1080, context.resources.displayMetrics.heightPixels)
        assertEquals(setOf("2160", "1080", "720"), offered())
    }

    @Test
    fun `a sound in several qualities is Media3's to change between`() {
        fun quality(language: String, name: String, bitrate: Int) =
            sound(language, name).buildUpon().setPeakBitrate(bitrate).build()
        val source = NotingSource(
            source(quality("ja", "other", 128_000), listOf(quality("en", "low", 64_000), quality("en", "high", 320_000))),
        )
        val bench = bench(OpenTracks(wishes(sound = listOf("en"))))
        bench.open(source)
        bench.untilReady()
        assertEquals(setOf("low", "high"), source.names.single().toSet())
        bench.pick(AUDIO, "a:1:0")
        bench.until("the pick") { source.names.last() == listOf("low") }
    }

    @Test
    @Config(qualifiers = "ja")
    fun `neither the system's language nor its captions choose anything`() {
        val captions = context.getSystemService(Context.CAPTIONING_SERVICE) as CaptioningManager
        shadowOf(captions).setEnabled(true)
        shadowOf(captions).setLocale(Locale.JAPANESE)
        val film = source(picture(1080), sound("en"), sound("ja"), text("ja", roles = C.ROLE_FLAG_CAPTION), text("en"))
        val source = NotingSource(film)
        bench(OpenTracks(wishes())).run {
            open(source)
            untilReady()
        }
        assertEquals(listOf(listOf("1080", "en")), source.names)
    }

    @Test
    fun `cover pictures and pictures for fast winding are never chosen`() {
        val film = source(
            Format.Builder().setSampleMimeType(MimeTypes.IMAGE_JPEG).setLabel("cover").build(),
            // Media3 only changes between qualities that name their bitrate.
            listOf(
                picture(2160, 9_000_000, roles = C.ROLE_FLAG_TRICK_PLAY),
                picture(480, 1_000_000),
                picture(720, 3_000_000),
            ),
            sound("en"),
        )
        val source = NotingSource(film)
        val bench = bench(OpenTracks(wishes()))
        bench.open(source)
        bench.untilReady()
        assertEquals(setOf("480", "720", "en"), source.names.single().toSet())
        assertEquals(listOf("v:1:1", "v:1:2", "a:2:0"), bench.told.last().map { it.id })
    }

    /** Task 7 sets tunneling this way after every build. */
    @Test
    fun `Media3's other settings still count`() {
        val source = NotingSource(flags)
        val bench = bench(OpenTracks(wishes()))
        val player = bench.player
        assertTrue(player.trackSelectionParameters is DefaultTrackSelector.Parameters)
        player.trackSelectionParameters = (player.trackSelectionParameters as DefaultTrackSelector.Parameters)
            .buildUpon().setTunnelingEnabled(true).build()
        assertTrue((player.trackSelectionParameters as DefaultTrackSelector.Parameters).tunnelingEnabled)
        bench.open(source)
        bench.untilReady()
        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true).build()
        bench.until("no sound") { bench.selected == listOf("v:0:0", "t:6:0") }
    }

    /** A selector has more to it than a choice. What a new Media3 adds must be passed on too. */
    @Test
    fun `everything that a player asks its selector is passed on to Media3's`() {
        val own = newTrackSelector(context, OpenTracks(wishes())).javaClass
        val open = TrackSelector::class.java.declaredMethods.filter { method ->
            Modifier.isPublic(method.modifiers) && !Modifier.isFinal(method.modifiers) && !method.isSynthetic
        }
        assertTrue(open.size >= 9)
        val missing = open.filter { method ->
            own.getMethod(method.name, *method.parameterTypes).declaringClass == TrackSelector::class.java
        }
        assertEquals(emptyList<Any>(), missing.map { it.name })
    }

    /** Until these are asked for, which the player's thread does, and the main one has told of the tracks. */
    private fun waitFor(bench: TrackBench, network: NotingNetwork, vararg parts: String) =
        bench.until("asking for ${parts.toList()}", seen = { network.asked }) {
            bench.told.isNotEmpty() && parts.all { part -> network.asked.any { part in it } }
        }

    @Test
    fun `a stream loads the wished sound, and never the others`() {
        val main = """
            #EXTM3U
            #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",DEFAULT=YES,URI="sound-en.m3u8"
            #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Japanese",LANGUAGE="jpn",URI="sound-ja.m3u8"
            #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",LANGUAGE="en",DEFAULT=YES,URI="text-en.m3u8"
            #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="Français",LANGUAGE="fr",URI="text-fr.m3u8"
            #EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=640x360,CODECS="avc1.42c01e,mp4a.40.2",AUDIO="a",SUBTITLES="s"
            360.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=6000000,RESOLUTION=1920x1080,CODECS="avc1.640028,mp4a.40.2",AUDIO="a",SUBTITLES="s"
            1080.m3u8
            #EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=300000,RESOLUTION=1280x720,CODECS="avc1.42c01e",URI="wind.m3u8"
        """.trimIndent()
        fun list(name: String) = "#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\n$name-1.ts\n#EXT-X-ENDLIST\n"
        val lists = listOf("360", "1080", "sound-en", "sound-ja", "text-en", "text-fr", "wind")
            .associate { "https://tv.example/$it.m3u8" to list(it).toByteArray() }
        val network = NotingNetwork(lists + ("https://tv.example/main.m3u8" to main.toByteArray()))
        val bench = bench(OpenTracks(wishes(sound = listOf("ja"), text = listOf("fr"), maxHeight = 720)))
        bench.open(HlsMediaSource.Factory(network).createMediaSource(mediaItem("https://tv.example/main.m3u8")))
        waitFor(bench, network, "360-1.ts", "sound-ja-1.ts", "text-fr-1.ts")
        val others = network.asked.filter { address ->
            listOf("sound-en", "text-en", "1080", "wind").any { it in address }
        }
        assertEquals(emptyList<String>(), others)
        assertEquals(
            listOf("360p", "1080p", "English", "Japanese", "English", "Français"),
            bench.told.last().map { it.label },
        )
    }

    @Test
    fun `a manifest's choice is right too, though its tracks come by other rules`() {
        fun set(type: String, content: String, vararg names: String) = names.joinToString(
            "",
            "<AdaptationSet contentType=\"$type\" $content" +
                "<SegmentTemplate media=\"\$RepresentationID\$-\$Number\$.m4s\" initialization=\"\$RepresentationID\$-init.mp4\" duration=\"4\"/>",
            "</AdaptationSet>",
        ) { "<Representation id=\"$it\" bandwidth=\"100000\" ${if (type == "video") "width=\"640\" height=\"360\"" else ""}/>" }
        val role = "<Role schemeIdUri=\"urn:mpeg:dash:role:2011\" value="
        val trick = "<EssentialProperty schemeIdUri=\"http://dashif.org/guidelines/trickmode\" value=\"1\"/>"
        val manifest = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" type=\"static\" mediaPresentationDuration=\"PT60S\"><Period>" +
            set("audio", "id=\"2\" lang=\"en\" mimeType=\"audio/mp4\" codecs=\"mp4a.40.2\">$role\"commentary\"/>", "remarks") +
            set("video", "id=\"9\" mimeType=\"video/mp4\" codecs=\"avc1.42c01e\">$trick", "wind") +
            set("video", "id=\"1\" mimeType=\"video/mp4\" codecs=\"avc1.42c01e\">", "film") +
            set("audio", "id=\"3\" lang=\"en\" mimeType=\"audio/mp4\" codecs=\"mp4a.40.2\">$role\"main\"/>", "english") +
            set("audio", "id=\"4\" lang=\"fr\" mimeType=\"audio/mp4\" codecs=\"mp4a.40.2\">$role\"dub\"/>", "french") +
            "</Period></MPD>"
        val network = NotingNetwork(mapOf("https://tv.example/film.mpd" to manifest.toByteArray()))
        val bench = bench(OpenTracks(wishes(sound = listOf("en"))))
        bench.open(DashMediaSource.Factory(network).createMediaSource(mediaItem("https://tv.example/film.mpd")))
        waitFor(bench, network, "film-", "english-")
        assertEquals(emptyList<String>(), network.asked.filter { address -> listOf("remarks", "french", "wind").any { it in address } })
        assertEquals(listOf("en", null, "en", "fr"), bench.told.last().map { it.language })
    }

    private fun number(value: Int) = byteArrayOf(value.toByte())

    @Test
    fun `a file is read once from its beginning, with the wished sound`() {
        fun track(number: Int, type: Int, codec: String, vararg more: ByteArray) = element(
            0xAE,
            element(0xD7, number(number)),
            element(0x83, number(type)),
            element(0x86, codec.toByteArray()),
            *more,
        )
        val sounds = Part("tracks") {
            element(
                TRACKS,
                track(1, 1, "V_VP8", element(0xE0, element(0xB0, byteArrayOf(2, 0)), element(0xBA, byteArrayOf(1, 0)))),
                track(2, 2, "A_AC3", element(0x22B59C, "eng".toByteArray()), element(0x55AF, number(1))),
                track(3, 2, "A_AC3", element(0x22B59C, "ger".toByteArray()), element(0x536E, "Deutsch 5.1".toByteArray())),
                track(4, 2, "A_AC3", element(0x22B59C, "eng".toByteArray()), element(0x88, number(0))),
            )
        }
        val address = "https://files.example/film.mkv"
        val network = NotingNetwork(mapOf(address to MatroskaFile(info(), sounds, *film()).bytes))
        val bench = bench(OpenTracks(wishes(sound = listOf("en"))))
        bench.open(
            ProgressiveMediaSource.Factory(
                network,
                ExtractorsFactory { arrayOf(SkyMatroskaExtractor(DefaultSubtitleParserFactory(), 0)) },
            ).createMediaSource(mediaItem(address)),
        )
        bench.until("the tracks") { bench.told.isNotEmpty() }
        assertEquals(listOf("256p", "English", "Deutsch 5.1", "English 2"), bench.told.last().map { it.label })
        assertEquals(listOf("v:0:0", "a:3:0"), bench.told.first().filter { it.selected }.map { it.id })
        assertEquals("nothing is thrown away and read again", listOf(address), network.asked)
    }
}
