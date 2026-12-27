package dev.akash.skyplayer.screen

import android.content.Context
import android.os.Looper
import android.os.SystemClock
import androidx.test.core.app.ApplicationProvider
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** When the window asks for a mode, when it gives it back, and how long a film waits. */
@RunWith(RobolectricTestRunner::class)
internal class FrameRateMatcherTest {
    private val tv = FakeTv(23.976f, 24f, 50f, 59.94f, 60f)
    private val activity = tv.newActivity()
    private val matcher = FrameRateMatcher(ApplicationProvider.getApplicationContext<Context>()).apply { attach(activity) }
    private val player = Any()

    /** After how long the display was ready. Null while it isn't. */
    private var readyMs: Long? = null
    private var timesReady = 0
    private var calls = 0

    private fun match(rate: Double?, by: Any = player) {
        val fromMs = SystemClock.uptimeMillis()
        readyMs = null
        timesReady = 0
        val call = ++calls
        matcher.match(by, rate) {
            // One that still waits is told when the next one comes.
            if (call == calls) {
                readyMs = SystemClock.uptimeMillis() - fromMs
                timesReady++
            }
        }
    }

    private fun pass(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    private fun ids(vararg rates: Float?) = rates.map { rate -> rate?.let(tv::idOf) ?: 0 }

    private fun assertReady(about: Long) = assertTrue("After $readyMs ms", readyMs!! in about - 5..about + 30)

    @Test
    fun `the window asks, and the film waits until the TV shows it`() {
        match(24.0)
        assertEquals(ids(null, 24f), activity.asked)
        pass(300)
        assertNull("Android has said nothing yet", readyMs)
        tv.switchTo(24f)
        pass(900)
        assertNull("The TV is still black", readyMs)
        pass(200)
        assertReady(1_300)
        pass(5_000)
        assertEquals(1, timesReady)
    }

    @Test
    fun `it waits for two seconds at most`() {
        match(24.0)
        pass(1_600)
        tv.switchTo(24f)
        pass(1_000)
        assertReady(2_000)
        match(50.0)
        pass(3_000)
        assertReady(2_000)
        assertEquals(1, timesReady)
    }

    @Test
    fun `another mode than the one asked for is no answer`() {
        match(24.0)
        tv.switchTo(50f)
        pass(1_500)
        assertNull(readyMs)
    }

    @Test
    fun `nothing is asked for and nobody waits where the display is right, or has nothing better`() {
        match(60.0)
        assertReady(0)
        match(30.0)
        assertReady(0)
        // None of the usual rates was found.
        match(null)
        assertReady(0)
        assertEquals(ids(null), activity.asked)
    }

    @Test
    fun `the next episode finds the mode there`() {
        match(24.0)
        tv.switchTo(24f)
        pass(2_000)
        matcher.rest(player)
        pass(9_000)
        matcher.stay(player)
        // However long it takes to find out its rate.
        pass(60_000)
        match(24.0)
        assertReady(0)
        assertEquals(ids(null, 24f), activity.asked)
    }

    @Test
    fun `an open right behind another waits for the same change`() {
        match(24.0)
        pass(500)
        match(24.0)
        assertNull(readyMs)
        tv.switchTo(24f)
        pass(1_100)
        assertReady(1_000)
        assertEquals(ids(null, 24f), activity.asked)
    }

    @Test
    fun `one that Android never gave isn't waited for again`() {
        match(24.0)
        pass(2_500)
        match(24.0)
        assertReady(0)
    }

    @Test
    fun `ten seconds after a stop the window has its old wish again`() {
        match(24.0)
        tv.switchTo(24f)
        matcher.rest(player)
        pass(9_900)
        assertEquals(ids(null, 24f), activity.asked)
        pass(200)
        assertEquals(ids(null, 24f, null), activity.asked)
    }

    @Test
    fun `with the player's end the window has it at once`() {
        match(24.0)
        matcher.leave(player)
        assertEquals(ids(null, 24f, null), activity.asked)
        // Once is enough.
        matcher.leave(player)
        pass(20_000)
        assertEquals(ids(null, 24f, null), activity.asked)
    }

    @Test
    fun `what the app's window had asked for itself comes back, and not nothing`() {
        activity.window.attributes = activity.window.attributes.apply { preferredDisplayModeId = tv.idOf(59.94f) }
        match(24.0)
        match(50.0)
        matcher.leave(player)
        assertEquals(ids(null, 59.94f, 24f, 50f, 59.94f), activity.asked)
    }

    @Test
    fun `a film that nothing fits, after one that had its mode, gets the old mode`() {
        match(24.0)
        tv.switchTo(24f)
        pass(2_000)
        match(null)
        assertEquals(ids(null, 24f, null), activity.asked)
        assertNull(readyMs)
        tv.switchTo(60f)
        pass(1_100)
        assertReady(1_000)
    }

    @Test
    fun `a film that comes while the display goes back asks again`() {
        match(24.0)
        tv.switchTo(24f)
        pass(2_000)
        matcher.leave(player)
        // It hasn't gone yet.
        match(24.0)
        assertEquals(ids(null, 24f, null, 24f), activity.asked)
        matcher.leave(player)
        assertEquals(ids(null, 24f, null, 24f, null), activity.asked)
    }

    @Test
    fun `a player that goes takes nothing from the one after it`() {
        val next = Any()
        match(24.0)
        matcher.rest(player)
        matcher.stay(next)
        match(24.0, by = next)
        matcher.rest(player)
        matcher.leave(player)
        pass(20_000)
        assertEquals(ids(null, 24f), activity.asked)
        matcher.leave(next)
        assertEquals(ids(null, 24f, null), activity.asked)
    }

    @Test
    fun `an activity that is made anew asks for the same, and one that goes for good asks no more`() {
        match(24.0)
        matcher.detach(comesBack = true)
        assertReady(0)
        val second = tv.newActivity()
        matcher.attach(second)
        assertEquals(ids(null, 24f), second.asked)
        assertEquals("It goes together with its window", ids(null, 24f), activity.asked)
        matcher.detach(comesBack = false)
        assertEquals(ids(null, 24f, null), second.asked)
        // The film still plays when somebody comes back to it.
        val third = tv.newActivity()
        matcher.attach(third)
        assertEquals(ids(null, 24f), third.asked)
        matcher.leave(player)
        assertEquals(ids(null, 24f, null), third.asked)
    }

    @Test
    fun `without an activity nobody waits, and none is asked later`() {
        matcher.detach(comesBack = false)
        assertFalse(matcher.hasChoice)
        match(24.0)
        assertReady(0)
        val second = tv.newActivity()
        matcher.attach(second)
        assertTrue(matcher.hasChoice)
        assertEquals(ids(null), second.asked)
        matcher.leave(player)
        assertEquals(ids(null), second.asked)
    }

    @Test
    fun `there is a choice only among modes of one size`() {
        assertTrue(matcher.hasChoice)
        // It has one more, in another size.
        FakeTv(60f)
        assertFalse(matcher.hasChoice)
        match(24.0)
        assertReady(0)
        assertEquals(ids(null), activity.asked)
    }

    @Test
    fun `a device test can say which rates there are`() {
        FakeTv(60f)
        matcher.ratesForTest = floatArrayOf(23.976f, 24f)
        assertTrue(matcher.hasChoice)
        match(24.0)
        assertEquals(listOf(0, 1_002), activity.asked)
        pass(2_100)
        assertReady(2_000)
        match(24.0)
        assertReady(0)
        matcher.leave(player)
        assertEquals(listOf(0, 1_002, 0), activity.asked)
    }
}
