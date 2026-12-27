package dev.akash.skyplayer.extract

import android.content.Context
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.ParserException
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.test.utils.TestExoPlayerBuilder
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.box
import dev.akash.skyplayer.decode.FakeFfmpeg
import dev.akash.skyplayer.decode.SkyRenderersFactory
import dev.akash.skyplayer.decode.Unplayable
import dev.akash.skyplayer.decode.planFor
import dev.akash.skyplayer.decode.unplayable
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.ints
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.transportStream
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** A film whose picture nobody can read says so, whatever it is packed in, and nobody waits for the picture for ever. */
@RunWith(RobolectricTestRunner::class)
class LostPictureTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private var player: ExoPlayer? = null
    private val states = mutableListOf<Int>()

    @After
    fun release() {
        player?.release()
    }

    /** Opens [film] as our player does, until its tracks are known or it has failed. */
    private fun open(film: ByteArray): ExoPlayer {
        player?.release()
        val opened = TestExoPlayerBuilder(context).setRenderersFactory(SkyRenderersFactory(context, planFor(), FakeFfmpeg)).build()
        player = opened
        states.clear()
        opened.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(playbackState: Int) {
                states += playbackState
            }
        })
        opened.setMediaSource(
            ProgressiveMediaSource.Factory({ ByteArrayDataSource(film) }, SkyExtractors())
                .createMediaSource(MediaItem.fromUri("memory:film")),
        )
        opened.prepare()
        waitUntil { opened.currentTracks != Tracks.EMPTY || opened.playerError != null }
        return opened
    }

    private fun waitUntil(isSo: () -> Boolean) {
        val deadline = System.nanoTime() + 30_000_000_000
        while (!isSo()) {
            check(System.nanoTime() < deadline) { "it waits for ever" }
            shadowOf(Looper.getMainLooper()).idle()
            Thread.yield()
        }
    }

    private fun bytes(vararg values: Int) = values.map(Int::toByte).toByteArray()

    @Test
    fun `in a transport stream`() {
        val film = transportStream(0, 6400, 0xEA to ByteArray(500) { 0x55 })
        assertEquals(Unplayable("video/x-unknown VC-1", locked = false), unplayable(open(film).currentTracks))
    }

    @Test
    fun `in an MP4`() {
        val samples = box("stts", ints(0, 1, 3, 1000)) + box("stsc", ints(0, 1, 1, 3, 1)) + box("stsz", ints(0, 10, 3)) + box("stco", ints(0, 1, 32))
        val format = box("stsd", ints(0, 1), box("SVQ3", ByteArray(78)))
        val media = box(
            "mdia",
            box("mdhd", ints(0, 0, 0, 1000, 0, 0)),
            box("hdlr", ints(0, 0), "vide".toByteArray()),
            box("minf", box("stbl", format, samples)),
        )
        val header = box("tkhd", ints(1, 0, 0, 1, *IntArray(15), 320 shl 16, 240 shl 16))
        val film = box("ftyp", "isom".toByteArray(), ints(0)) + box("mdat", ByteArray(100)) +
            box("moov", box("mvhd", ints(0, 0, 0, 1000)), box("trak", header, media))
        assertEquals(Unplayable("video/x-unknown SVQ3", locked = false), unplayable(open(film).currentTracks))
    }

    /** Five minutes of sound with these pictures beside it, as FFmpeg packs Motion JPEG and covers alike. */
    private fun matroska(picturesMs: (cluster: Int) -> List<Int>) = MatroskaFile(
        info(300_000.0),
        Part("tracks") {
            element(
                TRACKS,
                element(0xAE, element(0xD7, bytes(1)), element(0x83, bytes(1)), element(0x86, "V_MJPEG".toByteArray())),
                element(0xAE, element(0xD7, bytes(2)), element(0x83, bytes(2)), element(0x86, "A_AC3".toByteArray())),
            )
        },
        *Array(150) { cluster(it, picturesMs(it)) },
    ).bytes

    /** The file doesn't say whether it is one: only its pictures do, once the sound could play already. */
    @Test
    fun `as Motion JPEG in Matroska`() {
        val film = open(matroska { (0..<2000 step 40).toList() })
        waitUntil { film.playerError != null }
        assertEquals(FailureKindMessage.UNSUPPORTED, failureOf(film.playerError!!).kind)
        assertFalse("not a sound was heard", Player.STATE_READY in states)
    }

    @Test
    fun `but music with a cover plays`() {
        val music = open(matroska { if (it == 0) listOf(0) else emptyList() })
        assertNull(unplayable(music.currentTracks))
        waitUntil { music.playbackState == Player.STATE_READY || music.playerError != null }
        assertNull(music.playerError)
        assertTrue(music.currentTracks.isTypeSelected(C.TRACK_TYPE_AUDIO))
    }

    /** Media3 takes each picture there for MPEG-2, and waits for its first header. This one is H.264. */
    @Test
    fun `in a program stream`() {
        val pack = bytes(0, 0, 1, 0xBA, 0x44, 0, 4, 0, 4, 1, 1, 0x89, 0xC3, 0xF8)
        val sound = bytes(0xFF, 0xFD, 0xA4, 0) + ByteArray(572)
        val picture = bytes(0, 0, 1, 0x09, 0xF0, 0, 0, 1, 0x67, 0x64, 0, 0x1F) + ByteArray(560) { 0x55 }
        fun packet(stream: Int, content: ByteArray) =
            bytes(0, 0, 1, stream, content.size + 8 shr 8, content.size + 8 and 0xFF, 0x80, 0x80, 5, 0x21, 0, 1, 0, 1) + content
        val film = (1..200).fold(byteArrayOf()) { all, _ -> all + pack + packet(0xC0, sound) + packet(0xE0, picture) }
        val error = open(film).playerError
        assertNotNull(error)
        assertTrue("$error", error!!.cause is ParserException)
        assertEquals(FailureKindMessage.SOURCE, failureOf(error).kind)
    }

    /** Media3 knows H.264 there and stops at any other. This one is Sorenson's H.263, as the first web films have it. */
    @Test
    fun `in a Flash film`() {
        fun tag(type: Int, content: ByteArray) =
            bytes(type, 0, 0, content.size, 0, 0, 0, 0, 0, 0, 0) + content + ints(content.size + 11)
        val film = "FLV".toByteArray() + bytes(1, 5, 0, 0, 0, 9, 0, 0, 0, 0) + tag(9, bytes(0x12) + ByteArray(99)) + tag(9, bytes(0x22) + ByteArray(99))
        val error = open(film).playerError
        assertNotNull(error)
        assertTrue("$error", error!!.cause is ParserException)
        assertEquals(FailureKindMessage.UNSUPPORTED, failureOf(error).kind)
    }
}
