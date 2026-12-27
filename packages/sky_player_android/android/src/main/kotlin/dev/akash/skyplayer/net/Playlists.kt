package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist.Segment
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist.ServerControl
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist.Rendition
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist.Variant
import androidx.media3.exoplayer.hls.playlist.HlsPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import androidx.media3.exoplayer.upstream.ParsingLoadable
import java.util.concurrent.ConcurrentHashMap

/** The same playlist, but for what is named. */
internal fun HlsMediaPlaylist.with(
    startOffsetUs: Long = this.startOffsetUs,
    mediaSequence: Long = this.mediaSequence,
    segments: List<Segment> = this.segments,
    serverControl: ServerControl = this.serverControl,
) = HlsMediaPlaylist(
    playlistType,
    baseUri,
    tags,
    startOffsetUs,
    preciseStart,
    startTimeUs,
    hasDiscontinuitySequence,
    discontinuitySequence,
    mediaSequence,
    version,
    targetDurationUs,
    partTargetDurationUs,
    hasIndependentSegments,
    hasEndTag,
    hasProgramDateTime,
    protectionSchemes,
    segments,
    trailingParts,
    serverControl,
    renditionReports,
    interstitials,
    lastSeenInitSegment,
)

/** As above, for the one with all qualities. */
internal fun HlsMultivariantPlaylist.with(
    variants: List<Variant> = this.variants,
    muxedCaptionFormats: List<Format>? = this.muxedCaptionFormats,
    hasIndependentSegments: Boolean = this.hasIndependentSegments,
) = HlsMultivariantPlaylist(
    baseUri,
    tags,
    variants,
    videos,
    audios,
    subtitles,
    closedCaptions,
    muxedAudioFormat,
    muxedCaptionFormats,
    hasIndependentSegments,
    variableDefinitions,
    sessionKeyDrmInitData,
    contentSteeringInfo,
)

/**
 * Has a quality say nothing of its formats (`CODECS`) where it names a sound but no picture, and has a size. Where no
 * quality has one or names a picture, all of them: it may be radio, or a film whose playlist forgets it.
 *
 * Media3 believes what is said there. It would take the stream for sound alone without a look at a segment
 * (`HlsMediaPeriod.buildAndPrepareMainSampleStreamWrapper`), and leave out H.264 where it finds it all the same
 * (`DefaultHlsExtractorFactory.createTsExtractor`): a film without its picture, and without a word. Where nothing is said it
 * looks.
 *
 * With [always] that goes for every quality. What the playlist says of a picture isn't true all the time, and Media3 would
 * begin only with one. And where the playlist says nothing of pictures, its smallest quality no longer comes first: whoever
 * began with that has found none.
 */
internal class PictureUnsaid(private val inner: HlsPlaylistParserFactory, private val always: Boolean = false) :
    HlsPlaylistParserFactory by inner {
    override fun createPlaylistParser() = inner.createPlaylistParser().let { parser ->
        ParsingLoadable.Parser<HlsPlaylist> { uri, input ->
            val playlist = parser.parse(uri, input)
            if (playlist is HlsMultivariantPlaylist) heard(playlist) else playlist
        }
    }

    private fun heard(all: HlsMultivariantPlaylist): HlsMultivariantPlaylist {
        val isLikeRadio = all.variants.none { it.format.height > 0 || namesPicture(it.format.codecs) }
        fun isUnsaid(quality: Variant) =
            quality.format.run { codecs != null && (always || !namesPicture(codecs) && (isLikeRadio || height > 0)) }
        val said = all.variants.map { if (isUnsaid(it)) silent(it) else it }
        // A player begins with the first. In old playlists that is the sound alone, for the slowest links.
        val mayBeSound = always && isLikeRadio && said.first().format.bitrate <= said.minOf { it.format.bitrate }
        val inOrder = if (mayBeSound) said.drop(1) + said.first() else said
        return if (inOrder == all.variants) all else all.with(variants = inOrder)
    }

    private fun silent(quality: Variant) = quality.run {
        Variant(
            url,
            format.buildUpon().setCodecs(null).build(),
            videoGroupId,
            audioGroupId,
            subtitleGroupId,
            captionGroupId,
            pathwayId,
            stableVariantId,
        )
    }
}

/** Whether a playlist's [codecs] have a picture. */
internal fun namesPicture(codecs: String?) = Util.getCodecsOfType(codecs, C.TRACK_TYPE_VIDEO) != null

/**
 * Has [tell] hear of each playlist of [inner] whether it may still grow, and [texts] where the playlists of its texts are,
 * before anything that it names is asked for.
 */
internal class Told(
    private val inner: HlsPlaylistParserFactory,
    private val texts: (Set<Uri>) -> Unit = {},
    private val tell: (isLive: Boolean) -> Unit,
) : HlsPlaylistParserFactory {
    override fun createPlaylistParser() = told(inner.createPlaylistParser())

    override fun createPlaylistParser(
        multivariantPlaylist: HlsMultivariantPlaylist,
        previousMediaPlaylist: HlsMediaPlaylist?,
    ) = told(inner.createPlaylistParser(multivariantPlaylist, previousMediaPlaylist))

    private fun told(parser: ParsingLoadable.Parser<HlsPlaylist>) = ParsingLoadable.Parser { uri, input ->
        parser.parse(uri, input).also {
            if (it is HlsMediaPlaylist) tell(!it.hasEndTag)
            if (it is HlsMultivariantPlaylist) texts(it.subtitles.mapNotNullTo(mutableSetOf(), Rendition::url))
        }
    }
}

/**
 * Has [tell] hear when a playlist of [inner] comes again and has let go of its beginning. Only a channel's does that. The
 * number of its first segment alone says nothing: a film may count from any.
 *
 * Each is held against its own last copy, never against another quality's, which may count otherwise. So this has to be the
 * first to see them ([SameWindow] changes numbers). What Media3 had last of a playlist says where that came from: some
 * servers send each copy from another address.
 */
internal class LettingGo(private val inner: HlsPlaylistParserFactory, private val tell: () -> Unit) :
    HlsPlaylistParserFactory {
    /** The first number in the last copy of each, by the address it came from. */
    private val began = ConcurrentHashMap<String, Long>()

    /** Media3 reads what the source's own address leads to with this one, and that may be the only playlist. */
    override fun createPlaylistParser() = watched(inner.createPlaylistParser(), last = null)

    override fun createPlaylistParser(
        multivariantPlaylist: HlsMultivariantPlaylist,
        previousMediaPlaylist: HlsMediaPlaylist?,
    ) = watched(inner.createPlaylistParser(multivariantPlaylist, previousMediaPlaylist), previousMediaPlaylist)

    private fun watched(parser: ParsingLoadable.Parser<HlsPlaylist>, last: HlsMediaPlaylist?) =
        ParsingLoadable.Parser { uri, input ->
            val playlist = parser.parse(uri, input)
            if (playlist is HlsMediaPlaylist) {
                val before = last?.let { began[it.baseUri] }
                if (before != null && playlist.mediaSequence > before) tell()
                began[playlist.baseUri] = playlist.mediaSequence
            }
            playlist
        }
}

/**
 * Has every live playlist of [inner] say that it is to be played [holdBackUs] behind its end, whatever it says itself.
 *
 * Media3 takes the same wish of a media item for a distance from the device's clock, where a playlist has dates
 * (`HlsMediaSource.createTimelineForLive`). But a server may be half a minute late, and a TV box wrong by hours: then
 * a channel would begin at its very end with nothing to buffer, or at the oldest that it still has. What the playlist
 * says is counted from its end.
 */
internal class HeldBack(private val inner: HlsPlaylistParserFactory, private val holdBackUs: Long) :
    HlsPlaylistParserFactory {
    override fun createPlaylistParser() = held(inner.createPlaylistParser())

    override fun createPlaylistParser(
        multivariantPlaylist: HlsMultivariantPlaylist,
        previousMediaPlaylist: HlsMediaPlaylist?,
    ) = held(inner.createPlaylistParser(multivariantPlaylist, previousMediaPlaylist))

    private fun held(parser: ParsingLoadable.Parser<HlsPlaylist>) = ParsingLoadable.Parser { uri, input ->
        val playlist = parser.parse(uri, input)
        if (playlist is HlsMediaPlaylist && !playlist.hasEndTag) held(playlist) else playlist
    }

    private fun held(playlist: HlsMediaPlaylist): HlsMediaPlaylist {
        val ours = holdBackUs
        val server = playlist.serverControl
            .run { ServerControl(skipUntilUs, canSkipDateRanges, ours, ours, canBlockReload) }
        // A place that it names would count before the distance.
        return playlist.with(startOffsetUs = C.TIME_UNSET, serverControl = server)
    }
}

/**
 * Has the playlists of a live stream's qualities begin with the same segment.
 *
 * Where a quality's window lies Media3 knows by its dates. Without them it takes the first playlist that it reads of
 * one to begin where the last one of the quality that plays did
 * (`DefaultHlsPlaylistTracker.getLoadedPlaylistStartTimeUs`). If the window has moved on in between, it takes every
 * segment for the one before, and leaves one out at the change: seconds of a picture that stands, on a link that has
 * just become too slow.
 *
 * So what the new one no longer has is put in front of it from the other's playlist, and what the other one hasn't yet
 * let go of is what it begins with. A segment has the same number in every quality, as hls.js takes it too. Playlists
 * that don't look alike stay as they are.
 */
internal class SameWindow(private val inner: HlsPlaylistParserFactory) : HlsPlaylistParserFactory {
    /** The last playlist of each quality, by its address, the newest last. */
    private val last = LinkedHashMap<Uri, HlsMediaPlaylist>()

    /** Media3 asks for this one at each start, for the main playlist. What was read before says nothing from then on. */
    override fun createPlaylistParser(): ParsingLoadable.Parser<HlsPlaylist> {
        synchronized(last) { last.clear() }
        return inner.createPlaylistParser()
    }

    override fun createPlaylistParser(
        multivariantPlaylist: HlsMultivariantPlaylist,
        previousMediaPlaylist: HlsMediaPlaylist?,
    ): ParsingLoadable.Parser<HlsPlaylist> {
        val parser = inner.createPlaylistParser(multivariantPlaylist, previousMediaPlaylist)
        val qualities = multivariantPlaylist.variants.mapTo(HashSet()) { it.url }
        if (qualities.size < 2) return parser
        return ParsingLoadable.Parser { uri, input ->
            val playlist = parser.parse(uri, input)
            if (playlist !is HlsMediaPlaylist) return@Parser playlist
            if (playlist.hasEndTag || playlist.hasProgramDateTime) return@Parser playlist
            synchronized(last) {
                val other = last.entries.lastOrNull { it.key != uri }?.value
                val isKnown = previousMediaPlaylist != null && playlist.follows(previousMediaPlaylist)
                val same = if (other == null || isKnown) playlist else playlist.beginningAs(other)
                if (uri in qualities) {
                    last.remove(uri)
                    last[uri] = same
                }
                same
            }
        }
    }

    /** Whether Media3 can tell by [before], the same quality's last one, where it lies. */
    private fun HlsMediaPlaylist.follows(before: HlsMediaPlaylist) =
        mediaSequence - before.mediaSequence in 0..before.segments.size

    private fun HlsMediaPlaylist.beginningAs(other: HlsMediaPlaylist): HlsMediaPlaylist {
        val moved = mediaSequence - other.mediaSequence
        val longer = if (moved > 0) other.segments else segments
        val count = Math.abs(moved)
        if (moved == 0L || targetDurationUs != other.targetDurationUs || count >= longer.size) return this
        val apart = longer.take(count.toInt() + 1)
        // Nor over a break: what is counted there may be counted differently.
        if (apart.any { it.relativeDiscontinuitySequence != 0 }) return this
        val movedUs = apart.last().relativeStartTimeUs * if (moved > 0) 1 else -1
        val kept = (if (moved > 0) segments else segments.drop(count.toInt()))
            .map { it.copyWith(it.relativeStartTimeUs + movedUs, it.relativeDiscontinuitySequence) }
        return with(
            startOffsetUs = if (startOffsetUs == C.TIME_UNSET) C.TIME_UNSET else maxOf(0, startOffsetUs + movedUs),
            mediaSequence = other.mediaSequence,
            segments = if (moved > 0) apart.dropLast(1) + kept else kept,
        )
    }
}
