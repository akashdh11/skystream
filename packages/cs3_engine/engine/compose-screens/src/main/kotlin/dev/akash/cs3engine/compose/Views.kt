package dev.akash.cs3engine.compose

import android.content.Context
import android.graphics.Typeface
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.CheckBox
import android.widget.CompoundButton
import android.widget.EditText
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.SeekBar
import android.widget.TextView
import androidx.appcompat.widget.SwitchCompat
import androidx.compose.foundation.text.KeyboardActionScope
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation

/**
 * Makes a page's [Piece]s into the engine's own views, which it reads and presses as any other screen's. A view
 * is made once for its node and only what changed is set. What the person does goes back through [Person].
 */
internal class PageViews(private val context: Context, private val person: Person) {
    /** Hears what the person does: it runs the page's own code, then looks whether the page took it. */
    interface Person {
        fun did(action: () -> Unit)

        /** The page draws what it still has to. */
        fun catchUp()

        fun focus(node: Node)
    }

    /** The page itself writes its values: a slider can't tell, when a press has opened the page. */
    private var writing = false

    fun show(pieces: List<Piece>, into: LinearLayout) {
        writing = true
        try {
            fill(into, pieces)
        } finally {
            writing = false
        }
    }

    private fun view(piece: Piece): View = when (piece) {
        is Piece.Text -> text(piece)
        is Piece.Button -> button(piece)
        is Piece.Image -> own(piece.node) { ImageView(context) }.also { it.describe(piece.name) }
        is Piece.Check -> check(piece)
        is Piece.Slider -> slider(piece)
        is Piece.Input -> input(piece)
        is Piece.Own -> piece.part.view
        is Piece.Group -> group(piece)
    }

    /** [node]'s own view, a new one when it was of another kind. */
    private inline fun <reified T : View> own(node: Node, make: () -> T): T =
        node.view?.takeIf { it.javaClass == T::class.java } as T? ?: make().also { node.view = it }

    private fun fill(group: LinearLayout, pieces: List<Piece>) {
        val views = pieces.map { piece -> view(piece).also { it.weigh(piece.share ?: 0f) } }
        if (group.childCount == views.size && views.indices.all { group.getChildAt(it) === views[it] }) return
        group.removeAllViews()
        for (view in views) {
            (view.parent as? ViewGroup)?.removeView(view)
            group.addView(view)
        }
    }

    private fun View.weigh(weight: Float) {
        if (((layoutParams as? LinearLayout.LayoutParams)?.weight ?: 0f) == weight) return
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, weight)
    }

    private fun View.describe(name: String?) {
        if (contentDescription?.toString() != name) contentDescription = name
    }

    private fun View.enable(on: Boolean) {
        if (isEnabled != on) isEnabled = on
    }

    private fun TextView.write(words: String) {
        if (text.toString() != words) text = words
    }

    /** [onPress] is what a press does from now on, or nothing while it isn't [on]. */
    private fun View.pressable(node: Node, on: Boolean, onPress: (() -> Unit)?) {
        enable(on)
        node.pressed = onPress.takeIf { on }
        if (!hasOnClickListeners()) setOnClickListener { person.did { node.pressed?.invoke() } }
    }

    private fun group(piece: Piece.Group): View {
        val node = piece.node
        val group = if (piece.tile) node.tile ?: LinearLayout(context).also { node.tile = it } else node.group ?: LinearLayout(context).also { node.group = it }
        val orientation = if (piece.row) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
        if (group.orientation != orientation) group.orientation = orientation
        val tap = piece.tap
        if (tap != null) {
            group.pressable(node, tap.enabled, tap.onClick)
            group.describe(tap.label)
        } else {
            if (group.hasOnClickListeners()) group.setOnClickListener(null)
            group.enable(true)
        }
        fill(group, piece.pieces)
        return group
    }

    private fun text(piece: Piece.Text): View = own(piece.node) { TextView(context) }.also { view ->
        view.write(piece.text)
        val size = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, if (piece.heading) HEADING_SP else BODY_SP, view.resources.displayMetrics)
        if (view.textSize != size) {
            view.setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
            view.setTypeface(null, if (piece.heading) Typeface.BOLD else Typeface.NORMAL)
        }
    }

    private fun button(piece: Piece.Button): View {
        val words = piece.words
        val view: View = if (words != null) own(piece.node) { Button(context) }.also { it.write(words) } else own(piece.node) { ImageButton(context) }.also { it.describe(piece.name) }
        view.pressable(piece.node, piece.enabled, piece.onClick)
        return view
    }

    private fun check(piece: Piece.Check): View {
        val toggle = piece.toggle
        val view: CompoundButton = when (toggle.kind) {
            Toggle.Kind.Switch -> own(piece.node) { SwitchCompat(context) }
            Toggle.Kind.Checkbox -> own(piece.node) { CheckBox(context) }
            Toggle.Kind.Radio -> own(piece.node) { RadioButton(context) }
        }
        // The person's press turned the view already: it's as the page says again, whether the page took it or not.
        if (view.isChecked != toggle.checked) view.isChecked = toggle.checked
        view.pressable(piece.node, toggle.enabled && piece.onClick != null, piece.onClick)
        return view
    }

    private fun slider(piece: Piece.Slider): View = own(piece.node) { bar(piece.node) }.also { view ->
        val slide = piece.slide
        val scale = Scale(slide)
        if (view.max != scale.max) view.max = scale.max
        val position = scale.position(slide.value)
        if (view.progress != position) view.progress = position
        view.enable(slide.enabled)
        view.describe(piece.name)
    }

    private fun bar(node: Node) = SeekBar(context).also { view ->
        view.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(seekBar: SeekBar, progress: Int, fromUser: Boolean) {
                val slide = node.part as? Slide ?: return
                if (fromUser && !writing) person.did { slide.onChange(Scale(slide).chosen(progress)) }
            }

            override fun onStartTrackingTouch(seekBar: SeekBar) {}

            override fun onStopTrackingTouch(seekBar: SeekBar) {
                if (writing) return
                // What it does at the end may have the value in it, which has only just changed.
                person.catchUp()
                (node.part as? Slide)?.onFinished?.let { person.did(it) }
            }
        })
    }

    private fun input(piece: Piece.Input): View = own(piece.node) { edit(piece.node) }.also { view ->
        val field = piece.field
        val type = inputType(field)
        if (view.inputType != type) view.inputType = type
        val action = when (field.options.imeAction) {
            ImeAction.Go -> EditorInfo.IME_ACTION_GO
            ImeAction.Next -> EditorInfo.IME_ACTION_NEXT
            ImeAction.Previous -> EditorInfo.IME_ACTION_PREVIOUS
            ImeAction.Search -> EditorInfo.IME_ACTION_SEARCH
            ImeAction.Send -> EditorInfo.IME_ACTION_SEND
            else -> EditorInfo.IME_ACTION_DONE
        }
        if (view.imeOptions != action) view.imeOptions = action
        if (view.hint?.toString() != piece.hint) view.hint = piece.hint
        view.write(field.value)
        view.enable(field.enabled)
    }

    private fun edit(node: Node) = EditText(context).also { view ->
        view.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence, start: Int, count: Int, after: Int) {}

            override fun onTextChanged(s: CharSequence, start: Int, before: Int, count: Int) {}

            override fun afterTextChanged(s: Editable) {
                val field = node.part as? Field ?: return
                val text = s.toString()
                // The page's own words, written by [input].
                if (text == field.value) return
                person.did {
                    person.focus(node)
                    field.onChange(text)
                }
            }
        })
        view.setOnEditorActionListener { _, _, _ ->
            val field = node.part as? Field
            val done = field?.actions?.of(field.options.imeAction)
            if (done != null) person.did { NoDefault.done() }
            done != null
        }
    }

    /** There's no keyboard here to do anything of its own. */
    private object NoDefault : KeyboardActionScope {
        override fun defaultKeyboardAction(imeAction: ImeAction) {}
    }

    private fun inputType(field: Field): Int {
        val keyboard = field.options.keyboardType
        // Either says that the words are secret: a page with a button that shows them only takes the dots away.
        if (keyboard == KeyboardType.NumberPassword) return InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD
        if (field.shownAs is PasswordVisualTransformation) return InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
        if (keyboard == KeyboardType.Password) return InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
        return when (keyboard) {
            KeyboardType.Number, KeyboardType.Decimal, KeyboardType.Phone -> InputType.TYPE_CLASS_NUMBER
            KeyboardType.Email -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS
            KeyboardType.Uri -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            else -> if (field.oneLine) InputType.TYPE_CLASS_TEXT else InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
        }
    }

    private companion object {
        const val HEADING_SP = 18f
        const val BODY_SP = 14f
    }
}
