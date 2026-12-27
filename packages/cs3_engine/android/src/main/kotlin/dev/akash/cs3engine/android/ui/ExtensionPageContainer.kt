package dev.akash.cs3engine.android.ui

import android.content.Context
import android.graphics.drawable.ColorDrawable
import android.os.SystemClock
import android.view.KeyEvent
import android.view.View
import android.view.ViewTreeObserver
import android.view.inputmethod.InputMethodManager
import android.webkit.WebView
import android.widget.FrameLayout

/**
 * Holds an extension's page while the sheet shows it, and reports where keyboard and D-pad focus leave it: when the
 * page has no more controls in a direction, Android searches for the next view from here, and Flutter moves its own
 * focus on instead ([exit] hears forward, backward, up, down, left or right). A remote's OK on a toggle is Space. The
 * full-screen view's page ([keepFocus]) keeps them: a game gets every arrow, and Back is its way out.
 *
 * A WebView is white until its page has painted something. [ground], the app's own color, lies over it until then.
 */
internal class ExtensionPageContainer(
    context: Context,
    private val keepFocus: Boolean = false,
    private val ground: Int? = null,
    private val exit: (String) -> Unit,
) : FrameLayout(context) {
    /** Flutter's focus is on the page: a layout that took Android's away (the keyboard resizing) gives it back. */
    var wantsFocus = false

    private var exiting: String? = null
    private var pendingFocus: Entry? = null

    /** How focus comes into the page: at its first control, at its last, or [BACK] where the page had it. */
    enum class Entry { FIRST, LAST, BACK }

    private val laidOut = ViewTreeObserver.OnGlobalLayoutListener { onLaidOut() }

    /**
     * Flutter marks the view it shows "auto" for screen readers. Android leaves a plain container on "auto" out of what
     * a reader gets, and the page in it with it.
     */
    override fun setImportantForAccessibility(mode: Int) = super.setImportantForAccessibility(
        if (mode == IMPORTANT_FOR_ACCESSIBILITY_AUTO) IMPORTANT_FOR_ACCESSIBILITY_YES else mode,
    )

    /** Compose goes on to lay out a view that it held, with the size that it had there, wherever the view is by now. */
    private val staysInPlace = OnLayoutChangeListener { child, left, top, right, bottom, _, _, _, _ ->
        val isOff = left != 0 || top != 0 || right != width || bottom != height
        if (isOff && child.parent === this && width > 0 && height > 0) child.layout(0, 0, width, height)
    }

    override fun onViewRemoved(child: View?) {
        super.onViewRemoved(child)
        child?.removeOnLayoutChangeListener(staysInPlace)
    }

    override fun onViewAdded(child: View?) {
        super.onViewAdded(child)
        child?.addOnLayoutChangeListener(staysInPlace)
        val page = child as? WebView ?: return
        if (ground == null || page.contentHeight > 0) return
        foreground = ColorDrawable(ground)
        uncoverOncePainted(page, SystemClock.uptimeMillis() + LONGEST_COVER_MS)
    }

    private fun uncoverOncePainted(page: WebView, until: Long) {
        when {
            page.parent !== this || SystemClock.uptimeMillis() >= until -> foreground = null
            page.contentHeight == 0 -> postDelayed({ uncoverOncePainted(page, until) }, LOOK_MS)
            // The page has its content: this is called once the next frame shows it.
            else -> {
                page.postVisualStateCallback(0, object : WebView.VisualStateCallback() {
                    override fun onComplete(requestId: Long) {
                        foreground = null
                    }
                })
                postDelayed({ foreground = null }, until - SystemClock.uptimeMillis())
            }
        }
    }

    /** The window's observer outlives this view, so it hears the layouts only while it's in the window. */
    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        viewTreeObserver.addOnGlobalLayoutListener(laidOut)
    }

    override fun onDetachedFromWindow() {
        viewTreeObserver.removeOnGlobalLayoutListener(laidOut)
        super.onDetachedFromWindow()
    }

    private fun onLaidOut() {
        val page = getChildAt(0) ?: return
        giveFocusBack()
        pendingFocus?.let { entry ->
            if (page.width > 0 && page.height > 0) {
                pendingFocus = null
                post { focusPage(entry) }
            }
        }
    }

    private fun giveFocusBack() {
        val page = getChildAt(0) ?: return
        if (wantsFocus && !page.hasFocus() && page.isShown && page.width > 0 && page.height > 0) comeBackTo(page)
    }

    /**
     * Focus is in the page again, where the page had it. With a remote WebView goes to the page's first control each time
     * it's asked to take focus, unless it's told not to. What an extension may have told it can't be read: Android's own
     * default is put back.
     */
    private fun comeBackTo(page: View) {
        if (page !is WebView || page.isInTouchMode) {
            page.requestFocus()
            return
        }
        page.settings.setNeedInitialFocus(false)
        page.requestFocus()
        page.settings.setNeedInitialFocus(true)
        // Nothing in it had the focus, or it's another page by now.
        page.evaluateJavascript(HAS_FOCUSED) { has -> if (has != "true" && page.hasFocus()) page.requestFocus(View.FOCUS_DOWN) }
    }

    /**
     * The page comes back into sight. Android took its focus as its extension hid it, and no layout has to follow its
     * return: without this a remote would reach nothing but Back.
     */
    override fun focusableViewAvailable(v: View) {
        super.focusableViewAvailable(v)
        // Android is still changing the view.
        post { giveFocusBack() }
    }

    private val page: WebView? get() = getChildAt(0) as? WebView

    /** Focus into the page, as [entry] says. Before it has a size, once it has one. */
    fun focusPage(entry: Entry) {
        val page = page ?: return
        if (page.width == 0 || page.height == 0) {
            pendingFocus = entry
            return
        }
        wantsFocus = true
        if (page.hasFocus()) return
        when (entry) {
            Entry.BACK -> comeBackTo(page)
            // Outside touch mode WebView focuses the page's first control itself, inside frames too.
            Entry.FIRST -> page.requestFocus(View.FOCUS_DOWN)
            Entry.LAST -> page.requestFocus(View.FOCUS_UP)
        }
        if (entry == Entry.LAST) page.evaluateJavascript(FOCUS_LAST, null) else if (page.isInTouchMode) page.evaluateJavascript(FOCUS_FIRST, null)
    }

    fun blurPage() {
        pendingFocus = null
        clearFocus()
    }

    override fun clearFocus() {
        if (isShown) wantsFocus = false
        super.clearFocus()
        // Android 7.1 settles whom its keyboard serves in a later message. A page that leaves the window before that
        // takes the keyboard with it: the app's own view has the focus then, and no field of it gets a letter. To ask
        // is to settle it now.
        context.getSystemService(InputMethodManager::class.java)?.isActive()
    }

    override fun requestChildFocus(child: View?, focused: View?) {
        wantsFocus = true
        super.requestChildFocus(child, focused)
    }

    override fun focusSearch(focused: View?, direction: Int): View? {
        val towards = when (direction) {
            View.FOCUS_FORWARD -> FORWARD
            View.FOCUS_BACKWARD -> BACKWARD
            View.FOCUS_UP -> UP
            View.FOCUS_DOWN -> DOWN
            View.FOCUS_LEFT -> LEFT
            View.FOCUS_RIGHT -> RIGHT
            else -> return super.focusSearch(focused, direction)
        }
        if (!keepFocus) focusLeft(towards)
        // Focus stays here until Flutter moves it.
        return focused
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_DPAD_CENTER || event.keyCode == KeyEvent.KEYCODE_BUTTON_A) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) press(event)
            return true
        }
        if (super.dispatchKeyEvent(event)) return true
        if (event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_TAB) {
            if (!keepFocus) focusLeft(if (event.isShiftPressed) BACKWARD else FORWARD)
            return true
        }
        return false
    }

    /** A remote's OK: Space on a toggle (a challenge's checkbox), Enter elsewhere. Only the person's own key changes. */
    private fun press(ok: KeyEvent) {
        val page = page ?: return
        page.evaluateJavascript(TOGGLES) { toggles ->
            val key = if (toggles == "true") KeyEvent.KEYCODE_SPACE else ok.keyCode
            val time = SystemClock.uptimeMillis()
            page.dispatchKeyEvent(KeyEvent(time, time, KeyEvent.ACTION_DOWN, key, 0))
            page.dispatchKeyEvent(KeyEvent(time, time, KeyEvent.ACTION_UP, key, 0))
        }
    }

    /**
     * Tab leaving makes WebView search twice in a row: one exit is reported, the more specific winning. [wantsFocus]
     * stays as it is: nothing may lie that way, and when Flutter does move its focus it calls [clearFocus].
     */
    fun focusLeft(direction: String) {
        val first = exiting == null
        if (first || direction == FORWARD || direction == BACKWARD) exiting = direction
        if (!first) return
        post {
            val towards = exiting ?: return@post
            exiting = null
            exit(towards)
        }
    }

    companion object {
        /** [ground] goes by then, whatever the page has to show. */
        private const val LONGEST_COVER_MS = 3000L
        private const val LOOK_MS = 50L

        const val FORWARD = "forward"
        const val BACKWARD = "backward"
        const val UP = "up"
        const val DOWN = "down"
        const val LEFT = "left"
        const val RIGHT = "right"

        private const val FOCUSABLE = "a[href],button,input,select,textarea,[tabindex]:not([tabindex=\\\"-1\\\"])"
        private const val FOCUS_FIRST = "(function(){var a=document.activeElement;if(a&&a!==document.body)return;" +
            "var e=document.querySelector('$FOCUSABLE');if(e)e.focus();})()"
        private const val HAS_FOCUSED = "(function(){var a=document.activeElement;" +
            "return !!a&&a!==document.body&&a!==document.documentElement;})()"
        private const val FOCUS_LAST = "(function(){var e=document.querySelectorAll('$FOCUSABLE');" +
            "if(e.length)e[e.length-1].focus();})()"
        private const val TOGGLES = "(function(){var a=document.activeElement;" +
            "if(!a||a===document.body||a===document.documentElement||a.isContentEditable)return false;" +
            "var t=a.tagName;if(t==='A'||t==='TEXTAREA'||t==='SELECT')return false;" +
            "if(t==='INPUT')return /^(checkbox|radio|button|submit|reset|image)$/i.test(a.type);" +
            "return true;})()"
    }
}
