@file:JvmName("AndroidView_androidKt")

package androidx.compose.ui.viewinterop

import android.content.Context
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import dev.akash.cs3engine.compose.Leaf
import dev.akash.cs3engine.compose.OwnView

/** One of the older kind of views inside the page. [update] runs again whenever a state it read changes. */
@Composable
fun <T : View> AndroidView(factory: (Context) -> T, modifier: Modifier = Modifier, update: (T) -> Unit = {}) {
    val context = LocalContext.current
    val view = remember { factory(context) }
    update(view)
    Leaf(OwnView(view), modifier)
}
