package dev.akash.cs3engine.android

import android.os.Bundle
import android.os.Looper
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.fragment.app.DialogFragment
import androidx.fragment.app.Fragment
import androidx.fragment.app.FragmentActivity
import androidx.fragment.app.FragmentManager
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class FragmentListenersTest {
    private val activity = Robolectric.buildActivity(FragmentActivity::class.java).setup().get()
    private val manager = activity.supportFragmentManager
    private val seen = mutableListOf<String?>()

    class Settings : DialogFragment() {
        override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, state: Bundle?): View = TextView(context)
    }

    private open class Failing : FragmentManager.FragmentLifecycleCallbacks() {
        override fun onFragmentViewCreated(fm: FragmentManager, f: Fragment, v: View, state: Bundle?) {
            throw NoClassDefFoundError("a player")
        }
    }

    /** What fails may stand in the class that a listener is made from. */
    private class FailingToo : Failing()

    private inner class Good : FragmentManager.FragmentLifecycleCallbacks() {
        override fun onFragmentResumed(fm: FragmentManager, f: Fragment) {
            seen += f.tag
        }
    }

    private fun idle() = shadowOf(Looper.getMainLooper()).idle()

    private fun shown(tag: String) = (manager.findFragmentByTag(tag) as DialogFragment).dialog?.isShowing == true

    @Test
    fun `a listener that fails goes, and the fragment that it failed at opens all the same`() {
        manager.registerFragmentLifecycleCallbacks(FailingToo(), true)
        manager.registerFragmentLifecycleCallbacks(Good(), true)
        Settings().show(manager, "one")
        val error = assertFailsWith<NoClassDefFoundError> { idle() }
        assertTrue(FragmentListeners.letGo(error, manager))
        idle()
        assertTrue(shown("one"))
        Settings().show(manager, "two")
        idle()
        assertTrue(shown("two"))
        assertEquals(listOf<String?>("one", "two"), seen, "the others hear of them as before")
    }

    @Test
    fun `one that listens to a fragment's own fragments goes as well`() {
        val outer = Settings().also { it.show(manager, "outer") }
        idle()
        outer.childFragmentManager.registerFragmentLifecycleCallbacks(Failing(), true)
        Settings().show(outer.childFragmentManager, "inner")
        val error = assertFailsWith<NoClassDefFoundError> { idle() }
        assertTrue(FragmentListeners.letGo(error, manager))
        idle()
        assertTrue((outer.childFragmentManager.findFragmentByTag("inner") as DialogFragment).dialog!!.isShowing)
    }

    @Test
    fun `any other error leaves them alone`() {
        manager.registerFragmentLifecycleCallbacks(Good(), true)
        assertFalse(FragmentListeners.letGo(IllegalStateException(), manager))
        Settings().show(manager, "one")
        idle()
        assertEquals(listOf<String?>("one"), seen)
    }
}
