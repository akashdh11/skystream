package dev.akash.cs3engine.ui

import android.graphics.Typeface
import android.text.InputType
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import android.widget.AbsListView
import android.widget.AdapterView
import android.widget.Button
import android.widget.CompoundButton
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.RadioButton
import android.widget.SeekBar
import android.widget.Space
import android.widget.Spinner
import android.widget.Switch
import android.widget.TextView
import androidx.appcompat.widget.SwitchCompat
import androidx.recyclerview.widget.RecyclerView

/**
 * An extension's window as the tree SkyStream's sheet draws (the spec's "The protocol"): meaning only
 * (text, controls, structure), never sizes or colours. Every platform reads its views with it: Android
 * the real ones, the JVM its stand-ins. Main thread only. [references] gives the extension's own words for
 * one of its resource ids: Android leaves a layout's reference to them as "@id" when the app's theme can't
 * resolve it (an icon button's words), which the sheet would otherwise show. [drawn] gives plain views for one that
 * draws everything itself, as Compose's does, with the views that stand in it, and null for any other.
 */
class UiTree(
    val ids: NodeIds,
    private val drawn: (View) -> View? = { null },
    private val references: (Int) -> CharSequence? = { null },
) {
    /** The window of each node that was a window's root ([windowOf]). */
    private val roots = HashMap<Int, String>()

    /**
     * One window: its [id] and [kind] as the host names them, and its [root]'s tree. [fullScreen]: it asks for the whole
     * screen; [keepScreenOn]: that the screen stays on; [orientation]: what its extension asked of the activity while it
     * shows, as Android's `SCREEN_ORIENTATION_*` (Phase 7c's §1 and §5); [takesBack]: Back is its page's own now, which
     * goes back a step by it, and doesn't close it; [steps] counts those. Each key only when it says something.
     */
    fun window(
        id: String,
        kind: String,
        title: String?,
        cancelable: Boolean,
        root: View,
        hidden: Boolean?,
        fullScreen: Boolean = false,
        keepScreenOn: Boolean = false,
        orientation: Int? = null,
        takesBack: Boolean = false,
        steps: StepsBack? = null,
    ): Map<String, Any?> {
        val window = linkedMapOf<String, Any?>("id" to id, "kind" to kind, "cancelable" to cancelable)
        if (title != null) window["title"] = title
        if (hidden != null) window["hidden"] = hidden
        if (fullScreen) window["fullScreen"] = true
        if (keepScreenOn) window["keepScreenOn"] = true
        if (orientation != null) window["orientation"] = orientation
        if (takesBack) window["takesBack"] = true
        val shown = rootOf(root)
        roots[shown["id"] as Int] = id
        steps?.shows(shown)
        steps?.count?.takeIf { it > 0 }?.let { window["stepsBack"] = it }
        window["root"] = shown
        return window
    }

    /** A window's [root] as a node: an empty column when there is nothing to show. */
    fun rootOf(root: View): Map<String, Any?> =
        node(root) ?: linkedMapOf("id" to ids.of(root), "kind" to "column", "children" to emptyList<Any>())

    /** The window that [node] was the root of when the app read it, also if its page has put another view there since. */
    fun windowOf(node: Int): String? = roots[node]

    /** [view]'s node: null when it's hidden, a bare view or space, or a container with nothing to show. */
    fun node(view: View): Map<String, Any?>? {
        if (view.visibility != View.VISIBLE) return null
        drawn(view)?.let { return node(it) }
        val kind = kind(view)
        if (kind == "other" && (view.javaClass == View::class.java || view is Space)) return null
        drawnSwitch(view)?.let { on -> return switch(view, on) }
        if (view is ViewGroup && kind in CONTAINERS) return container(view, kind)
        return leaf(view, kind)
    }

    /** [root]'s words in reading order, its texts' and labels': what a kept window is told by, the first its title. */
    fun wordsOf(root: View): List<String> {
        val words = mutableListOf<String>()
        fun walk(node: Map<String, Any?>) {
            (node["text"] as? String)?.takeIf { it.isNotBlank() }?.let(words::add)
            (node["label"] as? String)?.takeIf { it.isNotBlank() }?.let(words::add)
            @Suppress("UNCHECKED_CAST")
            (node["children"] as? List<Map<String, Any?>>)?.forEach(::walk)
        }
        node(root)?.let(::walk)
        return words
    }

    private fun container(group: ViewGroup, kind: String): Map<String, Any?>? {
        val children = childrenOf(group).mapNotNull(::node)
        val tappable = group.hasOnClickListeners()
        if (kind != "list") {
            if (children.isEmpty() && !tappable) return null
            // A wrapper (a dialog's frames, a lone card): one child and no tap of its own gives way to it.
            if (children.size == 1 && !tappable) return children[0]
        }
        val node = linkedMapOf<String, Any?>("id" to ids.of(group), "kind" to kind)
        if (tappable) node["tappable"] = true
        if (!group.isEnabled) node["enabled"] = false
        words(group.contentDescription)?.takeIf { it.isNotBlank() }?.let { node["label"] = it }
        if (kind == "list") node["items"] = itemCount(group)
        weight(group)?.let { node["weight"] = it }
        node["children"] = children
        return node
    }

    /** [view], a switch its extension draws itself ([drawnSwitch]), as any other. */
    private fun switch(view: View, on: Boolean): Map<String, Any?> {
        val node = linkedMapOf<String, Any?>("id" to ids.of(view), "kind" to "switch", "tappable" to true, "checked" to on)
        if (!view.isEnabled) node["enabled"] = false
        words(view.contentDescription)?.takeIf { it.isNotBlank() }?.let { node["label"] = it }
        weight(view)?.let { node["weight"] = it }
        return node
    }

    private fun leaf(view: View, kind: String): Map<String, Any?> {
        val node = linkedMapOf<String, Any?>("id" to ids.of(view), "kind" to kind)
        if (!view.isEnabled) node["enabled"] = false
        if (view.hasOnClickListeners() || view is CompoundButton || view is Button) node["tappable"] = true
        words(view.contentDescription)?.takeIf { it.isNotBlank() }?.let { node["label"] = it }
        when (view) {
            is TextView -> {
                node["text"] = words(view.text).orEmpty()
                when {
                    view is EditText -> {
                        words(view.hint)?.let { node["hint"] = it }
                        node["input"] = inputKind(view.inputType)
                    }
                    view is CompoundButton -> node["checked"] = view.isChecked
                    view !is Button && isHeading(view) -> node["heading"] = true
                }
            }
            is Spinner -> {
                val adapter = view.adapter
                node["options"] = (0 until minOf(adapter?.count ?: 0, MAX_OPTIONS)).map { adapter.getItem(it)?.toString().orEmpty() }
                node["selected"] = view.selectedItemPosition
            }
            is ProgressBar -> if (view is SeekBar || !view.isIndeterminate) {
                node["value"] = view.progress
                node["max"] = view.max
            }
        }
        weight(view)?.let { node["weight"] = it }
        return node
    }

    /** [text] as a string, with an extension's raw resource reference ("@2130968613") read as its words when it has them. */
    private fun words(text: CharSequence?): String? {
        val string = text?.toString() ?: return null
        val id = RAW_REFERENCE.matchEntire(string)?.groupValues?.get(1)?.toLongOrNull() ?: return string
        if (id !in EXTENSION_IDS) return string
        return runCatching { references(id.toInt()) }.getOrNull()?.toString() ?: string
    }

    companion object {
        private val CONTAINERS = setOf("column", "row", "list")
        private const val MAX_OPTIONS = 200
        private val RAW_REFERENCE = Regex("@(\\d+)")

        /** An extension's own resources: package 0x7f, as Android numbers an app's. */
        private val EXTENSION_IDS = 0x7F000000L..0x7FFFFFFFL

        /**
         * Whether [view] is a switch its extension draws itself, and if so whether it is on, else null (Streamlah's
         * two ways to tell, GPL-3.0, commit 24f3f89). It is tapped, and either a frame that holds nothing but a track
         * and a knob, bare views, on once the knob has moved along or the frame says it is selected or activated; or
         * one view of a class of the extension's own that says whether it is checked.
         */
        fun drawnSwitch(view: View): Boolean? {
            if (!view.hasOnClickListeners()) return null
            if (view is ViewGroup) {
                val parts = (0 until view.childCount).mapNotNull(view::getChildAt).filter { it.visibility == View.VISIBLE }
                if (parts.size !in 2..3 || parts.any { it.javaClass != View::class.java }) return null
                return view.isSelected || view.isActivated || parts.any { it.translationX > 0.5f }
            }
            if (kind(view) != "other") return null
            return CHECKED.firstNotNullOfOrNull { name ->
                runCatching { view.javaClass.getMethod(name) }.getOrNull()
                    ?.takeIf { it.returnType == Boolean::class.javaPrimitiveType }
                    ?.let { method -> runCatching { method.invoke(view) as Boolean }.getOrNull() }
            }
        }

        /** What a drawn switch's class may call its state. */
        private val CHECKED = listOf("isChecked", "getChecked")

        /** The node kind of [view]'s class. Order matters: a RadioButton is a CompoundButton is a Button is a TextView. */
        fun kind(view: View): String = when {
            view is WebView || view is PageStandIn -> "page"
            view is RadioButton -> "radio"
            view is Switch || view is SwitchCompat -> "switch"
            view is CompoundButton -> "checkbox"
            view is EditText -> "field"
            view is Button -> "button"
            view is TextView -> "text"
            view is ImageButton -> "iconButton"
            view is ImageView -> "image"
            view is Spinner -> "dropdown"
            view is SeekBar -> "slider"
            view is ProgressBar -> "progress"
            view is RecyclerView || view is AbsListView -> "list"
            view is LinearLayout && view.orientation == LinearLayout.HORIZONTAL -> "row"
            view is ViewGroup -> "column"
            else -> "other"
        }

        /**
         * A list's items in item order; a frame's from top to bottom, what it pins to its top first and to its bottom
         * last, wherever it was added (a header, a bar with Save); any other group's children as laid out.
         */
        private fun childrenOf(group: ViewGroup): List<View> {
            val children = (0 until group.childCount).mapNotNull { group.getChildAt(it) }
            return when (group) {
                is RecyclerView -> children.sortedBy { group.getChildAdapterPosition(it) }
                is FrameLayout -> children.sortedBy(::pinned)
                else -> children
            }
        }

        /** Where a frame pins [child]: before its others (its top), after them (its bottom), or neither. */
        private fun pinned(child: View): Int {
            val gravity = (child.layoutParams as? FrameLayout.LayoutParams)?.gravity ?: -1
            if (gravity == -1) return 0
            // Gravity's own numbers: its vertical mask, TOP and BOTTOM.
            return when (gravity and 0x70) {
                0x30 -> -1
                0x50 -> 1
                else -> 0
            }
        }

        private fun itemCount(list: ViewGroup): Int = when (list) {
            is RecyclerView -> list.adapter?.itemCount ?: 0
            is AdapterView<*> -> list.adapter?.count ?: 0
            else -> list.childCount
        }

        private fun isHeading(text: TextView): Boolean {
            val resources = text.resources
            val sp = text.textSize / (resources.displayMetrics.density * resources.configuration.fontScale)
            // Bold by weight (isBold), by style (textStyle="bold"; Robolectric keeps only this), or, for a
            // font without a bold face, by the paint.
            val typeface = text.typeface
            val bold = typeface != null && (typeface.isBold || typeface.style and Typeface.BOLD != 0)
            return sp >= 18f || bold || text.paint.isFakeBoldText
        }

        private fun inputKind(type: Int): String {
            val cls = type and InputType.TYPE_MASK_CLASS
            val variation = type and InputType.TYPE_MASK_VARIATION
            return when {
                cls == InputType.TYPE_CLASS_NUMBER && variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD -> "password"
                cls == InputType.TYPE_CLASS_NUMBER || cls == InputType.TYPE_CLASS_PHONE -> "number"
                cls == InputType.TYPE_CLASS_TEXT && variation in PASSWORDS -> "password"
                cls == InputType.TYPE_CLASS_TEXT && variation in EMAILS -> "email"
                cls == InputType.TYPE_CLASS_TEXT && variation == InputType.TYPE_TEXT_VARIATION_URI -> "url"
                type and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0 -> "multiline"
                else -> "text"
            }
        }

        private val PASSWORDS = setOf(
            InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
        )
        private val EMAILS = setOf(InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS, InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS)

        private fun weight(view: View): Float? = (view.layoutParams as? LinearLayout.LayoutParams)?.weight?.takeIf { it > 0f }
    }
}
