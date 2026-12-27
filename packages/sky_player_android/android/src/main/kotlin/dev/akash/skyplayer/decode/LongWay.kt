package dev.akash.skyplayer.decode

import androidx.media3.common.C

/**
 * When a picture on the way to a place asks for a look ahead, whether a key frame nearer to the place is there already.
 *
 * HLS and DASH hand out a segment from its beginning, whatever lies in it: 8 s of 4K cost a phone 3.5 s until the
 * place's own picture came, and many a TV box decodes no faster than that. With a key frame every second or two, all
 * but the last stretch is for nothing. A file is read from the key frame before the place, so nothing is found there.
 *
 * Going on from another key frame empties the decoder, which costs some pictures. So it has to be worth it, and since a
 * segment arrives bit by bit, there is a while between two looks.
 */
internal class LongWay {
    private var lastUs: Long? = null
    private var lookedMs: Long? = null
    private var wasKeyFrame = false

    /**
     * Whether pictures are marked as key frames that aren't: some servers' MP4s mark every one. A decoder that begins
     * with such a picture shows a grey or a broken one. Where each really is one, all of them are decoded, as before.
     */
    private var isEachMarked = false

    fun setOut() {
        lastUs = null
        lookedMs = null
        wasKeyFrame = false
        isEachMarked = false
    }

    /** The decoder gets the next picture, some time before it gives it. */
    fun given(isKeyFrame: Boolean) {
        isEachMarked = isEachMarked || isKeyFrame && wasKeyFrame
        wasKeyFrame = isKeyFrame
    }

    /**
     * At [nowMs] the decoder gives the picture of [pictureUs], and the place is [placeUs]. [endUs] is where the film
     * ends, or [C.TIME_UNSET], which [isLive] explains or doesn't.
     *
     * Behind the last picture of a film that is loaded to its end, Media3 leaves out that one as well, and the sound may
     * go on for minutes. So nothing is left out nearer to the end than the app has films loaded ahead, nor where pictures
     * come seldom.
     */
    fun isWorthALook(pictureUs: Long, placeUs: Long, endUs: Long, isLive: Boolean, nowMs: Long): Boolean {
        val gapUs = pictureUs - (lastUs ?: pictureUs)
        lastUs = pictureUs
        val mayLeaveOut = if (endUs == C.TIME_UNSET) isLive else endUs - placeUs > LAST_MINUTES_US
        if (!mayLeaveOut || isEachMarked || gapUs !in 1..STILLS_US || placeUs - pictureUs <= SHORT_US) return false
        if (nowMs - (lookedMs ?: return look(nowMs)) < BETWEEN_LOOKS_MS) return false
        return look(nowMs)
    }

    private fun look(nowMs: Long): Boolean {
        lookedMs = nowMs
        return true
    }

    private companion object {
        const val SHORT_US = 500_000L
        const val STILLS_US = 200_000L
        const val LAST_MINUTES_US = 360_000_000L
        const val BETWEEN_LOOKS_MS = 250L
    }
}
