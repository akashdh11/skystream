package dev.akash.skyplayer.subtitles

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.text.Cue
import androidx.media3.extractor.text.CueEncoder
import androidx.media3.test.utils.FakeMediaPeriod.TrackDataFactory
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem

/** One line of a film's own text. */
internal class OwnLine(val fromMs: Long, val toMs: Long, val words: String) {
    /** As Media3's extractors hand it on. */
    val bytes: ByteArray get() = CueEncoder().encode(listOf(Cue.Builder().setText(words).build()), (toMs - fromMs) * 1_000)
}

/** Lines that say the same from one to the next, a second each: Media3's pretended source gives none that has begun. */
internal fun linesOf(words: String, fromMs: Long, toMs: Long) =
    (fromMs..<toMs step 1_000).map { OwnLine(it, it + 1_000, words) }.toTypedArray()

/** A text track of the film. Its lines each have an end, as in SRT; those of a PGS track last until the next one. */
internal fun ownText(haveEnds: Boolean = true): Format = Format.Builder()
    .setSampleMimeType(MimeTypes.APPLICATION_MEDIA3_CUES)
    .setCodecs(if (haveEnds) MimeTypes.APPLICATION_SUBRIP else MimeTypes.APPLICATION_PGS)
    .setCueReplacementBehavior(
        if (haveEnds) Format.CUE_REPLACEMENT_BEHAVIOR_MERGE else Format.CUE_REPLACEMENT_BEHAVIOR_REPLACE,
    )
    .setLanguage("en")
    .build()

internal fun tracksOf(vararg lines: OwnLine) = TrackDataFactory { _, _ ->
    lines.map { FakeSampleStreamItem.sample(it.fromMs * 1_000, C.BUFFER_FLAG_KEY_FRAME, it.bytes) } +
        FakeSampleStreamItem.END_OF_STREAM_ITEM
}
