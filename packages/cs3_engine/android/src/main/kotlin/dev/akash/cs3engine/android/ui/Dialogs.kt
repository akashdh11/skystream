package dev.akash.cs3engine.android.ui

import android.annotation.SuppressLint
import android.app.Dialog
import android.content.DialogInterface
import android.os.SystemClock
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.view.Window
import androidx.activity.OnBackPressedCallback
import androidx.activity.OnBackPressedDispatcher
import androidx.activity.OnBackPressedDispatcherOwner
import androidx.appcompat.view.WindowCallbackWrapper
import java.lang.reflect.Field

/** The [Dialog] a captured window belongs to, for closing it as Back does. */
internal object Dialogs {
    /** A decor view's window: not in the SDK, but open to apps (greylisted) on every Android since 7. */
    private val decorWindow: Field? by lazy(LazyThreadSafetyMode.NONE) {
        runCatching {
            Class.forName("com.android.internal.policy.DecorView").getDeclaredField("mWindow").apply { isAccessible = true }
        }.getOrNull()
    }

    /** A dialog's key listener: Dialog keeps it private (the hidden-API "unsupported" list, as [decorWindow]). */
    private val keyListener: Field? by lazy(LazyThreadSafetyMode.NONE) {
        runCatching { Dialog::class.java.getDeclaredField("mOnKeyListener").apply { isAccessible = true } }
            .onFailure { Log.w("cs3", "a dialog's key listener can't be read, so Back goes to the dialog itself: $it") }
            .getOrNull()
    }

    private fun listenerOf(dialog: Dialog?) = dialog?.let { runCatching { keyListener?.get(it) as? DialogInterface.OnKeyListener }.getOrNull() }

    /**
     * Whether [dialog] has a key listener, which hears Back before the dialog does ([keyBack]): many a page goes back by
     * one. Whether it would take the next Back nobody can say beforehand.
     */
    fun hearsKeys(dialog: Dialog?): Boolean = listenerOf(dialog) != null

    /**
     * Whether [dialog] is of a class of the extension's with a Back of its own (`onBackPressed`), which may turn a page by
     * it. The platform's and the libraries' own only close.
     */
    fun overridesBack(dialog: Dialog?): Boolean {
        val declaredBy = dialog?.let { runCatching { it.javaClass.getMethod("onBackPressed").declaringClass.name }.getOrNull() } ?: return false
        return LIBRARIES.none(declaredBy::startsWith)
    }

    private val LIBRARIES = listOf("android.", "androidx.", "com.android.", "com.google.android.material.")

    /**
     * Back as Android's Back key reaches [dialog] without predictive back (Phase 7c's §3): its key listener gets Back's
     * down and up. True when it took either: the dialog's own Back is then left alone.
     */
    fun keyBack(dialog: Dialog): Boolean {
        val listener = listenerOf(dialog) ?: return false
        val (down, up) = backKeys()
        val tookDown = listener.onKey(dialog, KeyEvent.KEYCODE_BACK, down)
        val tookUp = listener.onKey(dialog, KeyEvent.KEYCODE_BACK, up)
        return tookDown || tookUp
    }

    /**
     * Back's down and up as the device's own Back key makes them: timed now, the up's downTime its down's. A listener
     * that times its double Back from eventTime would take a Back timed 0 for its second.
     */
    fun backKeys(): Pair<KeyEvent, KeyEvent> {
        val now = SystemClock.uptimeMillis()
        return KeyEvent(now, now, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_BACK, 0) to
            KeyEvent(now, SystemClock.uptimeMillis(), KeyEvent.ACTION_UP, KeyEvent.KEYCODE_BACK, 0)
    }

    /**
     * Whether a callback of the extension's takes Back from [dialog] now, which goes a step back by it: Compose's
     * `BackHandler` is one. Compose's own dialogs and sheets always have one of theirs, first, to close by: that alone is
     * no page's.
     */
    fun pageTakesBack(dialog: Dialog?): Boolean {
        if (dialog !is OnBackPressedDispatcherOwner) return false
        val dispatcher = dialog.onBackPressedDispatcher
        if (!dispatcher.hasEnabledCallbacks()) return false
        return !dialog.javaClass.name.startsWith("androidx.compose.") || enabledCallbacks(dispatcher) > 1
    }

    /** How many callbacks of [dispatcher] are enabled. It keeps them private. */
    private fun enabledCallbacks(dispatcher: OnBackPressedDispatcher): Int =
        (runCatching { callbacksOf?.get(dispatcher) }.getOrNull() as? List<*>)?.count { (it as? OnBackPressedCallback)?.isEnabled == true } ?: 0

    private val callbacksOf: Field? by lazy(LazyThreadSafetyMode.NONE) {
        runCatching { OnBackPressedDispatcher::class.java.getDeclaredField("onBackPressedCallbacks").apply { isAccessible = true } }
            .onFailure { Log.w("cs3", "a dispatcher's callbacks can't be read: $it") }
            .getOrNull()
    }

    /** The window whose root [root] is, of an activity or a dialog. */
    fun windowOf(root: View): Window? =
        decorWindow?.takeIf { it.declaringClass.isInstance(root) }?.let { field -> runCatching { field.get(root) as? Window }.getOrNull() }

    /** The dialog whose window [root] is: the window calls back to it, through AppCompat's wrapper if it has one. */
    @SuppressLint("RestrictedApi")
    fun of(root: View): Dialog? {
        var callback = windowOf(root)?.callback
        while (callback is WindowCallbackWrapper) callback = callback.wrapped
        return callback as? Dialog
    }
}
