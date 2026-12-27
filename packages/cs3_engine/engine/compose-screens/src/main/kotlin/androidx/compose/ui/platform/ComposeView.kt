package androidx.compose.ui.platform

import android.content.Context
import android.util.AttributeSet
import android.widget.LinearLayout
import androidx.compose.runtime.Composable
import dev.akash.cs3engine.compose.Screens

/** The view a page drawn with Compose lives in: its page is composed while it's inside a showing window (Screens). */
abstract class AbstractComposeView(context: Context, attrs: AttributeSet?, defStyleAttr: Int) : LinearLayout(context, attrs, defStyleAttr) {
    /** Where the extension made it: whose windows the page's own dialogs are. */
    internal val madeFrom = Throwable("page made")

    init {
        orientation = VERTICAL
    }

    @Composable
    abstract fun Content()

    internal abstract val hasPage: Boolean

    val hasComposition: Boolean get() = Screens.isOpen(this)

    fun setViewCompositionStrategy(strategy: ViewCompositionStrategy) {}

    fun createComposition() {
        check(hasPage) { "createComposition requires either a parent reference or the View to be attached to a window." }
        Screens.wait(this)
    }

    fun disposeComposition() = Screens.close(this)
}

class ComposeView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
    defStyleAttr: Int = 0,
) : AbstractComposeView(context, attrs, defStyleAttr) {
    private var page: (@Composable () -> Unit)? = null

    override val hasPage: Boolean get() = page != null

    @Composable
    override fun Content() {
        page?.invoke()
    }

    fun setContent(content: @Composable () -> Unit) {
        page = content
        Screens.close(this)
        Screens.wait(this)
    }
}
