package dev.akash.skyplayer.subtitles

import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Test

class SubtitleTimelineTest {
    private fun of(vararg cues: Triple<Long, Long, String>) =
        SubtitleTimeline(cues.map { (start, end, text) -> Timed(start, end, text) })

    /** What shows at each change from [fromMs] on, as `500 a+b`. */
    private fun SubtitleTimeline<String>.changes(fromMs: Long = 0): String {
        val seen = mutableListOf<String>()
        var at = fromMs
        while (at != Long.MAX_VALUE) {
            check(seen.size < 1000) { "No end of changes" }
            val now = at(at)
            seen += "$at ${now.what.joinToString("+").ifEmpty { "-" }}"
            check(now.untilMs > at) { "The change after $at is at ${now.untilMs}" }
            at = now.untilMs
        }
        return seen.joinToString(", ")
    }

    @Test
    fun `a cue shows from its start to just before its end`() {
        val cues = of(Triple(1000, 3000, "a"), Triple(4000, 5000, "b"))
        assertEquals("0 -, 1000 a, 3000 -, 4000 b, 5000 -", cues.changes())
        assertEquals(listOf("a"), cues.at(2999).what)
        assertEquals(listOf("b"), cues.at(4500).what)
    }

    @Test
    fun `a sign and a line show together, and each start and end is a change`() {
        val cues = of(Triple(1000, 9000, "sign"), Triple(2000, 4000, "line"), Triple(4000, 6000, "next"))
        assertEquals("0 -, 1000 sign, 2000 sign+line, 4000 sign+next, 6000 sign, 9000 -", cues.changes())
    }

    @Test
    fun `times out of order are put in order`() {
        val cues = of(Triple(8000, 9000, "c"), Triple(1000, 2000, "a"), Triple(3000, 4000, "b"))
        assertEquals("0 -, 1000 a, 2000 -, 3000 b, 4000 -, 8000 c, 9000 -", cues.changes())
    }

    @Test
    fun `cues of one start stay in the file's order`() =
        assertEquals("0 a+b, 1000 -", of(Triple(0, 1000, "a"), Triple(0, 1000, "b")).changes())

    @Test
    fun `a cue without an end shows until the next one`() {
        val cues = of(Triple(1000, UNTIL_NEXT, "a"), Triple(1000, UNTIL_NEXT, "b"), Triple(60_000, 61_000, "c"))
        assertEquals("0 -, 1000 a+b, 60000 c, 61000 -", cues.changes())
    }

    @Test
    fun `the last cue doesn't stay for the rest of the film for want of an end`() =
        assertEquals("0 -, 1000 a, 6000 -", of(Triple(1000, UNTIL_NEXT, "a")).changes())

    @Test
    fun `a cue that ends before it begins shows for a while, but not over the next one`() {
        assertEquals("0 -, 9000 a, 14000 -", of(Triple(9000, 1000, "a")).changes())
        assertEquals("0 -, 9000 a, 10000 b, 11000 -", of(Triple(9000, 1000, "a"), Triple(10_000, 11_000, "b")).changes())
    }

    @Test
    fun `a cue that lasts no time never shows`() =
        assertEquals("0 -", of(Triple(1000, 1000, "a")).changes())

    @Test
    fun `before the film's start nothing shows, and the first change is known`() {
        val now = of(Triple(0, 1000, "a")).at(-300_000)
        assertEquals(emptyList<String>(), now.what)
        assertEquals(0L, now.untilMs)
    }

    @Test
    fun `without a cue nothing ever changes`() {
        val now = SubtitleTimeline<String>(emptyList()).at(0)
        assertEquals(emptyList<String>() to Long.MAX_VALUE, now.what to now.untilMs)
    }

    @Test
    fun `of thousands at one time only the latest show, and the next change is still right`() {
        val cues = SubtitleTimeline(List(100_000) { Timed(it / 1000L, 5000L + it, "$it") })
        val now = cues.at(4000)
        assertEquals(List(MOST_AT_ONCE) { "${100_000 - MOST_AT_ONCE + it}" }, now.what)
        assertEquals(5000L, now.untilMs)
    }

    @Test
    fun `it shows what a look at every cue would find`() {
        val random = Random(13)
        repeat(200) {
            val cues = List(random.nextInt(1, 25)) { number ->
                val start = random.nextLong(0, 40)
                Timed(start, start + random.nextLong(0, 15), "$number")
            }
            val timeline = SubtitleTimeline(cues)
            for (at in -2L..60L) {
                val showing = cues.sortedBy { it.startMs }.filter { at >= it.startMs && at < it.endMs }
                val real = cues.filter { it.endMs > it.startMs }
                val next = (real.map { it.startMs } + real.map { it.endMs }).filter { it > at }.minOrNull()
                val now = timeline.at(at)
                assertEquals(showing.map { it.what }, now.what)
                assertEquals(next ?: Long.MAX_VALUE, now.untilMs)
            }
        }
    }
}
