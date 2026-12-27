package androidx.compose.foundation

import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier

/** Where a page is scrolled to: the app scrolls it, so the page's own state only keeps what it is told. */
class ScrollState(initial: Int) : ScrollableState {
    var value: Int by mutableIntStateOf(initial)
        private set
    val maxValue: Int get() = 0
    val interactionSource: InteractionSource = MutableInteractionSource()
    override val isScrollInProgress: Boolean get() = false

    suspend fun scrollTo(value: Int): Float {
        val before = this.value
        this.value = value
        return (value - before).toFloat()
    }
}

@Composable
fun rememberScrollState(initial: Int = 0): ScrollState = remember { ScrollState(initial) }

fun Modifier.verticalScroll(state: ScrollState, enabled: Boolean = true, flingBehavior: FlingBehavior? = null, reverseScrolling: Boolean = false): Modifier = this

fun Modifier.horizontalScroll(state: ScrollState, enabled: Boolean = true, flingBehavior: FlingBehavior? = null, reverseScrolling: Boolean = false): Modifier = this
