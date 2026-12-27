// The rules by which a Compose screen becomes widgets follow Streamlah's engine-compose/src/main/kotlin/Mirror.kt (commit
// 24f3f89), GPL-3.0, where they serve computers. Changed for Android's own Compose, and in what names a control.

package dev.akash.cs3engine.android.ui

import android.graphics.Typeface
import android.os.SystemClock
import android.text.InputType
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.CompoundButton
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsConfiguration
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnitType
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Between the words that name one control. */
private const val BETWEEN = "  ·  "

/** Marks that only point on, at the end of a row. */
private val ARROWS = setOf("›", ">", "→", "❯", "»", "〉", "⟩", "▸", "▶")

/** What stands lower than this in a field, of its height, is written under it. */
private const val FOOT = 0.75f

/** Words of this size are a heading for all that comes, as the sheet has it. */
private const val HEADING_SP = 18f

/** The least height of a place to press, as Material has it. */
private const val FINGER_DP = 48f

/** A slider's range is taken as it is up to so many steps. */
private const val MOST_STEPS = 100_000f

/** So many readings in a row wait for a list to grow. */
private const val MOST_WAITS = 5

/** So long Compose has for what a press changes. What it then says is what counts. */
private const val ANSWERS_MS = 300L

/** Of what a control consists of, all that its widget shows. */
private val SHOWN = listOf(
    SemanticsProperties.Text,
    SemanticsProperties.EditableText,
    SemanticsProperties.InputText,
    SemanticsProperties.ToggleableState,
    SemanticsProperties.Selected,
    SemanticsProperties.ProgressBarRangeInfo,
    SemanticsProperties.Role,
    SemanticsProperties.ContentDescription,
    SemanticsProperties.Disabled,
    SemanticsProperties.Password,
    SemanticsProperties.Heading,
)

/** Of what can be done with it, all that makes it another widget. */
private val TAKEN = listOf(
    SemanticsActions.OnClick, SemanticsActions.OnLongClick, SemanticsActions.SetText, SemanticsActions.SetProgress,
)

/**
 * What a Compose screen tells screen readers (its semantics), as plain widgets: texts, buttons, switches, fields, sliders, and
 * the rows and columns around them. `UiTree` reads these and `UiActions` presses them as any extension's own, and a press goes
 * on to Compose. A widget stands for the same control as long as that is there, so that it keeps its number.
 */
internal class ComposeMirror(private val screen: View) {
    private val root = screen as RootForTest
    private val widgets = HashMap<String, View>()
    private var parts = emptyMap<Int, Part>()
    private var said = ""
    private var shown: View? = null

    /** What [makeRoom] has just seen: read next, with nothing in between. */
    private var fresh: Part? = null

    /** When what is shown is made anew all the same: after a press Compose may stay as it was, and a widget has moved. 0 for never. */
    private var checkAtMs = 0L

    /** A control or words, the widget for it, and where on the screen it stands. */
    private class Piece(val part: Part, val view: View, val bounds: Rect = part.bounds)

    /** Which widgets were needed this time. The others go. */
    private val used = HashSet<String>()

    private fun look(): Part? = Part.of(root.semanticsOwner.unmergedRootSemanticsNode, places())

    /** The ordinary views that stand in the screen, by where. Compose's own name for them is an inner one, as in [ComposeRoom]. */
    private fun places(): Map<*, *> {
        val group = screen as? ViewGroup ?: return emptyMap<Any, Any>()
        val views = (0 until group.childCount).map(group::getChildAt)
        val handler = views.firstOrNull { it.javaClass.name == "androidx.compose.ui.platform.AndroidViewsHandler" }
        return handler?.run { javaClass.getMethod("getLayoutNodeToHolder").invoke(this) } as Map<*, *>? ?: emptyMap<Any, Any>()
    }

    private val rooms = HashMap<Int, ComposeRoom>()
    private var waits = 0

    /** Gives every list room for more rows. True when one has more of it now, and the screen is worth a wait. */
    fun makeRoom(): Boolean {
        fresh = look()
        val all = fresh?.all()?.toList().orEmpty()
        rooms.keys.retainAll(all.mapTo(HashSet()) { it.id })
        val hasMore = all.fold(false) { changed, it -> ComposeRoom.give(it, rooms) || changed }
        // One that changes its look all the time loses its room each time, and the sheet would wait for ever.
        waits = if (hasMore && waits < MOST_WAITS) waits + 1 else 0
        return waits > 0
    }

    fun read(): View? {
        val top = fresh ?: look()
        fresh = null
        val says = StringBuilder().also { top?.tell(it) }.toString()
        val isDue = checkAtMs != 0L && SystemClock.uptimeMillis() >= checkAtMs
        if (isDue) checkAtMs = 0
        parts = top?.all().orEmpty().associateBy { it.id }
        if (says == said && !isDue) return shown
        said = says
        widgets.values.forEach { (it as? ViewGroup)?.removeAllViews() }
        used.clear()
        shown = top?.let(::build)
        widgets.keys.retainAll(used)
        return shown
    }

    /** Notes all that is shown of a part and of what lies in it. */
    private fun Part.tell(to: StringBuilder) {
        to.append(id).append('{')
        for (property in SHOWN) config.getOrNull(property)?.let { to.append(property.name).append('=').append(it).append(';') }
        for (action in TAKEN) if (action in config) to.append(action.name).append(';')
        if (place != null) to.append(System.identityHashCode(place)).append(';')
        bounds.run { to.append("$left,$top,$right") }
        children.forEach { it.tell(to) }
        to.append('}')
    }

    /** Whether [widget] is one of those that are shown. */
    fun has(widget: View): Boolean = generateSequence(widget) { it.parent as? View }.any { it === shown }

    // Presses.

    /**
     * Does [action] with the control [id], wherever that stands by now. One that the screen has lost meanwhile isn't pressed,
     * nor what stands in its place. The host reads the screen again after each press.
     */
    fun act(id: Int, action: (SemanticsConfiguration) -> Unit) {
        val target = look()?.let { parts[id]?.aimedAt(it) } ?: return
        action(target.config)
        checkAtMs = SystemClock.uptimeMillis() + ANSWERS_MS
    }

    fun click(id: Int) = act(id) { it.getOrNull(SemanticsActions.OnClick)?.action?.invoke() }

    private fun longClick(id: Int) = act(id) { it.getOrNull(SemanticsActions.OnLongClick)?.action?.invoke() }

    // Widgets.

    private inline fun <reified T : View> widget(part: Part, kind: String, make: () -> T): T {
        val key = "${part.id}:$kind"
        used += key
        return widgets[key] as? T ?: make().also { widgets[key] = it }
    }

    private fun build(part: Part): View? {
        val config = part.config
        return when {
            part.place != null -> widget(part, "place") { MirrorPlace(screen.context) }.apply { holder = part.place as View }
            part.isField -> if (SemanticsActions.SetText in config) field(part) else chosen(part)
            // A row of tabs is a choice too.
            part.isToggle -> toggle(part)
            SemanticsProperties.ProgressBarRangeInfo in config -> control(part, bar(part))
            part.isPressed && isBackground(part) -> null
            part.isPressed && part.controls.isEmpty() && (part.role == Role.Button || part.words.size <= 1) ->
                control(part, button(part, onOneLine(part.words)))
            part.isPressed -> group(part)
            part.ownWords.isNotEmpty() -> words(part)
            else -> group(part)
        }
    }

    /** What closes a sheet with a press beside it. SkyStream's own sheet has its × for that. */
    private fun isBackground(part: Part): Boolean =
        part.children.isEmpty() && part.bounds == Rect(0f, 0f, screen.width.toFloat(), screen.height.toFloat())

    /** [view], as able as [part] is. */
    private fun <T : View> control(part: Part, view: T): T {
        view.isEnabled = !part.isDisabled
        if (SemanticsActions.OnLongClick in part.config) {
            view.setOnLongClickListener {
                longClick(part.id)
                true
            }
        }
        return view
    }

    /** [first], and under it what else lies in [part]. */
    private fun with(part: Part, first: View, others: List<View>): View =
        if (others.isEmpty()) first else stacked(part, "with", listOf(first) + others)

    /**
     * A field, and under it what lies in it besides: buttons, and the words at its foot. Of the others the upper ones are its
     * label. One alone may be either, for a label stands where the words will be as long as there are none.
     */
    private fun field(part: Part): View {
        val value = part.value
        val (foot, names) = part.named().partition { it.bounds.center.y > part.bounds.top + part.bounds.height * FOOT }
        val field = control(part, widget(part, "field") { MirrorField(screen.context, this, part.id) }).apply {
            if (text.toString() != value) shows { setText(value) }
            contentDescription = names.firstOrNull()?.let(::written) ?: part.description
            hint = names.getOrNull(1)?.takeIf { value.isEmpty() }?.let(::written)
            inputType = InputType.TYPE_CLASS_TEXT or
                if (part.isSecret) InputType.TYPE_TEXT_VARIATION_PASSWORD else InputType.TYPE_TEXT_VARIATION_NORMAL
        }
        return with(part, field, part.controls.mapNotNull(::build) + foot.map(::text))
    }

    /** What is written in a field besides its value. A label may say the same as that. */
    private fun Part.named(): List<Part> = texts.filter { written(it) != value && written(it) != drawnValue }.ifEmpty { texts }

    private fun written(part: Part) = part.ownWords.joinToString(" ")

    /**
     * A field that takes no words. Its extension opens a menu with a press on it, or with the arrow in it. Without either it
     * only shows what is chosen, and what lies in it has a use of its own.
     */
    private fun chosen(part: Part): View {
        // The dots of a secret are no text to read, and the secret isn't either.
        val value = part.drawnValue
        val words = listOfNotNull(part.named().firstOrNull()?.let(::written), value.ifBlank { null }).distinct().joinToString(BETWEEN)
        val inside = part.controls
        val opensItself = part.role == Role.DropdownList || part.isMadePressable
        val arrow = inside.singleOrNull()?.takeIf { it.isPressed && !it.isToggle && it.words.isEmpty() && it.description == null }
        if (!opensItself && arrow == null) {
            val text = widget(part, "said") { TextView(screen.context) }.apply { text = words }
            return with(part, text, inside.mapNotNull(::build))
        }
        val button = widget(part, "chosen") { Button(screen.context) }.apply {
            text = words
            isEnabled = !(if (opensItself) part.isDisabled && !part.isMadePressable else arrow!!.isDisabled)
            setOnClickListener { click(if (opensItself) part.id else arrow!!.id) }
        }
        return with(part, button, if (arrow != null) emptyList() else inside.mapNotNull(::build))
    }

    private fun toggle(part: Part): View {
        val state = part.config.getOrNull(SemanticsProperties.ToggleableState)
        val view: CompoundButton = when (part.role) {
            Role.Switch -> widget(part, "switch") { MirrorSwitch(screen.context, this, part.id) }
            Role.RadioButton, Role.Tab -> widget(part, "radio") { MirrorRadioButton(screen.context, this, part.id) }
            // What is only pressed to be chosen may be pressed again, which a choice isn't.
            else -> widget(part, "check") { MirrorCheckBox(screen.context, this, part.id) }
        }
        control(part, view).isChecked =
            if (state != null) state == ToggleableState.On else part.config[SemanticsProperties.Selected]
        // A row that is chosen as a whole often holds a round box that says the same.
        val inside = part.controls.filterNot { it.isToggle && it.role == part.role && it.words.isEmpty() }
        val words = part.wordsAlone
        view.text = words.singleOrNull() ?: part.description?.takeIf { words.isEmpty() }.orEmpty()
        val row = if (words.size < 2) view else {
            val lines = listOf("title" to words[0], "line" to words.drop(1).joinToString(BETWEEN))
            titled(part, lines.map { (kind, line) -> widget(part, kind) { TextView(screen.context) }.apply { text = line } }, view)
        }
        return with(part, row, inside.mapNotNull(::build))
    }

    /** A switch without words of its own behind its [title] and one line at most, which is how the sheet draws a row for it. */
    private fun titled(part: Part, words: List<TextView>, toggle: CompoundButton): View =
        stacked(part, "titled", twoLines(words) + toggle).apply { orientation = LinearLayout.HORIZONTAL }

    private fun twoLines(words: List<TextView>): List<TextView> {
        if (words.size > 2) words[1].text = words.drop(1).joinToString(BETWEEN) { it.text }
        return words.take(2)
    }

    private fun stacked(part: Part, kind: String, views: List<View>): LinearLayout =
        widget(part, kind) { LinearLayout(screen.context) }.apply {
            orientation = LinearLayout.VERTICAL
            for (view in views) {
                (view.parent as? ViewGroup)?.removeView(view)
                addView(view)
            }
        }

    private fun bar(part: Part): View {
        val info = part.config[SemanticsProperties.ProgressBarRangeInfo]
        if (SemanticsActions.SetProgress !in part.config) {
            val style = android.R.attr.progressBarStyleHorizontal
            return widget(part, "progress") { ProgressBar(screen.context, null, style) }.apply {
                isIndeterminate = info == ProgressBarRangeInfo.Indeterminate
                val scale = BarScale.of(info)
                max = scale.max
                progress = scale.stepOf(info.current)
            }
        }
        return widget(part, "slider") { MirrorSlider(screen.context, this, part.id) }.apply {
            scale = BarScale.of(info)
            contentDescription = part.description
            shows {
                max = scale.max
                progress = scale.stepOf(info.current)
            }
        }
    }

    /** The [words] on a button. A mark belongs to the word beside it, and one that only points on goes. */
    private fun onOneLine(words: List<String>): String {
        val said = words.filterNot { it.trim() in ARROWS }.ifEmpty { words }
        fun isMark(word: String) = word.none(Char::isLetterOrDigit)
        return said.reduceIndexedOrNull { i, line, word ->
            line + (if (isMark(said[i - 1]) || isMark(word)) " " else BETWEEN) + word
        }.orEmpty()
    }

    private fun button(part: Part, words: String): View {
        val view = if (words.isEmpty()) {
            widget(part, "icon") { ImageButton(screen.context) }.apply { contentDescription = part.description }
        } else {
            widget(part, "button") { Button(screen.context) }.apply { text = words }
        }
        return view.apply { setOnClickListener { click(part.id) } }
    }

    /** Words, and under them a button for each link in them. */
    private fun words(part: Part): View {
        val text = control(part, text(part))
        val links = part.config[SemanticsProperties.Text].flatMap { all ->
            all.getLinkAnnotations(0, all.length).sortedBy { it.start }.map { all.text.substring(it.start, it.end) }
        }
        val inside = part.children.filter { it.isControl }
        return with(part, text, inside.mapIndexed { i, it -> button(it, if (inside.size == links.size) links[i] else "") })
    }

    private fun text(part: Part): TextView = widget(part, "text") { TextView(screen.context) }.apply {
        text = written(part)
        // Whatever it opened the last time.
        setOnClickListener(null)
        val layouts = ArrayList<TextLayoutResult>()
        part.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(layouts)
        val style = layouts.firstOrNull()?.layoutInput?.style
        textSize = style?.fontSize?.takeIf { it.type == TextUnitType.Sp }?.value ?: 14f
        val isBold = SemanticsProperties.Heading in part.config ||
            (style?.fontWeight ?: FontWeight.Normal) >= FontWeight.SemiBold
        typeface = if (isBold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
    }

    // Rows and columns.

    /**
     * What lies in [part]. One thing alone gives way to itself, unless it's pressed as a whole. Compose says nothing of a row
     * or a column, only where each thing stands.
     */
    private fun group(part: Part): View? {
        val all = withoutCovers(part.ordered.mapNotNull { child -> build(child)?.let { Piece(child, it) } })
        val pieces = withTitledToggles(withNamedSliders(withoutMarks(all)))
        if (part.isPressed) return pressed(part, pieces)
        if (pieces.size < 2) return pieces.firstOrNull()?.view
        val lines = lines(pieces)
        if (lines.size == 1) return stacked(part, "row", pieces.map { it.view }).apply { orientation = LinearLayout.HORIZONTAL }
        // What stands side by side on one line gets a row of its own, as a bar at the top.
        return stacked(part, "column", lines.map { line ->
            if (line.size == 1) return@map line[0].view
            stacked(line[0].part, "band", line.map { it.view }).apply { orientation = LinearLayout.HORIZONTAL }
        })
    }

    /** What stands side by side, one behind the other. */
    private fun lines(pieces: List<Piece>): List<List<Piece>> {
        val lines = ArrayList<MutableList<Piece>>()
        for (piece in pieces) {
            val last = lines.lastOrNull()
            if (last != null && piece.bounds.isBeside(last.last().bounds)) last += piece else lines += mutableListOf(piece)
        }
        return lines
    }

    /** Without what lies over another piece only to take the press for it, as over a field that isn't to be written in. */
    private fun withoutCovers(pieces: List<Piece>): List<Piece> = pieces.filterNot { cover ->
        val part = cover.part
        val isBare = cover.view is ImageButton && part.description == null
        val under = if (isBare) pieces.find { isText(it.view) && it.part.bounds.center in part.bounds } else null
        under?.view?.setOnClickListener { click(part.id) }
        under != null
    }

    /**
     * A card or a row that is pressed as a whole. The sheet gives a press to words alone: a switch in it does what the press
     * does, and any other control stands behind the words.
     */
    private fun pressed(part: Part, pieces: List<Piece>): View {
        val (words, others) = pieces.partition { wordsOnly(it.view).isNotEmpty() }
        if (words.isEmpty() && others.size == 1 && toggleIn(others[0].view) != null) return others[0].view
        val texts = words.flatMap { wordsOnly(it.view) }
        val card = control(part, stacked(part, "card", twoLines(texts)))
        card.setOnClickListener { click(part.id) }
        card.contentDescription = part.ownDescription
        if (others.isEmpty()) return card
        return stacked(part, "column", (if (texts.isEmpty()) emptyList() else listOf(card)) + others.map { it.view })
    }

    private fun Rect.isBeside(other: Rect) =
        (left >= other.right - ROUNDING || right <= other.left + ROUNDING) && top < other.bottom && other.top < bottom

    /** Without marks beside words: one that only points on goes, any other joins the nearest words on its line, or those under it. */
    private fun withoutMarks(pieces: List<Piece>): List<Piece> {
        if (pieces.size < 2 || pieces.all { isMark(it.view) }) return pieces
        val gone = HashSet<Piece>()
        for ((index, piece) in pieces.withIndex()) {
            if (!isMark(piece.view)) continue
            val mark = (piece.view as TextView).text.trim().toString()
            fun far(other: Piece) = max(other.bounds.left - piece.bounds.right, piece.bounds.left - other.bounds.right)
            val named = pieces.filter { !isMark(it.view) && wordsOnly(it.view).isNotEmpty() }
            val beside = named.filter { it.bounds.isBeside(piece.bounds) }.minByOrNull(::far)
            val hasLine = pieces.any { it !== piece && it.bounds.isBeside(piece.bounds) }
            val words = beside ?: if (hasLine) null else pieces.getOrNull(index + 1)?.takeIf { it in named }
            if (mark !in ARROWS && mark.isNotEmpty()) {
                val text = wordsOnly((words ?: continue).view).first()
                text.text = if (pieces.indexOf(words) < index) "${text.text} $mark" else "$mark ${text.text}"
            }
            gone += piece
        }
        return pieces - gone
    }

    /** An emoji or an arrow. Not a large or bold one: a "–" stands where a figure will be. */
    private fun isMark(view: View): Boolean {
        if (!isText(view)) return false
        val text = view as TextView
        return text.text.none(Char::isLetterOrDigit) && text.typeface?.isBold != true && text.textSize < HEADING_SP * scale
    }

    private fun isText(view: View) = view.javaClass == TextView::class.java

    /** The words of what consists of nothing else, or nothing. */
    private fun wordsOnly(view: View): List<TextView> = when {
        view.hasOnClickListeners() -> emptyList()
        isText(view) -> listOf(view as TextView)
        view is LinearLayout -> {
            val inside = (0 until view.childCount).map { wordsOnly(view.getChildAt(it)) }
            if (inside.any { it.isEmpty() }) emptyList() else inside.flatten()
        }
        else -> emptyList()
    }

    /**
     * The words before a slider name it: those at the beginning of the line over it, or a title over that one. The figure that is
     * written beside it is its own, and doesn't stand there again.
     */
    private fun withNamedSliders(pieces: List<Piece>): List<Piece> {
        val gone = HashSet<Piece>()
        for ((index, piece) in pieces.withIndex()) {
            val slider = piece.view as? MirrorSlider ?: continue
            val figure = slider.progress.toString()
            fun words(place: Int) = pieces.getOrNull(place)?.takeIf { it !in gone }?.let { wordsOnly(it.view) }.orEmpty()
            fun isFigure(place: Int) = words(place).run { isNotEmpty() && all { it.text.trim().toString() == figure } }
            if (isFigure(index + 1)) gone += pieces[index + 1]
            if (isFigure(index - 1)) gone += pieces[index - 1]
            val over = lines((pieces.subList(0, index) - gone).takeLastWhile { wordsOnly(it.view).isNotEmpty() })
            val (title, name) = List(2) { over.getOrNull(over.size - 2 + it)?.let { line -> wordsOnly(line[0].view).first() } }
            val isTitled = title != null && name != null && title.textSize > name.textSize && title.textSize < HEADING_SP * scale
            (if (isTitled) title else name)?.let { slider.contentDescription = it.text }
        }
        return pieces - gone
    }

    private val scale get() = screen.resources.displayMetrics.scaledDensity

    private fun toggleIn(view: View): CompoundButton? =
        view as? CompoundButton ?: (view as? LinearLayout)?.run { getChildAt(childCount - 1) as? CompoundButton }

    /** A switch, a box or a choice without words of its own, as Material's are, has those that stand beside it. */
    private fun withTitledToggles(pieces: List<Piece>): List<Piece> {
        val gone = HashSet<Piece>()
        val titled = HashMap<Piece, Piece>()
        for ((index, piece) in pieces.withIndex()) {
            val toggle = piece.view as? CompoundButton ?: continue
            if (toggle.text.isNotEmpty()) continue
            val before = { wordsBeside(piece, pieces.subList(0, index).asReversed() - gone).asReversed() }
            val behind = { wordsBeside(piece, pieces.subList(index + 1, pieces.size)) }
            val words = if (hasWordsBefore(piece, pieces)) before().ifEmpty(behind) else behind().ifEmpty(before)
            if (words.isEmpty()) continue
            gone += words
            val bounds = words.fold(piece.bounds) { all, it -> all.with(it.bounds) }
            val row = titled(piece.part, words.flatMap { wordsOnly(it.view) }, toggle)
            titled[piece] = Piece(piece.part, row, bounds)
        }
        return (pieces - gone).map { titled[it] ?: it }
    }

    /** A switch stands behind its words and a box before them, unless a line of several tells by its beginning or its end. */
    private fun hasWordsBefore(toggle: Piece, pieces: List<Piece>): Boolean {
        val line = pieces.filter { it === toggle || it.bounds.isBeside(toggle.bounds) }
        fun isBare(piece: Piece) = (piece.view as? CompoundButton)?.text?.isEmpty() == true
        if (line.count(::isBare) > 1 && isBare(line.first()) != isBare(line.last())) return isBare(line.last())
        return toggle.view is MirrorSwitch
    }

    /**
     * Of [others], the nearest first, the words on one side of [toggle]. A heading over its row stands on that side as well:
     * so it's those in the smallest layout around the toggle that has words. Where that is no row, and holds more, it's those
     * that begin or end where the toggle does, or have it in their middle.
     */
    private fun wordsBeside(toggle: Piece, others: List<Piece>): List<Piece> {
        val at = toggle.bounds
        val near = others.firstOrNull() ?: return emptyList()
        val row = layoutsAround(near).toSet().let { around -> layoutsAround(toggle).firstOrNull { it in around } }
        val run = others.takeWhile {
            (it.bounds.left >= at.right - ROUNDING || it.bounds.right <= at.left + ROUNDING) &&
                wordsOnly(it.view).isNotEmpty() && row in layoutsAround(it)
        }
        var room: Rect? = null
        val rooms = run.map { piece -> (room?.with(piece.bounds) ?: piece.bounds).also { room = it } }
        // Material gives a small control the place of a finger, and a row begins and ends where that does.
        val finger = max(0f, FINGER_DP * screen.resources.displayMetrics.density - at.height) / 2
        fun isOff(rect: Rect) = minOf(
            abs(rect.center.y - at.center.y),
            minOf(abs(rect.top - at.top), abs(rect.top - at.top + finger)),
            minOf(abs(rect.bottom - at.bottom), abs(rect.bottom - at.bottom - finger)),
        )
        val beside = rooms.indices.filter { rooms[it].isBeside(at) }
        val whole = beside.lastOrNull()?.takeIf { it == run.lastIndex && isOff(rooms[it]) <= 2 * ROUNDING }
        val last = whole ?: beside.minByOrNull { isOff(rooms[it]) } ?: return emptyList()
        return run.take(last + 1)
    }

    private fun layoutsAround(piece: Piece) = generateSequence(piece.part.node.layoutInfo.parentInfo) { it.parentInfo }

    private fun Rect.with(other: Rect) =
        Rect(min(left, other.left), min(top, other.top), max(right, other.right), max(bottom, other.bottom))
}

/**
 * How a bar's range is counted in whole steps. Whole numbers (a count, seconds) stay as the extension shows them. [tick] is how
 * far apart the places are at which it stops, 0 where it stops anywhere.
 */
internal class BarScale(private val from: Float, private val size: Float, val max: Int, private val isExact: Boolean, private val tick: Float) {
    fun stepOf(value: Float): Int = if (isExact) value.roundToInt() else ((value - from) / size * max).roundToInt()

    /** What [step] stands for, seen from [before]: it goes on by one tick at least, or a slider with few would never move. */
    fun valueOf(step: Int, before: Int): Float {
        val value = value(step)
        if (tick <= 0f || step == before) return value
        val ticks = ((value - from) / tick).roundToInt()
        val was = ((value(before) - from) / tick).roundToInt()
        val next = if (ticks != was) ticks else if (step > before) was + 1 else was - 1
        return (from + next * tick).coerceIn(from, from + size)
    }

    private fun value(step: Int): Float =
        if (isExact) step.toFloat().coerceIn(from, from + size) else from + step.toFloat() / max * size

    companion object {
        fun of(info: ProgressBarRangeInfo): BarScale {
            val from = info.range.start
            val to = info.range.endInclusive
            val size = (to - from).takeIf { it > 0f } ?: 1f
            val tick = if (info.steps > 0) size / (info.steps + 1) else 0f
            // A slider from 0 to 1 has no whole number between its ends, nor has one that stops at every half. A short one
            // without stops may be for either: what it holds tells.
            val isWhole = from >= 0f && from % 1f == 0f && to % 1f == 0f && to in 2f..MOST_STEPS
            val isExact = isWhole && if (tick > 0f) tick.isWhole() else size > 10f || size > 2f && info.current.isWhole()
            val max = if (isExact) to.toInt() else if (info.steps > 0) info.steps + 1 else 100
            return BarScale(from, size, max, isExact, tick)
        }

        private fun Float.isWhole() = abs(this - roundToInt()) < 0.001f
    }
}
