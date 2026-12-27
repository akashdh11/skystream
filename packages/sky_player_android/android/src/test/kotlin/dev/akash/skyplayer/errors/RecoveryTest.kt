package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.ParserException
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.exoplayer.ExoTimeoutException
import androidx.media3.exoplayer.dash.DashManifestStaleException
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistTracker
import androidx.media3.exoplayer.source.BehindLiveWindowException
import androidx.media3.exoplayer.source.UnrecognizedInputFormatException
import dev.akash.skyplayer.extract.LatePicture
import dev.akash.skyplayer.extract.MediaKind
import dev.akash.skyplayer.net.NoCommonTls
import dev.akash.skyplayer.net.PageInstead
import dev.akash.skyplayer.net.RefusedByServer
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.TcpRefused
import dev.akash.skyplayer.net.UnsupportedAddress
import dev.akash.skyplayer.net.brokenConnection
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage.EXPIRED
import dev.akash.skyplayer.pigeon.FailureKindMessage.NETWORK
import dev.akash.skyplayer.pigeon.FailureKindMessage.SOURCE
import java.io.EOFException
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What is done about an error that stopped the player: each of the plan's seven answers, and its limit. */
@RunWith(RobolectricTestRunner::class)
class RecoveryTest {
    private val film = KnownOfOpen(kind = StreamKind.FILE, wasReady = true)
    private val channel = KnownOfOpen(kind = StreamKind.HLS, isLive = true, isSurelyLive = true, wasReady = true)

    private val behind = Errors.source(BehindLiveWindowException(), PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW)
    private val stuck = Errors.source(HlsPlaylistTracker.PlaylistStuckException(Uri.parse(Errors.ADDRESS)), 2000)
    private val reset = Errors.source(HlsPlaylistTracker.PlaylistResetException(Uri.parse(Errors.ADDRESS)), 2000)
    private val stale = Errors.source(DashManifestStaleException(), 2000)
    private val unrecognized = Errors.source(
        UnrecognizedInputFormatException(Errors.ADDRESS, Uri.parse(Errors.ADDRESS), emptyList()),
        PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED,
    )
    private val unprepared = Errors.source(
        ParserException.createForMalformedContainer("Loading finished before preparation is complete.", null),
        PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED,
    )
    private val noPlaylist = Errors.source(
        ParserException.createForMalformedManifest("Input does not start with the #EXTM3U header.", null),
        PlaybackException.ERROR_CODE_PARSING_MANIFEST_MALFORMED,
    )

    private fun status(code: Int) = Errors.source(Errors.status(code), PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS)

    private fun assertGivesUp(kind: FailureKindMessage, error: PlaybackException, known: KnownOfOpen) =
        assertEquals(kind, (recoveryFrom(error, known) as Recovery.GiveUp).failure.kind)

    // The rest of a film.

    /** Media3 has nothing left to load, and waits for sound that never comes. It is a failed check to it. */
    private val hungry = Errors.unexpected(StuckPlayerException(StuckPlayerException.STUCK_BUFFERING_NOT_LOADING, 4_000), 1004)

    @Test
    fun `a film that can't go on close to its end is over`() {
        val late = film.copy(positionMs = 5_400_000, lengthMs = 6_000_000)
        for (error in listOf(hungry, unprepared)) {
            assertEquals(Recovery.Ended, recoveryFrom(error, late))
            assertGivesUp(SOURCE, error, late.copy(positionMs = 5_399_000))
            assertGivesUp(SOURCE, error, late.copy(lengthMs = null))
            assertGivesUp(SOURCE, error, late.copy(wasReady = false))
        }
        assertEquals(Recovery.Ended, recoveryFrom(hungry, late.copy(kind = StreamKind.HLS)))
    }

    @Test
    fun `a part of a playlist that can't be read is no end, however late it comes`() {
        val late = channel.copy(isLive = false, positionMs = 5_900_000, lengthMs = 6_000_000)
        assertGivesUp(SOURCE, unprepared, late)
        assertGivesUp(SOURCE, unprepared, late.copy(kind = StreamKind.DASH))
    }

    @Test
    fun `a server that is to blame close to the end is no end`() {
        val late = film.copy(positionMs = 5_900_000, lengthMs = 6_000_000)
        val page = Errors.source(PageInstead(), PlaybackException.ERROR_CODE_IO_UNSPECIFIED)
        assertGivesUp(SOURCE, page, late)
        assertGivesUp(EXPIRED, status(403), late)
        assertGivesUp(NETWORK, Errors.source(brokenConnection(), 2001), late)
        assertEquals(Recovery.PrepareAnew(false, 0), recoveryFrom(Errors.source(brokenConnection(), 2001), late.copy(restartAfterMs = 0)))
    }

    // 1

    @Test
    fun `behind the live window it goes to where the stream starts, and so with a playlist that stands still`() {
        for (error in listOf(behind, stuck, reset, stale)) {
            assertEquals(Recovery.ToLive(null), recoveryFrom(error, channel))
            assertEquals(Recovery.ToLive(null), recoveryFrom(error, channel.copy(noPictureMs = 59_999)))
            assertGivesUp(NETWORK, error, channel.copy(noPictureMs = 60_000))
        }
    }

    @Test
    fun `a playlist is stuck for whoever plays ahead of it, and they go back to the live head`() {
        val ahead = channel.copy(positionMs = 50_000, aheadOfLiveMs = 4_000)
        assertEquals(Recovery.ToLive(46_000), recoveryFrom(stuck, ahead))
        assertEquals("nearly there", Recovery.ToLive(null), recoveryFrom(stuck, ahead.copy(aheadOfLiveMs = 100)))
        assertEquals(Recovery.ToLive(null), recoveryFrom(behind, ahead))
    }

    @Test
    fun `a playlist without its last line is over once it has stood long enough, and until then nothing moves`() {
        val list = channel.copy(isSurelyLive = false, positionMs = 59_000, lengthMs = 60_000)
        assertEquals(Recovery.Ended, recoveryFrom(stuck, list))
        val inDoubt = list.copy(lengthMs = null, aheadOfLiveMs = 4_000)
        assertEquals("not to its edge", Recovery.ToLive(59_000), recoveryFrom(stuck, inDoubt))
        assertGivesUp(NETWORK, stuck, inDoubt.copy(noPictureMs = 60_000))
        assertEquals("not all of it was played", Recovery.ToLive(20_000), recoveryFrom(stuck, list.copy(positionMs = 20_000)))
        assertEquals("it has dropped its beginning", Recovery.ToLive(null), recoveryFrom(behind, inDoubt))
    }

    // 2

    @Test
    fun `a source that isn't what it was declared to be is read as what its first bytes say, once`() {
        val cases = listOf(
            Triple(StreamKind.FILE, MediaKind.PLAYLIST, StreamKind.HLS),
            Triple(StreamKind.FILE, MediaKind.MANIFEST, StreamKind.DASH),
            Triple(StreamKind.HLS, MediaKind.FILE, StreamKind.FILE),
            Triple(StreamKind.HLS, MediaKind.MANIFEST, StreamKind.DASH),
            Triple(StreamKind.DASH, MediaKind.PLAYLIST, StreamKind.HLS),
        )
        for ((declared, bytes, really) in cases) {
            val known = KnownOfOpen(kind = declared, firstBytes = bytes)
            for (error in if (declared == StreamKind.FILE) listOf(unrecognized, unprepared) else listOf(noPlaylist)) {
                assertEquals(Recovery.ReadAs(really), recoveryFrom(error, known))
                assertGivesUp(SOURCE, error, known.copy(done = setOf(Once.READ_AS)))
            }
        }
    }

    @Test
    fun `where the first bytes say nothing new, it fails`() {
        for (bytes in listOf(MediaKind.FILE, MediaKind.PAGE, MediaKind.UNKNOWN)) {
            assertGivesUp(SOURCE, unrecognized, KnownOfOpen(kind = StreamKind.FILE, firstBytes = bytes))
        }
        val page = Errors.source(PageInstead(), 2000)
        assertGivesUp(SOURCE, page, KnownOfOpen(kind = StreamKind.FILE, firstBytes = MediaKind.PAGE))
        assertGivesUp(SOURCE, unprepared, film.copy(firstBytes = MediaKind.PLAYLIST))
    }

    // 3

    @Test
    fun `a status that counts on a live stream gets a fresh playlist, once`() {
        for (code in listOf(403, 404, 410)) assertEquals(Recovery.FreshPlaylist, recoveryFrom(status(code), channel))
        assertGivesUp(EXPIRED, status(403), channel.copy(done = setOf(Once.FRESH_PLAYLIST)))
        assertGivesUp(NETWORK, status(404), channel.copy(done = setOf(Once.FRESH_PLAYLIST), restartAfterMs = 5_000))
        val again = recoveryFrom(status(403), channel.copy(done = setOf(Once.FRESH_PLAYLIST), restartAfterMs = 5_000))
        assertEquals("and then it is refused", Recovery.PrepareAnew(fromStart = false, afterMs = 5_000), again)
        assertGivesUp(EXPIRED, status(403), channel.copy(wasReady = false))
    }

    @Test
    fun `a film that was refused before its picture came is prepared anew until its minute is over`() {
        val refused = film.copy(wasReady = true, restartAfterMs = 5_000)
        assertEquals(Recovery.PrepareAnew(fromStart = false, afterMs = 5_000), recoveryFrom(status(403), refused))
        assertGivesUp(EXPIRED, status(403), refused.copy(restartAfterMs = null))
        assertGivesUp(EXPIRED, status(403), refused.copy(wasReady = false))
        assertGivesUp(NETWORK, status(404), refused)
    }

    // 4

    @Test
    fun `a media server that wants UDP gets another player once, also before the first picture`() {
        val refused = Errors.source(TcpRefused(), PlaybackException.ERROR_CODE_IO_UNSPECIFIED)
        for (known in listOf(KnownOfOpen(), channel.copy(kind = StreamKind.FILE))) {
            assertEquals(Recovery.BuildAgain, recoveryFrom(refused, known))
        }
        assertGivesUp(NETWORK, refused, KnownOfOpen(done = setOf(Once.BUILT_AGAIN)))
        val other = Errors.source(RefusedByServer(461), PlaybackException.ERROR_CODE_IO_UNSPECIFIED)
        assertGivesUp(NETWORK, other, KnownOfOpen())
    }

    /** Another player for another reason has nothing to do with it, nor the other way round. */
    @Test
    fun `a picture that comes late is waited for by another player, once`() {
        val late = Errors.source(LatePicture(), PlaybackException.ERROR_CODE_IO_UNSPECIFIED)
        val stream = KnownOfOpen(kind = StreamKind.HLS)
        for (known in listOf(stream, stream.copy(wasReady = true, done = setOf(Once.BUILT_AGAIN)))) {
            assertEquals(Recovery.AwaitPicture, recoveryFrom(late, known))
        }
        assertGivesUp(FailureKindMessage.UNSUPPORTED, late, stream.copy(wasReady = true, done = setOf(Once.AWAITED)))
    }

    @Test
    fun `after a surface or a release that took too long it is built again, once`() {
        val slow = Errors.unexpected(
            ExoTimeoutException(ExoTimeoutException.TIMEOUT_OPERATION_DETACH_SURFACE),
            PlaybackException.ERROR_CODE_TIMEOUT,
        )
        assertEquals(Recovery.BuildAgain, recoveryFrom(slow, film))
        assertGivesUp(FailureKindMessage.UNKNOWN, slow, film.copy(done = setOf(Once.BUILT_AGAIN)))
        val apart = Errors.unexpected(
            StuckPlayerException(StuckPlayerException.STUCK_BUFFERING_NOT_LOADING, 4_000),
            PlaybackException.ERROR_CODE_FAILED_RUNTIME_CHECK,
        )
        assertGivesUp(SOURCE, apart, film)
    }

    @Test
    fun `after a mistake of the player's own it is built again too, once, if it has played`() {
        val mistake = Errors.unexpected(IllegalStateException(), 1004)
        assertEquals(Recovery.BuildAgain, recoveryFrom(mistake, channel))
        assertGivesUp(FailureKindMessage.UNKNOWN, mistake, channel.copy(done = setOf(Once.BUILT_AGAIN)))
        assertGivesUp(FailureKindMessage.UNKNOWN, mistake, channel.copy(wasReady = false))
        assertGivesUp(SOURCE, hungry, film)
    }

    // 5

    @Test
    fun `where a file has no more data, its end says what that is`() {
        for (error in listOf(Errors.source(EOFException(), 2000), status(416))) {
            assertEquals(Recovery.Ended, recoveryFrom(error, film.copy(end = End.END)))
            assertGivesUp(SOURCE, error, film.copy(end = End.CUT_OFF))
            assertEquals(
                Recovery.PrepareAnew(fromStart = true, afterMs = 0),
                recoveryFrom(error, film.copy(end = End.BROKEN, startsAnew = true, restartAfterMs = 0)),
            )
        }
        assertGivesUp(NETWORK, status(416), channel.copy(isLive = false, end = End.END))
    }

    // 6

    @Test
    fun `a broken connection is prepared anew, for as long as the outage may last`() {
        val error = Errors.source(brokenConnection(), PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED)
        val again = film.copy(restartAfterMs = 2_000)
        assertEquals(Recovery.PrepareAnew(fromStart = false, afterMs = 2_000), recoveryFrom(error, again))
        assertEquals(
            "a channel from its start: anywhere else costs a second connection",
            Recovery.PrepareAnew(fromStart = true, afterMs = 2_000),
            recoveryFrom(error, again.copy(startsAnew = true)),
        )
        assertEquals(
            "only noted while nobody waits",
            Recovery.PrepareAnew(fromStart = false, afterMs = null),
            recoveryFrom(error, again.copy(isWanted = false)),
        )
        assertEquals(Recovery.PrepareAnew(false, 2_000), recoveryFrom(status(503), again))
        assertGivesUp(NETWORK, error, film.copy(restartAfterMs = null))
    }

    // 7

    @Test
    fun `a film that no part of the engine reads is said to be that, whatever it was declared as`() {
        for ((declared, error) in listOf(
            StreamKind.FILE to unrecognized, StreamKind.HLS to noPlaylist, StreamKind.DASH to noPlaylist,
        )) {
            val known = KnownOfOpen(kind = declared, firstBytes = MediaKind.FOREIGN)
            assertGivesUp(FailureKindMessage.UNSUPPORTED, error, known)
            assertGivesUp(NETWORK, status(503), known)
        }
    }

    @Test
    fun `everything else fails, and what is told is the first error`() {
        assertGivesUp(FailureKindMessage.UNSUPPORTED, Errors.source(UnsupportedAddress(), 2000), KnownOfOpen())
        val first = Failure(NETWORK, "The first", 503)
        val known = KnownOfOpen(kind = StreamKind.FILE, firstFailure = first)
        assertEquals(Recovery.GiveUp(first), recoveryFrom(unprepared, known))
        val later = recoveryFrom(status(403), known.copy(wasReady = true))
        assertEquals("one from before the picture is over", 403, (later as Recovery.GiveUp).failure.httpStatus)
        val key = Errors.source(IOException(), PlaybackException.ERROR_CODE_DRM_LICENSE_ACQUISITION_FAILED)
        assertGivesUp(FailureKindMessage.DRM, key, known)
        assertGivesUp(FailureKindMessage.TLS, Errors.source(NoCommonTls(), 2000), known)
    }
}
