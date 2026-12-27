package dev.akash.skyplayer.cs3

import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** CloudStream has no tests of these rules. These say what its code does. */
@RunWith(RobolectricTestRunner::class)
internal class LiveManagerTest {
    private var nowMs = 1_000_000L
    private var isDynamic = true
    private var durationMs = 30_000L
    private var positionMs = 0L
    private var offsetMs = C.TIME_UNSET

    private val player = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(Player::class.java)) { _, method, _ ->
        when (method.name) {
            "isCurrentMediaItemDynamic" -> isDynamic
            "getDuration" -> durationMs
            "getCurrentPosition" -> positionMs
            "getCurrentLiveOffset" -> offsetMs
            "getCurrentMediaItemIndex" -> 0
            else -> throw UnsupportedOperationException(method.name)
        }
    } as Player
    private val live = LiveManager(player) { nowMs }

    /** A window of the stream comes. */
    private fun window(durationMs: Long = 30_000, isDynamic: Boolean = true) {
        this.durationMs = durationMs
        val us = if (durationMs == C.TIME_UNSET) durationMs else durationMs * 1_000
        live.onTimelineChanged(SinglePeriodTimeline(us, true, isDynamic, false, null, MediaItem.EMPTY), 0)
    }

    @Test
    fun `without a time of the server's the live point goes by when the window came`() {
        // The middle of the window, less a bit, is nearer than five seconds from its end.
        window()
        assertEquals(8_000, live.getTimeAheadOfLive(20_000))
        nowMs += 5_000
        assertEquals(3_000, live.getTimeAheadOfLive(20_000))
        assertEquals(0, live.getTimeAheadOfLive(17_000))
        window(durationMs = 10_000)
        assertEquals("a short one", 8_000, live.getTimeAheadOfLive(10_000))
    }

    @Test
    fun `with one it goes by that`() {
        window(durationMs = 600_000)
        offsetMs = 2_000
        positionMs = 598_000
        assertEquals("five seconds behind", 3_000, live.getTimeAheadOfLive(598_000))
        offsetMs = 20_000
        positionMs = 580_000
        assertEquals("also for another place", 3_000, live.getTimeAheadOfLive(598_000))
        assertEquals(0, live.getTimeAheadOfLive(580_000))
        offsetMs = 700_000
        // The middle of ten minutes, less three seconds.
        assertEquals("one that can't be is left aside", 1_000, live.getTimeAheadOfLive(298_000))
    }

    @Test
    fun `a film, and a stream of which nothing is known, have no live point`() {
        assertEquals(0, live.getTimeAheadOfLive(20_000))
        window(durationMs = C.TIME_UNSET)
        live.onTimelineChanged(Timeline.EMPTY, 0)
        assertEquals(0, live.getTimeAheadOfLive(20_000))
        isDynamic = false
        window(isDynamic = false)
        assertEquals(0, live.getTimeAheadOfLive(29_000))
    }
}
