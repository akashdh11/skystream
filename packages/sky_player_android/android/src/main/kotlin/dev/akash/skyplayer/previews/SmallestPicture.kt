package dev.akash.skyplayer.previews

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.StreamKey
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import androidx.media3.exoplayer.upstream.ParsingLoadable
import dev.akash.skyplayer.net.with

/** One of a stream's qualities, as its playlist names it. Zero or less is unknown. */
internal data class Quality(val width: Int, val bitrate: Int, val canBeShown: Boolean)

/** Where the one is that is enough for a picture and costs the least, or null when none will do. */
internal fun smallestOf(qualities: List<Quality>): Int? {
    val shown = qualities.withIndex().filter { it.value.canBeShown }
    val enough = shown.filter { it.value.width >= PREVIEW_WIDTH }
        .ifEmpty { shown.filter { it.value.width <= 0 } }
        // All are narrower than a picture may be. Then the widest is the nearest to it.
        .ifEmpty { listOfNotNull(shown.maxByOrNull { it.value.width }) }
    return enough.minWithOrNull(compareBy({ it.value.width }, { it.value.bitrate }))?.index
}

/** Which one of a playlist's qualities that is, by its place. */
private fun HlsMultivariantPlaylist.smallest(): Int? = smallestOf(
    variants.map {
        val format = it.format
        val picture = Util.getCodecsOfType(format.codecs, C.TRACK_TYPE_VIDEO)
        val isSoundOnly = format.codecs != null && picture == null && format.width <= 0
        Quality(format.width, format.bitrate, !isSoundOnly && !lacksBase(format.codecs))
    },
)

/**
 * What the pictures are made of where the film plays [playing]: that, or what its playlist, [all], says of its smallest
 * quality. Whatever that leaves out is taken to be as in the film.
 */
internal fun madeOf(playing: Format, all: HlsMultivariantPlaylist?): Format {
    val smallest = all?.smallest()?.let { all.variants[it].format } ?: return playing
    val codecs = Util.getCodecsOfType(smallest.codecs, C.TRACK_TYPE_VIDEO)
    val mimeType = MimeTypes.getVideoMediaMimeType(codecs)
    return playing.buildUpon().apply {
        if (mimeType != null) setSampleMimeType(mimeType).setCodecs(codecs)
        if (smallest.width > 0 && smallest.height > 0) setWidth(smallest.width).setHeight(smallest.height)
        if (smallest.colorInfo != null) setColorInfo(smallest.colorInfo)
    }.build()
}

/**
 * Has a stream of several qualities be only the smallest, and without the sound beside it. `FrameExtractor` lets nobody
 * choose, and Media3 would take the one that fits the screen: ten times as much for a picture as wide as a finger.
 *
 * And has it begin at its beginning, wherever it wants to be begun (`#EXT-X-START`): `FrameExtractor` counts from
 * there, and each picture would be that of another place.
 */
internal class SmallestPicture(private val inner: HlsPlaylistParserFactory) : HlsPlaylistParserFactory {
    override fun createPlaylistParser() = small(inner.createPlaylistParser())

    override fun createPlaylistParser(
        multivariantPlaylist: HlsMultivariantPlaylist,
        previousMediaPlaylist: HlsMediaPlaylist?,
    ) = small(inner.createPlaylistParser(multivariantPlaylist, previousMediaPlaylist))

    private fun small(parser: ParsingLoadable.Parser<HlsPlaylist>) = ParsingLoadable.Parser { uri, input ->
        when (val playlist = parser.parse(uri, input)) {
            is HlsMultivariantPlaylist -> playlist.onlySmallest()
            is HlsMediaPlaylist -> playlist.with(startOffsetUs = C.TIME_UNSET)
            else -> playlist
        }
    }

    private fun HlsMultivariantPlaylist.onlySmallest(): HlsMultivariantPlaylist {
        val index = smallest() ?: return this
        return copy(listOf(StreamKey(HlsMultivariantPlaylist.GROUP_INDEX_VARIANT, index)))
    }
}
