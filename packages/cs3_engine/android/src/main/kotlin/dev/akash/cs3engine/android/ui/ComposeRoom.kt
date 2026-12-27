package dev.akash.cs3engine.android.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.LayoutInfo
import androidx.compose.ui.layout.LayoutModifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsConfiguration
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import kotlin.math.max

/** By so much the room of a list grows each time, and that often at most: some three hundred rows of two lines. */
private const val STEP_DP = 6000
private const val MOST_STEPS = 4

/** What turns pages has one of them in sight, each as large as the room. */
private val PAGED = listOf(SemanticsActions.PageUp, SemanticsActions.PageDown, SemanticsActions.PageLeft, SemanticsActions.PageRight)

/**
 * Compose makes only those rows of a list that fit, and SkyStream's sheet shows every one. With this a list is measured as if
 * there were room for many, however small a dialog or its extension makes it, and takes no more place than before.
 */
internal class ComposeRoom private constructor(private val isTall: Boolean) : LayoutModifier {
    private var pixels by mutableIntStateOf(0)

    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        // Compose can't tell of any two sizes, both large. The one that the room isn't for stays as it is.
        val roomy = constraints.run {
            if (isTall) Constraints.fitPrioritizingWidth(minWidth, maxWidth, minHeight, max(maxHeight, pixels))
            else Constraints.fitPrioritizingHeight(minWidth, max(maxWidth, pixels), minHeight, maxHeight)
        }
        val list = measurable.measure(roomy)
        return layout(constraints.constrainWidth(list.width), constraints.constrainHeight(list.height)) { list.place(0, 0) }
    }

    companion object {
        /**
         * Gives the list [part], if it is one, more room when more rows would come. True when it did. [rooms] are those of the
         * screen, by the lists' numbers: an extension that changes how its list looks takes the room out with it.
         */
        fun give(part: Part, rooms: MutableMap<Int, ComposeRoom>): Boolean {
            val isTall = part.config.hasMore(SemanticsProperties.VerticalScrollAxisRange)
            if (!isTall && !part.config.hasMore(SemanticsProperties.HorizontalScrollAxisRange)) return false
            if (SemanticsActions.ScrollToIndex !in part.config || PAGED.any { it in part.config }) return false
            val list = part.node.layoutInfo
            val room = rooms.getOrPut(part.id) { ComposeRoom(isTall) }
            if (!list.modifier.any { it === room }) {
                list.modifier = list.modifier.then(room)
                if (room.pixels > 0) return true
            }
            val step = (STEP_DP * list.density.density).toInt()
            if (room.pixels >= step * MOST_STEPS) return false
            room.pixels += step
            return true
        }

        /** Whether more would come behind those in sight, or before them: some lists open at what is chosen. */
        private fun SemanticsConfiguration.hasMore(along: androidx.compose.ui.semantics.SemanticsPropertyKey<androidx.compose.ui.semantics.ScrollAxisRange>) =
            getOrNull(along)?.run { maxValue() > value() || value() > 0 } == true

        /**
         * Compose's own name for this is an inner one. The app ships the library as it is, names and all, and a test holds
         * this to its version.
         */
        private var LayoutInfo.modifier: Modifier
            get() = javaClass.getMethod("getModifier").invoke(this) as Modifier
            set(value) {
                javaClass.getMethod("setModifier", Modifier::class.java).invoke(this, value)
            }
    }
}
