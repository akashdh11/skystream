package dev.akash.cs3engine.compose

import android.content.Context
import android.view.View
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.window.DialogProperties

/** [content] in a view, made as an extension makes one. */
fun viewOf(context: Context, content: @Composable () -> Unit): View = ComposeView(context).apply { setContent(content) }

/** Takes no press: its values stay as they are. */
@Composable
fun StubbornPage() {
    Column {
        Row(Modifier.fillMaxWidth()) {
            Text("Locked")
            Switch(false, {})
        }
        Slider(0.25f, {})
        OutlinedTextField("fixed", {}, label = { Text("Word") })
    }
}

/** Fails where it's told to: as it's drawn first, at a press, as it's drawn again, or in work of its own. */
@Composable
fun FailingPage(at: String) {
    if (at == "first") error("first")
    var again by remember { mutableStateOf(false) }
    var works by remember { mutableStateOf(false) }
    Column {
        Text("Here")
        Button({ if (at == "press") error("press") else if (at == "again") again = true else works = true }) { Text("Go") }
        if (again) error("again")
        if (works) LaunchedEffect(Unit) { error("work") }
    }
}

/** Says when it's drawn and when it goes. */
@Composable
fun LivingPage(heard: (String) -> Unit) {
    Text("Alive")
    DisposableEffect(Unit) {
        heard("came")
        onDispose { heard("went") }
    }
}

/** A dialog that its own buttons close alone, with a step of Back inside, over a page with one too. */
@Composable
fun AskingPage(heard: (String) -> Unit) {
    var isOpen by remember { mutableStateOf(false) }
    var details by remember { mutableStateOf(false) }
    BackHandler { heard("page") }
    Button({ isOpen = true }) { Text("Ask") }
    if (isOpen) {
        AlertDialog(
            onDismissRequest = { heard("dismissed") },
            confirmButton = { Button({ isOpen = false }) { Text("Done") } },
            text = {
                Column {
                    BackHandler(details) { details = false }
                    Text(if (details) "Details" else "Short")
                    Button({ details = true }) { Text("Details") }
                }
            },
            properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false),
        )
    }
}

/** A dialog that stays open until its screen ends. */
@Composable
fun OpenDialogPage(back: Boolean = true, outside: Boolean = true, heard: (String) -> Unit) {
    Text("Under it")
    AlertDialog({ heard("dismissed") }, confirmButton = {}, title = { Text("Over it") }, properties = DialogProperties(back, outside))
}

/** What a page does at the end of a change has the value in it that the page was last drawn with. */
@Composable
fun LateValuesPage(heard: (String) -> Unit) {
    @Composable
    fun field(value: String, change: (String) -> Unit) =
        OutlinedTextField(value, change, keyboardActions = KeyboardActions(onDone = { heard("done $value") }), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done))

    @Composable
    fun slider(value: Float, change: (Float) -> Unit) = Slider(value, change, onValueChangeFinished = { heard("finished $value") })
    var word by remember { mutableStateOf("") }
    var share by remember { mutableFloatStateOf(0.333f) }
    Column {
        field(word) { word = it }
        slider(share) { share = it }
    }
}

/** A switch whose press fails, a field that takes no words, and a slider that knows no number yet. */
@Composable
fun OddPage() {
    Column {
        Switch(false, { error("press") })
        OutlinedTextField("fixed", { error("read only") }, readOnly = true)
        Slider(Float.NaN, {})
    }
}

/** Rows that change their places. */
@Composable
fun MovingPage() {
    val rows = remember { mutableStateListOf("one", "two", "three") }
    Column {
        Button({ rows.add(0, rows.removeAt(2)) }) { Text("Turn") }
        Button({ rows.removeAt(0) }) { Text("Drop") }
        for (row in rows) {
            key(row) {
                Row(Modifier.fillMaxWidth()) {
                    Checkbox(row == "two", {})
                    Text(row)
                }
            }
        }
    }
}

/** Never at rest: it asks for one frame after another. */
@Composable
fun RestlessPage() {
    var frames by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) { while (true) withFrameNanos { frames++ } }
    Text("$frames frames")
}

/** Sliders of several ranges. What each came to stands beside it. */
@Composable
fun SlidersPage() {
    @Composable
    fun one(name: String, range: ClosedFloatingPointRange<Float>, steps: Int, first: Float) {
        var value by remember { mutableFloatStateOf(first) }
        Text("$name $value")
        Slider(value, { value = it }, valueRange = range, steps = steps)
    }
    Column {
        one("share", 0f..1f, 0, 0.5f)
        one("quarters", 0f..1f, 3, 0.25f)
        one("seconds", 0f..120f, 0, 40f)
        one("below", -10f..10f, 0, 0f)
    }
}

/** Sliders with their number beside them, in each place where pages write it; the last says more than the number. */
@Composable
fun NumbersPage() {
    var value by remember { mutableFloatStateOf(20f) }
    @Composable
    fun slider(modifier: Modifier = Modifier) = Slider(value, { value = it }, modifier, valueRange = 0f..60f)
    Column {
        Row {
            Text("Results", Modifier.weight(1f))
            Text("${value.toInt()}")
        }
        slider()
        Text("Pages")
        Row {
            slider(Modifier.weight(1f))
            Text("${value.toInt()}")
        }
        Text("Tries")
        Text("${value.toInt()}")
        slider()
        Row {
            Text("Wait", Modifier.weight(1f))
            Text("${value.toInt()} s")
        }
        slider()
    }
}

/** Every kind of secret field, and one that isn't. */
@Composable
fun SecretsPage() {
    @Composable
    fun one(keyboard: KeyboardType, dots: Boolean) = OutlinedTextField(
        "",
        {},
        placeholder = { Text("$keyboard $dots") },
        keyboardOptions = KeyboardOptions(keyboardType = keyboard),
        visualTransformation = if (dots) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
    )
    Column {
        one(KeyboardType.Text, dots = true)
        one(KeyboardType.Password, dots = true)
        one(KeyboardType.Password, dots = false)
        one(KeyboardType.NumberPassword, dots = false)
        one(KeyboardType.Number, dots = false)
        one(KeyboardType.Uri, dots = false)
        one(KeyboardType.Text, dots = false)
    }
}

/** Things that take a tap, in the ways pages write them. */
@Composable
fun TapsPage(heard: (String) -> Unit) {
    Column {
        Row(Modifier.fillMaxWidth().clickable { heard("row") }) {
            Text("Row")
            Text("Line one")
            Text("Line two")
        }
        // The words open something, the switch is its own.
        Row(Modifier.fillMaxWidth().clickable { heard("words") }) {
            Column(Modifier.weight(1f)) { Text("Both") }
            Switch(true, { heard("switch $it") })
        }
        Text("Link", Modifier.clickable { heard("link") })
        Row(Modifier.fillMaxWidth().clickable(enabled = false) { heard("never") }) { Text("Off") }
    }
}
