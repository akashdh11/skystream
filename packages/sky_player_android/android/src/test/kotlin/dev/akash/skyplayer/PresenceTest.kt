package dev.akash.skyplayer

import dev.akash.skyplayer.Audience.LISTENS
import dev.akash.skyplayer.Audience.NOBODY
import dev.akash.skyplayer.Audience.WATCHES
import dev.akash.skyplayer.subtitles.FakeAlarms
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What Android's signs mean, and what follows from them for a player. */
internal class PresenceTest {
    private val heard = mutableListOf<Boolean>()
    private val stage = Stage { heard += it }

    /** Gives the stage these signs, one after the other, and tells after which it said something. */
    private fun said(vararg signs: Pair<String, Stage.() -> Unit>): List<String> = signs.mapNotNull { (name, sign) ->
        heard.clear()
        stage.sign()
        heard.singleOrNull()?.let { "$name: ${if (it) "on" else "off"}" }
    }

    private val created = "created" to { it: Stage -> it.attached() }
    private val start = "start" to Stage::started
    private val stop = "stop" to { it: Stage -> it.stopped(isMadeAnew = false) }
    private val stopToTurn = "stop to turn" to { it: Stage -> it.stopped(isMadeAnew = true) }
    private val goesToTurn = "goes to turn" to { it: Stage -> it.detached(comesBack = true) }
    private val gone = "gone" to { it: Stage -> it.detached(comesBack = false) }
    private val dark = "dark" to { it: Stage -> it.screen(isLit = false) }
    private val lit = "lit" to { it: Stage -> it.screen(isLit = true) }

    @Test
    fun `without an activity it counts as on the screen`() = assertTrue(stage.isOnScreen)

    @Test
    fun `Home and back`() = assertEquals(listOf("stop: off", "start: on"), said(created, start, stop, start))

    @Test
    fun `a phone's dark screen counts before the activity stops, and until it is unlocked`() =
        assertEquals(listOf("dark: off", "start: on"), said(created, start, dark, stop, lit, start))

    @Test
    fun `a TV that is on again before its activity has stopped`() =
        assertEquals(listOf("dark: off", "lit: on"), said(created, start, dark, lit))

    @Test
    fun `a TV may be switched off while another app is on the screen, and a phone only gets dark`() {
        val said = mutableListOf<String>()
        for (isTv in listOf(true, false)) {
            lateinit var stage: Stage
            stage = Stage({ isTv }) { said += "TV $isTv: on screen $it, off ${stage.isOff}" }
            stage.stopped(isMadeAnew = false)
            stage.screen(isLit = false)
        }
        val home = listOf(true, false).map { "TV $it: on screen false, off false" }
        assertEquals(listOf(home[0], "TV true: on screen false, off true", home[1]), said)
    }

    @Test
    fun `a small window that is closed is heard no more, until the app is back`() {
        assertEquals(listOf("closed: off"), said(created, start, "closed" to { it: Stage -> it.stopped(isMadeAnew = false, isClosed = true) }))
        assertTrue(stage.isOff)
        assertEquals(listOf("start: on"), said(start))
        assertFalse(stage.isOff)
        said(stop)
        assertFalse(stage.isOff)
    }

    @Test
    fun `an activity that starts behind a dark screen is seen by nobody`() =
        assertEquals(listOf("dark: off", "lit: on"), said(created, start, dark, stop, start, lit))

    @Test
    fun `a rotation that makes the activity anew is no way out`() =
        assertEquals(emptyList<String>(), said(created, start, stopToTurn, goesToTurn, created, start))

    @Test
    fun `turned while it was away, it is on again with the new activity`() =
        assertEquals(listOf("stop: off", "created: on"), said(created, start, stop, goesToTurn, created, start))

    @Test
    fun `an activity that goes for good takes the player with it, and another one brings it back`() =
        assertEquals(listOf("gone: off", "created: on"), said(created, start, gone, created, start))

    // One player.

    private val wishes = Wishes().apply { plays = true }
    private val time = FakeAlarms()
    private val told = mutableListOf<String>()
    private val presence: Presence = 
        Presence(wishes, time, isOnScreen = true, { told += "$it to ${now()}" }, { told += "rest" })

    private fun now(): Audience = presence.audience

    private fun wants(plays: Boolean) {
        wishes.plays = plays
        presence.look()
    }

    @Test
    fun `off the screen it is held back, and what the viewer wants stays`() {
        presence.stands(isOnScreen = false)
        assertEquals(NOBODY, now())
        assertFalse(wishes.playsNow)
        assertTrue(wishes.plays)
        presence.stands(isOnScreen = true)
        assertEquals(WATCHES, now())
        assertTrue(wishes.playsNow)
        assertEquals(listOf("WATCHES to NOBODY", "NOBODY to WATCHES"), told)
    }

    @Test
    fun `what is over behind other apps goes on when the app is back, and can be heard again`() {
        presence.playsBehind = true
        presence.endsBehind()
        assertEquals("on the screen nothing ends", WATCHES, now())
        presence.stands(isOnScreen = false)
        assertEquals(LISTENS, now())
        presence.endsBehind()
        assertEquals(NOBODY, now())
        presence.stands(isOnScreen = false)
        wants(false)
        wants(true)
        assertEquals(NOBODY, now())
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
        presence.stands(isOnScreen = false)
        assertEquals(LISTENS, now())
    }

    @Test
    fun `what the viewer pauses while it is away stays paused, and what they start waits`() {
        presence.stands(isOnScreen = false)
        wants(false)
        presence.stands(isOnScreen = true)
        assertFalse(wishes.playsNow)

        presence.stands(isOnScreen = false)
        wants(true)
        assertFalse(wishes.playsNow)
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
    }

    @Test
    fun `what played goes on by itself up to ten minutes after it was left, and then waits for the viewer`() {
        for ((awayMs, goesOn) in listOf(600_000L to true, 600_001L to false)) {
            wishes.plays = true
            presence.stands(isOnScreen = false)
            time.pass(awayMs - 1_000)
            // The TV is switched off behind Home. That is no new time away.
            presence.stands(isOnScreen = false, isOff = true)
            time.pass(1_000)
            presence.stands(isOnScreen = true)
            assertEquals("$awayMs", listOf(goesOn, goesOn), listOf(wishes.plays, wishes.playsNow))
        }
        // From play on all is as before, and what is paused stays so, however short the time.
        wants(true)
        presence.stands(isOnScreen = false)
        time.pass(20_000)
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
        wants(false)
        presence.stands(isOnScreen = false)
        presence.stands(isOnScreen = true)
        assertFalse(wishes.playsNow)
    }

    @Test
    fun `the ten minutes begin anew with whoever presses play while nobody is there`() {
        for ((awayMs, goesOn) in listOf(600_000L to true, 600_001L to false)) {
            wants(false)
            presence.stands(isOnScreen = false)
            time.pass(7_200_000)
            wants(true)
            time.pass(awayMs)
            // That it is to play is no news.
            wants(true)
            presence.stands(isOnScreen = true)
            assertEquals("$awayMs", goesOn, wishes.playsNow)
        }
    }

    @Test
    fun `it stands paused before anybody hears that somebody is back`() {
        val heard = mutableListOf<Boolean>()
        presence.tell { heard += wishes.playsNow }
        presence.stands(isOnScreen = false)
        time.pass(3_600_000)
        presence.stands(isOnScreen = true)
        assertEquals(listOf(false, false), heard)
    }

    @Test
    fun `whoever has listened for hours finds it playing, and the ten minutes begin when they stop`() {
        presence.playsBehind = true
        presence.stands(isOnScreen = false)
        time.pass(7_200_000)
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
        presence.stands(isOnScreen = false)
        time.pass(7_200_000)
        presence.endsBehind()
        time.pass(500_000)
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
        // Play on a headset is the viewer's word, however long ago they paused it.
        presence.stands(isOnScreen = false)
        wants(false)
        time.pass(7_200_000)
        wants(true)
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
    }

    @Test
    fun `it rests after thirty seconds away, once`() {
        presence.stands(isOnScreen = false)
        time.pass(29_999)
        assertFalse("rest" in told)
        time.pass(1)
        time.pass(60_000)
        presence.trim(80)
        assertEquals(1, told.count { it == "rest" })
        presence.stands(isOnScreen = true)
        presence.stands(isOnScreen = false)
        time.pass(30_000)
        assertEquals(2, told.count { it == "rest" })
    }

    @Test
    fun `whoever is back in time finds it as it was`() {
        presence.stands(isOnScreen = false)
        time.pass(29_000)
        presence.stands(isOnScreen = true)
        time.pass(60_000)
        assertFalse("rest" in told)
        assertEquals(0, time.waiting)
    }

    @Test
    fun `it rests at once when Android wants the memory, and only while it is away`() {
        for (level in listOf(5, 10, 15, 20, 40, 60, 80)) presence.trim(level)
        assertEquals(emptyList<String>(), told)
        presence.stands(isOnScreen = false)
        // The app has only left the screen.
        presence.trim(20)
        assertFalse("rest" in told)
        presence.trim(40)
        assertTrue("rest" in told)
        time.pass(60_000)
        assertEquals(1, told.count { it == "rest" })
    }

    @Test
    fun `to be heard it plays on, without an end`() {
        presence.playsBehind = true
        presence.stands(isOnScreen = false)
        assertEquals(LISTENS, now())
        assertTrue(wishes.playsNow)
        presence.trim(40)
        time.pass(3_600_000)
        assertFalse("rest" in told)
        presence.stands(isOnScreen = true)
        assertEquals(listOf("WATCHES to LISTENS", "LISTENS to WATCHES"), told)
    }

    @Test
    fun `paused by a listener it holds nothing for long, and plays on when they want`() {
        presence.playsBehind = true
        presence.stands(isOnScreen = false)
        wants(false)
        assertEquals(NOBODY, now())
        time.pass(30_000)
        assertTrue("rest" in told)
        wants(true)
        assertEquals(LISTENS, now())
        assertTrue(wishes.playsNow)
    }

    @Test
    fun `a TV that is switched off has no listeners, and no sound comes from behind when it goes on`() {
        presence.playsBehind = true
        presence.stands(isOnScreen = false)
        assertEquals(LISTENS, now())
        presence.stands(isOnScreen = false, isOff = true)
        assertEquals(NOBODY, now())
        presence.stands(isOnScreen = false)
        assertEquals(NOBODY, now())
        presence.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
        presence.stands(isOnScreen = false)
        assertEquals(LISTENS, now())
    }

    @Test
    fun `the setting counts at once, also while it is away`() {
        presence.stands(isOnScreen = false)
        presence.playsBehind = true
        assertEquals(LISTENS, now())
        presence.playsBehind = false
        assertEquals(NOBODY, now())
        assertFalse(wishes.playsNow)
    }

    @Test
    fun `one that is made while the app is away knows it, and says nothing`() {
        val late = Presence(wishes, time, isOnScreen = false, { told += "$it" }, { told += "rest" })
        assertEquals(NOBODY, late.audience)
        assertFalse(wishes.playsNow)
        late.look()
        assertEquals(emptyList<String>(), told)
        late.stands(isOnScreen = true)
        assertTrue(wishes.playsNow)
    }

    @Test
    fun `a player that ends leaves nothing to come`() {
        presence.stands(isOnScreen = false)
        presence.end()
        assertEquals(0, time.waiting)
    }
}
