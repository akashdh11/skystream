package androidx.compose.ui.platform

/** When a page ends: ours always does when its view leaves its window. */
interface ViewCompositionStrategy {
    object DisposeOnDetachedFromWindow : ViewCompositionStrategy
    object DisposeOnDetachedFromWindowOrReleasedFromPool : ViewCompositionStrategy
    object DisposeOnViewTreeLifecycleDestroyed : ViewCompositionStrategy

    companion object {
        val Default: ViewCompositionStrategy get() = DisposeOnDetachedFromWindowOrReleasedFromPool
    }
}
