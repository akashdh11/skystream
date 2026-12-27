package dev.akash.skyplayer.session

import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.IDLE
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.subtitles.FakeAlarms
import org.junit.Assert.assertEquals
import org.junit.Test

class BackgroundTest {
    private val happened = mutableListOf<String>()

    private inner class Told(private val name: String) : Hold {
        override fun take() {
            happened += "$name on"
        }

        override fun letGo() {
            happened += "$name off"
        }
    }

    private val alarms = FakeAlarms()
    private val background = Background(alarms, service = Told("service"), awake = Told("awake")) { happened += "time is up" }

    /** What happens during [work]. */
    private fun during(work: () -> Unit): List<String> {
        happened.clear()
        work()
        return happened.toList()
    }

    @Test
    fun `what it does, by its state`() {
        for ((state, work) in listOf(OPENING to Work.WAITS, BUFFERING to Work.WAITS, READY to Work.PLAYS)) {
            assertEquals(work, workOf(state, isPaused = false, hasNext = false))
            assertEquals(Work.PAUSED, workOf(state, isPaused = true, hasNext = true))
        }
        assertEquals(Work.NONE, workOf(IDLE, isPaused = false, hasNext = true))
        assertEquals(Work.LOOKS_ON, workOf(FAILED, isPaused = false, hasNext = false))
        assertEquals(Work.PAUSED, workOf(FAILED, isPaused = true, hasNext = true))
        assertEquals(Work.LOOKS_ON, workOf(ENDED, isPaused = false, hasNext = true))
        assertEquals(Work.NONE, workOf(ENDED, isPaused = false, hasNext = false))
    }

    @Test
    fun `the service begins on the screen, and the lock when nobody sees it any more`() {
        assertEquals(emptyList<String>(), during { background.does(Work.PAUSED, isUnseen = false) })
        assertEquals(listOf("service on"), during { background.does(Work.PLAYS, isUnseen = false) })
        assertEquals(listOf("awake on"), during { background.does(Work.PLAYS, isUnseen = true) })
        assertEquals(emptyList<String>(), during { background.does(Work.PLAYS, isUnseen = true) })
        assertEquals(listOf("awake off"), during { background.does(Work.PLAYS, isUnseen = false) })
        assertEquals(listOf("service off"), during { background.does(Work.NONE, isUnseen = false) })
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `a pause lets the processor sleep at once, and the service go after ten minutes`() {
        background.does(Work.PLAYS, isUnseen = true)
        assertEquals(listOf("awake off"), during { background.does(Work.PAUSED, isUnseen = true) })
        // Snapshots go on coming, and must not put the end off.
        assertEquals(
            emptyList<String>(),
            during {
                alarms.pass(300_000)
                background.does(Work.PAUSED, isUnseen = true)
                alarms.pass(299_999)
            },
        )
        assertEquals(listOf("service off", "time is up"), during { alarms.pass(1) })
        assertEquals(emptyList<String>(), during { background.does(Work.PAUSED, isUnseen = true) })
        assertEquals(listOf("service on", "awake on"), during { background.does(Work.PLAYS, isUnseen = true) })
    }

    @Test
    fun `between two episodes it stays awake, for a minute at most`() {
        background.does(Work.PLAYS, isUnseen = true)
        assertEquals(
            emptyList<String>(),
            during {
                background.does(Work.LOOKS_ON, isUnseen = true)
                alarms.pass(59_999)
                background.does(Work.PLAYS, isUnseen = true)
                alarms.pass(3_600_000)
            },
        )
        background.does(Work.LOOKS_ON, isUnseen = true)
        assertEquals(listOf("awake off", "service off", "time is up"), during { alarms.pass(60_000) })
    }

    @Test
    fun `whoever waits for the connection stays awake for ten minutes at most, and begins anew when it plays`() {
        for (isUnseen in listOf(true, false)) {
            background.does(Work.PLAYS, isUnseen)
            background.does(Work.WAITS, isUnseen)
            alarms.pass(599_999)
            background.does(Work.PLAYS, isUnseen)
            background.does(Work.WAITS, isUnseen)
            assertEquals(emptyList<String>(), during { alarms.pass(599_999) })
            assertEquals("time is up", during { alarms.pass(1) }.last())
            assertEquals(emptyList<String>(), during { background.does(Work.WAITS, isUnseen) })
            assertEquals("service on", during { background.does(Work.PLAYS, isUnseen) }.first())
        }
    }

    @Test
    fun `a service that begins while it waits has its ten minutes too`() {
        background.does(Work.WAITS, isUnseen = false)
        // Another player had the buttons in between.
        background.end(isForGood = false)
        assertEquals(listOf("service on", "awake on"), during { background.does(Work.WAITS, isUnseen = true) })
        assertEquals(listOf("awake off", "service off", "time is up"), during { alarms.pass(600_000) })
    }

    @Test
    fun `it lasts for what has a service or begins one, until the time is up`() {
        fun lasting() = Work.entries.filter(background::lastsFor)
        assertEquals(listOf(Work.PLAYS, Work.WAITS), lasting())
        background.does(Work.WAITS, isUnseen = true)
        assertEquals(Work.entries - Work.NONE, lasting())
        alarms.pass(600_000)
        assertEquals(listOf(Work.PLAYS), lasting())
    }

    @Test
    fun `stop ends it at once, and nothing waits any more`() {
        background.does(Work.PLAYS, isUnseen = true)
        background.does(Work.PAUSED, isUnseen = true)
        assertEquals(listOf("service off"), during { background.end(isForGood = true) })
        assertEquals(0, alarms.waiting)
        assertEquals(emptyList<String>(), during { background.end(isForGood = true) })
    }
}
