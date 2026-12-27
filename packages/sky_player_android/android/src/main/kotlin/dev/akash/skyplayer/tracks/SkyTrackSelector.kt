package dev.akash.skyplayer.tracks

import android.content.Context
import android.util.Pair
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Timeline
import androidx.media3.common.TrackSelectionParameters
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.trackselection.TrackSelector
import androidx.media3.exoplayer.trackselection.TrackSelectorResult
import androidx.media3.exoplayer.upstream.BandwidthMeter

/** What one ExoPlayer chooses its tracks with. Each needs its own; [tracks] are those of the open. */
internal fun newTrackSelector(context: Context, tracks: OpenTracks): TrackSelector = SkyTrackSelector(context, tracks)

/**
 * Media3's selector with our choice in it. The choice is made here, before anything is loaded, and
 * not when the tracks are told of: then the wrong sound would have been fetched, and a file even
 * has to go back for the right one.
 *
 * Media3's own is a part of this one and not its parent, because the parent lets nobody see the
 * groups in the order of the source (`MappingTrackSelector.selectTracks` is final).
 */
private class SkyTrackSelector(context: Context, tracks: OpenTracks) : TrackSelector() {
    private val media3 = NarrowedTrackSelector(context, tracks)

    init {
        tracks.chooseAgain = { invalidate(/* parameters = */ null) }
    }

    override fun selectTracks(
        rendererCapabilities: Array<RendererCapabilities>,
        trackGroups: TrackGroupArray,
        periodId: MediaSource.MediaPeriodId,
        timeline: Timeline,
    ): TrackSelectorResult {
        media3.groups = trackGroups
        return media3.selectTracks(rendererCapabilities, trackGroups, periodId, timeline)
    }

    override fun init(listener: InvalidationListener, bandwidthMeter: BandwidthMeter) {
        super.init(listener, bandwidthMeter)
        media3.init(listener, bandwidthMeter)
    }

    override fun release() {
        media3.release()
        super.release()
    }

    override fun onSelectionActivated(info: Any?) = media3.onSelectionActivated(info)

    override fun onParametersActivated(parameters: TrackSelectionParameters?) = media3.onParametersActivated(parameters)

    override fun getParameters(): TrackSelectionParameters = media3.parameters

    override fun setParameters(parameters: TrackSelectionParameters) = media3.setParameters(parameters)

    override fun isSetParametersSupported() = media3.isSetParametersSupported

    override fun setAudioAttributes(audioAttributes: AudioAttributes) = media3.setAudioAttributes(audioAttributes)

    override fun getRendererCapabilitiesListener(): RendererCapabilities.Listener? = media3.rendererCapabilitiesListener
}

/**
 * Media3's selector, which sees only the pictures and sounds that it may take. Which of them, one
 * or several to change between, is still its choice, and it knows the screen, the decoders and
 * tunneling. Subtitles are none of its business: its own rules follow the system's captions.
 */
private class NarrowedTrackSelector(context: Context, private val tracks: OpenTracks) : DefaultTrackSelector(context) {
    /** Those to choose from, in the order of the source. */
    var groups: TrackGroupArray = TrackGroupArray.EMPTY

    private var subtitle: Pair<ExoTrackSelection.Definition, Int>? = null

    override fun selectAllTracks(
        definitions: Array<ExoTrackSelection.Definition?>,
        mappedTrackInfo: MappedTrackInfo,
        rendererFormatSupports: Array<Array<IntArray>>,
        rendererMixedMimeTypeAdaptationSupports: IntArray,
        params: Parameters,
    ) {
        // Which renderer each group went to, and its place there.
        val places = List(groups.length) { group ->
            (0 until mappedTrackInfo.rendererCount).firstNotNullOfOrNull { renderer ->
                val own = mappedTrackInfo.getTrackGroups(renderer)
                (0 until own.length).firstOrNull { own[it] === groups[group] }?.let { Place(renderer, it) }
            }
        }
        val choice = tracks.choose(groups) { group, index ->
            val place = places[group]
            if (place == null) {
                C.FORMAT_UNSUPPORTED_TYPE
            } else {
                RendererCapabilities.getFormatSupport(rendererFormatSupports[place.renderer][place.group][index])
            }
        }
        subtitle = choice.subtitle?.takeIf { !it.isFile }?.let {
            Pair(ExoTrackSelection.Definition(groups[it.group], it.index), places[it.group]!!.renderer)
        }
        val allowed = (choice.pictures + choice.sounds).mapTo(HashSet()) { places[it.group] to it.index }
        // The array has one more part than there are renderers, for the groups that none takes.
        val narrowed = Array(rendererFormatSupports.size) { renderer ->
            val supports = rendererFormatSupports[renderer]
            if (renderer == mappedTrackInfo.rendererCount || mappedTrackInfo.getRendererType(renderer) !in NARROWED) {
                supports
            } else {
                Array(supports.size) { group ->
                    IntArray(supports[group].size) { index ->
                        if (Place(renderer, group) to index in allowed) supports[group][index] else UNSUPPORTED
                    }
                }
            }
        }
        super.selectAllTracks(
            definitions,
            mappedTrackInfo,
            narrowed,
            rendererMixedMimeTypeAdaptationSupports,
            params,
        )
    }

    override fun selectTextTrack(
        mappedTrackInfo: MappedTrackInfo,
        rendererFormatSupports: Array<Array<IntArray>>,
        params: Parameters,
        selectedAudioLanguage: String?,
    ): Pair<ExoTrackSelection.Definition, Int>? = subtitle

    /** A cover, or the small pictures for a seek bar: neither is what a viewer came for. */
    override fun selectImageTrack(
        mappedTrackInfo: MappedTrackInfo,
        rendererFormatSupports: Array<Array<IntArray>>,
        params: Parameters,
    ): Pair<ExoTrackSelection.Definition, Int>? = null

    private data class Place(val renderer: Int, val group: Int)

    private companion object {
        val NARROWED = setOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)
        val UNSUPPORTED = RendererCapabilities.create(C.FORMAT_UNSUPPORTED_TYPE)
    }
}
