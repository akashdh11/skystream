package dev.akash.skyplayer.errors

import androidx.media3.common.ParserException
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.ExoTimeoutException
import androidx.media3.exoplayer.dash.DashManifestStaleException
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistTracker.PlaylistResetException
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistTracker.PlaylistStuckException
import androidx.media3.exoplayer.source.BehindLiveWindowException
import dev.akash.skyplayer.extract.LatePicture
import dev.akash.skyplayer.extract.MediaKind
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.TcpRefused
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.IOException

/** What is done once in an open, or once until there is a picture again. */
internal enum class Once { READ_AS, FRESH_PLAYLIST, BUILT_AGAIN, AWAITED }

/** What is known of an open when an error has stopped its player. */
internal data class KnownOfOpen(
    /** How it is read now. */
    val kind: StreamKind = StreamKind.FILE,
    /** What its first bytes say that it is (`MediaSniffer.kind`). */
    val firstBytes: MediaKind = MediaKind.UNKNOWN,
    /** Whether Media3 plays it as a channel. It may be a film that doesn't say where it ends. */
    val isLive: Boolean = false,
    /** Whether it is known to have no end. */
    val isSurelyLive: Boolean = false,
    /** Whether there has been a picture ([Outage.wasReady]). */
    val wasReady: Boolean = false,
    /** For how long errors have kept it away, up to now ([Patience.lastsMs]). */
    val noPictureMs: Long = 0,
    val positionMs: Long = 0,
    /** How long the film is. Null for a channel, and where nobody knows. A playlist that has stopped growing tells it, too. */
    val lengthMs: Long? = null,
    /** How far that is ahead of where a live stream can be played (CloudStream's `LiveManager`). */
    val aheadOfLiveMs: Long = 0,
    /** What it means that there is no more data ([SourceEnd.ofData]). */
    val end: End = End.END,
    /** Whether it can only begin at its start ([SourceFacts.startsAnew]). */
    val startsAnew: Boolean = false,
    /** When to prepare it anew after an error of the connection, or a refusal ([Outage.restartAfterMs]). */
    val restartAfterMs: Long? = null,
    /** Whether somebody waits for it. */
    val isWanted: Boolean = true,
    /** The first error that counted, where Media3 was let on after it ([LoadRules.firstFailure]). */
    val firstFailure: Failure? = null,
    /** What was done already. [Once.FRESH_PLAYLIST] and [Once.AWAITED] are forgotten when there is a picture. */
    val done: Set<Once> = emptySet(),
)

/** What the player does about an error that has stopped it. All but the last are silent. */
internal sealed interface Recovery {
    /** Goes on at [positionMs], or where the stream starts by itself, and prepares it. */
    data class ToLive(val positionMs: Long?) : Recovery

    /** Builds it again as another [kind]. */
    data class ReadAs(val kind: StreamKind) : Recovery

    /** Prepares it anew, a channel at its edge. */
    data object FreshPlaylist : Recovery

    /** Builds an ExoPlayer again, at the same place. */
    data object BuildAgain : Recovery

    /** The same, and the next one waits for the picture that comes there. */
    data object AwaitPicture : Recovery

    /** It is over, and that is no error. */
    data object Ended : Recovery

    /** Prepares it anew in [afterMs], or, where that is null, when somebody waits for it. */
    data class PrepareAnew(val fromStart: Boolean, val afterMs: Long?) : Recovery

    data class GiveUp(val failure: Failure) : Recovery
}

/** For so long a live stream may be led back to its edge without a picture. */
private const val NO_PICTURE_MS = 60_000L

/** Nearer to the live edge than this is at it. CloudStream's number (`CS3IPlayer.kt:1627`). */
private const val AT_THE_EDGE_MS = 100L

/**
 * What to do about [error]. Errors about decoding never get here: `Decoding` takes them before.
 */
internal fun recoveryFrom(error: PlaybackException, known: KnownOfOpen): Recovery {
    val last = failureOf(error)
    // Once there was a picture, what went wrong on the way to it is over. And what counts is a missing key, or a server
    // that the app can reach another way.
    val counts = last.kind == FailureKindMessage.DRM || last.kind == FailureKindMessage.TLS
    val failure = known.firstFailure.takeUnless { known.wasReady || counts } ?: last
    val really = kindBy(known.firstBytes)
    return when {
        error.has<PlaylistStuckException>() && !known.isSurelyLive -> afterLastPart(failure, known)
        error.isBehind() || error.has<PlaylistStuckException>() -> when {
            known.noPictureMs >= NO_PICTURE_MS -> Recovery.GiveUp(failure.copy(kind = FailureKindMessage.NETWORK))
            !error.isBehind() && known.aheadOfLiveMs > AT_THE_EDGE_MS ->
                Recovery.ToLive(known.positionMs - known.aheadOfLiveMs)
            else -> Recovery.ToLive(positionMs = null)
        }
        // Another engine plays it, or another source of the same film. Nothing is broken.
        !known.wasReady && error.has<ParserException>() && known.firstBytes == MediaKind.FOREIGN ->
            Recovery.GiveUp(Failure(FailureKindMessage.UNSUPPORTED, "The engine can't read this kind of file"))
        // Not only Media3's two errors for a file: a film that is declared as a playlist is none either.
        !known.wasReady && error.has<ParserException>() && really != null && really != known.kind &&
            Once.READ_AS !in known.done -> Recovery.ReadAs(really)
        error.has<LatePicture>() && Once.AWAITED !in known.done -> Recovery.AwaitPicture
        // The next one asks the media server for UDP.
        Once.BUILT_AGAIN !in known.done &&
            (error.has<ExoTimeoutException>() || error.has<TcpRefused>() || isOwnFault(error, known)) -> Recovery.BuildAgain
        known.kind == StreamKind.FILE && known.wasReady && isPastTheEnd(error) -> recoveryAtEnd(failure, known)
        isOverAt(error, known) -> Recovery.Ended
        else -> afterLoad(error.first<IOException>()?.let(::faultOf), failure, known) ?: Recovery.GiveUp(failure)
    }
}

/**
 * Whether Media3 or we have made a mistake, in a source that has played. One that is known: a seek to the start of
 * an HLS segment that lies over the one before it, as after a change between qualities that are cut at different
 * places (`HlsMediaChunk.getFirstSampleIndex`).
 */
private fun isOwnFault(error: PlaybackException, known: KnownOfOpen) = known.wasReady &&
    error is ExoPlaybackException && error.type == ExoPlaybackException.TYPE_UNEXPECTED &&
    !error.has<StuckPlayerException>()

/**
 * A playlist without its last line has stopped growing, and all of it has been played. That is the end of a film, once it
 * has stood for long enough. Until then it is asked for again and again, and nothing moves.
 */
private fun afterLastPart(failure: Failure, known: KnownOfOpen): Recovery = when {
    known.lengthMs != null && endOf(known.lengthMs, known.positionMs) == End.END -> Recovery.Ended
    known.noPictureMs >= NO_PICTURE_MS -> Recovery.GiveUp(failure.copy(kind = FailureKindMessage.NETWORK))
    else -> Recovery.ToLive(known.positionMs)
}

/** What to do where nothing more comes, by what that means. */
internal fun recoveryAtEnd(failure: Failure, known: KnownOfOpen): Recovery = when (known.end) {
    End.END -> Recovery.Ended
    End.CUT_OFF -> Recovery.GiveUp(failure.copy(kind = FailureKindMessage.SOURCE))
    End.BROKEN -> prepareAnew(known) ?: Recovery.GiveUp(failure)
}

/**
 * Whether what is broken is only the rest of a film, by the measure for one that breaks off ([endOf]). Its
 * sound may end long before its picture: then the picture fills the buffer, and Media3 waits in vain for sound.
 * Not where the server is to blame: it may have the rest in a moment, or another one has. And not where one part
 * of a playlist can't be read: more parts come after it.
 */
private fun isOverAt(error: PlaybackException, known: KnownOfOpen): Boolean {
    val isBroken = error.has<StuckPlayerException>() || known.kind == StreamKind.FILE && error.has<ParserException>()
    return isBroken && known.wasReady && known.lengthMs != null && endOf(known.lengthMs, known.positionMs) == End.END
}

private fun afterLoad(fault: LoadFault?, failure: Failure, known: KnownOfOpen): Recovery? = when {
    // A licence that is refused comes with a status too.
    failure.kind == FailureKindMessage.DRM -> null
    fault == LoadFault.CONNECTION -> prepareAnew(known)
    failure.httpStatus != null && known.isLive && known.wasReady && Once.FRESH_PLAYLIST !in known.done ->
        Recovery.FreshPlaylist
    // Not even at a channel's edge does the server let us in, which it may do again in a moment. Or it has refused a film
    // before the picture, which has come all the same from what was here.
    failure.isRefusal && known.wasReady -> prepareAnew(known)
    else -> null
}

private fun prepareAnew(known: KnownOfOpen): Recovery? {
    val afterMs = known.restartAfterMs ?: return null
    // Any other place than its start would cost a channel a second connection, and many allow only one.
    return Recovery.PrepareAnew(known.startsAnew, afterMs.takeIf { known.isWanted })
}

/** The playlist has gone on without the player, or back to its beginning. */
private fun PlaybackException.isBehind() = has<BehindLiveWindowException>() ||
    errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW ||
    has<PlaylistResetException>() || has<DashManifestStaleException>()

private fun kindBy(firstBytes: MediaKind) = when (firstBytes) {
    MediaKind.PLAYLIST -> StreamKind.HLS
    MediaKind.MANIFEST -> StreamKind.DASH
    MediaKind.FILE -> StreamKind.FILE
    MediaKind.FOREIGN, MediaKind.PACK, MediaKind.PAGE, MediaKind.UNKNOWN -> null
}
