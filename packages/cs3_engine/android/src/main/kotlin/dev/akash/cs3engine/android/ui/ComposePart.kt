package dev.akash.cs3engine.android.ui

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsConfiguration
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.toSize

/** So far two places on the screen may overlap by rounding, in pixels. */
internal const val ROUNDING = 2f

/** The marks that a field shows in place of a secret's letters. */
private const val MASKS = "•●∙*∗⬤◦○"

/** What an extension may draw in front of the words of whatever has the focus. */
private val FOCUS_MARKS = setOf("✓", "✔", "•", "●", "›", "→", "❯", "»", "▸", "▶")

private val FIGURES = Regex("\\d+")

/**
 * One node of what Compose tells screen readers, and what lies in it, as it was when the screen was read. What is hidden from
 * them isn't there. [place] is the holder of an ordinary view that stands here.
 */
internal class Part(val node: SemanticsNode, val children: List<Part>, val place: Any?) {
    private var parent: Part? = null

    init {
        for (child in children) child.parent = this
    }

    val id get() = node.id
    val config: SemanticsConfiguration = node.config

    /** Where it stands, in sight or not: what is scrolled out has its place as well. */
    val bounds = Rect(node.positionInRoot, node.size.toSize())

    val isPressed = SemanticsActions.OnClick in config
    val isToggle = SemanticsProperties.ToggleableState in config || isPressed && SemanticsProperties.Selected in config
    val isField = SemanticsProperties.EditableText in config
    private val isSlider = SemanticsActions.SetProgress in config
    val isControl = isPressed || isField || isToggle || isSlider
    val isDisabled = SemanticsProperties.Disabled in config
    val role: Role? = config.getOrNull(SemanticsProperties.Role)
    val ownDescription = config.getOrNull(SemanticsProperties.ContentDescription)?.firstOrNull()

    /** What is written here, but not in what lies in it. */
    val ownWords = config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }.filter(String::isNotBlank)

    /** What lies in it, in reading order. */
    val ordered: List<Part> by lazy(LazyThreadSafetyMode.NONE) { inOrder(children) }

    /** All words in it, in reading order. */
    val words: List<String> by lazy(LazyThreadSafetyMode.NONE) { ownWords + ordered.flatMap { it.words } }

    /** The same without those of the controls in it. */
    val wordsAlone: List<String> by lazy(LazyThreadSafetyMode.NONE) {
        ownWords + ordered.filterNot { it.isControl }.flatMap { it.wordsAlone }
    }

    /** What an icon in it is called. */
    val description: String? by lazy(LazyThreadSafetyMode.NONE) {
        ownDescription ?: children.firstNotNullOfOrNull { it.description }
    }

    /** The controls in it, but not those that lie in another one. */
    val controls: List<Part> by lazy(LazyThreadSafetyMode.NONE) {
        ordered.flatMap { if (it.isControl) listOf(it) else it.controls }
    }

    /** What is written in it from top to bottom, but for the words of its controls. */
    val texts: List<Part> by lazy(LazyThreadSafetyMode.NONE) {
        fun inside(part: Part): List<Part> = part.children.flatMap {
            if (it.isControl) emptyList() else if (it.ownWords.isNotEmpty()) listOf(it) else inside(it)
        }
        inside(this).sortedBy { it.bounds.top } // A field's label first, wherever that stands.
    }

    /** What a field holds, and what it draws, which for a secret is something else. */
    val value: String get() = (config.getOrNull(SemanticsProperties.InputText) ?: config[SemanticsProperties.EditableText]).text
    val drawnValue: String get() = config[SemanticsProperties.EditableText].text

    /** Whether the field hides its letters, by Compose's own way or by one of the extension's. */
    val isSecret: Boolean
        get() = SemanticsProperties.Password in config || drawnValue.count { it in MASKS } > value.count { it in MASKS }

    /**
     * Whether its extension made it pressable. A field has a press of its own, which takes the focus and does nothing more.
     */
    val isMadePressable: Boolean
        get() = node.layoutInfo.getModifierInfo().any { "Clickable" in it.modifier.javaClass.simpleName }

    fun all(): Sequence<Part> = sequence {
        yield(this@Part)
        for (child in children) yieldAll(child.all())
    }

    // Which control a press was meant for.

    /** The words on a button have its name too, and are no control. */
    private val kind = listOf(isControl, isField, isToggle, isSlider)

    /** What it is called. A field's value and a switch's state are no part of that. */
    private val name: List<String> by lazy(LazyThreadSafetyMode.NONE) {
        (if (isField) texts.flatMap { it.ownWords } else words) + listOfNotNull(description)
    }

    /** The words that tell it from others of its name, the nearest there are: a "Remove" is known by what it removes. */
    private val company: List<String> by lazy(LazyThreadSafetyMode.NONE) {
        generateSequence(this) { it.parent }.map { it.wordsNear() }.firstOrNull { it.isNotEmpty() }.orEmpty()
    }

    /** What is written on its line, or if nothing is, right before it, back to another control. */
    private fun wordsNear(): List<String> {
        val around = parent?.ordered ?: return emptyList()
        return around.filter { it !== this && !it.isControl && it.bounds.sharesLine(bounds) }.flatMap { it.words }.ifEmpty {
            around.takeWhile { it !== this }.takeLastWhile { !it.isControl && it.controls.isEmpty() }.flatMap { it.words }
        }
    }

    /**
     * This control in [now], the screen as it is by now. Compose hands on a row's place to the next row when one goes, or to
     * those of another page, so its number alone may be another's. Null when there is no telling.
     */
    fun aimedAt(now: Part): Part? {
        val all = now.all().filter { it.kind == kind }.toList()
        val same = all.filter { it.name == name && it.company == company }
        val moved = same.find { it.id == id } ?: same.singleOrNull()?.takeIf { company.isNotEmpty() }
        return moved ?: all.find { it.id == id }?.takeIf { it.isStill(this, all) }
    }

    /** Whether this is what [before] was, by the same number, though a word of it or beside it is another by now. [all] are of its kind. */
    private fun isStill(before: Part, all: List<Part>): Boolean {
        // What is moved or typed changes what is written beside it, and nothing is lost by one time more.
        if (isField || isSlider) return true
        // A "Cancel (12/80)" counts on.
        val called = before.name.counted()
        if (name.counted() != called) return false
        fun List<Part>.isOnly() = count { it.name.counted() == called } == 1
        if (all.isOnly() && before.root().all().filter { it.kind == kind }.toList().isOnly()) return true
        val title = before.company.firstOrNull { words -> words.any(Char::isLetter) }
        return title != null && title in company
    }

    private fun List<String>.counted() = map { it.replace(FIGURES, "0") }

    private fun root(): Part = parent?.root() ?: this

    companion object {
        /** [node] and all that lies in it. [places] knows the ordinary views that stand in the screen. Null when it's hidden. */
        fun of(node: SemanticsNode, places: Map<*, *>): Part? {
            // The second is what older Compose says for the first.
            @Suppress("DEPRECATION")
            val isHidden = SemanticsProperties.HideFromAccessibility in node.config ||
                SemanticsProperties.InvisibleToUser in node.config
            if (isHidden) return null
            val parts = node.children.mapNotNull { of(it, places) }
            return Part(node, if (hasFocus(node)) withoutFocusMark(parts) else parts, places[node.layoutInfo])
        }

        private fun hasFocus(node: SemanticsNode) =
            node.config.getOrNull(SemanticsProperties.Focused) == true && SemanticsActions.OnClick in node.config

        /**
         * On a TV something in the screen always has the focus, and nobody sees that screen. The sheet shows where its own is, and
         * a "✓ No" would look like an answer that is given already.
         */
        private fun withoutFocusMark(parts: List<Part>): List<Part> {
            fun isMark(part: Part) = !part.isControl && part.children.isEmpty() &&
                part.ownWords.singleOrNull()?.let { it.trim() in FOCUS_MARKS } == true
            val rest = parts.filterNot(::isMark)
            return if (rest.any { it.words.isNotEmpty() }) rest else parts
        }
    }
}

internal fun Rect.sharesLine(other: Rect) = top < other.bottom - ROUNDING && other.top < bottom - ROUNDING

/**
 * [all] as a person reads them. Compose hands them out as it placed them: a dialog's second button first, a new line last. A
 * thing comes behind what stands over it, and behind what stands before it on its line; for all else its order holds, so that
 * a column beside a switch stays together.
 */
private fun inOrder(all: List<Part>): List<Part> {
    if (all.size < 2) return all
    fun Part.isBefore(other: Part): Boolean {
        val here = bounds
        val there = other.bounds
        val sharesColumn = here.left < there.right - ROUNDING && there.left < here.right - ROUNDING
        if (here.sharesLine(there) == sharesColumn) return false
        if (sharesColumn) return here.top < there.top
        val isRtl = node.layoutInfo.layoutDirection == LayoutDirection.Rtl
        return (here.left < there.left) != isRtl
    }
    val left = ArrayList(all)
    return List(all.size) {
        left.removeAt(left.indices.firstOrNull { at -> left.none { it.isBefore(left[at]) } } ?: 0)
    }
}
