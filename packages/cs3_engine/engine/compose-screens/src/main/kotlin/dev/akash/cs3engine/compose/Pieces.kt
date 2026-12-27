package dev.akash.cs3engine.compose

/** A page as the app is to draw it: words, controls and groups, without looks. Read from the nodes after each change. */
internal sealed class Piece {
    /** Its share of its row, or null. */
    var share: Float? = null

    class Text(val node: Node, val text: String, val heading: Boolean, val small: Boolean) : Piece()

    /** A button with [words], or with none an icon button called [name]. */
    class Button(val node: Node, val words: String?, val name: String?, val enabled: Boolean, val onClick: () -> Unit) : Piece()

    class Image(val node: Node, val name: String) : Piece()
    class Check(val node: Node, val toggle: Toggle, val onClick: (() -> Unit)?) : Piece()
    class Slider(val node: Node, val slide: Slide, var name: String? = null) : Piece()
    class Input(val node: Node, val field: Field, val hint: String?) : Piece()
    class Own(val part: OwnView) : Piece()

    /** [tap]: the whole of it takes a tap. [tile]: it's the words of a group that has controls too. */
    class Group(val node: Node, val row: Boolean, val pieces: List<Piece>, val tap: Tap? = null, val tile: Boolean = false) : Piece()
}

/** Reads a page's nodes into [Piece]s, and finds its open dialogs. */
internal class PageReader {
    val alerts = ArrayList<Node>()

    /** A layout around that takes a tap: a toggle with no callback of its own does what it does. */
    private class Around(val tap: Tap) {
        var taken = false
    }

    fun read(nodes: List<Node>): List<Piece> = nodes.flatMap { read(it, inRow = false, around = null) }

    private fun read(node: Node, inRow: Boolean, around: Around?): List<Piece> {
        val pieces = when (val part = node.part) {
            null -> layout(node, around)
            is Words -> words(node, part)
            is Picture -> picture(node, part)
            is Press -> listOf(button(node, part, around))
            is Toggle -> listOf(check(node, part, around))
            is Slide -> listOf(Piece.Slider(node, part))
            is Field -> field(node, part, inRow, around)
            is FieldSlot -> emptyList()
            is OwnView -> listOf(Piece.Own(part))
            is Alert -> {
                alerts += node
                emptyList()
            }
        }
        (node.width as? Width.Share)?.let { width -> pieces.singleOrNull()?.share = width.weight }
        return pieces
    }

    private fun words(node: Node, words: Words): List<Piece> {
        if (words.text.isBlank()) return emptyList()
        val piece = Piece.Text(node, words.text, words.weight >= SEMI_BOLD || (words.sp ?: 0f) >= HEADING_SP, node.width == Width.Fixed)
        val tap = node.tap ?: return listOf(piece)
        return listOf(tapped(node, listOf(piece), tap, row = true))
    }

    private fun picture(node: Node, picture: Picture): List<Piece> {
        val name = picture.description?.takeIf { it.isNotBlank() }
        node.tap?.let { return listOf(Piece.Button(node, null, name, it.enabled, it.onClick)) }
        return listOfNotNull(name?.let { Piece.Image(node, it) })
    }

    private fun check(node: Node, toggle: Toggle, around: Around?): Piece {
        val change = toggle.onChange
        if (change != null) return Piece.Check(node, toggle) { change(!toggle.checked) }
        if (around == null) return Piece.Check(node, toggle, null)
        around.taken = true
        return Piece.Check(node, toggle.copy(enabled = toggle.enabled && around.tap.enabled), around.tap.onClick)
    }

    private fun button(node: Node, press: Press, around: Around?): Piece {
        val inside = node.children.flatMap { read(it, inRow = true, around) }
        val words = inside.texts().joinToString(" ") { it.text.trim() }
        return Piece.Button(node, words.ifEmpty { null }, inside.names().firstOrNull(), press.enabled, press.onClick)
    }

    private fun field(node: Node, field: Field, inRow: Boolean, around: Around?): List<Piece> {
        fun part(part: Field.Part) = node.children.filter { (it.part as? FieldSlot)?.part == part }
            .flatMap { slot -> slot.children.flatMap { read(it, inRow = false, around) } }
        val label = part(Field.Part.Label).texts().firstOrNull()
        val hint = part(Field.Part.Placeholder).texts().joinToString(" ") { it.text }.ifEmpty { null }
        val beside = part(Field.Part.Beside).filterNot { it is Piece.Image || it is Piece.Text && isSign(it.text) }
        val pieces = listOfNotNull(label?.let { Piece.Text(it.node, it.text, heading = false, small = false) }) +
            Piece.Input(node, field, hint) + beside + part(Field.Part.Supporting)
        if (pieces.size == 1 || !inRow) return pieces
        return listOf(Piece.Group(node, row = false, pieces))
    }

    private fun layout(node: Node, around: Around?): List<Piece> {
        val tap = node.tap
        val own = tap?.let(::Around)
        val row = node.layout == Layout.Row
        var pieces = node.children.flatMap { read(it, inRow = row, around = own ?: around) }
        if (node.layout != Layout.Column) pieces = signs(pieces)
        pieces = sliders(pieces)
        // A toggle did what the tap around it does: the two are one.
        if (tap != null && own?.taken != true) return listOfNotNull(pieces.takeIf { it.isNotEmpty() }?.let { tapped(node, it, tap, row) })
        if (row || own?.taken == true) pieces = toggleRow(pieces)
        return when (pieces.size) {
            0 -> emptyList()
            // One thing in a layout of its own is that thing, and stands where the layout does.
            1 -> listOf(sized(node, pieces.single()))
            else -> listOf(Piece.Group(node, row, pieces))
        }
    }

    /** A lone text in a box of a fixed size is a badge beside other words. */
    private fun sized(node: Node, piece: Piece): Piece =
        if (piece is Piece.Text && node.width == Width.Fixed) Piece.Text(piece.node, piece.text, piece.heading, small = true) else piece

    /** What [node], which takes a tap, holds: a button, a row that opens something, or words that take the tap beside controls. */
    private fun tapped(node: Node, pieces: List<Piece>, tap: Tap, row: Boolean): Piece {
        val texts = pieces.texts()
        val controls = pieces.controls()
        if (controls.isEmpty()) {
            val only = texts.singleOrNull()
            return when {
                texts.isEmpty() || only != null && isSign(only.text) ->
                    Piece.Button(node, null, pieces.names().firstOrNull() ?: only?.text?.trim() ?: tap.label, tap.enabled, tap.onClick)
                only != null && node.width != Width.Full && node.width !is Width.Share -> Piece.Button(node, only.text.trim(), null, tap.enabled, tap.onClick)
                else -> Piece.Group(node, row, twoLines(texts), tap)
            }
        }
        if (texts.isEmpty()) return Piece.Group(node, row, if (row) toggleRow(pieces) else pieces)
        return Piece.Group(node, row, listOf(Piece.Group(node, false, twoLines(texts), tap, tile = true).also { it.share = 1f }) + controls)
    }

    /** One toggle and words beside it: a title, and the other words in one line under it, which is what the app draws as a toggle's row. */
    private fun toggleRow(pieces: List<Piece>): List<Piece> {
        val controls = pieces.controls()
        val texts = pieces.texts()
        if (controls.singleOrNull() !is Piece.Check || texts.isEmpty()) return pieces
        return twoLines(texts) + controls
    }

    private fun twoLines(texts: List<Piece.Text>): List<Piece.Text> =
        if (texts.size <= 2) texts else listOf(texts[0], texts[1].let { Piece.Text(it.node, texts.drop(1).joinToString("  ·  ") { t -> t.text.trim() }, false, false) })

    /**
     * A row's signs: an arrow that only points on goes (the app draws its own), any other sign goes to the words after it
     * ("🔔 Sounds"), and letters in a small box before them go. (The arrows' rule is Streamlah's, GPL-3.0, commit 24f3f89,
     * engine-compose's Mirror.kt.)
     */
    private fun signs(pieces: List<Piece>): List<Piece> {
        if (pieces.size < 2) return pieces
        val out = ArrayList<Piece>()
        var before = ""
        for ((i, piece) in pieces.withIndex()) {
            if (piece is Piece.Text) {
                val text = piece.text.trim()
                if (text in POINTERS) continue
                val wordsFollow = i + 1 < pieces.size && firstText(pieces[i + 1])?.let { !isSign(it.text) } == true
                if (wordsFollow && isSign(text)) {
                    before += "$text "
                    continue
                }
                if (wordsFollow && piece.small && text.length <= 3) continue
            }
            out += if (before.isEmpty()) piece else withBefore(piece, before)
            before = ""
        }
        return out
    }

    /** The text [piece] begins with, when it is words alone. */
    private fun firstText(piece: Piece): Piece.Text? = when (piece) {
        is Piece.Text -> piece
        is Piece.Group -> piece.pieces.firstOrNull()?.takeIf { piece.tap == null }?.let(::firstText)
        else -> null
    }

    private fun withBefore(piece: Piece, before: String): Piece = when (piece) {
        is Piece.Text -> Piece.Text(piece.node, before + piece.text, piece.heading, piece.small)
        is Piece.Group -> Piece.Group(piece.node, piece.row, listOf(withBefore(piece.pieces[0], before)) + piece.pieces.drop(1))
        else -> piece
    }.also { it.share = piece.share }

    /** A slider is called by the first words before it. Its own number beside it goes: the app writes that at the slider. */
    private fun sliders(pieces: List<Piece>): List<Piece> {
        if (pieces.none { it is Piece.Slider && it.name == null }) return pieces
        val out = ArrayList<Piece>()
        var number: String? = null
        for (piece in pieces) {
            val isNumber = piece is Piece.Text && piece.text.trim() == number
            number = null
            if (isNumber) continue
            if (piece is Piece.Slider && piece.name == null) {
                number = Scale(piece.slide).position(piece.slide.value).toString()
                out.removeLastOrNull()?.let { before -> without(before, number)?.let(out::add) }
                piece.name = out.lastOrNull { it.texts().isNotEmpty() }?.texts()?.first()?.text
            }
            out += piece
        }
        return out
    }

    /** [piece] without [number], which it is, or which its row ends with. */
    private fun without(piece: Piece, number: String): Piece? {
        fun isNumber(piece: Piece) = piece is Piece.Text && piece.text.trim() == number
        if (isNumber(piece)) return null
        if (piece !is Piece.Group || !piece.row || piece.tap != null || !isNumber(piece.pieces.last())) return piece
        val rest = piece.pieces.dropLast(1)
        return (rest.singleOrNull() ?: Piece.Group(piece.node, row = true, rest)).also { it.share = piece.share }
    }

    private fun List<Piece>.texts(): List<Piece.Text> = flatMap { it.texts() }

    private fun Piece.texts(): List<Piece.Text> = when (this) {
        is Piece.Text -> listOf(this)
        is Piece.Group -> pieces.texts()
        else -> emptyList()
    }

    private fun List<Piece>.names(): List<String> = flatMap {
        when (it) {
            is Piece.Image -> listOf(it.name)
            is Piece.Group -> it.pieces.names()
            else -> emptyList()
        }
    }

    /** The things in [this] that take a press or a word: a group that takes a tap is one. */
    private fun List<Piece>.controls(): List<Piece> = flatMap {
        when (it) {
            is Piece.Text, is Piece.Image -> emptyList()
            is Piece.Group -> if (it.tap != null) listOf(it) else it.pieces.controls()
            else -> listOf(it)
        }
    }

    companion object {
        private const val SEMI_BOLD = 600
        private const val HEADING_SP = 18f

        /** Signs that say "this opens something". */
        private val POINTERS = setOf("›", ">", "→", "❯", "»", "▸", "▶", "⟩", "➔", "➜", "▾", "▼", "⌄", "˅", "⏷", "⯆")

        /** No letter and no digit, in any script. */
        fun isSign(text: String): Boolean = text.isNotBlank() && text.codePoints().noneMatch(Character::isLetterOrDigit)
    }
}
