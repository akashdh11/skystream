package dev.akash.cs3test

import android.content.Context
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.ui.platform.ComposeView
import com.google.android.material.bottomsheet.BottomSheetDialogFragment
import com.lagradost.cloudstream3.plugins.Plugin
import dev.akash.cs3test.compose.ComposePage

/** SkyStream's second extension for tests: no provider, and a settings screen that is drawn with Compose. */
class ComposePlugin : Plugin() {
    override fun load(context: Context) {
        openSettings = { activity ->
            ComposeSettings().show((activity as AppCompatActivity).supportFragmentManager, "skystream-test-compose")
        }
    }
}

/** A bottom sheet with one view in it, which Compose fills, as such extensions make theirs. */
class ComposeSettings : BottomSheetDialogFragment() {
    override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?): View {
        val prefs = requireContext().getSharedPreferences("skystream_test_compose", Context.MODE_PRIVATE)
        return ComposeView(requireContext()).apply { setContent { ComposePage(prefs, ::dismiss) } }
    }
}
