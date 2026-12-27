package dev.akash.skyplayer

import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.common.VideoSize
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.IDLE
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.pigeon.SnapshotMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What Dart is told, when, and in which order. Time goes by hand here. */
@RunWith(RobolectricTestRunner::class)
internal class ReportsTest {
    private val time = HandClock()
    private val heard = Heard { time.nowMs }
    private val around = Surroundings()
    private val exo = ScriptedExo(time)
    private var reports = reports()

    /** How much of what was played the buffer still holds. */
    private var keptBehindMs: Long? = null

    /** What is known of a stream without an end. */
    private val signs = Signs()

    private fun reports(openId: Long = 3, startMs: Long? = null, seekId: Long = 0, isLocal: Boolean = false): Reports {
        return Reports(openId, Opened(isLocal, isLiveHint = null), startMs, seekId, heard, around, time)
    }

    /** The source opens, and Media3 has read [timeline]. */
    private fun open(timeline: Timeline = film(3_600_000), startMs: Long = 0) {
        exo.moveTo(startMs)
        reports.follow(exo, signs) { keptBehindMs }
        reports.tell()
        exo.turn { state = Player.STATE_BUFFERING }
        exo.turn { this.timeline = timeline }
    }

    /** It is open and plays, and Dart has heard all that there is to hear of that. */
    private fun play(timeline: Timeline = film(3_600_000), startMs: Long = 0) {
        open(timeline, startMs)
        exo.draw()
        exo.turn { state = Player.STATE_READY }
        time.pass(3_000)
        assertTrue("${heard.now}", heard.now.playing)
    }

    private fun seek(seekId: Long, targetMs: Long) {
        exo.seekTo(targetMs)
        reports.seeking(seekId, targetMs)
    }

    private fun land() {
        exo.draw()
        exo.turn { state = Player.STATE_READY }
    }

    private fun during(happens: () -> Unit) = heard.during(happens)

    /** What of it is a snapshot. It fails when something else is among it. */
    private fun told(happens: () -> Unit) = during(happens).map { it as SnapshotMessage }

    private fun assertSilent(ms: Long = 600_000) {
        assertEquals(emptyList<Any>(), during { time.pass(ms) })
        assertFalse("something is still to come", time.isWaiting)
    }

    // An open.

    @Test
    fun `what opens is told at once, and nothing more until something happens`() {
        around.rate = 1.5
        around.volume = 0.4
        reports = reports(openId = 7, startMs = 30_000, seekId = 2)
        val said = during { reports.tell() }
        val expected = SnapshotMessage(
            openId = 7,
            seekId = 2,
            state = OPENING,
            paused = false,
            positionMs = 30_000,
            playing = false,
            rate = 1.5,
            durationMs = 0,
            bufferedMs = 30_000,
            isSeekable = false,
            isLive = false,
            atLiveEdge = false,
            volume = 0.4,
            route = "media3",
            isDormant = false,
        )
        assertEquals(listOf(expected), said)
        assertSilent()
    }

    @Test
    fun `its place is the start until its picture is there`() {
        reports = reports(startMs = 30_000)
        open(startMs = 30_000)
        // Media3 finds out by and by where it can begin.
        exo.moveTo(28_600)
        exo.turn { loads = true }
        time.pass(1_000)
        assertEquals(setOf(30_000L), heard.snapshots.map { it.positionMs }.toSet())
        assertEquals(setOf(OPENING), heard.snapshots.map { it.state }.toSet())
        land()
        assertEquals(listOf(READY, 28_600L), heard.now.run { listOf(state, positionMs) })
    }

    @Test
    fun `before anything is open, what is set is told`() {
        reports = Reports(0, null, null, 0, heard, around, time)
        around.volume = 0.3
        around.rate = 2.0
        val said = told { reports.tell() }.single()
        assertEquals(listOf(0L, IDLE, false, 0.3, 2.0), said.run { listOf(openId, state, paused, volume, rate) })
        assertSilent()
    }

    @Test
    fun `nothing of an old open comes behind a new one`() {
        play()
        val old = reports
        val oldExo = exo
        assertEquals("the end itself says nothing", emptyList<Any>(), during { old.end() })
        reports = reports(openId = 4, seekId = 5)
        reports.tell()
        val said = during {
            oldExo.turn { state = Player.STATE_ENDED }
            oldExo.draw()
            old.tell()
            old.seeking(9, 1_000)
            old.event(EventMessage(3, EventKindMessage.TRACKS_CHANGED))
            old.failed(failure(3))
            old.follow(oldExo)
            oldExo.turn { state = Player.STATE_READY }
        }
        assertEquals(emptyList<Any>(), said)
        assertEquals(0, oldExo.followers)
        assertSilent()
    }

    // When something is told.

    @Test
    fun `a pause is told at once and where it is, and then nothing more`() {
        play()
        time.pass(700)
        val said = told { exo.turn { wanted = false } }.single()
        assertEquals(
            listOf(READY, true, false, exo.currentPosition),
            said.run { listOf(state, paused, playing, positionMs) },
        )
        assertSilent()
    }

    @Test
    fun `what happens at once is told at once`() {
        play()
        val changes = listOf<Pair<String, () -> Unit>>(
            "a pause" to { exo.turn { wanted = false } },
            "on again" to { exo.turn { wanted = true } },
            "a call" to { exo.turn { suppression = Player.PLAYBACK_SUPPRESSION_REASON_TRANSIENT_AUDIO_FOCUS_LOSS } },
            "the call is over" to { exo.turn { suppression = Player.PLAYBACK_SUPPRESSION_REASON_NONE } },
            "a speed" to {
                around.rate = 1.1
                exo.turn { speed = 1.1f }
            },
            "a volume" to {
                around.volume = 0.2
                reports.tell()
            },
            "no more data" to { exo.turn { state = Player.STATE_BUFFERING } },
            "data again" to { exo.turn { state = Player.STATE_READY } },
            "the end" to { exo.turn { state = Player.STATE_ENDED } },
        )
        for ((what, change) in changes) assertEquals(what, 1, told(change).size)
    }

    @Test
    fun `what changes in one turn makes one snapshot`() {
        play()
        around.rate = 2.0
        around.volume = 0.5
        val said = during {
            exo.turn {
                wanted = false
                speed = 2f
                bufferedMs = 90_000
                size = VideoSize(1280, 720)
            }
        }.filterIsInstance<SnapshotMessage>()
        assertEquals(1, said.size)
        assertEquals(listOf(true, 2.0, 0.5, 90_000L), said.single().run { listOf(paused, rate, volume, bufferedMs) })
    }

    @Test
    fun `while it plays a message comes with each new second of the film`() {
        play()
        for (speed in listOf(1.0, 2.0, 0.5)) {
            around.rate = speed
            exo.turn {
                this.speed = speed.toFloat()
                soundSpeed = speed.toFloat()
            }
            time.pass(3_000)
            val said = told { time.pass(10_000) }.map { it.positionMs }
            assertEquals("at $speed: $said", 10 * speed, said.size.toDouble(), 1.0)
            assertTrue("at $speed: $said", said.all { it % 1_000 <= 100 })
        }
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
    }

    @Test
    fun `nothing ever comes more often than four times a second by itself`() {
        open()
        exo.quietly { loads = true }
        // It waits for data, and what has come grows with every look.
        val waiting = heard.times.size
        repeat(200) {
            exo.turn { bufferedMs += 400 }
            time.pass(25)
        }
        assertSpaced("while it opens", waiting)
        land()
        time.pass(500)

        val playing = heard.times.size
        repeat(200) {
            exo.turn { bufferedMs += 400 }
            if (it % 7 == 0) exo.moveTo(exo.currentPosition + 200)
            time.pass(25)
        }
        assertSpaced("while it plays, and its clock is a wild one", playing)

        around.rate = 8.0
        exo.turn {
            speed = 8f
            soundSpeed = 8f
        }
        val fast = heard.times.size
        time.pass(5_000)
        assertSpaced("at eight times the speed", fast)
    }

    private fun assertSpaced(what: String, from: Int) {
        val gaps = heard.times.drop(from).zipWithNext { a, b -> b - a }
        assertTrue("$what: nothing came", gaps.size > 3)
        assertTrue("$what: $gaps", gaps.min() >= 250)
    }

    @Test
    fun `while it is paused, what has come is told until all of it is there`() {
        play()
        exo.turn {
            wanted = false
            loads = true
            bufferedMs = 20_000
        }
        val said = told {
            repeat(50) {
                exo.quietly { bufferedMs += 1_000 }
                time.pass(100)
            }
        }
        assertEquals("in five seconds", 5.0, said.size.toDouble(), 1.0)
        assertEquals(70_000, exo.bufferedMs)
        exo.turn {
            bufferedMs = 71_234
            loads = false
        }
        time.pass(250)
        assertEquals(71_234, heard.now.bufferedMs)
        assertSilent()
    }

    /** Seen on a phone: all of it came within a second, and the bar showed six seconds of forty for good. */
    @Test
    fun `the last of what has come is told, though Media3 says it only after the end of the load`() {
        play()
        exo.turn {
            wanted = false
            loads = true
            bufferedMs = 6_250
        }
        time.pass(1_100)
        exo.turn { loads = false }
        time.pass(900)
        exo.quietly { bufferedMs = 40_000 }
        time.pass(1_000)
        assertEquals(40_000, heard.now.bufferedMs)
        assertSilent()

        // On a busy device it looks late.
        exo.turn { loads = true }
        exo.turn { loads = false }
        time.pass(2_500)
        exo.quietly { bufferedMs = 45_000 }
        time.pass(1_000)
        assertEquals("late", 45_000, heard.now.bufferedMs)
        assertSilent()
    }

    @Test
    fun `a channel that is paused for long is told of seldom`() {
        // Without a window nothing else is new about it, however long it stands.
        signs.isChannel = true
        play(stream)
        exo.turn { wanted = false }
        // As long as it is at the live edge, every second.
        val first = told { time.pass(5_000) }
        assertEquals(5.0, first.size.toDouble(), 1.0)
        time.pass(10_000)
        assertEquals("that it no longer is there", false, heard.now.atLiveEdge)
        assertEquals("then every ten seconds", 6.0, told { time.pass(60_000) }.size.toDouble(), 1.0)
        assertTrue("${heard.now}", heard.now.liveOffsetMs!! >= 60_000 - 10_000)
    }

    @Test
    fun `that a stream is live is told in one step, with all that belongs to it`() {
        play(window(movedMs = 0, lengthMs = 30_000, manifest = listed(segments = 5)), startMs = 10_000)
        for (segments in 6..16) {
            time.pass(6_000)
            exo.turn { timeline = window(movedMs = 0, segments * 6_000L, manifest = listed(segments)) }
        }
        time.pass(1_000)
        val (before, since) = heard.snapshots.partition { !it.isLive }
        fun SnapshotMessage.says() = listOf(durationMs, isSeekable, seekableStartMs, atLiveEdge, liveOffsetMs == null)
        // Before its list has come there is nothing to seek in.
        assertEquals(
            listOf(listOf(0L, false, null, false, true), listOf(0L, true, 0L, false, true)),
            before.map { it.says() }.distinct(),
        )
        assertEquals(listOf(0L, true, 0L, true, false), since.first().says())
        assertTrue("${heard.now}", heard.now.isLive)
    }

    @Test
    fun `that a playlist has come to its end is told also in a pause, and then nobody looks any more`() {
        play(window(movedMs = 0, manifest = listed(segments = 10)))
        exo.turn { wanted = false }
        val said = told { time.pass(30_000) }.single()
        assertEquals(listOf(60_000L, true, false, true), said.run { listOf(durationMs, isSeekable, isLive, paused) })
        assertFalse("it is looked at", time.isWaiting)
    }

    @Test
    fun `without an ExoPlayer what is set is told, and nothing else`() {
        reports.tell()
        val said = told {
            around.volume = 0.7
            reports.tell()
            around.plays = false
            reports.tell()
            around.rate = 1.25
            reports.tell()
            reports.tell()
        }
        assertEquals(
            listOf(listOf(0.7, false, 1.0), listOf(0.7, true, 1.0), listOf(0.7, true, 1.25)),
            said.map { listOf(it.volume, it.paused, it.rate) },
        )
        assertSilent()
    }

    @Test
    fun `the speed is the one that was asked for, unless Media3 keeps to another`() {
        play()
        around.rate = 1.1
        exo.turn { speed = 1.1f }
        assertEquals(1.1, heard.now.rate, 0.0)
        around.rate = 1.5
        exo.turn { speed = 1f }
        assertEquals("the sound isn't decoded, and so can't be sped up", 1.0, heard.now.rate, 0.0)
    }

    // The clock.

    @Test
    fun `it plays from when its position moves, and Dart's clock never goes back for it`() {
        exo.quietly { soundRuns = false }
        open()
        land()
        assertEquals(listOf(READY, false, false), heard.now.run { listOf(state, paused, playing) })
        assertEquals("the sound has yet to start", emptyList<Any>(), during { time.pass(600) })
        exo.quietly { soundRuns = true }
        val start = told { time.pass(200) }.single()
        assertTrue("$start", start.playing && start.positionMs in 1..100)
        time.pass(5_000)
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
        assertTrue(heard.isAt(exo.currentPosition))
    }

    @Test
    fun `when its data runs out it stands still, and plays on once it moves`() {
        play()
        time.pass(400)
        val stall = told { exo.turn { state = Player.STATE_BUFFERING } }.single()
        assertEquals(
            listOf(BUFFERING, false, false, exo.currentPosition),
            stall.run { listOf(state, paused, playing, positionMs) },
        )
        assertEquals("nothing loads", emptyList<Any>(), during { time.pass(5_000) })
        exo.quietly { soundRuns = false }
        // No picture is waited for: the one of this place is on the screen.
        val again = told { exo.turn { state = Player.STATE_READY } }.single()
        assertEquals(listOf(READY, false), again.run { listOf(state, playing) })
        exo.quietly { soundRuns = true }
        assertTrue(told { time.pass(100) }.single().playing)
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
    }

    @Test
    fun `where a pause caught it is told late, and that is no start`() {
        play()
        for (isLate in listOf(false, true)) {
            exo.turn { wanted = false }
            exo.quietly { soundRuns = false }
            time.pass(5_000)
            // The sound had got a little further when it stopped.
            if (!isLate) exo.moveTo(exo.currentPosition + 15)
            exo.turn { wanted = true }
            if (isLate) exo.moveTo(exo.currentPosition + 15)
            time.pass(500)
            assertFalse("late: $isLate: ${heard.now}", heard.now.playing)
            exo.quietly { soundRuns = true }
            time.pass(2_000)
            assertTrue("late: $isLate: ${heard.now}", heard.now.playing && heard.isAt(exo.currentPosition))
        }
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
    }

    @Test
    fun `a pause freezes Dart's clock, though Media3 tells late where it stopped`() {
        play()
        exo.turn {
            wanted = false
            loads = true
            bufferedMs = 10_000
        }
        val paused = heard.now
        // It comes without a word, and what is loaded meanwhile brings the next snapshots.
        exo.moveTo(exo.currentPosition + 50)
        val said = told {
            repeat(5) {
                exo.quietly { bufferedMs += 1_000 }
                time.pass(1_000)
            }
        }
        assertTrue("$said", said.size >= 4)
        assertEquals(setOf(paused.positionMs), said.map { it.positionMs }.toSet())

        // A seek has to say where it came to, however near that is.
        val placeMs = exo.currentPosition
        seek(5, placeMs)
        exo.moveTo(placeMs + 20)
        land()
        assertEquals(listOf(READY, placeMs + 20), heard.now.run { listOf(state, positionMs) })
    }

    @Test
    fun `when the device holds the sound up while Media3 plays, Dart's clock stands too`() {
        play()
        exo.quietly { soundRuns = false }
        time.pass(1_100)
        val stands = heard.now
        assertEquals(
            listOf(READY, false, false, exo.currentPosition),
            stands.run { listOf(state, paused, playing, positionMs) },
        )
        assertEquals("nothing new", emptyList<Any>(), during { time.pass(5_000) })
        exo.quietly { soundRuns = true }
        assertTrue(told { time.pass(200) }.single().playing)
    }

    @Test
    fun `while Media3 only seldom looks at the sound's clock, Dart's goes on evenly`() {
        exo.tracks = tracksOf(SOUND)
        play()
        exo.quietly { looksEveryMs = 375 }
        time.pass(2_000)
        val said = told { time.pass(10_000) }
        assertEquals("a second, a message: $said", 10.0, said.size.toDouble(), 1.0)
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
        assertTrue("Dart at ${heard.positionMs}, the sound at ${exo.soundMs}", heard.isAt(exo.soundMs))
        // Nor does a pause set it back, of which the old position is told first.
        time.pass(300)
        val dartMs = heard.positionMs
        val oldMs = exo.currentPosition
        assertEquals("it isn't old enough for this", 300, dartMs - oldMs)
        val paused = told {
            exo.turn {
                wanted = false
                moveTo(oldMs)
            }
        }
        assertEquals(dartMs, paused.single().positionMs)
        // But a clock that has gone wrong is put right.
        exo.turn { wanted = true }
        time.pass(3_000)
        exo.moveTo(exo.soundMs - 5_000)
        time.pass(3_000)
        assertEquals(exo.soundMs.toDouble(), heard.positionMs.toDouble(), 250.0)
    }

    @Test
    fun `not even when that is once a second, which is Media3's longest, at any speed`() {
        exo.tracks = tracksOf(SOUND)
        play()
        for (speed in listOf(1.0, 0.5, 2.0)) {
            around.rate = speed
            exo.turn {
                this.speed = speed.toFloat()
                soundSpeed = speed.toFloat()
                looksEveryMs = 1
            }
            time.pass(3_000)
            exo.quietly { looksEveryMs = 1_000 }
            val said = told { time.pass(20_000) }
            assertTrue("at $speed: $said", said.all { it.playing } && said.size in 9..41)
            assertTrue("at $speed: back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
            assertTrue("at $speed: Dart at ${heard.positionMs}, the sound at ${exo.soundMs}", heard.isAt(exo.soundMs))
        }
        // One that really stands is still found out.
        exo.quietly { soundRuns = false }
        time.pass(3_000)
        assertEquals(listOf(false, exo.soundMs), heard.now.run { listOf(playing, positionMs) })
    }

    @Test
    fun `after a new speed Dart's clock is put right while the old sound still plays`() {
        play()
        around.rate = 2.0
        exo.turn { speed = 2f }
        assertEquals(2.0, heard.now.rate, 0.0)
        time.pass(700)
        exo.quietly { soundSpeed = 2f }
        time.pass(300)
        assertTrue("Dart at ${heard.positionMs}, it at ${exo.currentPosition}", heard.isAt(exo.currentPosition))
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 260)
        val corrected = heard.setBackMs
        time.pass(10_000)
        assertEquals("nothing more to put right", corrected, heard.setBackMs)
    }

    @Test
    fun `what comes due on a busy main thread waits for what Media3 has said meanwhile`() {
        play()
        val before = heard.times.size
        val said = told {
            repeat(20) { i ->
                time.pass(1_130)
                time.busy(700, 30L * i) { exo.behindTheScenes { loads = !loads } }
            }
            time.pass(2_000)
        }
        // Where the film would have begun, by each of them.
        val begins = said.mapIndexed { i, it -> it.positionMs - heard.times[before + i] }
        assertTrue("$begins", begins.max() - begins.min() < 100)
        assertTrue("${said.size}", said.size >= 30)
    }

    @Test
    fun `where Media3 has more to say than one thing after a busy moment, no place is told but the last one`() {
        play()
        for (changes in listOf(longArrayOf(100, 150), longArrayOf(100, 150, 200))) {
            // Each time a little later in the second, which is where a snapshot comes by itself.
            repeat(20) {
                time.pass(1_130)
                time.busy(700, *changes) { exo.behindTheScenes { loads = !loads } }
                time.pass(300)
                assertTrue("Dart at ${heard.positionMs}, it at ${exo.soundMs}", heard.isAt(exo.soundMs))
            }
            assertTrue("${changes.size} changes: back by ${heard.setBackMs} ms", heard.setBackMs <= 100)
        }
    }

    @Test
    fun `a place that is behind is told a turn later, however much more Media3 says, and at once with an event`() {
        play()
        time.pass(1_600)
        // Media3 itself has fallen back, and always has more to say.
        exo.moveTo(exo.currentPosition - 700)
        val before = heard.times.size
        var turns = 0
        var toldAfter: Int? = null
        val talk = object : Runnable {
            override fun run() {
                if (toldAfter == null && heard.times.size > before) toldAfter = turns
                if (++turns < 50) time.later(0, this)
                exo.turn { loads = !loads }
            }
        }
        talk.run()
        assertEquals("not in the same turn", before, heard.times.size)
        time.pass(0)
        assertTrue("after $toldAfter turns", toldAfter in 1..2)
        assertEquals(exo.currentPosition, heard.now.positionMs)

        time.pass(1_600)
        exo.moveTo(exo.currentPosition - 700)
        val event = EventMessage(3, EventKindMessage.TRACKS_CHANGED)
        val said = during { reports.event(event) }
        assertEquals(listOf(exo.currentPosition, event), listOf((said.first() as SnapshotMessage).positionMs, said.last()))
    }

    @Test
    fun `a clock that goes wrong by itself is right again within a second`() {
        play()
        exo.moveTo(exo.currentPosition - 700)
        time.pass(1_000)
        assertTrue("Dart at ${heard.positionMs}, it at ${exo.currentPosition}", heard.isAt(exo.currentPosition))
    }

    // Seeks.

    @Test
    fun `a seek is answered at once, with its number, its target and the state after it`() {
        play()
        val answer = told { seek(1, 600_000) }.single()
        assertEquals(
            listOf(1L, 600_000L, BUFFERING, false, false),
            answer.run { listOf(seekId, positionMs, state, playing, paused) },
        )
        assertEquals("the turn's end has nothing to add", emptyList<Any>(), during { exo.turn() })
        assertEquals(listOf(READY, 600_000L), told { land() }.single().run { listOf(state, positionMs) })
    }

    @Test
    fun `during a seek in a live stream it is the target that is so far from live`() {
        play(window(movedMs = 0), startMs = 40_000)
        val from = heard.now
        assertTrue("$from", from.atLiveEdge)
        val back = told { seek(1, 15_000) }.single()
        assertEquals(listOf(BUFFERING, false), listOf(back.state, back.atLiveEdge))
        assertEquals(from.liveOffsetMs!! + from.positionMs - 15_000.0, back.liveOffsetMs!!.toDouble(), 1_000.0)
        val again = told { seek(2, 40_000) }.single()
        assertEquals(listOf(BUFFERING, true), listOf(again.state, again.atLiveEdge))
    }

    @Test
    fun `of several seeks in a row only the last target shows`() {
        play()
        val said = told {
            seek(1, 600_000)
            exo.turn()
            time.pass(50)
            seek(2, 1_200_000)
            exo.turn()
            time.pass(300)
            seek(3, 900_000)
            exo.turn()
            time.pass(300)
            land()
        }
        assertEquals(
            listOf(listOf(1L, 600_000L), listOf(2L, 1_200_000L), listOf(3L, 900_000L), listOf(3L, 900_000L)),
            said.map { listOf(it.seekId, it.positionMs) },
        )
    }

    @Test
    fun `the target stays until the picture is there, also when Media3 ends up elsewhere`() {
        play()
        seek(1, 600_000)
        // It has found the keyframe before it. The picture has yet to come.
        exo.moveTo(598_200)
        exo.turn { loads = true }
        time.pass(1_000)
        assertEquals(listOf(BUFFERING, 600_000L), heard.now.run { listOf(state, positionMs) })
        land()
        assertEquals(listOf(READY, 598_200L), heard.now.run { listOf(state, positionMs) })
    }

    @Test
    fun `it plays from wherever it lands`() {
        play()
        for ((seekId, placeMs) in listOf(1L to 598_200L, 2L to 601_800L)) {
            seek(seekId, 600_000)
            exo.moveTo(placeMs)
            exo.quietly { soundRuns = false }
            val there = told { land() }.single()
            assertEquals(listOf(READY, placeMs, false), there.run { listOf(state, positionMs, playing) })
            assertEquals("the sound has yet to start", emptyList<Any>(), during { time.pass(300) })
            exo.quietly { soundRuns = true }
            assertTrue(told { time.pass(150) }.single().playing)
        }
    }

    @Test
    fun `an end stays one when its ExoPlayer goes, and is told once`() {
        play(film(60_000), startMs = 50_000)
        exo.moveTo(60_000)
        exo.turn { state = Player.STATE_ENDED }
        val said = told {
            reports.leave()
            reports.tell()
            time.pass(60_000)
            val next = ScriptedExo(time)
            next.moveTo(60_000)
            reports.follow(next)
            next.turn { state = Player.STATE_BUFFERING }
            next.turn { timeline = film(60_000) }
            next.turn { state = Player.STATE_ENDED }
        }
        assertEquals("$said", setOf(ENDED), (said + heard.now).map { it.state }.toSet())
    }

    @Test
    fun `a seek away from the end doesn't say once more that it has ended`() {
        for (saysSo in listOf("Media3", "who knows better")) {
            reports = reports()
            exo.quietly { state = Player.STATE_IDLE }
            play(film(60_000), startMs = 50_000)
            exo.moveTo(60_000)
            if (saysSo == "Media3") {
                exo.turn { state = Player.STATE_ENDED }
            } else {
                exo.turn { state = Player.STATE_IDLE }
                reports.isEnd = true
                reports.tell()
            }
            assertEquals(saysSo, listOf(ENDED, 60_000L, false), heard.now.run { listOf(state, positionMs, playing) })
            val said = told {
                seek(1, 5_000)
                exo.turn { state = Player.STATE_BUFFERING }
                land()
            }
            assertEquals(saysSo, listOf(BUFFERING, READY), said.map { it.state })
            reports.end()
        }
    }

    @Test
    fun `a seek before there is an ExoPlayer moves the start`() {
        reports = reports(startMs = 30_000)
        reports.tell()
        val answer = told { reports.seeking(1, 90_000) }.single()
        assertEquals(listOf(1L, 90_000L, OPENING), answer.run { listOf(seekId, positionMs, state) })
        open(startMs = 90_000)
        land()
        assertEquals(listOf(READY, 90_000L), heard.now.run { listOf(state, positionMs) })
        assertEquals(listOf(30_000L, 90_000L), heard.snapshots.map { it.positionMs }.distinct())
    }

    @Test
    fun `so does one before Media3 has read anything`() {
        reports.follow(exo)
        reports.tell()
        exo.turn { state = Player.STATE_BUFFERING }
        val answer = told { seek(1, 90_000) }.single()
        assertEquals(listOf(1L, 90_000L, OPENING), answer.run { listOf(seekId, positionMs, state) })
        exo.turn { timeline = film(3_600_000) }
        land()
        assertEquals(listOf(READY, 90_000L), heard.now.run { listOf(state, positionMs) })
    }

    @Test
    fun `where nothing can be sought only the number is answered`() {
        play(film(null, isSeekable = false))
        time.pass(300)
        val answer = told { reports.seeking(4, null) }.single()
        assertEquals(
            listOf(4L, READY, true, exo.currentPosition, false),
            answer.run { listOf(seekId, state, playing, positionMs, isSeekable) },
        )
    }

    @Test
    fun `a seek that names no target shows it once it is there`() {
        play()
        val before = exo.currentPosition
        val said = told {
            exo.seekTo(500_000)
            reports.tell()
            exo.turn { loads = true }
            time.pass(1_000)
            land()
        }
        assertEquals(listOf(BUFFERING, READY), said.map { it.state })
        assertEquals(listOf(before, 500_000L), said.map { it.positionMs })
    }

    @Test
    fun `where a drag along the bar holds it back it isn't paused`() {
        play()
        exo.turn { suppression = Player.PLAYBACK_SUPPRESSION_REASON_SCRUBBING }
        assertEquals(listOf(READY, false, false), heard.now.run { listOf(state, paused, playing) })
    }

    // The picture. PictureTest has the real one.

    @Test
    fun `it is ready when its picture is there`() {
        open()
        exo.turn { state = Player.STATE_READY }
        time.pass(1_500)
        assertEquals(OPENING, heard.now.state)
        exo.draw()
        assertEquals(READY, told { exo.turn() }.single().state)
    }

    @Test
    fun `without news of a picture it is ready after two seconds of Media3 being ready`() {
        open()
        exo.turn { state = Player.STATE_READY }
        time.pass(1_900)
        // For a moment it waits for data again, and so the two seconds begin anew.
        exo.turn { state = Player.STATE_BUFFERING }
        time.pass(500)
        exo.turn { state = Player.STATE_READY }
        val from = time.nowMs
        time.pass(5_000)
        assertEquals(2_000, heard.times[heard.snapshots.indexOfFirst { it.state == READY }] - from)

        // And so for a seek.
        seek(1, 600_000)
        exo.turn { state = Player.STATE_READY }
        val again = time.nowMs
        time.pass(5_000)
        val at = heard.times[heard.snapshots.indexOfFirst { it.state == READY && it.seekId == 1L }]
        assertEquals(2_000, at - again)
    }

    @Test
    fun `a picture from before the seek doesn't count`() {
        play()
        seek(1, 600_000)
        time.pass(10)
        exo.draw(agoMs = 30)
        exo.turn { state = Player.STATE_READY }
        assertEquals(BUFFERING, heard.now.state)
        exo.draw()
        exo.turn()
        assertEquals(READY, heard.now.state)
    }

    @Test
    fun `nor does one on a view that is gone`() {
        open()
        exo.draw(onTheView = false)
        exo.turn { state = Player.STATE_READY }
        assertEquals(OPENING, heard.now.state)
        exo.draw()
        exo.turn()
        assertEquals(READY, heard.now.state)
    }

    @Test
    fun `where nobody can see a picture it is ready with the sound`() {
        val cases = listOf<Pair<String, () -> Unit>>(
            "no view" to { around.hasView = false },
            "in the background" to { around.isInBackground = true },
            "only sound" to { exo.quietly { tracks = tracksOf(SOUND) } },
        )
        for ((what, sets) in cases) {
            around.hasView = true
            around.isInBackground = false
            exo.quietly {
                state = Player.STATE_IDLE
                tracks = tracksOf(PICTURE, SOUND)
            }
            sets()
            reports = reports()
            open()
            exo.turn { state = Player.STATE_READY }
            assertEquals(what, READY, heard.now.state)
            reports.end()
        }
    }

    @Test
    fun `when the view goes while a picture is waited for, it is ready`() {
        open()
        exo.turn { state = Player.STATE_READY }
        around.hasView = false
        assertEquals(READY, told { reports.tell() }.single().state)
    }

    @Test
    fun `a seek to where its picture stands is over with Media3`() {
        play()
        exo.turn { wanted = false }
        val place = exo.currentPosition
        // To the same place, and to one from which Media3 comes back to the keyframe here.
        for ((seekId, targetMs) in listOf(1L to place, 2L to place + 1_500)) {
            seek(seekId, targetMs)
            exo.moveTo(place)
            exo.turn { state = Player.STATE_READY }
            assertEquals(listOf(READY, place, seekId), heard.now.run { listOf(state, positionMs, this.seekId) })
        }
        seek(3, place + 1_500)
        exo.turn { state = Player.STATE_READY }
        assertEquals("elsewhere", BUFFERING, heard.now.state)
    }

    // An ExoPlayer that goes, and the next.

    @Test
    fun `what is built again keeps what was known of it, and goes on where it was`() {
        play(startMs = 100_000)
        exo.turn {
            size = VideoSize(1280, 720)
            bufferedMs = 130_000
        }
        time.pass(1_300)
        val place = exo.currentPosition
        assertEquals("Media3 may tell once more what it still has", emptyList<Any>(), during { reports.leave() })
        assertEquals(0, exo.followers)
        val said = told { reports.tell() }.single()
        assertEquals(
            listOf(BUFFERING, false, false, place, 3_600_000L, true, 1280L, 720L),
            said.run { listOf(state, paused, playing, positionMs, durationMs, isSeekable, videoWidth, videoHeight) },
        )
        assertSilent()

        val next = ScriptedExo(time)
        next.moveTo(place)
        next.quietly { state = Player.STATE_BUFFERING }
        reports.follow(next)
        assertEquals(emptyList<Any>(), during { reports.tell() })
        next.turn { timeline = film(3_600_000) }
        next.turn { state = Player.STATE_READY }
        assertEquals("the new one has yet to draw", BUFFERING, heard.now.state)
        next.draw()
        next.turn()
        assertEquals(listOf(READY, place), heard.now.run { listOf(state, positionMs) })
        time.pass(1_000)
        assertTrue(heard.now.playing)
        assertEquals(setOf(3_600_000L), heard.snapshots.drop(5).map { it.durationMs }.toSet())
    }

    @Test
    fun `a seek while there is no ExoPlayer moves the place where it goes on`() {
        play()
        reports.leave()
        reports.tell()
        reports.seeking(1, 700_000)
        assertEquals(listOf(BUFFERING, 1L, 700_000L), heard.now.run { listOf(state, seekId, positionMs) })
    }

    @Test
    fun `while a broken connection is tried again it buffers where it was`() {
        play()
        val place = exo.currentPosition
        // An error leaves Media3 idle, until it is prepared again.
        exo.turn { state = Player.STATE_IDLE }
        exo.quietly { state = Player.STATE_IDLE }
        time.pass(3_000)
        assertEquals(listOf(BUFFERING, false, place), heard.now.run { listOf(state, playing, positionMs) })
        exo.turn { state = Player.STATE_BUFFERING }
        exo.turn { state = Player.STATE_READY }
        assertEquals("the picture has yet to come", BUFFERING, heard.now.state)
        exo.draw()
        exo.turn()
        assertEquals(listOf(READY, place), heard.now.run { listOf(state, positionMs) })
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 2)
    }

    @Test
    fun `an end that is none buffers`() {
        play()
        reports.isEnd = false
        exo.turn { state = Player.STATE_ENDED }
        assertEquals(listOf(BUFFERING, false), heard.now.run { listOf(state, playing) })
    }

    @Test
    fun `it is put down where it plays for nobody and has no ExoPlayer`() {
        fun during(happens: () -> Unit) = told(happens).map { it.isDormant }
        assertEquals(listOf(false), during { reports.tell() })
        around.isHeld = true
        around.plays = false
        assertEquals("one that only opens waits as well", listOf(true), during { reports.tell() })
        around.isHeld = false
        around.plays = true
        play()
        around.isHeld = true
        exo.turn { wanted = false }
        assertEquals("its ExoPlayer is held", false, heard.now.isDormant)
        reports.leave()
        assertEquals(listOf(true), during { reports.tell() })
        assertEquals("a seek moves the place only", listOf(true), during { reports.seeking(1, 50_000) })
        assertSilent()
        around.isHeld = false
        assertEquals(listOf(false), during { reports.tell() })
    }

    @Test
    fun `nothing is put down where nothing is open, or it has failed`() {
        around.isHeld = true
        reports.failed(failure(3))
        assertEquals(listOf(FAILED, false), heard.now.run { listOf(state, isDormant) })
        reports = Reports(3, null, null, 0, heard, around, time)
        reports.tell()
        assertEquals(listOf(IDLE, false), heard.now.run { listOf(state, isDormant) })
    }

    // How far back the buffer reaches.

    @Test
    fun `what is still held behind it is told along, where the buffer knows`() {
        play(startMs = 100_000)
        assertEquals(null, heard.now.bufferedFromMs)
        keptBehindMs = 20_000
        time.pass(1_000)
        heard.now.run { assertEquals(positionMs - 20_000, bufferedFromMs) }
        keptBehindMs = 200_000
        time.pass(1_000)
        assertEquals("no film begins before its beginning", 0L, heard.now.bufferedFromMs)
        // By itself it is no news.
        exo.turn { wanted = false }
        keptBehindMs = 5_000
        assertSilent()
    }

    @Test
    fun `behind a target that isn't held nothing is held either, until it is there`() {
        keptBehindMs = 20_000
        play(startMs = 100_000)
        exo.turn { bufferedMs = 130_000 }
        time.pass(1_000)
        val from = heard.now.bufferedFromMs!!
        seek(seekId = 1, targetMs = from)
        assertEquals("a step back", from, heard.now.bufferedFromMs)
        land()
        assertEquals("and there Media3 is asked again", from - 20_000, heard.now.bufferedFromMs)
        seek(seekId = 2, targetMs = 900_000)
        assertEquals(900_000L, heard.now.bufferedFromMs)
        time.pass(1_000)
        assertEquals("what was held is of the place before", 900_000L, heard.now.bufferedFromMs)
        land()
        assertEquals(880_000L, heard.now.bufferedFromMs)
        reports.leave()
        reports.tell()
        heard.now.run { assertEquals("without an ExoPlayer nothing is held", positionMs, bufferedFromMs) }
    }

    @Test
    fun `behind a target further on in the buffer no more is held than was behind the place before`() {
        keptBehindMs = 20_000
        play(startMs = 100_000)
        exo.turn { bufferedMs = 160_000 }
        time.pass(1_000)
        seek(seekId = 1, targetMs = 150_000)
        assertEquals(130_000L, heard.now.bufferedFromMs)
    }

    // The end of it.

    private fun failure(openId: Long) = EventMessage(
        openId = openId,
        kind = EventKindMessage.FAILED,
        failureKind = FailureKindMessage.NETWORK,
        message = "It broke",
        recoverable = false,
    )

    @Test
    fun `a failure comes behind the snapshot that says it, and then nothing more`() {
        play()
        val place = exo.currentPosition
        val said = during { reports.failed(failure(3)) }
        assertEquals(2, said.size)
        val snapshot = said[0] as SnapshotMessage
        assertEquals(
            listOf(FAILED, false, place, false, 3_600_000L),
            snapshot.run { listOf(state, playing, positionMs, isSeekable, durationMs) },
        )
        assertEquals(failure(3), said[1])
        assertEquals("Media3's own end of it", emptyList<Any>(), during { exo.turn { state = Player.STATE_IDLE } })
        assertSilent()

        // There is nothing to seek in, and nothing goes on by itself.
        val answer = told { reports.seeking(5, 1_000) }.single()
        assertEquals(listOf(FAILED, 5L, place), answer.run { listOf(state, seekId, positionMs) })
    }

    @Test
    fun `a failure while it opens stands at the start`() {
        reports = reports(startMs = 30_000)
        reports.tell()
        reports.failed(failure(3))
        assertEquals(listOf(FAILED, 30_000L), heard.now.run { listOf(state, positionMs) })
    }

    @Test
    fun `what is stopped leaves nothing but the volume and the speed`() {
        around.volume = 0.6
        around.rate = 1.5
        exo.quietly {
            speed = 1.5f
            soundSpeed = 1.5f
        }
        play()
        exo.turn { size = VideoSize(1280, 720) }
        time.pass(1_000)
        // What is stopped is no open any more, and so gets a new one that has nothing.
        reports.end()
        reports = Reports(3, null, null, 0, heard, around, time)
        val said = told { reports.tell() }.single()
        val expected = SnapshotMessage(
            openId = 3,
            seekId = 0,
            state = IDLE,
            paused = false,
            positionMs = 0,
            playing = false,
            rate = 1.5,
            durationMs = 0,
            bufferedMs = 0,
            isSeekable = false,
            isLive = false,
            atLiveEdge = false,
            volume = 0.6,
            route = "media3",
            isDormant = false,
        )
        assertEquals(expected, said)
        assertSilent()
        around.volume = 0.1
        assertEquals(expected.copy(volume = 0.1), told { reports.tell() }.single())
    }

    // Events.

    @Test
    fun `an event comes behind the snapshot of the same change`() {
        play()
        val tracks = EventMessage(3, EventKindMessage.TRACKS_CHANGED, tracks = emptyList())
        exo.quietly { wanted = false }
        val said = during { reports.event(tracks) }
        assertEquals(2, said.size)
        assertTrue((said[0] as SnapshotMessage).paused)
        assertEquals(tracks, said[1])
        assertEquals("nothing else is new", listOf<Any>(tracks), during { reports.event(tracks) })

        // Also what would have waited for its turn.
        exo.quietly { timeline = film(1_800_000) }
        val again = during { reports.event(tracks) }
        assertEquals(1_800_000L, (again[0] as SnapshotMessage).durationMs)
    }

    @Test
    fun `where a decoder doesn't tell the shape of the pixels, the stream does`() {
        play()
        val said = during {
            exo.turn {
                picture = PICTURE.buildUpon().setPixelWidthHeightRatio(64f / 45).build()
                size = VideoSize(720, 576)
            }
            time.pass(250)
        }
        val event = said.filterIsInstance<EventMessage>().single()
        assertEquals(1024L to 576L, event.width to event.height)
    }

    @Test
    fun `a shape that no pixel has is taken for a square`() {
        play()
        for ((place, ratio) in listOf(Float.NaN, Float.POSITIVE_INFINITY, 0f, -1f, 1e30f).withIndex()) {
            val said = during {
                // Another width each time, so that there is news.
                exo.turn { size = VideoSize(720 + place, 576, ratio) }
                time.pass(250)
            }
            val event = said.filterIsInstance<EventMessage>().single()
            assertEquals("$ratio", 720L + place to 576L, event.width to event.height)
        }
    }

    @Test
    fun `the picture's size is told as it is shown, and then as an event`() {
        play()
        val said = during {
            exo.turn { size = VideoSize(720, 576, 64f / 45) }
            time.pass(250)
        }
        val index = said.indexOfFirst { it is EventMessage }
        val event = said[index] as EventMessage
        assertEquals(
            listOf(EventKindMessage.VIDEO_SIZE_CHANGED, 3L, 1024L, 576L),
            event.run { listOf(kind, openId, width, height) },
        )
        val before = said[index - 1] as SnapshotMessage
        assertEquals(listOf<Long?>(1024, 576), before.run { listOf(videoWidth, videoHeight) })
        assertEquals("once", 1, said.count { it is EventMessage })
        // Without a surface Media3 says for a moment that there is no picture.
        assertEquals(emptyList<Any>(), during { exo.turn { size = VideoSize.UNKNOWN } })
        assertEquals(1024L, told { time.pass(1_000) }.last().videoWidth)
    }

    // How long it is.

    @Test
    fun `a length that the position passes is none`() {
        play(film(60_000), startMs = 50_000)
        assertEquals(60_000, heard.now.durationMs)
        time.pass(20_000)
        assertEquals(0, heard.now.durationMs)
        assertTrue("it still plays, and can be sought", heard.now.playing && heard.now.isSeekable)
    }

    @Test
    fun `a target beyond the end takes no length away`() {
        play(film(60_000), startMs = 40_000)
        seek(1, 70_000)
        time.pass(3_000)
        assertEquals("on its way", 60_000, heard.now.durationMs)
        exo.moveTo(60_000)
        exo.turn { state = Player.STATE_ENDED }
        assertEquals(listOf(ENDED, 60_000L, 60_000L), heard.now.run { listOf(state, positionMs, durationMs) })
        seek(2, 30_000)
        land()
        assertEquals(listOf(READY, 60_000L), heard.now.run { listOf(state, durationMs) })
    }

    @Test
    fun `a length that grows while an online file plays is none`() {
        play(film(2_000))
        assertEquals(2_000, heard.now.durationMs)
        exo.turn { timeline = film(4_000) }
        time.pass(250)
        assertEquals(listOf(0L, true), heard.now.run { listOf(durationMs, isSeekable) })

        reports.end()
        reports = reports(isLocal = true)
        exo.quietly { state = Player.STATE_IDLE }
        play(film(2_000))
        exo.turn { timeline = film(4_000) }
        time.pass(250)
        assertEquals("on the device all of it is there", 4_000, heard.now.durationMs)
    }
}
