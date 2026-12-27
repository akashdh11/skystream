package dev.akash.skyplayer.tracks

import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import org.junit.Assert.assertEquals
import org.junit.Test

class QualityLimitTest {
    private fun rung(height: Long?, bitrate: Long? = null, group: Int = 0, isSure: Boolean = true) = SourceTrack(
        told = TrackMessage(
            type = TrackTypeMessage.VIDEO,
            id = "$height/$bitrate/$group",
            label = "",
            flags = emptyList(),
            selected = false,
            height = height,
            bitrate = bitrate,
        ),
        group = group,
        index = 0,
        isSure = isSure,
    )

    private val ladder = listOf(rung(1080), rung(360), rung(720), rung(2160), rung(540))

    private fun heights(pictures: List<SourceTrack>, limit: Long?) = underLimit(pictures, limit).map { it.told.height }

    @Test
    fun `automatic quality takes all that fits`() {
        assertEquals(listOf<Long?>(1080, 360, 720, 540), heights(ladder, 1080))
        assertEquals(listOf<Long?>(360, 720, 540), heights(ladder, 1079))
        assertEquals("no limit", listOf<Long?>(1080, 360, 720, 2160, 540), heights(ladder, null))
        assertEquals(emptyList<Long?>(), heights(emptyList(), 720))
    }

    @Test
    fun `where every quality is taller it takes the lowest`() {
        assertEquals(listOf<Long?>(360), heights(ladder, 240))
        assertEquals(listOf<Long?>(1080), heights(listOf(rung(1080)), 240))
    }

    @Test
    fun `the lowest of a height is the one with the fewest bits, in each group`() {
        val pictures = listOf(
            rung(1080, 8_000_000),
            rung(1080, 5_000_000),
            rung(2160, 4_000_000),
            rung(1080, 3_000_000, group = 1),
            rung(1080, 6_000_000, group = 1),
            rung(2160, 9_000_000, group = 2),
        )
        // Which of the two groups is for Media3 to say: it knows what decodes them.
        assertEquals(listOf("1080/5000000/0", "1080/3000000/1"), underLimit(pictures, 720).map { it.id })
    }

    @Test
    fun `a quality that doesn't say its height fits`() {
        val unknown = listOf(rung(null, 800_000), rung(null, 5_000_000))
        assertEquals(unknown, underLimit(unknown, 480))
        assertEquals(listOf<Long?>(null), heights(listOf(rung(1080), rung(null)), 480))
    }

    @Test
    fun `what may not play is taken only where nothing else is there`() {
        val mixed = listOf(rung(480), rung(1080), rung(720, isSure = false), rung(2160, isSure = false))
        assertEquals(listOf<Long?>(480, 1080), heights(mixed, null))
        assertEquals(listOf<Long?>(480), heights(mixed, 720))
        assertEquals("one that plays goes before the limit", listOf<Long?>(1080), heights(listOf(rung(1080), rung(720, isSure = false)), 720))
        val unsure = listOf(rung(1080, isSure = false), rung(2160, isSure = false))
        assertEquals(listOf<Long?>(1080, 2160), heights(unsure, null))
        assertEquals(listOf<Long?>(1080), heights(unsure, 1080))
    }
}
