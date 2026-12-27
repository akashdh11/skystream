package dev.akash.skyplayer.buffer

import androidx.media3.common.TrackGroup
import androidx.media3.datasource.TransferListener
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.source.BaseMediaSource
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.FixedTrackSelection
import androidx.media3.exoplayer.upstream.Allocator
import androidx.test.core.app.ApplicationProvider
import java.lang.reflect.Method
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The parts of a player between which ours stand, and that none of them notices. */
@RunWith(RobolectricTestRunner::class)
class BackBufferSourceTest {
    private val budget = ByteBudget(48 shl 20, 40_000, 60_000, 1_000, 3_000, 30_000)
    private val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
    private val parts = bufferParts(budget, memory)
    private val allocator = parts.loadControl.getAllocator(PlayerId("film"))

    private val insidePeriod = Inside(MediaPeriod::class.java)
    private lateinit var insideAllocator: Allocator
    private val source = parts.around(Source())
    private val period =
        source.createPeriod(MediaSource.MediaPeriodId("film"), allocator, 0)

    @Test
    fun `whatever is called reaches the period and the stream inside, and the answer comes back`() {
        for (method in MediaPeriod::class.java.methods) {
            // These two put something of ours in the place of what they get.
            if (method.name == "prepare" || method.name == "selectTracks") continue
            insidePeriod.assertHears(method, period)
        }
        val inside = Inside(SampleStream::class.java)
        val stream = select(inside.proxy).single()!!
        for (method in SampleStream::class.java.methods) inside.assertHears(method, stream)
    }

    @Test
    fun `a seek goes to a keyframe that is near, and else to its very place`() {
        val nearly = SeekParameters(300_000, 300_000)
        // The period inside answers 7: for the first that is a keyframe, for the second all that it may come short.
        assertEquals(7, period.getAdjustedSeekPositionUs(250_000, nearly))
        assertEquals(300_007, period.getAdjustedSeekPositionUs(300_007, nearly))
        assertEquals(7, period.getAdjustedSeekPositionUs(9_000_000, SeekParameters.CLOSEST_SYNC))
    }

    @Test
    fun `nothing of Media3's interfaces is left to its defaults`() {
        val stream = select(Inside(SampleStream::class.java).proxy).single()!!
        val ours = listOf(
            MediaPeriod::class to period,
            SampleStream::class to stream,
            MediaSource::class to source,
            // The one for the player, and what the period inside gets of it.
            Allocator::class to allocator,
            Allocator::class to insideAllocator,
        )
        for ((type, wrapper) in ours) {
            val left = type.java.methods
                .filter { !it.isAnnotationPresent(java.lang.Deprecated::class.java) }
                .filter { wrapper.javaClass.getMethod(it.name, *it.parameterTypes) == it }
            // Media3's player never calls it: whoever needs it says so.
            assertEquals("$type", emptyList<Method>(), left)
        }
    }

    @Test
    fun `the player hears of the period it knows, and the source of its own`() {
        val heard = mutableListOf<Pair<String, Any?>>()
        period.prepare(
            object : MediaPeriod.Callback {
                override fun onPrepared(mediaPeriod: MediaPeriod) {
                    heard += "prepared" to mediaPeriod
                }

                override fun onContinueLoadingRequested(source: MediaPeriod) {
                    heard += "more" to source
                }
            },
            7,
        )
        val (name, arguments) = insidePeriod.calls.first { it.first != "getBufferedPositionUs" }
        assertEquals("prepare" to 7L, name to arguments[1])
        val callback = arguments[0] as MediaPeriod.Callback
        callback.onPrepared(insidePeriod.proxy)
        callback.onContinueLoadingRequested(insidePeriod.proxy)
        assertEquals(listOf("prepared" to period, "more" to period), heard)

        source.releasePeriod(period)
        assertEquals(listOf<Any>(insidePeriod.proxy), released)
    }

    @Test
    fun `a stream that stays is the same for the player, and a new one is a new one`() {
        val (first, second) = List(2) { Inside(SampleStream::class.java).proxy }
        val streams = select(first)
        val before = streams.single()
        assertNotNull(before)
        select(first, streams, stays = true)
        assertSame(before, streams.single())
        select(second, streams)
        assertNotNull(streams.single())
        assertNotSame(before, streams.single())
        select(null, streams)
        assertNull(streams.single())
    }

    /** Selects one track, for which the period inside gives a stream. */
    private fun select(
        stream: SampleStream?,
        streams: Array<SampleStream?> = arrayOfNulls(1),
        stays: Boolean = false,
    ): Array<SampleStream?> {
        val selection = FixedTrackSelection(TrackGroup(FilmPeriod.PICTURE), 0).takeIf { stream != null }
        insidePeriod.onCall = { name, arguments ->
            if (name == "selectTracks") {
                @Suppress("UNCHECKED_CAST")
                val inner = arguments[2] as Array<SampleStream?>
                // It sees its own streams, and not what the player has around them.
                if (stays) assertSame(stream, inner.single())
                inner[0] = stream
                (arguments[3] as BooleanArray)[0] = !stays
            }
        }
        val resets = BooleanArray(1)
        val startUs =
            period.selectTracks(arrayOf(selection), booleanArrayOf(stays), streams, resets, 7)
        assertEquals(insidePeriod.answers[Long::class.java], startUs)
        assertEquals(!stays, resets.single())
        val arguments = insidePeriod.calls.last { it.first == "selectTracks" }.second
        assertSame(selection, (arguments[0] as Array<*>).single())
        assertEquals(stays, (arguments[1] as BooleanArray).single())
        assertEquals(7L, arguments[4])
        return streams
    }

    private val released = mutableListOf<Any>()

    private inner class Source : BaseMediaSource() {
        override fun getMediaItem() = throw UnsupportedOperationException()

        override fun maybeThrowSourceInfoRefreshError() = Unit

        override fun prepareSourceInternal(mediaTransferListener: TransferListener?) = Unit

        override fun releaseSourceInternal() = Unit

        override fun createPeriod(
            id: MediaSource.MediaPeriodId,
            allocator: Allocator,
            startPositionUs: Long,
        ): MediaPeriod {
            insideAllocator = allocator
            return insidePeriod.proxy
        }

        override fun releasePeriod(mediaPeriod: MediaPeriod) {
            released += mediaPeriod
        }
    }

    /** Something of Media3's that writes down what it is called with, and answers. */
    private class Inside<T : Any>(type: Class<T>) {
        val calls = mutableListOf<Pair<String, List<Any?>>>()
        var onCall: (name: String, arguments: List<Any?>) -> Unit = { _, _ -> }

        /** One of everything that is asked for or answered. */
        val answers = mapOf<Class<*>, Any?>(
            Long::class.java to 7L,
            Int::class.java to 3,
            Boolean::class.java to true,
            List::class.java to listOf<Any>(),
            Void.TYPE to null,
            TrackGroupArray::class.java to TrackGroupArray(TrackGroup(FilmPeriod.PICTURE)),
            SeekParameters::class.java to SeekParameters.CLOSEST_SYNC,
            LoadingInfo::class.java to LoadingInfo.Builder().setPlaybackSpeed(2f).build(),
            FormatHolder::class.java to FormatHolder(),
            DecoderInputBuffer::class.java to DecoderInputBuffer.newNoDataInstance(),
        )

        val proxy: T = type.cast(
            Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { proxy, method, arguments ->
                when (method.name) {
                    "equals" -> proxy === arguments[0]
                    "hashCode" -> System.identityHashCode(proxy)
                    "toString" -> type.simpleName
                    else -> {
                        val all = arguments.orEmpty().toList()
                        calls += method.name to all
                        onCall(method.name, all)
                        answers.getValue(method.returnType)
                    }
                }
            },
        )!!

        fun assertHears(method: Method, around: Any) {
            calls.clear()
            val arguments = method.parameterTypes.map(answers::getValue)
            val answer = method.invoke(around, *arguments.toTypedArray())
            // What it does besides comes after it.
            assertEquals(method.name to arguments, calls.first())
            assertEquals(method.name, answers.getValue(method.returnType), answer)
        }
    }
}
