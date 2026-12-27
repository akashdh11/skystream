package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.exoplayer.source.ProgressiveMediaExtractor
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What a host's answers say of it: whether it sends a part of a file from any place. */
@RunWith(RobolectricTestRunner::class)
internal class HostRangesTest {
    private object ReadsNothing : ProgressiveMediaExtractor {
        override fun init(
            dataReader: DataReader,
            uri: Uri,
            responseHeaders: Map<String, List<String>>,
            position: Long,
            length: Long,
            output: ExtractorOutput,
        ) = Unit

        override fun release() = Unit
        override fun disableSeekingOnMp3Streams() = Unit
        override fun getCurrentInputPosition() = 0L
        override fun seek(position: Long, seekTimeUs: Long) = Unit
        override fun read(positionHolder: PositionHolder) = C.RESULT_END_OF_INPUT
    }

    private val facts = SourceFacts()
    private val end = SourceEnd(isLiveHint = false, facts)
    private val watched = WatchedExtractor(ReadsNothing, facts)

    /** Null [headers] for what comes from the disk cache, or from the device: there is no answer then. */
    private fun after(
        headers: Map<String, List<String>>?,
        from: Long,
        uri: String = "https://films.example/film.ts",
    ): Boolean {
        val nothing = DataReader { _, _, _ -> C.RESULT_END_OF_INPUT }
        val length = C.LENGTH_UNSET.toLong()
        if (headers != null) end.answered(from, headers)
        watched.init(nothing, Uri.parse(uri), headers.orEmpty(), from, length, ExtractorOutput.PLACEHOLDER)
        return facts.beginsAnywhere
    }

    @Test
    fun `the last answer counts that says something about it`() {
        assertFalse("all of it from its start", after(ALL, from = 0))
        assertTrue("a part", after(PART, from = 100))
        assertTrue("from its start again, where many hosts don't name their ranges", after(ALL, from = 0))
        assertTrue("from the disk cache", after(null, from = 100))
        assertFalse("all of it where a part was asked for", after(ALL, from = 100))
        assertFalse("and it says that it could", after(CLAIMS, from = 100))
        assertFalse("nothing is said", after(emptyMap(), from = 0))
        assertFalse("from the disk cache", after(null, from = 0))
        assertTrue("a file on the device", after(null, from = 0, uri = "file:///films/film.ts"))
        assertFalse("all of it where a part was asked for", after(ALL, from = 100))
        assertTrue("all of it from its start, by a host that names its ranges", after(CLAIMS, from = 0))
    }

    private companion object {
        val ALL = mapOf("Content-Length" to listOf("1000"))
        val CLAIMS = ALL + ("accept-ranges" to listOf("bytes"))
        val PART = ALL + ("Content-Range" to listOf("bytes 100-999/1000"))
    }
}
