package dev.akash.cs3engine.android.ui

import android.content.Context
import android.util.Log
import android.view.View
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * An extension's page: its own WebView, lent while the app shows it. Its Dart view is `CloudStreamPageView`, in the
 * app's `cloudstream_page_view.dart`.
 */
internal class ExtensionPageFactory(private val ui: () -> AndroidUiHost?) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as Map<*, *>
        val session = (params["session"] as Number).toInt()
        val node = (params["node"] as Number).toInt()
        // The full-screen view's page keeps the D-pad and the keyboard (Phase 7c): a game gets every arrow.
        val keepFocus = params["keepFocus"] == true
        lateinit var container: ExtensionPageContainer
        val ground = (params["ground"] as? Number)?.toInt()
        container = ExtensionPageContainer(context, keepFocus, ground) { direction -> ui()?.pageFocusLeft(container, direction) }
        // The page can go between the app's reading of the tree and this view. The next reading, half a second later at
        // most, takes its node away and this view with it.
        if (ui()?.lendPage(session, node, container) != true) Log.i("cs3", "a page went before the sheet could show it")
        return object : PlatformView {
            override fun getView(): View = container

            override fun dispose() {
                ui()?.returnPage(container)
            }
        }
    }

    companion object {
        const val VIEW_TYPE = "cs3_engine/page"
    }
}
