package dev.akash.skyplayer.net

import androidx.media3.exoplayer.hls.playlist.DefaultHlsPlaylistParserFactory
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import androidx.media3.exoplayer.upstream.ParsingLoadable

/**
 * Takes every segment of an HLS stream with several qualities for one that can be played by itself, as
 * hls.js and Shaka do, whether the playlist says so (`EXT-X-INDEPENDENT-SEGMENTS`) or not. Many don't.
 *
 * Media3 then changes the quality only by loading the time of the last segment once more, and not at all
 * once that has been played (`HlsChunkSource.java:1081`, `:1179`). On a link that has become too slow it
 * always has, so the quality would never go down.
 *
 * A stream may be cut elsewhere all the same. For that there is `fromWholePicture`. There Media3 keeps the
 * quality it has for as long as nothing is ahead (`HlsChunkSource.java:1145`), so a link that is too slow from
 * the first segment on stays with its first choice. Such streams break the rules of HLS, and to call that
 * quality excluded would cost more: a segment that is gone would find no other quality to go on in.
 */
internal class IndependentSegments : HlsPlaylistParserFactory {
    private val media3 = DefaultHlsPlaylistParserFactory()

    override fun createPlaylistParser(): ParsingLoadable.Parser<HlsPlaylist> = media3.createPlaylistParser()

    /** A quality's playlist takes over what the one with all of them says (`HlsPlaylistParser.java:862`). */
    override fun createPlaylistParser(
        multivariantPlaylist: HlsMultivariantPlaylist,
        previousMediaPlaylist: HlsMediaPlaylist?,
    ): ParsingLoadable.Parser<HlsPlaylist> =
        media3.createPlaylistParser(sayingSo(multivariantPlaylist), previousMediaPlaylist)

    private fun sayingSo(all: HlsMultivariantPlaylist): HlsMultivariantPlaylist {
        if (all.hasIndependentSegments || all.variants.size < 2) return all
        return all.with(hasIndependentSegments = true)
    }
}
