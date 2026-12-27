/*
 * Copyright (C) 2016 The Android Open Source Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
package dev.akash.skyplayer.cs3

import android.text.Html
import android.text.Spanned
import androidx.media3.common.text.Cue

/*
 * The part of CloudStream's `ui/player/CustomSubripParser.kt` (GPL-3.0), itself a copy of Media3's
 * `SubripParser`, that makes a cue out of its lines. FORK.md says what differs from it.
 */

/** Up to the next bracket only: a long line full of open ones would be read again for each of them. */
private val TAG = Regex("""\{\\[^\{\}]*\}""")
private val ALIGNMENT_TAG = Regex("""\{\\an[1-9]\}""")

private const val START_FRACTION = 0.08f
private const val MID_FRACTION = 0.5f
private const val END_FRACTION = 1 - START_FRACTION

/** The cue with these [lines] of an SRT file. */
internal fun subripCue(lines: String): Cue {
    // Only the first of several places counts.
    val alignment = TAG.findAll(lines).map { it.value }.firstOrNull(ALIGNMENT_TAG::matches)?.get(4)?.digitToInt()
    val html = lines.lineSequence().joinToString("<br>") { it.replace(TAG, "").trim { char -> char <= ' ' } }

    @Suppress("DEPRECATION")
    return cueAt(Html.fromHtml(html), alignment)
}

/** [alignment] is the place on a number pad: 1 is at the bottom left, 9 at the top right. */
private fun cueAt(text: Spanned, alignment: Int?): Cue {
    val cue = Cue.Builder().setText(text)
    if (alignment == null) return cue.build()
    val (position, positionAnchor) = when (alignment % 3) {
        1 -> START_FRACTION to Cue.ANCHOR_TYPE_START
        2 -> MID_FRACTION to Cue.ANCHOR_TYPE_MIDDLE
        else -> END_FRACTION to Cue.ANCHOR_TYPE_END
    }
    val (line, lineAnchor) = when (alignment) {
        in 1..3 -> END_FRACTION to Cue.ANCHOR_TYPE_END
        in 4..6 -> MID_FRACTION to Cue.ANCHOR_TYPE_MIDDLE
        else -> START_FRACTION to Cue.ANCHOR_TYPE_START
    }
    return cue.setPosition(position).setPositionAnchor(positionAnchor)
        .setLine(line, Cue.LINE_TYPE_FRACTION).setLineAnchor(lineAnchor)
        .build()
}
