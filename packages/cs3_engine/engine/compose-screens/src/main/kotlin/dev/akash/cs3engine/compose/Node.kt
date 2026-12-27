package dev.akash.cs3engine.compose

import android.view.View
import android.widget.LinearLayout
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.AbstractApplier
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ComposeNode
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusState
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.node.ComposeUiNode
import androidx.compose.ui.text.input.VisualTransformation

/** The kinds of layout a page is made of. Row, Column and Box are inlined in the page, which hands their node one of these. */
internal enum class Layout : MeasurePolicy { Row, Column, Box }

/** What a node is, beside a layout. */
internal sealed interface Part

/** A text: its size in sp when the page gives one, and its weight. */
internal data class Words(val text: String, val sp: Float?, val weight: Int) : Part

/** An icon or a picture: only what it's called. */
internal data class Picture(val description: String?) : Part

/** A button, with its content as children. */
internal data class Press(val enabled: Boolean, val onClick: () -> Unit) : Part

/** A switch, a checkbox or a radio button. With no [onChange] of its own, the layout around it that takes a tap is what it does. */
internal data class Toggle(val kind: Kind, val checked: Boolean, val enabled: Boolean, val onChange: ((Boolean) -> Unit)?) : Part {
    enum class Kind { Switch, Checkbox, Radio }
}

internal data class Slide(
    val value: Float,
    val start: Float,
    val end: Float,
    val steps: Int,
    val enabled: Boolean,
    val onChange: (Float) -> Unit,
    val onFinished: (() -> Unit)?,
) : Part

/** A text field, with the parts around it as children. */
internal data class Field(
    val value: String,
    val enabled: Boolean,
    val onChange: (String) -> Unit,
    val shownAs: VisualTransformation,
    val options: KeyboardOptions,
    val actions: KeyboardActions,
    val oneLine: Boolean,
    val interactions: MutableInteractionSource?,
) : Part {
    enum class Part { Label, Placeholder, Beside, Supporting }
}

/** One of a field's parts, with its content as children. */
internal data class FieldSlot(val part: Field.Part) : Part

/** One of the older kind of views. */
internal data class OwnView(val view: View) : Part

/** A dialog over the page, with its content as children: a window of its own. */
internal data class Alert(val onDismiss: () -> Unit, val backCloses: Boolean, val outsideCloses: Boolean) : Part {
    val closes get() = backCloses || outsideCloses
}

/** `Modifier.clickable`. */
internal class Tap(val enabled: Boolean, val label: String?, val onClick: () -> Unit) : Modifier.Element

/** How wide a page wants a thing, as far as it says what it is: over all of its line, a share of it, or a fixed size. */
internal sealed class Width : Modifier.Element {
    object Full : Width()
    object Fixed : Width()
    class Share(val weight: Float) : Width()
}

/** `Modifier.onFocusChanged`. */
internal class FocusHeard(val heard: (FocusState) -> Unit) : Modifier.Element

internal class Focus(override val isFocused: Boolean, override val hasFocus: Boolean) : FocusState {
    override val isCaptured: Boolean get() = false

    companion object {
        val None = Focus(isFocused = false, hasFocus = false)
        val Here = Focus(isFocused = true, hasFocus = true)
        val Inside = Focus(isFocused = false, hasFocus = true)
    }
}

/** One thing of a page as Compose keeps it. Its views are made once and kept: the app knows a view by its number. */
internal class Node : ComposeUiNode {
    var part: Part? = null
    var parent: Node? = null
    val children = ArrayList<Node>()
    var layout: Layout = Layout.Column
        private set
    override var measurePolicy: MeasurePolicy
        get() = layout
        set(value) {
            layout = value as? Layout ?: Layout.Column
        }

    var tap: Tap? = null
        private set
    var width: Width? = null
        private set
    var focusHeard: List<FocusHeard> = emptyList()
        private set
    override var modifier: Modifier = Modifier
        set(value) {
            field = value
            tap = null
            width = null
            focusHeard = emptyList()
            value.foldIn(Unit) { _, element ->
                when (element) {
                    is Tap -> if (tap == null) tap = element
                    is Width -> if (width !is Width.Share && (width == null || element !is Width.Fixed)) width = element
                    is FocusHeard -> focusHeard = focusHeard + element
                }
            }
        }

    /** A dialog's: what takes Back inside it. */
    var backSteps: BackSteps? = null

    /** Whether [focusHeard] have been told how things stand once, as Compose tells them. */
    var focusTold = false

    /** What a press on its view does now. */
    var pressed: (() -> Unit)? = null

    /** Its own view, the group its content stands in, and the group of its words when they take the tap alone. */
    var view: View? = null
    var group: LinearLayout? = null
    var tile: LinearLayout? = null
}

/** Compose's changes to the tree; [changed] once after each batch of them. */
internal class NodeApplier(root: Node, private val changed: () -> Unit) : AbstractApplier<Node>(root) {
    override fun insertTopDown(index: Int, instance: Node) {}

    override fun insertBottomUp(index: Int, instance: Node) {
        instance.parent = current
        current.children.add(index, instance)
    }

    override fun remove(index: Int, count: Int) {
        repeat(count) { current.children.removeAt(index).parent = null }
    }

    override fun move(from: Int, to: Int, count: Int) = current.children.move(from, to, count)

    override fun onClear() = root.children.clear()
    override fun onEndChanges() = changed()
}

@Composable
internal fun Leaf(part: Part, modifier: Modifier) = ComposeNode<Node, NodeApplier>(
    factory = { Node() },
    update = {
        set(part) { this.part = it }
        set(modifier) { this.modifier = it }
    },
)

@Composable
internal fun PartNode(part: Part?, modifier: Modifier, content: @Composable () -> Unit) = ComposeNode<Node, NodeApplier>(
    factory = { Node() },
    update = {
        set(part) { this.part = it }
        set(modifier) { this.modifier = it }
    },
    content = content,
)

@Composable
internal fun LayoutNode(layout: Layout, modifier: Modifier, content: @Composable () -> Unit) = ComposeNode<Node, NodeApplier>(
    factory = { Node() },
    update = {
        set(layout) { this.measurePolicy = it }
        set(modifier) { this.modifier = it }
    },
    content = content,
)

@Composable
internal fun PressNode(press: Press, modifier: Modifier, content: @Composable () -> Unit) = PartNode(press, modifier, content)

@Composable
internal fun FieldNode(field: Field, modifier: Modifier, content: @Composable () -> Unit) = PartNode(field, modifier, content)

@Composable
internal fun FieldPart(part: Field.Part, content: (@Composable () -> Unit)?) {
    if (content != null) PartNode(FieldSlot(part), Modifier, content)
}

/** A dialog's content has Back steps of its own: they come before the page's. */
@Composable
internal fun AlertNode(alert: Alert, content: @Composable () -> Unit) {
    val steps = remember { BackSteps() }
    ComposeNode<Node, NodeApplier>(
        factory = { Node() },
        update = {
            set(alert) { this.part = it }
            set(steps) { this.backSteps = it }
        },
        content = { CompositionLocalProvider(LocalBackSteps provides steps, content = content) },
    )
}
