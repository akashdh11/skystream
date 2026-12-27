package dev.akash.cs3engine.android.ui

import android.annotation.SuppressLint
import android.content.Context
import android.view.View
import android.widget.CheckBox
import android.widget.EditText
import android.widget.RadioButton
import android.widget.SeekBar
import android.widget.Switch
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.text.AnnotatedString

/*
 * The widgets of a ComposeMirror that a person changes. A press goes to Compose's control of that number and changes nothing
 * here: the next reading shows what came of it. Android's constructors call some of these before the mirror is known.
 */

@SuppressLint("ViewConstructor", "AppCompatCustomView")
internal class MirrorField(context: Context, private val mirror: ComposeMirror?, private val node: Int) : EditText(context) {
    private var isShowing = false

    /** Shows what Compose says, which is no edit. */
    fun shows(change: MirrorField.() -> Unit) {
        isShowing = true
        change()
        isShowing = false
    }

    override fun setText(text: CharSequence?, type: BufferType?) {
        super.setText(text, type)
        if (isShowing) return
        val words = AnnotatedString(text?.toString().orEmpty())
        mirror?.act(node) { it.getOrNull(SemanticsActions.SetText)?.action?.invoke(words) }
    }

    override fun onEditorAction(actionCode: Int) {
        mirror?.act(node) { it.getOrNull(SemanticsActions.OnImeAction)?.action?.invoke() }
    }
}

@SuppressLint("ViewConstructor", "UseSwitchCompatOrMaterialCode")
internal class MirrorSwitch(context: Context, private val mirror: ComposeMirror, private val node: Int) : Switch(context) {
    override fun performClick(): Boolean {
        mirror.click(node)
        return true
    }
}

@SuppressLint("ViewConstructor", "AppCompatCustomView")
internal class MirrorCheckBox(context: Context, private val mirror: ComposeMirror, private val node: Int) : CheckBox(context) {
    override fun performClick(): Boolean {
        mirror.click(node)
        return true
    }
}

@SuppressLint("ViewConstructor", "AppCompatCustomView")
internal class MirrorRadioButton(context: Context, private val mirror: ComposeMirror, private val node: Int) : RadioButton(context) {
    override fun performClick(): Boolean {
        mirror.click(node)
        return true
    }
}

@SuppressLint("ViewConstructor", "AppCompatCustomView")
internal class MirrorSlider(context: Context, private val mirror: ComposeMirror?, private val node: Int) : SeekBar(context) {
    var scale = BarScale(from = 0f, size = 1f, max = 100, isExact = false, tick = 0f)
    private var isShowing = false

    /** Shows what Compose says, which is no move. */
    fun shows(change: MirrorSlider.() -> Unit) {
        isShowing = true
        change()
        isShowing = false
    }

    override fun setProgress(progress: Int) {
        val mirror = mirror
        if (mirror == null || isShowing) return super.setProgress(progress)
        val value = scale.valueOf(progress, before = this.progress)
        super.setProgress(scale.stepOf(value))
        mirror.act(node) { it.getOrNull(SemanticsActions.SetProgress)?.action?.invoke(value) }
    }
}

/** Where an ordinary view stands among what Compose draws: [holder] is what it lies in. */
@SuppressLint("ViewConstructor")
internal class MirrorPlace(context: Context) : View(context) {
    var holder: View? = null
}
