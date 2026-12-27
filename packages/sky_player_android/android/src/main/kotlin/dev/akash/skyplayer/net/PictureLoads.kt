package dev.akash.skyplayer.net

import androidx.media3.common.C
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.hls.SkyHls
import androidx.media3.exoplayer.source.CompositeSequenceableLoaderFactory
import androidx.media3.exoplayer.source.DefaultCompositeSequenceableLoaderFactory
import androidx.media3.exoplayer.source.SequenceableLoader
import androidx.media3.exoplayer.source.chunk.ChunkSampleStream
import dev.akash.skyplayer.decode.PictureRest
import java.io.IOException

/**
 * What Media3 loads side by side where the sound has segments of its own. Once the picture is at [rest] nothing of it
 * comes, and the player hears of the other loaders alone: how far they are, and whether they load. On the way back the
 * picture's begins at the place, unless what it has reaches as far. The sound's never hears of it.
 *
 * Behind the last of the sound the picture's goes on, too. For where all is there Media3 turns to the next part of the
 * film for good, and what were missing of this one then would never come.
 */
internal class PictureLoads(
    private val rest: PictureRest,
    private val media3: CompositeSequenceableLoaderFactory = DefaultCompositeSequenceableLoaderFactory(),
) : CompositeSequenceableLoaderFactory by media3 {
    override fun create(loaders: List<SequenceableLoader>, trackTypes: List<List<Int>>): SequenceableLoader {
        val all = media3.create(loaders, trackTypes)
        val (pictures, others) = loaders.indices.partition {
            loaders[it].canGoTo && C.TRACK_TYPE_VIDEO in trackTypes[it] && C.TRACK_TYPE_AUDIO !in trackTypes[it]
        }
        if (pictures.isEmpty() || others.none { C.TRACK_TYPE_AUDIO in trackTypes[it] }) return all
        return Loads(all, media3.create(others.map(loaders::get), others.map(trackTypes::get)), pictures.map(loaders::get))
    }

    private inner class Loads(
        private val all: SequenceableLoader,
        private val heard: SequenceableLoader,
        private val pictures: List<SequenceableLoader>,
    ) : SequenceableLoader {
        /** For another sound or text Media3 makes a new one of these, and the picture's loader may have rested before. */
        private var rests = rest.stopsLoading
        private val now get() = if (rests) heard else all

        private fun look(positionUs: Long) {
            val rests = rest.isOn && rest.hasBegun && heard.nextLoadPositionUs != C.TIME_END_OF_SOURCE
            val isChange = this.rests != rests
            this.rests = rests
            rest.stopsLoading = rests
            if (!isChange) return
            // Media3 only asks for more when a load has ended. The picture would wait for one of the sound, which may have
            // had its last. And the sound would wait for one of the picture, that fails now or takes longer than it lasts.
            val info = LoadingInfo.Builder().setPlaybackPositionUs(positionUs).build()
            if (!rests) for (picture in pictures) {
                picture.goOnFrom(positionUs)
                picture.continueLoading(info)
            }
            heard.continueLoading(info)
        }

        override fun reevaluateBuffer(positionUs: Long) {
            look(positionUs)
            now.reevaluateBuffer(positionUs)
        }

        override fun continueLoading(loadingInfo: LoadingInfo): Boolean {
            look(loadingInfo.playbackPositionUs)
            return now.continueLoading(loadingInfo)
        }

        override fun getBufferedPositionUs() = now.bufferedPositionUs

        override fun getNextLoadPositionUs() = now.nextLoadPositionUs

        override fun isLoading() = now.isLoading
    }

    /** Whether it can be sent to a place without the others. */
    private val SequenceableLoader.canGoTo get() = this is ChunkSampleStream<*> || SkyHls.isLoader(this)

    private fun SequenceableLoader.goOnFrom(positionUs: Long) {
        val reachesUs = bufferedPositionUs
        val isThere = reachesUs == C.TIME_END_OF_SOURCE || reachesUs > positionUs
        if (isThere && !hasFailed()) return
        if (this is ChunkSampleStream<*>) {
            // Inside of what it has it would only jump, and keep the error.
            seekToUs(FAR_US)
            seekToUs(positionUs)
        } else {
            SkyHls.goTo(this, positionUs)
        }
    }

    /** Whether an error has ended it. While it rested nobody has heard of that. */
    private fun SequenceableLoader.hasFailed() = try {
        if (this is ChunkSampleStream<*>) maybeThrowError() else SkyHls.maybeThrowError(this)
        false
    } catch (_: IOException) {
        true
    }

    private companion object {
        /** Behind the end of any film. */
        const val FAR_US = Long.MAX_VALUE / 2
    }
}
