package dev.akash.skyplayer

import android.os.SystemClock
import android.util.Log
import androidx.media3.common.Format
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.exoplayer.DecoderCounters
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.mediacodec.MediaCodecRenderer.DecoderInitializationException
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import dev.akash.skyplayer.decode.DecoderPlan
import dev.akash.skyplayer.decode.NextPicture
import dev.akash.skyplayer.decode.PictureLook
import dev.akash.skyplayer.decode.Retry
import dev.akash.skyplayer.decode.SkyRenderersFactory
import dev.akash.skyplayer.decode.SoundOut
import dev.akash.skyplayer.decode.Trouble
import dev.akash.skyplayer.decode.WRONG_KEYS
import dev.akash.skyplayer.decode.codecName
import dev.akash.skyplayer.decode.soundOut
import dev.akash.skyplayer.decode.toPicture
import dev.akash.skyplayer.decode.troubleIn
import dev.akash.skyplayer.decode.undecoded
import dev.akash.skyplayer.decode.unplayable
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage

/**
 * Who decodes in one open. It watches each ExoPlayer that the open builds, one after the other, and says
 * when there has to be another, and from which plan.
 *
 * It builds nothing and lets go of nothing itself: that is [Playback]'s, by [rebuild]. All of it is for the
 * main thread.
 */
internal class Decoding(
    private val first: DecoderPlan,
    private val wishes: Wishes,
    private val reports: Reports,
    /** Takes back what the viewer has picked for a type, and tells whether there was such a pick. */
    private val goBack: (TrackTypeMessage) -> Boolean,
    /** Builds the ExoPlayer again, after so many milliseconds. */
    private val rebuild: (delayMs: Long) -> Unit,
    private val onFailed: (FailureKindMessage, String) -> Unit,
) {
    /** What this open goes by. A plan holds what was tried, so no build may begin with a fresh one. */
    private var plan = first

    /** Null while there is no ExoPlayer. */
    private var build: Build? = null

    /** How the sound went out last, and whether anybody here can decode it. A new ExoPlayer begins with that. */
    private var way = SoundOut.PLAIN
    private var canDecode = true

    /**
     * Whether another ExoPlayer may be built just for a speed: somebody here can decode the sound, and the
     * film doesn't begin again for it.
     */
    private val canGoAnotherWay: Boolean get() = canDecode && reports.canGoOnAnew

    /** As they are heard. Sound that is decoded elsewhere can't be made louder, and knows one speed only. */
    val volume: Double get() = way.heard(wishes.volume)
    val rate: Double
        get() = if (plan.forRate(wishes.rate, way) != null && !canGoAnotherWay) 1.0 else wishes.rate

    /** The decoders that Dart was told of last, by their names. */
    private val told = mutableMapOf<TrackTypeMessage, String>()

    /** The plan for the next ExoPlayer. Since the last one, the viewer may have wished for another speed. */
    fun nextPlan(): DecoderPlan {
        if (canDecode) plan.forRate(wishes.rate, way)?.let { plan = it }
        return plan
    }

    /** Watches [exo], which was built from [nextPlan] with these [renderers]. */
    fun follow(exo: ExoPlayer, renderers: SkyRenderersFactory) {
        val next = Build(exo, renderers)
        build = next
        exo.addAnalyticsListener(next)
        if (plan.tunneling) exo.setTunneling(true)
        setVolume()
        setRate()
    }

    /** The ExoPlayer goes. What still comes of it counts no more. */
    fun leave() {
        val old = build ?: return
        build = null
        old.exo.removeAnalyticsListener(old)
    }

    fun setVolume() {
        val build = build ?: return
        build.exo.volume = minOf(wishes.volume, 1.0).toFloat()
        build.renderers.boost.gain = wishes.volume.toFloat()
    }

    /** Where the sound goes out in a way that knows one speed only, this takes another way, or none. */
    fun setRate() {
        val exo = build?.exo ?: return
        val other = plan.forRate(wishes.rate, way)
        if (other != null && canGoAnotherWay) {
            // At the end nothing is built again. [Playback] asks once more when it leaves that.
            if (!reports.hasEnded) again(Retry(other), "another speed needs decoded sound")
            return
        }
        // A speed must not end the film, nor change its language, nor take it back to its start.
        exo.setPlaybackSpeed(rate.toFloat())
    }

    /** Whether the ExoPlayer that there is plays in tunnel mode. */
    val isTunneling: Boolean get() = build?.renderers?.plan?.tunneling == true

    /** Takes the viewer's wish while it plays. */
    fun setTunneling(wanted: Boolean) {
        val build = build
        if (build == null) {
            plan = plan.withTunneling(wanted)
        } else {
            build.exo.setTunneling(build.renderers.tunneling(wanted))
            plan = build.renderers.plan
        }
    }

    /**
     * Takes an [error] that has stopped the player, and tells whether it goes on. If not, the error isn't
     * about decoding, or nothing is left to try.
     */
    fun goesOnAfter(error: PlaybackException): Boolean {
        val build = build ?: return false
        val failure = undecoded(error) ?: return isLockedPick(error)
        val retry = build.renderers.after(error, build.playedMs, reports.canGoOnAnew) ?: withoutPick(troubleIn(error))
            ?: return false
        recover(retry, failure.message, failure.kind)
        return true
    }

    /** Whether the key for what the viewer has picked is missing. What played before it had one. */
    private fun isLockedPick(error: PlaybackException): Boolean {
        val failure = failureOf(error)
        if (failure.kind != FailureKindMessage.DRM) return false
        recover(withoutPick(null) ?: return false, failure.message, failure.kind)
        return true
    }

    /** Takes a decoder that hangs, and tells whether it goes on. */
    fun goesOnAfterHang(): Boolean {
        val build = build ?: return false
        val retry = build.renderers.after(Trouble.Hang, build.playedMs) ?: withoutPick(Trouble.Hang) ?: return false
        recover(retry, HANGS)
        return true
    }

    /**
     * To be called about once a second for as long as the picture has nothing to show. A decoder that takes
     * all that it is given and gives nothing back fails in no call, so Media3 waits for it for ever. Cheap
     * boxes have such ones, and a wrong key may end there too. [hasMore] says whether there is something of
     * the picture that it has still to take.
     */
    fun pictureIsDue(hasMore: Boolean) {
        givesNothing(build?.silentPicture(hasMore) ?: return)
    }

    /**
     * To be called about once a second while the picture has a decoder. After the first picture Media3 calls it ready
     * for as long as there is more to decode. So one could stand until the end of the film, while the sound goes on.
     * A film that would begin at its start again for that does better with its sound.
     */
    fun pictureIsAt(look: PictureLook) {
        val picture = build?.frozenPicture(look) ?: return
        if (reports.canGoOnAnew) givesNothing(picture, isStuck = true)
    }

    /**
     * To be called when nothing more of the picture comes. Its decoder may have taken a short film to its end before
     * anybody grew impatient, and have given nothing back. Then that isn't the end.
     */
    fun pictureIsThrough() {
        if (reports.hasEnded) return
        val build = build ?: return
        // Radio may have its cover as a picture track. It has played without it so far.
        givesNothing(build.swallowedPicture() ?: return, isMissed = !build.isCover)
    }

    /**
     * The decoder of [picture] is of no use. Unless the picture [isMissed], the film goes on without it at the worst.
     * One that [isStuck] has shown that it can decode it, and only needs a new start. It gets one a minute, and no
     * failure: the sound goes on, and the picture may come back by itself, as where a channel's own was broken.
     */
    private fun givesNothing(picture: Format, isMissed: Boolean = true, isStuck: Boolean = false) {
        val build = build ?: return
        val isLocked = picture.drmInitData != null
        val trouble = Trouble.Decoder(
            mimeType = picture.sampleMimeType.orEmpty(),
            picture = picture.toPicture(),
            ffmpeg = false,
            encrypted = isLocked,
        )
        // A wrong key looks like this too. A start without the hurry would take as long again, and the decoder be blamed.
        val retry = (if (isStuck) build.renderers.after(Trouble.Freeze, build.playedMs) else null)
            ?: (if (isLocked) null else build.renderers.after(trouble, build.playedMs))
            ?: withoutPick(trouble)
        if (retry == null && (isStuck || !isMissed)) return
        recoverOrFail(retry, "A decoder gives no picture of ${picture.codecName()}", isLocked)
    }

    /**
     * To be called about once a second for as long as the sound isn't ready, though there is some to decode. Media3
     * would wait for it for ever, and the picture with it.
     */
    fun soundIsDue() {
        val build = build ?: return
        val sound = build.silentSound() ?: return
        val isLocked = sound.drmInitData != null
        val trouble =
            Trouble.Decoder(sound.sampleMimeType.orEmpty(), picture = null, ffmpeg = false, encrypted = isLocked)
        // What has been decoded before only needs an output that is made anew.
        val isStuck = build.soundsGiven > 0
        val retry = (if (isStuck) build.renderers.after(Trouble.Clock, build.playedMs) else null)
            ?: build.renderers.after(trouble, build.playedMs) ?: withoutPick(trouble)
        recoverOrFail(retry, "The sound doesn't get ready: ${sound.codecName()}", isLocked)
    }

    private fun recoverOrFail(retry: Retry?, what: String, isLocked: Boolean) = when {
        retry != null -> recover(retry, what)
        isLocked -> onFailed(FailureKindMessage.DRM, WRONG_KEYS)
        else -> onFailed(FailureKindMessage.DECODER, what)
    }

    /**
     * Nothing is left to try. But what the viewer has picked may be too much for this device, and what played
     * before it isn't. All that was tried so far was tried with the pick, so it counts no more.
     */
    private fun withoutPick(trouble: Trouble?): Retry? {
        val types = when (trouble) {
            is Trouble.Decoder if trouble.picture != null -> listOf(TrackTypeMessage.VIDEO)
            is Trouble.Decoder, is Trouble.Output -> listOf(TrackTypeMessage.AUDIO)
            // Nobody knows which.
            else -> listOf(TrackTypeMessage.VIDEO, TrackTypeMessage.AUDIO)
        }
        return if (types.any(goBack)) Retry(first.withTunneling(plan.tunneling)) else null
    }

    /** Goes on by itself after a failure, of which Dart is told. */
    private fun recover(retry: Retry, what: String, kind: FailureKindMessage = FailureKindMessage.DECODER) {
        again(retry, what)
        reports.event(
            EventMessage(
                openId = reports.openId,
                kind = EventKindMessage.FAILED,
                failureKind = kind,
                message = what,
                recoverable = true,
            ),
        )
    }

    /** Tells who decodes from now on. The same one isn't told twice. */
    private fun tellDecoder(type: TrackTypeMessage, name: String, isHardware: Boolean) {
        if (told.put(type, name) == name) return
        reports.event(
            EventMessage(
                openId = reports.openId,
                kind = EventKindMessage.DECODER_SELECTED,
                decoderTrackType = type,
                decoderName = name,
                decoderHardware = isHardware,
            ),
        )
    }

    private fun again(retry: Retry, why: String) {
        Log.i(TAG, "Another ExoPlayer in ${retry.delayMs} ms: $why")
        plan = retry.plan
        rebuild(retry.delayMs)
    }

    /** Media3's own calls about one ExoPlayer, and what is known of it. */
    private inner class Build(val exo: ExoPlayer, val renderers: SkyRenderersFactory) : AnalyticsListener {
        private var beganMs: Long? = null
        private var pictureDecoder: String? = null
        private var picture: Format? = null
        private var sound: Format? = null

        /** Whether a hardware decoder for the picture has just not been to be had. */
        private var isHardwareTaken = false

        private val noPicture = Silence()
        private val noOther = Silence()
        private val nextPicture = NextPicture()
        private val noSound = Silence()

        /** How much the decoder had taken when the last picture came back, or at the last seek. */
        private var takenBefore = 0
        private val taken: Int get() = counted { queuedInputBufferCount }

        /** How many pictures it has given back, seen or not. */
        private val given: Int
            get() = counted { renderedOutputBufferCount + skippedOutputBufferCount + droppedBufferCount }

        private inline fun counted(what: DecoderCounters.() -> Int) = exo.videoDecoderCounters?.run {
            ensureUpdated()
            what()
        } ?: 0

        /** What a decoder had in it before a seek never comes back. */
        override fun onPositionDiscontinuity(
            eventTime: EventTime,
            oldPosition: Player.PositionInfo,
            newPosition: Player.PositionInfo,
            reason: Int,
        ) {
            if (reason != Player.DISCONTINUITY_REASON_SEEK) return
            takenBefore = taken
            nextPicture.forget()
        }

        /**
         * The picture that its decoder keeps to itself for too long now, though there is enough to decode. What
         * is buffered may be sound alone. So it counts only while the decoder has more to take, or has taken
         * more than any holds on to.
         */
        fun silentPicture(hasMore: Boolean): Format? {
            val pictures = given
            // The decoder counts anew each time it is switched on.
            if (pictures != noPicture.given || taken < takenBefore) takenBefore = if (pictures == 0) 0 else taken
            val isFed = hasMore || taken - takenBefore >= HELD_AT_MOST
            return noPicture.lasting(pictures, picture, isTrouble = pictureDecoder != null && isFed && waitsWithEnough)
        }

        /** The picture that has stood still for too long now, while the film plays and its decoder has the next one. */
        fun frozenPicture(look: PictureLook): Format? {
            val pictures = given
            val isMissing = nextPicture.isMissing(look, pictures)
            // In tunnel mode the device shows them by itself, and not each one tells of it.
            val counts = pictureDecoder != null && exo.isPlaying && !renderers.plan.tunneling
            return noOther.lasting(pictures, picture, isTrouble = isMissing && counts)
        }

        /** The sound that hasn't got ready for too long now, though there is enough to decode. */
        fun silentSound(): Format? = noSound.lasting(soundsGiven, sound, isTrouble = exo.playWhenReady && waitsWithEnough)

        /** How often sound has come back. */
        val soundsGiven: Int
            get() = exo.audioDecoderCounters?.run {
                ensureUpdated()
                renderedOutputBufferCount
            } ?: 0

        private val waitsWithEnough
            get() = exo.playbackState == Player.STATE_BUFFERING && exo.totalBufferedDuration >= ENOUGH_MS

        /** The picture of which its decoder has taken something, and given nothing back so far. */
        fun swallowedPicture(): Format? = picture?.takeIf { pictureDecoder != null && taken > 0 && given == 0 }

        /** Whether the decoder has been given a single picture. */
        val isCover get() = taken == 1

        /** The time since the first picture or sound. */
        val playedMs: Long get() = beganMs?.let { SystemClock.elapsedRealtime() - it } ?: 0

        private fun begins() {
            if (beganMs == null) beganMs = SystemClock.elapsedRealtime()
        }

        override fun onRenderedFirstFrame(eventTime: EventTime, output: Any, renderTimeMs: Long) = begins()

        override fun onAudioPositionAdvancing(eventTime: EventTime, playoutStartSystemTimeMs: Long) = begins()

        /** Comes for every error of a decoder, also of one that Media3 has another for. */
        override fun onVideoCodecError(eventTime: EventTime, videoCodecError: Exception) {
            val decoder = (videoCodecError as? DecoderInitializationException)?.codecInfo ?: return
            if (decoder.hardwareAccelerated) isHardwareTaken = true
        }

        override fun onVideoDecoderInitialized(
            eventTime: EventTime,
            decoderName: String,
            initializedTimestampMs: Long,
            initializationDurationMs: Long,
        ) {
            val isHardware = renderers.isHardware(decoderName)
            val hasSteppedIn = isHardwareTaken && !isHardware
            isHardwareTaken = false
            pictureDecoder = decoderName
            tellDecoder(TrackTypeMessage.VIDEO, decoderName, isHardware)
            val retry = if (hasSteppedIn) renderers.after(Trouble.StandIn, playedMs) else null
            if (retry != null) again(retry, "a slow decoder has stepped in for a busy one") else checkColours()
        }

        override fun onVideoDecoderReleased(eventTime: EventTime, decoderName: String) {
            if (pictureDecoder == decoderName) pictureDecoder = null
        }

        override fun onVideoInputFormatChanged(
            eventTime: EventTime,
            format: Format,
            decoderReuseEvaluation: DecoderReuseEvaluation?,
        ) {
            picture = format
            checkColours()
        }

        private fun checkColours() {
            val retry = renderers.afterFormat(pictureDecoder ?: return, picture ?: return) ?: return
            again(retry, "the picture turned out to be HDR")
        }

        override fun onAudioInputFormatChanged(
            eventTime: EventTime,
            format: Format,
            decoderReuseEvaluation: DecoderReuseEvaluation?,
        ) {
            sound = format
        }

        override fun onAudioDecoderInitialized(
            eventTime: EventTime,
            decoderName: String,
            initializedTimestampMs: Long,
            initializationDurationMs: Long,
        ) = tellDecoder(TrackTypeMessage.AUDIO, decoderName, renderers.isHardware(decoderName))

        override fun onAudioTrackInitialized(eventTime: EventTime, audioTrackConfig: AudioSink.AudioTrackConfig) {
            way = soundOut(audioTrackConfig)
            canDecode = sound?.let(renderers::decodes) ?: true
            // Media3 has set the speed back where this way knows only one.
            setRate()
            reports.tell()
        }

        override fun onTracksChanged(eventTime: EventTime, tracks: Tracks) {
            val lost = unplayable(tracks) ?: return
            if (lost.locked) {
                onFailed(FailureKindMessage.DRM, "The key for ${lost.codecs} is missing")
            } else {
                onFailed(FailureKindMessage.DECODER, "Nothing here can decode ${lost.codecs}")
            }
        }
    }

    private fun ExoPlayer.setTunneling(on: Boolean) {
        val now = trackSelectionParameters as? DefaultTrackSelector.Parameters ?: return
        trackSelectionParameters = now.buildUpon().setTunnelingEnabled(on).build()
    }

    /** For how long a decoder has given nothing back, by looks about a second apart. */
    private class Silence {
        /** What had come back at the last look. */
        var given = 0
            private set
        private var lookedAtMs = 0L
        private var sinceMs = 0L

        /** The [format], if it has lasted too long by now. Only that counts in which there [isTrouble]. */
        fun lasting(given: Int, format: Format?, isTrouble: Boolean): Format? {
            val nowMs = SystemClock.elapsedRealtime()
            val isSame = given == this.given && nowMs - lookedAtMs < LOST_SIGHT_MS
            if (!isTrouble || !isSame) sinceMs = nowMs
            this.given = given
            lookedAtMs = nowMs
            // The next key may still be under way.
            val limitMs = if (format?.drmInitData != null) SILENT_WITH_KEY_MS else SILENT_MS
            return format?.takeIf { nowMs - sinceMs >= limitMs }
        }
    }

    companion object {
        private const val TAG = "SkyPlayer"
        const val HANGS = "A decoder hangs"

        /** With so much of the film ahead it isn't the network that the picture waits for. */
        private const val ENOUGH_MS = 2_000L

        /** A decoder keeps up to 16 pictures to put them in order, and has some more under way. */
        private const val HELD_AT_MOST = 40
        private const val SILENT_MS = 8_000L

        /** Media3 asks for a licence twice, for 15 s each. */
        private const val SILENT_WITH_KEY_MS = 35_000L
        private const val LOST_SIGHT_MS = 3_000L
    }
}
