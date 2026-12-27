package dev.akash.skyplayer

import android.content.Context
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.trackselection.TrackSelector
import dev.akash.skyplayer.buffer.BufferParts
import dev.akash.skyplayer.decode.DecoderPlan
import dev.akash.skyplayer.decode.SkyRenderersFactory
import dev.akash.skyplayer.tracks.OpenTracks
import dev.akash.skyplayer.tracks.newTrackSelector

/** What one build has to know of its open. The [tracks] outlive what is built. */
internal class BuildNeeds(val plan: DecoderPlan, val buffers: BufferParts, val tracks: OpenTracks)

/**
 * What one ExoPlayer is built from. All of it is made anew for every build and never kept over one: a
 * load control refuses a second playback thread, and what a dead player still holds would count against
 * the new one.
 */
internal class PlayerParts(
    val renderers: SkyRenderersFactory,
    val loadControl: LoadControl,
    val trackSelector: TrackSelector,
    /** Puts around the media source what has to lie around it. */
    val around: (MediaSource) -> MediaSource = { it },
)

internal fun newPlayerParts(context: Context, needs: BuildNeeds, soundFails: (() -> Boolean)? = null) = PlayerParts(
    renderers = SkyRenderersFactory(context, needs.plan, soundFails = soundFails),
    loadControl = needs.buffers.loadControl,
    trackSelector = newTrackSelector(context, needs.tracks),
    around = needs.buffers::around,
)
