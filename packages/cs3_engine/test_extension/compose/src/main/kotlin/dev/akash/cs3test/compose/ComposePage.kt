package dev.akash.cs3test.compose

import android.content.SharedPreferences
import android.widget.TextView
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val Accent = Color(0xFF6750A4)

/** Settings drawn with Compose, with every kind of control such pages have. What is changed is kept in [prefs]; [close] ends the screen. */
@Composable
fun ComposePage(prefs: SharedPreferences, close: () -> Unit) {
    MaterialTheme(colorScheme = darkColorScheme(primary = Accent)) {
        var inMore by remember { mutableStateOf(false) }
        Column(
            Modifier.fillMaxWidth()
                .background(Brush.linearGradient(listOf(Accent, Color.Black)))
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (inMore) {
                BackHandler { inMore = false }
                Head("More", "A page inside the page", back = { inMore = false }, close)
                Text("Nothing to choose here.", fontSize = 13.sp, textAlign = TextAlign.Center)
            } else {
                Head("Compose settings", "Every kind of control", back = null, close)
                Toggles(prefs)
                Modes(prefs)
                Timeout(prefs)
                Words(prefs)
                Tile("📁", "More", "Opens a page inside this one") { inMore = true }
                Ends(prefs)
            }
        }
    }
}

@Composable
private fun Head(title: String, line: String, back: (() -> Unit)?, close: () -> Unit) {
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        if (back != null) Round("‹", back)
        Column(Modifier.weight(1f).padding(horizontal = 8.dp)) {
            Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(line, style = MaterialTheme.typography.bodySmall)
        }
        Round("✕", close)
    }
}

@Composable
private fun Round(sign: String, onClick: () -> Unit) {
    Box(
        Modifier.size(40.dp).clip(CircleShape).border(1.dp, Accent, CircleShape).clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Text(sign, fontSize = 20.sp) }
}

/** A row that opens something: a sign, a title and a line under it, and an arrow. */
@Composable
private fun Tile(sign: String, title: String, line: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { onClick() }.padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(sign)
        Column(Modifier.weight(1f)) {
            Text(title, fontWeight = FontWeight.Medium)
            Text(line, fontSize = 12.sp)
        }
        Text("›")
    }
}

@Composable
private fun Toggles(prefs: SharedPreferences) {
    var sounds by remember { mutableStateOf(prefs.getBoolean("sounds", true)) }
    fun turn() {
        sounds = !sounds
        prefs.edit().putBoolean("sounds", sounds).apply()
    }
    Text("Switches", fontSize = 18.sp)
    // The whole row takes the tap, and the switch shows it.
    Row(Modifier.fillMaxWidth().clickable { turn() }, verticalAlignment = Alignment.CenterVertically) {
        Text("🔔")
        Column(Modifier.weight(1f)) {
            Text("Sounds")
            Text("When a film is found", fontSize = 12.sp)
        }
        Switch(sounds, onCheckedChange = null, colors = SwitchDefaults.colors(checkedTrackColor = Accent))
    }
    var dark by remember { mutableStateOf(prefs.getBoolean("dark_page", false)) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("Dark posters", Modifier.weight(1f))
        Switch(dark, { dark = it; prefs.edit().putBoolean("dark_page", it).apply() })
    }
    AnimatedVisibility(dark) { Text("Posters are darker now.") }
    var newest by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Checkbox(newest, { newest = it }, colors = CheckboxDefaults.colors(checkedColor = Accent))
        Text("Newest first")
    }
}

@Composable
private fun Modes(prefs: SharedPreferences) {
    var mode by remember { mutableStateOf(prefs.getString("page_mode", "Fast")!!) }
    for (each in listOf("Fast", "Careful")) {
        Row(Modifier.fillMaxWidth().clickable { mode = each; prefs.edit().putString("page_mode", each).apply() }) {
            RadioButton(mode == each, onClick = null, colors = RadioButtonDefaults.colors(selectedColor = Accent))
            Text(each)
        }
    }
    var quality by remember { mutableStateOf("HD") }
    Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
        for (each in listOf("SD", "HD", "4K")) {
            Box(Modifier.clip(RoundedCornerShape(50)).clickable { quality = each }.padding(horizontal = 12.dp, vertical = 6.dp)) {
                Text(each, color = if (each == quality) Accent else Color.White)
            }
        }
    }
    Text("Quality: $quality")
}

@Composable
private fun Timeout(prefs: SharedPreferences) {
    var seconds by remember { mutableFloatStateOf(prefs.getInt("page_timeout", 30).toFloat()) }
    Text("Timeout: ${seconds.toInt()} s")
    Slider(
        value = seconds,
        onValueChange = { seconds = it },
        valueRange = 5f..60f,
        steps = 10,
        onValueChangeFinished = { prefs.edit().putInt("page_timeout", seconds.toInt()).apply() },
        colors = SliderDefaults.colors(thumbColor = Accent),
    )
}

@Composable
private fun Words(prefs: SharedPreferences) {
    val focus = LocalFocusManager.current
    var name by remember { mutableStateOf(prefs.getString("page_name", "")!!) }
    var isHere by remember { mutableStateOf(false) }
    OutlinedTextField(
        value = name,
        onValueChange = { name = it.take(12) },
        modifier = Modifier.fillMaxWidth().focusRequester(remember { FocusRequester() }).onFocusChanged { isHere = it.isFocused },
        label = { Text("Name") },
        placeholder = { Text("What the list is called") },
        supportingText = { Text(if (isHere) "At most 12 letters" else "The name of the list") },
        singleLine = true,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { prefs.edit().putString("page_name", name).apply(); focus.clearFocus() }),
    )
    var word by remember { mutableStateOf("") }
    var isShown by remember { mutableStateOf(false) }
    // Taken only once the field was pressed, which such pages wait for on a TV.
    val presses = remember { MutableInteractionSource() }
    var wasPressed by remember { mutableStateOf(false) }
    LaunchedEffect(presses) { presses.interactions.collect { if (it is PressInteraction.Release) wasPressed = true } }
    OutlinedTextField(
        value = word,
        onValueChange = { word = it },
        label = { Text("Secret word") },
        trailingIcon = { TextButton({ isShown = !isShown }) { Text(if (isShown) "Hide" else "Show") } },
        visualTransformation = if (isShown) VisualTransformation.None else PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
        interactionSource = presses,
    )
    if (wasPressed) Text("${word.length} letters", fontFamily = FontFamily.Monospace)
}

@Composable
private fun Ends(prefs: SharedPreferences) {
    var asks by remember { mutableStateOf(false) }
    var found by remember { mutableStateOf("Nothing looked for yet") }
    val scope = rememberCoroutineScope()
    val star = remember {
        ImageVector.Builder("Star", 24.dp, 24.dp, 24f, 24f)
            .addPath(PathParser().parsePathString("M12 2 L22 22 L2 22 Z").toNodes(), fill = SolidColor(Color.White))
            .build()
    }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
        Button(
            {
                found = "Looking…"
                scope.launch {
                    val count = withContext(Dispatchers.IO) { delay(300); 3 }
                    found = "$count found"
                }
            },
            Modifier.weight(1f),
            colors = ButtonDefaults.buttonColors(containerColor = Accent),
        ) {
            Icon(star, contentDescription = null, Modifier.size(18.dp))
            Text("Look")
        }
        OutlinedButton({ asks = true }, border = BorderStroke(1.dp, Accent), contentPadding = PaddingValues(horizontal = 16.dp)) { Text("Reset") }
    }
    Text(found, Modifier.heightIn(min = 20.dp))
    Spacer(Modifier.height(8.dp))
    val context = LocalContext.current
    AndroidView({ TextView(it).apply { text = "One of the older kind, in ${context.packageName.substringAfterLast('.').length} letters" } })
    if (asks) {
        AlertDialog(
            onDismissRequest = { asks = false },
            title = { Text("Reset everything?") },
            text = { Text("The page goes back to how it came.") },
            confirmButton = { TextButton({ prefs.edit().clear().apply(); found = "Reset"; asks = false }) { Text("Reset all") } },
            dismissButton = { TextButton({ asks = false }) { Text("Keep") } },
        )
    }
}
