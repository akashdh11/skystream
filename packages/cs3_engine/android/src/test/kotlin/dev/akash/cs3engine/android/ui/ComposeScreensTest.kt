package dev.akash.cs3engine.android.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.activity.ComponentDialog
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenu
import androidx.compose.material3.ExposedDropdownMenuAnchorType
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.FilterChip
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.focused
import androidx.compose.ui.semantics.invisibleToUser
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.viewinterop.AndroidView
import dev.akash.cs3engine.ui.NodeIds
import dev.akash.cs3engine.ui.Popups
import dev.akash.cs3engine.ui.Sorting
import dev.akash.cs3engine.ui.UiActions
import dev.akash.cs3engine.ui.UiSession
import dev.akash.cs3engine.ui.UiTree
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.util.ReflectionHelpers
import java.io.File
import java.time.Duration
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What SkyStream's sheet gets of a screen that an extension draws with Compose. */
@RunWith(RobolectricTestRunner::class)
class ComposeScreensTest {
    private val activity = Robolectric.buildActivity(ThemedActivity::class.java).setup().get()
    private val ids = NodeIds()
    private val screens = ComposeScreens()
    private val tree = UiTree(ids, screens::drawn)
    private var view: ComposeView? = null

    /** Lets [ms] go by, and draws, for that is when Compose gives a change its place. Nothing here is drawn by itself. */
    private fun idle(ms: Long = 500) {
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))
        view?.takeIf { it.width > 0 }?.run { draw(Canvas(Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888))) }
    }

    /** A frame that a test leaves waiting is lost with its looper, and Compose, which all tests here share, asks for no other. */
    @After
    fun closes() {
        view?.disposeComposition()
        idle()
    }

    /** Each test has a window manager of its own, and the hook is put into it once. */
    private fun hooks(host: AndroidUiHost) {
        ReflectionHelpers.setField(WindowHook, "installed", false)
        assertTrue(WindowHook.install(host))
    }

    private fun draws(content: @Composable () -> Unit) {
        view = ComposeView(activity).apply { setContent { MaterialTheme { Surface { Column { content() } } } } }
        activity.setContentView(view)
        idle()
    }

    private fun read(): Map<String, Any?> = assertNotNull(tree.node(view!!))

    @Suppress("UNCHECKED_CAST")
    private fun Map<String, Any?>.all(): List<Map<String, Any?>> =
        listOf(this) + (this["children"] as List<Map<String, Any?>>?).orEmpty().flatMap { it.all() }

    private fun kind(kind: String) = read().all().filter { it["kind"] == kind }

    /** A node in short: its kind, and its words or its label. */
    private fun Map<String, Any?>.short() =
        listOfNotNull(this["kind"], listOf(this["text"], this["label"]).firstOrNull { !(it as String?).isNullOrEmpty() }).joinToString(" ")

    private fun shorts() = read().all().filter { it["kind"] != "column" && it["kind"] != "row" }.map { it.short() }

    private fun does(node: Map<String, Any?>, action: String, value: Any? = null) {
        UiActions.apply(assertNotNull(ids.view(node["id"] as Int)), action, value)
        idle()
    }

    @Test
    fun `texts come in their order, with what is a heading`() {
        draws {
            Text("Sources", style = MaterialTheme.typography.headlineSmall)
            Text("Which sites are asked")
        }
        assertEquals(listOf("text Sources", "text Which sites are asked"), shorts())
        assertEquals(listOf(true, null), kind("text").map { it["heading"] })
    }

    @Test
    fun `a switch stands behind the words beside it, a title and one line`() {
        var one by mutableStateOf(true)
        var two by mutableStateOf(false)
        draws {
            Text("Languages")
            Row {
                Text("Subtitles")
                Switch(one, { one = it })
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.width(120.dp)) {
                    Text("Dubbed")
                    Text("Where there is one, and where the site says so")
                    Text("Beta")
                }
                Switch(two, { two = it })
            }
        }
        val words = "text Where there is one, and where the site says so  ·  Beta"
        assertEquals(listOf("text Languages", "text Subtitles", "switch", "text Dubbed", words, "switch"), shorts())
        assertEquals(listOf(2, 3), kind("row").map { (it["children"] as List<*>).size })
        assertEquals(listOf(true, false), kind("switch").map { it["checked"] })
        does(kind("switch")[1], "check", true)
        assertTrue(two)
        assertEquals(listOf(true, true), kind("switch").map { it["checked"] })
    }

    @Test
    fun `boxes, a choice and chips keep their state`() {
        var isTicked by mutableStateOf(false)
        var choice by mutableStateOf("720p")
        var isChosen by mutableStateOf(true)
        draws {
            Row {
                Checkbox(isTicked, { isTicked = it })
                Text("Cartoons")
            }
            for (name in listOf("720p", "1080p")) Row {
                RadioButton(choice == name, { choice = name })
                Text(name)
            }
            FilterChip(isChosen, { isChosen = !isChosen }, label = { Text("Anime") })
        }
        assertEquals(
            listOf("text Cartoons", "checkbox", "text 720p", "radio", "text 1080p", "radio", "checkbox Anime"), shorts(),
        )
        does(kind("radio")[1], "click")
        does(kind("checkbox")[0], "check", true)
        does(kind("checkbox")[1], "check", false)
        assertEquals(Triple("1080p", true, false), Triple(choice, isTicked, isChosen))
        assertEquals(listOf(false, true), kind("radio").map { it["checked"] })
    }

    @Test
    fun `a long text beside a switch at its top leaves the heading over it alone`() {
        draws {
            Text("Playback")
            Row {
                Column(Modifier.width(100.dp)) {
                    Text("Skip")
                    Text("Openings and endings go by, and what came before as well, where the site knows the times")
                }
                Switch(false, {})
            }
        }
        assertEquals("text Playback", shorts()[0])
        assertEquals(listOf(3), kind("row").map { (it["children"] as List<*>).size })
    }

    @Test
    fun `words belong to the switch of their own row, whatever its middle meets`() {
        draws {
            // With the heading over them these have the switch in their middle.
            Text("Playback", Modifier.height(12.dp))
            Row {
                Column {
                    Text("Skip", Modifier.height(24.dp))
                    Text("Openings", Modifier.height(36.dp))
                }
                Switch(false, {})
            }
            // The second line begins where the switch does.
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column {
                    Text("Loud", Modifier.height(24.dp))
                    Text("For quiet films", Modifier.height(72.dp))
                }
                Switch(false, {})
            }
            Row {
                Checkbox(false, {})
                Column {
                    Text("Anime", Modifier.height(24.dp))
                    Text("With and without subtitles", Modifier.height(80.dp))
                }
            }
            Row {
                Spacer(Modifier.width(80.dp))
                Text("Below it all")
            }
        }
        val rows = listOf("Skip", "Openings", "switch", "Loud", "For quiet films", "switch", "Anime", "With and without subtitles", "checkbox")
        assertEquals(listOf("Playback") + rows + "Below it all", shorts().map { it.removePrefix("text ") })
        assertEquals(listOf(3, 3, 3), kind("row").map { (it["children"] as List<*>).size })
    }

    @Test
    fun `a row that is a switch as a whole reads as one with the switch in it`() {
        var isOn by mutableStateOf(false)
        val pressed = mutableListOf<String>()
        draws {
            Row(Modifier.toggleable(isOn, role = Role.Switch) { isOn = it }) {
                Column {
                    Text("Autoplay")
                    Text("The next episode")
                }
                Switch(isOn, null)
            }
            Row(Modifier.clickable { pressed += "row" }) {
                Text("Only on Wi-Fi")
                Switch(isOn, { isOn = it })
            }
        }
        assertEquals(listOf("text Autoplay", "text The next episode", "switch", "text Only on Wi-Fi", "switch"), shorts())
        does(kind("switch")[0], "check", true)
        assertEquals(listOf(true, true), kind("switch").map { it["checked"] })
        does(kind("switch")[1], "check", false)
        assertEquals(false, isOn)
        assertEquals(emptyList(), pressed, "the switch in it has a press of its own")
    }

    @Test
    fun `tabs say which one is open`() {
        var at by mutableStateOf(0)
        draws {
            TabRow(at) { listOf("Films", "Series").forEachIndexed { i, name -> Tab(at == i, { at = i }, text = { Text(name) }) } }
        }
        assertEquals(listOf("radio Films" to true, "radio Series" to false), kind("radio").map { it.short() to it["checked"] })
        does(kind("radio")[1], "click")
        assertEquals(1, at)
    }

    @Test
    fun `a field takes words, and a secret one says that it is one`() {
        var address by mutableStateOf("old")
        var word by mutableStateOf("abc")
        draws {
            OutlinedTextField(address, { address = it }, label = { Text("Address") })
            OutlinedTextField(word, { word = it }, label = { Text("Password") }, visualTransformation = PasswordVisualTransformation())
        }
        assertEquals(listOf("Address", "Password"), kind("field").map { it["label"] })
        assertEquals(listOf("old", "abc"), kind("field").map { it["text"] }, "not the dots that stand for it")
        assertEquals(listOf("text", "password"), kind("field").map { it["input"] })
        assertEquals("old", address)
        does(kind("field")[0], "text", "new")
        assertEquals("new", address)
        assertEquals("new", kind("field")[0]["text"])
    }

    @Test
    fun `what lies in a field besides its words comes behind it`() {
        var key by mutableStateOf("")
        val pressed = mutableListOf<String>()
        draws {
            OutlinedTextField(
                key,
                { key = it },
                label = { Text("Key") },
                trailingIcon = { IconButton({ pressed += "clear" }, Modifier.semantics { contentDescription = "Clear" }) {} },
                supportingText = { Text("From your account") },
            )
            OutlinedTextField(key, { key = it }, placeholder = { Text("https://") })
        }
        assertEquals(listOf("field Key", "iconButton Clear", "text From your account", "field https://"), shorts())
        does(kind("iconButton")[0], "click")
        assertEquals(listOf("clear"), pressed)
        does(kind("field")[0], "text", "k")
        assertEquals(listOf("k", "k"), kind("field").map { it["text"] })
    }

    @Test
    fun `a field that is chosen from a menu is a button`() {
        // An open menu is a window that Robolectric never gets done with.
        var opens = false
        draws { Menu { opens = it } }
        assertEquals(listOf("button Quality  ·  1080p"), shorts())
        does(kind("button")[0], "click")
        assertTrue(opens)
    }

    @Test
    fun `a slider is called by the words before it, and the figure beside it is its own`() {
        var threads by mutableFloatStateOf(3f)
        var volume by mutableFloatStateOf(0.5f)
        draws {
            Row {
                Text("Threads")
                Text("${threads.toInt()}")
            }
            Slider(threads, { threads = it }, valueRange = 1f..8f, steps = 6)
            Text("Volume")
            Slider(volume, { volume = it })
        }
        assertEquals(listOf("text Threads", "slider Threads", "text Volume", "slider Volume"), shorts())
        assertEquals(listOf(3 to 8, 50 to 100), kind("slider").map { it["value"] to it["max"] })
        does(kind("slider")[0], "slide", 6)
        does(kind("slider")[1], "slide", 80)
        assertEquals(6f, threads)
        assertEquals(0.8f, volume, 0.01f)
    }

    @Test
    fun `buttons, icons and cards are pressed, and a disabled one says so`() {
        val pressed = mutableListOf<String>()
        draws {
            Button({ pressed += "save" }) { Text("Save") }
            Button({}, enabled = false) { Text("Reset") }
            IconButton({ pressed += "close" }, Modifier.semantics { contentDescription = "Close" }) {}
            Surface({ pressed += "card" }) {
                Column {
                    Text("A site")
                    Text("12 films")
                    Text("›")
                }
            }
        }
        assertEquals(listOf("button Save", "button Reset", "iconButton Close", "text A site", "text 12 films"), shorts())
        assertEquals(listOf(null, false), kind("button").map { it["enabled"] })
        does(kind("button")[0], "click")
        does(kind("iconButton")[0], "click")
        does(read().all().first { it["kind"] == "column" && it["tappable"] == true }, "click")
        assertEquals(listOf("save", "close", "card"), pressed)
    }

    @Test
    fun `a card with a button in it is pressed at its words, and the button by itself`() {
        val pressed = mutableListOf<String>()
        draws {
            Surface({ pressed += "card" }) {
                Row {
                    Column {
                        Text("A site")
                        Text("12 films")
                        Text("Since May")
                    }
                    TextButton({ pressed += "remove" }) { Text("Remove") }
                }
            }
        }
        assertEquals(listOf("text A site", "text 12 films  ·  Since May", "button Remove"), shorts())
        does(read().all().first { it["kind"] == "column" && it["tappable"] == true }, "click")
        does(kind("button")[0], "click")
        assertEquals(listOf("card", "remove"), pressed)
    }

    @Test
    fun `every row of a long list comes, not only those that fit`() {
        draws { LazyColumn { items((1..80).toList()) { Text("Source $it") } } }
        assertTrue(kind("text").size < 80)
        makeTall()
        assertEquals((1..80).map { "text Source $it" }, shorts())
    }

    /** As the host does: until nothing changes. */
    private fun makeTall() {
        var times = 0
        while (screens.makeTall(view!!)) {
            idle()
            assertTrue(++times < 10, "it comes to an end")
        }
    }

    @Test
    fun `the rows of a list in a small place come too, and a page that is turned stays as it is`() {
        val seen = mutableSetOf<Int>()
        draws {
            LazyColumn(Modifier.heightIn(max = 100.dp)) { items((1..40).toList()) { Text("Row $it") } }
            LazyRow { items((1..40).toList()) { Text("Chip number $it") } }
            HorizontalPager(rememberPagerState { 9 }) { seen += it; Text("Page $it") }
            Text("Below")
        }
        makeTall()
        val rows = (1..40).map { "text Row $it" }
        assertEquals(rows + (1..40).map { "text Chip number $it" } + listOf("text Page 0", "text Below"), shorts())
        assertTrue(seen.size < 9, "$seen")
        val list = view!!.height
        idle()
        assertEquals(list, view!!.height)
    }

    @Test
    fun `a list without end gets no more room than for some hundred rows`() {
        val count = mutableIntStateOf(100)
        draws {
            LazyColumn(Modifier.heightIn(max = 100.dp)) {
                items(count.intValue) {
                    if (it == count.intValue - 1) LaunchedEffect(it) { count.intValue += 100 }
                    Text("Row $it", Modifier.height(50.dp))
                }
            }
        }
        // The host looks again and again, and each time more has come.
        repeat(9) {
            makeTall()
            idle()
        }
        assertTrue(kind("text").size in 400..600, "${kind("text").size}")
    }

    @Test
    fun `a list that opens at what is chosen has the rows before that as well`() {
        draws {
            LazyColumn(Modifier.heightIn(max = 100.dp), rememberLazyListState(150)) {
                items((1..200).toList()) { Text("Row $it", Modifier.height(100.dp)) }
            }
        }
        makeTall()
        assertEquals((1..200).map { "text Row $it" }, shorts())
    }

    @Test
    fun `a list whose look changes all the time is read all the same`() {
        var alpha by mutableFloatStateOf(1f)
        draws { LazyColumn(Modifier.alpha(alpha).heightIn(max = 100.dp)) { items((1..40).toList()) { Text("Row $it") } } }
        var times = 0
        while (screens.makeTall(view!!)) {
            alpha = 1.5f - alpha
            idle()
            assertTrue(++times < 10, "it comes to an end")
        }
        // Once it has settled.
        makeTall()
        assertEquals((1..40).map { "text Row $it" }, shorts())
    }

    @Test
    fun `a long list from left to right that is high as well has room as far as Compose can tell`() {
        draws {
            CompositionLocalProvider(LocalDensity provides Density(3f)) {
                LazyRow(Modifier.requiredHeight(3000.dp)) { items((1..400).toList()) { Text("Chip $it", Modifier.width(100.dp)) } }
            }
        }
        makeTall()
        assertTrue(kind("text").size > 100, "${kind("text").size}")
    }

    @Test
    fun `what is scrolled out of sight keeps its words`() {
        val states = List(6) { mutableStateOf(false) }
        draws {
            Column(Modifier.height(100.dp).verticalScroll(rememberScrollState())) {
                states.forEachIndexed { i, it ->
                    Row {
                        Text("Site $i")
                        Switch(it.value, { on -> it.value = on })
                    }
                }
            }
        }
        assertEquals((0..5).flatMap { listOf("text Site $it", "switch") }, shorts())
        does(kind("switch")[5], "check", true)
        assertEquals(listOf(5), states.indices.filter { states[it].value })
    }

    @Test
    fun `a control keeps its number while the screen around it changes`() {
        var lines by mutableStateOf(1)
        draws {
            repeat(lines) { Text("Line $it") }
            Button({ lines++ }) { Text("More") }
        }
        val before = kind("button")[0]
        does(before, "click")
        assertEquals(listOf("text Line 0", "text Line 1", "button More"), shorts())
        assertEquals(before["id"], kind("button")[0]["id"])
    }

    @Test
    fun `an ordinary view in the middle of the screen comes in its place`() {
        val box = android.widget.CheckBox(activity).apply { text = "Stay signed in" }
        draws {
            Text("Sign in here")
            AndroidView({ box })
            Button({}) { Text("Save") }
        }
        assertEquals(listOf("text Sign in here", "checkbox Stay signed in", "button Save"), shorts())
        does(kind("checkbox")[0], "check", true)
        assertTrue(box.isChecked)
        assertEquals(true, kind("checkbox")[0]["checked"])
    }

    @Test
    fun `what the extension makes of a value is what shows`() {
        var digits by mutableStateOf("80")
        var size by mutableFloatStateOf(40f)
        var threads by mutableFloatStateOf(1f)
        draws {
            OutlinedTextField(digits, { digits = it.filter(Char::isDigit) }, label = { Text("Port") })
            Slider(size, { size = it }, valueRange = 0f..100f, steps = 4)
            Slider(threads, { threads = it }, valueRange = 1f..8f, steps = 6)
        }
        does(kind("field")[0], "text", "80a")
        assertEquals("80", kind("field")[0]["text"])
        // The sheet's + goes on by 5, and this one stops at every 20.
        does(kind("slider")[0], "slide", 45)
        assertEquals(60f, size, 0.01f)
        assertEquals(60, kind("slider")[0]["value"])
        does(kind("slider")[0], "slide", 55)
        assertEquals(40f, size, 0.01f)
        does(kind("slider")[1], "slide", 0)
        assertEquals(1, kind("slider")[1]["value"])
    }

    @Test
    fun `a mark stays with the words on its line`() {
        draws {
            for ((name, mark) in listOf("Server 1" to "✅", "Server 2" to "❌")) Row {
                Text(name)
                Text(mark)
            }
            Row {
                Text("🌙")
                Text("Dark")
                Text("›")
            }
            Row {
                Column {
                    Text("Adverts")
                    Text("In films")
                }
                Text("❌")
                Switch(false, {})
            }
            Text("✅")
        }
        val rows = listOf("text Server 1 ✅", "text Server 2 ❌", "text 🌙 Dark")
        assertEquals(rows + listOf("text Adverts ❌", "text In films", "switch", "text ✅"), shorts())
    }

    @Test
    fun `a button's mark stays with its word, and one for the focus of a screen that nobody sees goes`() {
        draws {
            for (hasFocus in listOf(true, false)) Button({}, Modifier.semantics { focused = hasFocus }) {
                Text("✓")
                Text("No")
            }
            for (words in listOf(listOf("🗑", "Delete"), listOf("✓"))) Button({}, Modifier.semantics { focused = true }) {
                for (word in words) Text(word)
            }
            Button({}) {
                Text("Next")
                Text("›")
            }
            Button({}) {
                Text("Clear")
                Text("12 MB")
            }
        }
        val marked = listOf("button No", "button ✓ No", "button 🗑 Delete", "button ✓")
        assertEquals(marked + listOf("button Next", "button Clear  ·  12 MB"), shorts())
    }

    @Test
    fun `boxes on one line each have the words that are theirs`() {
        val names = listOf("Sub", "Dub")
        val on = names.associateWith { mutableStateOf(false) }
        draws {
            Row { for (name in names) { Text(name); Checkbox(on.getValue(name).value, { on.getValue(name).value = it }) } }
            Row { for (name in names) { Checkbox(false, {}); Text(name) } }
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Row { for (name in names) { Checkbox(false, {}); Text(name) } }
            }
        }
        val row = listOf("text Sub", "checkbox", "text Dub", "checkbox")
        assertEquals(row + row + row, shorts())
        does(kind("checkbox")[0], "check", true)
        assertEquals(listOf("Sub"), names.filter { on.getValue(it).value })
    }

    @Test
    fun `a secret that its extension hides itself is one, and a shown one isn't`() {
        val dots = VisualTransformation { TransformedText(AnnotatedString("*".repeat(it.length)), OffsetMapping.Identity) }
        draws {
            OutlinedTextField("abc", {}, label = { Text("Key") }, visualTransformation = dots)
            OutlinedTextField("abc", {}, label = { Text("Key") })
            OutlinedTextField("ab*c", {}, label = { Text("Key") }, visualTransformation = dots)
            OutlinedTextField("ab*c", {}, label = { Text("Key") })
        }
        assertEquals(listOf("password", "text", "password", "text"), kind("field").map { it["input"] })
    }

    @Test
    fun `a slider between whole numbers that stops at others has as many steps as it has stops`() {
        var speed by mutableFloatStateOf(2.5f)
        draws {
            Slider(speed, { speed = it }, valueRange = 0f..5f, steps = 9)
            Slider(1.3f, {}, valueRange = 1f..2f, steps = 9)
            // Without stops, what it holds tells whether it is for whole numbers.
            Slider(2.5f, {}, valueRange = 1f..4f)
            Slider(2f, {}, valueRange = 1f..4f)
        }
        assertEquals(listOf(5 to 10, 3 to 10, 50 to 100, 2 to 4), kind("slider").map { it["value"] to it["max"] })
        does(kind("slider")[0], "slide", 6)
        assertEquals(3f, speed)
    }

    @Test
    fun `whatever opens the menu of a field that takes no words is pressed by it`() {
        val opened = mutableListOf<String>()
        draws {
            OutlinedTextField(
                "1080p", {}, readOnly = true, label = { Text("Quality") }, trailingIcon = { IconButton({ opened += "arrow" }) {} },
            )
            OutlinedTextField("Hindi", {}, Modifier.clickable { opened += "field" }, enabled = false, label = { Text("Language") })
            Box {
                OutlinedTextField("Dark", {}, readOnly = true, label = { Text("Look") })
                Box(Modifier.matchParentSize().clickable { opened += "cover" })
            }
            OutlinedTextField(
                "ab12", {}, readOnly = true, label = { Text("Code") },
                trailingIcon = { IconButton({ opened += "copy" }, Modifier.semantics { contentDescription = "Copy" }) {} },
            )
        }
        val all = read().all().filter { it["kind"] != "column" }
        val names = listOf("button Quality  ·  1080p", "button Language  ·  Hindi", "text Look  ·  Dark", "text Code  ·  ab12", "iconButton Copy")
        assertEquals(names, all.map { it.short() })
        assertEquals(listOf(true, true, true, null, true), all.map { it["tappable"] })
        assertEquals(List(5) { null }, all.map { it["enabled"] })
        all.filter { it["tappable"] == true }.forEach { does(it, "click") }
        assertEquals(listOf("arrow", "field", "cover", "copy"), opened)
    }

    @Test
    fun `a row that is chosen keeps the buttons in it, and a text its links`() {
        val pressed = mutableListOf<String>()
        draws {
            Row(Modifier.selectable(true, role = Role.RadioButton) { pressed += "row" }) {
                RadioButton(true, { pressed += "round" })
                Text("Server A")
                TextButton({ pressed += "edit" }) { Text("Edit") }
                IconButton({ pressed += "delete" }, Modifier.semantics { contentDescription = "Delete" }) {}
            }
            Text(buildAnnotatedString {
                append("By signing in you accept ")
                withLink(LinkAnnotation.Clickable("a") { pressed += "terms" }) { append("the terms") }
            })
            Surface(selected = false, onClick = { pressed += "chip" }) { Text("Anime") }
        }
        val row = listOf("radio Server A", "button Edit", "iconButton Delete")
        assertEquals(row + listOf("text By signing in you accept the terms", "button the terms", "checkbox Anime"), shorts())
        kind("button").forEach { does(it, "click") }
        does(kind("iconButton")[0], "click")
        assertEquals(listOf("edit", "terms", "delete"), pressed)
    }

    @Test
    fun `a press meant for a row that has gone doesn't reach the next one`() {
        val names = mutableStateListOf("A", "B", "C")
        val gone = mutableListOf<String>()
        draws {
            for (name in names) Row {
                Text(name)
                Button({ gone += name }) { Text("Delete") }
            }
        }
        val shown = kind("button")
        names.removeAt(0)
        idle()
        does(shown[1], "click")
        assertEquals(listOf("B"), gone, "where it is by now")
        does(shown[0], "click")
        assertEquals(listOf("B"), gone, "it isn't there any more")
    }

    @Test
    fun `a press meant for a row of one page doesn't reach that of the next`() {
        var page by mutableStateOf(listOf("A", "B"))
        val added = mutableListOf<String>()
        draws {
            for (name in page) {
                Row {
                    Text(name)
                    Text("Version 3")
                    Button({ added += "$name in a row" }) { Text("Add") }
                }
                Text(name)
                Text("Version 3")
                Button({ added += "$name in a card" }) { Text("Add") }
            }
        }
        val shown = kind("button")
        page = listOf("C", "D")
        idle()
        shown.forEach { does(it, "click") }
        assertEquals(emptyList(), added)
        kind("button").forEach { does(it, "click") }
        assertEquals(listOf("C in a row", "C in a card", "D in a row", "D in a card"), added)
    }

    @Test
    fun `a press reaches what counts on meanwhile, and a field that has just changed`() {
        var done by mutableIntStateOf(12)
        var word by mutableStateOf("")
        val pressed = mutableListOf<String>()
        draws {
            Text("$done of 80")
            Button({ pressed += "all" }) { Text("Cancel ($done/80)") }
            for (name in listOf("A", "B")) Row {
                Text(name)
                Text("$done s")
                Button({ pressed += name }) { Text("Stop") }
            }
            OutlinedTextField(
                word, { word = it }, supportingText = { Text("${word.length}/20") },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), keyboardActions = KeyboardActions(onDone = { pressed += word }),
            )
        }
        val shown = kind("button")
        done = 13
        idle()
        shown.forEach { does(it, "click") }
        val field = kind("field")[0]
        does(field, "text", "word")
        does(field, "submit")
        assertEquals(listOf("all", "A", "B", "word"), pressed)
    }

    @Test
    fun `a field that opens for writing becomes one, and keeps a label that says the same`() {
        var isClosed by mutableStateOf(true)
        draws {
            OutlinedTextField("Server", {}, readOnly = isClosed, label = { Text("Server") })
            @Suppress("DEPRECATION")
            Text("For nobody", Modifier.semantics { invisibleToUser() })
        }
        assertEquals(listOf("text Server"), shorts())
        isClosed = false
        idle()
        assertEquals(listOf("field Server"), shorts())
        assertEquals("Server", kind("field")[0]["label"])
    }

    @Test
    fun `a slider is called by its title, not by what stands beside or under that`() {
        draws {
            Row {
                Text("Buffer")
                Text("30 MB")
            }
            Slider(0.3f, {})
            Text("Wait", style = MaterialTheme.typography.titleMedium)
            Text("Before the next try", style = MaterialTheme.typography.bodySmall)
            Slider(0.3f, {})
        }
        assertEquals(listOf("Buffer", "Wait"), kind("slider").map { it["label"] })
    }

    @Test
    fun `other views are read as they are`() {
        assertNull(ComposeScreens().drawn(android.widget.TextView(activity)))
    }

    /** Over such a screen a dialog of Compose is a window of its own. */
    @Test
    fun `a dialog over the screen is a second window, and Back closes it`() = runBlocking {
        val published = mutableListOf<List<Map<String, Any?>>>()
        val listener = object : UiSession.Listener {
            override fun published(session: UiSession, windows: List<Map<String, Any?>>) {
                published += windows
            }

            override fun ended(session: UiSession, reason: String) = Unit
        }
        val plugin = File("/plugins/Test.cs3")
        val session = UiSession(1, plugin, listener)
        // As in the app: a dialog that Compose shows comes with a frame, and no code of the extension is on the stack.
        var isOpening = true
        val host = AndroidUiHost(WindowOwners(pluginIn = { plugin.takeIf { isOpening } }, pluginOf = { null }, activity = { activity }))
        hooks(host)
        var asks by mutableStateOf(false)
        var isCleared = false
        host.open(session, plugin) {
            val screen = ComposeView(activity).apply {
                setContent {
                    MaterialTheme {
                        TextButton({ asks = true }) { Text("Clear") }
                        if (asks) AlertDialog(
                            onDismissRequest = { asks = false },
                            title = { Text("Clear all?") },
                            text = { Text("Nothing brings it back") },
                            confirmButton = { TextButton({ isCleared = true; asks = false }) { Text("Yes") } },
                            dismissButton = { TextButton({ asks = false }) { Text("No") } },
                        )
                    }
                }
            }
            // Compose asks its window for a life and a state, which Android's plain dialog hasn't.
            ComponentDialog(activity).apply { setContentView(screen) }.show()
        }
        isOpening = false
        idle(1500)
        fun window(index: Int) = @Suppress("UNCHECKED_CAST") (published.last()[index]["root"] as Map<String, Any?>).all()
        fun says(index: Int) = window(index).filter { "text" in it }.map { it.short() }
        fun press(index: Int, words: String) = runBlocking {
            host.act(session, window(index).first { it["text"] == words }["id"] as Int, "click", null)
            idle(1500)
        }
        assertEquals(listOf("button Clear"), says(0))
        press(0, "Clear")
        assertEquals(2, published.last().size)
        assertEquals(listOf("text Clear all?", "text Nothing brings it back", "button No", "button Yes"), says(1))
        assertEquals(listOf(true, true), published.last().map { it["hidden"] })
        host.act(session, window(1).first()["id"] as Int, "close", null)
        idle(1500)
        assertEquals(1, published.last().size, "Back closes it")
        assertEquals(false, asks)
        press(0, "Clear")
        press(1, "Yes")
        assertTrue(isCleared)
        assertEquals(1, published.last().size)
    }

    @Test
    fun `a dialog of Compose's takes Back for a page only by a BackHandler in it, not to close by`() = runBlocking {
        val published = mutableListOf<List<Map<String, Any?>>>()
        val listener = object : UiSession.Listener {
            override fun published(session: UiSession, windows: List<Map<String, Any?>>) {
                published += windows
            }

            override fun ended(session: UiSession, reason: String) = Unit
        }
        val plugin = File("/plugins/Test.cs3")
        val session = UiSession(1, plugin, listener)
        val host = AndroidUiHost(WindowOwners(pluginIn = { plugin }, pluginOf = { null }, activity = { activity }))
        hooks(host)
        var isInside by mutableStateOf(false)
        host.open(session, plugin) {
            val screen = ComposeView(activity).apply {
                setContent {
                    Text("Settings")
                    Dialog({}, DialogProperties(dismissOnBackPress = false)) {
                        BackHandler(isInside) { isInside = false }
                        Text(if (isInside) "Inside" else "Please wait")
                    }
                }
            }
            ComponentDialog(activity).apply { setContentView(screen) }.show()
        }
        idle(1500)
        fun told() = published.last().map { it["takesBack"] }
        assertEquals(listOf(null, null), told())
        isInside = true
        idle(1500)
        assertEquals(listOf(null, true), told())
    }

    @Test
    fun `Back goes a step back in the screen as long as a BackHandler of it wants it`() = runBlocking {
        val published = mutableListOf<List<Map<String, Any?>>>()
        val listener = object : UiSession.Listener {
            override fun published(session: UiSession, windows: List<Map<String, Any?>>) {
                published += windows
            }

            override fun ended(session: UiSession, reason: String) = Unit
        }
        val plugin = File("/plugins/Test.cs3")
        val session = UiSession(1, plugin, listener)
        val host = AndroidUiHost(WindowOwners(pluginIn = { plugin }, pluginOf = { null }, activity = { activity }))
        hooks(host)
        var isInside by mutableStateOf(false)
        val dialog = ComponentDialog(activity)
        host.open(session, plugin) {
            dialog.setContentView(
                ComposeView(activity).apply {
                    setContent {
                        BackHandler(isInside) { isInside = false }
                        Text(if (isInside) "Inside" else "First")
                    }
                },
            )
            dialog.show()
        }
        idle(1500)
        fun told() = published.last().single().let { window ->
            @Suppress("UNCHECKED_CAST")
            listOf((window["root"] as Map<String, Any?>).all().firstNotNullOf { it["text"] }, window["takesBack"], window["stepsBack"])
        }
        fun back() = runBlocking {
            @Suppress("UNCHECKED_CAST")
            host.act(session, (published.last().single()["root"] as Map<String, Any?>)["id"] as Int, "close", null)
            idle(1500)
        }
        assertEquals(listOf("First", null, null), told())
        isInside = true
        idle(1500)
        assertEquals(listOf("Inside", true, null), told())
        back()
        assertEquals(listOf("First", null, 1), told())
        assertTrue(dialog.isShowing)
        back()
        assertEquals(false, dialog.isShowing)
    }

    @Test
    fun `a window that nobody asked for is kept by its words, though Compose has none before it is drawn`() {
        val kept = mutableListOf<List<String>>()
        val popups = object : Popups {
            override fun sort(plugin: File, holdsPage: Boolean, unseen: Boolean) = Sorting.Keep
            override fun sortPage(plugin: File) = Sorting.Keep
            override fun kept(plugin: File, titles: List<String>, added: String?) {
                kept += titles
            }

            override fun dropped(plugin: File, reason: String) = Unit
            override fun escaped(plugin: File, why: String) = Unit
        }
        val host = AndroidUiHost(WindowOwners(pluginIn = { File("/plugins/Test.cs3") }, pluginOf = { null }, activity = { activity }))
        host.attach(popups)
        hooks(host)
        for (words in listOf("Support us", "What is new")) {
            val screen = ComposeView(activity).apply { setContent { Text(words) } }
            ComponentDialog(activity).apply { setContentView(screen) }.show()
            idle(1500)
        }
        assertEquals(listOf("What is new", "Support us"), kept.last())
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Menu(opens: (Boolean) -> Unit) {
    ExposedDropdownMenuBox(expanded = false, opens) {
        OutlinedTextField(
            "1080p", {}, Modifier.menuAnchor(ExposedDropdownMenuAnchorType.PrimaryNotEditable), readOnly = true, label = { Text("Quality") },
        )
        ExposedDropdownMenu(expanded = false, { opens(false) }) { DropdownMenuItem({ Text("720p") }, { opens(false) }) }
    }
}
