package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.TrackOutput
import java.io.EOFException

/**
 * What the header of a stream says in "indx" (OpenDML): its pieces lie in stretches, and each of these has an index "ix##" of
 * its own somewhere in the file, at one of [places] and so many bytes long. [before] is how much of the stream lies before
 * each stretch, and at last how much there is in all: pieces, or bytes of a sound that counts them.
 *
 * ffmpeg ends each part of a file with a stretch of every stream, one index beside the other. VirtualDub writes all of them
 * at the end of the file, stream after stream, for 8192 pieces each.
 */
internal class SuperIndex(val places: LongArray, val sizes: LongArray, val before: LongArray) {
    val all: Long get() = before.last()

    /** The stretch in which it goes on behind the first [units]. */
    fun stretchAt(units: Long): Int = places.indices.lastOrNull { before[it] <= units } ?: 0

    /** Whether one index begins right where the last one ends. */
    fun isBeside(stretch: Int) = places[stretch] == places[stretch - 1] + sizes[stretch - 1]
}

/** The super index between [at] and [end] of a [header]. Null where there is none that makes sense. It counts [unit] bytes as one. */
internal fun superIndexIn(header: ByteArray, at: Int, end: Int, unit: Long = 1): SuperIndex? {
    // Four numbers for each entry, and each is the place of an index.
    if (end - at < SUPER_HEAD || header.number(at) != 4L) return null
    val count = header.number(at + 4)
    if (count !in 1..(end - at - SUPER_HEAD) / SUPER_ENTRY) return null
    val places = LongArray(count.toInt())
    val sizes = LongArray(places.size)
    val before = LongArray(places.size + 1)
    for (i in places.indices) {
        val entry = at + SUPER_HEAD + i * SUPER_ENTRY
        places[i] = header.place(entry)
        sizes[i] = header.number(entry + 8)
        before[i + 1] = before[i] + header.number(entry + 12) * unit
    }
    return SuperIndex(places, sizes, before)
}

/**
 * Calls [onPiece] for each piece of a stretch, by its [index], all of an "ix##": where the piece lies with its name and its
 * size, how many bytes it has, and whether it is a key frame.
 *
 * @return false for something else than such an index.
 */
internal fun eachPieceIn(index: ByteArray, onPiece: (place: Long, size: Long, isKey: Boolean) -> Unit): Boolean {
    if (index.size < INDEX_HEAD || index.name(0).let { !it.startsWith("ix") && !it.endsWith("ix") }) return false
    val numbers = index[8].toInt()
    if (numbers !in 2..3 || index[9] != 0.toByte() || index[11] != OF_PIECES) return false
    val base = index.place(20)
    val count = minOf(index.number(12), (index.size - INDEX_HEAD) / (4L * numbers)).toInt()
    if (base < 0) return false
    for (i in 0..<count) {
        val entry = INDEX_HEAD + i * 4 * numbers
        val size = index.number(entry + 4)
        // It names the place of what is in the piece.
        onPiece(base + index.number(entry) - 8, size and 0x7fffffff, size and 0x80000000 == 0L)
    }
    return true
}

private const val SUPER_HEAD = 24
private const val SUPER_ENTRY = 16
private const val INDEX_HEAD = 32
private const val OF_PIECES: Byte = 1

/** A sound of a film in parts: its [index], and how long a piece of it lasts or a byte. */
internal class PartedSound(val index: SuperIndex, val unitUs: Double, val countsPieces: Boolean)

/**
 * A key frame behind the first list. [picture] is its number and [before] how much of each sound lies before it. Those that
 * nothing tells of aren't there.
 */
internal class Stop(val place: Long, val picture: Long, val timeUs: Long, val before: Map<Int, Long>)

/** What a jump to a time leads to. */
internal sealed interface Goal {
    /** Something in the first list, which Media3 reads. */
    data object First : Goal

    class At(val stop: Stop, val next: Stop?) : Goal

    /** Nobody knows before this has been read. */
    class Unread(val indexes: Indexes) : Goal
}

/** The indexes of some [stretches] of the picture and of the sounds beside them, in the order in which they lie in the file. */
internal class Indexes(val stretches: IntRange, val all: List<Index>) {
    class Index(val stream: Int, val stretch: Int, val place: Long, val size: Int) {
        /** Null for one that can't be read. */
        var bytes: ByteArray? = null
    }

    var read = 0
    val next: Index? get() = all.getOrNull(read)
}

/**
 * From where a film goes on behind its first list, which ends before [from] and has [firstPictures] of the picture's pieces.
 * That is the stream [pictured], and each of them lasts [pictureUs].
 *
 * The [index] in the film's header says only where the indexes of its stretches lie. Reading one costs a request, so that
 * waits until somebody jumps into that stretch or plays into it. Then the places are kept from which it can go on, two in a
 * second at most, and nothing else of it.
 *
 * One that is broken counts as read, and has no such place. A jump into it goes back to the last one before it.
 */
internal class Stops(
    private val pictured: Int,
    private val index: SuperIndex,
    private val pictureUs: Double,
    private val sounds: Map<Int, PartedSound>,
    private val from: Long,
    private val firstPictures: Long,
    private val length: Long,
) {
    /** The key frames of a stretch, and what of the sounds lies before each of them. */
    private class Stretch(val places: LongArray, val pictures: LongArray, val before: Map<Int, LongArray>)

    /** Null for those that nobody has read. The seek map asks on another thread than the one that reads. */
    @Volatile
    private var known = arrayOfNulls<Stretch>(index.places.size)

    /** Whether the stretches of all streams end together, and each index comes before what the next one is of. */
    private val isByPart = sounds.values.all { it.index.places.size == index.places.size } && index.places.indices.drop(1).all { i ->
        val all = sounds.values.map { it.index } + index
        all.maxOf { it.places[i - 1] } < all.minOf { it.places[i] }
    }

    fun goalOf(timeUs: Long): Goal {
        // Times are rounded down.
        val picture = ((timeUs + 1) / pictureUs).toLong()
        if (picture < firstPictures) return Goal.First
        var i = index.stretchAt(picture)
        while (i >= 0 && index.before[i + 1] > firstPictures) {
            val stretch = known[i] ?: return Goal.Unread(indexesFrom(i))
            val last = stretch.places.indices.lastOrNull { fromUs(stretch, it) <= timeUs }
            if (last != null) {
                return Goal.At(stop(stretch, last), if (last + 1 < stretch.places.size) stop(stretch, last + 1) else null)
            }
            i--
        }
        return Goal.First
    }

    /** Mostly a sound lies a bit before its picture in the file. From here on hardly anything is missing of any of them. */
    private fun fromUs(stretch: Stretch, i: Int): Long {
        val soundsUs = stretch.before.maxOfOrNull { (stream, before) -> before[i] * sounds.getValue(stream).unitUs } ?: 0.0
        return maxOf(timeOf(stretch, i), soundsUs.toLong() - HARDLY_ANY_US)
    }

    private fun timeOf(stretch: Stretch, i: Int) = (stretch.pictures[i] * pictureUs).toLong()

    private fun stop(stretch: Stretch, i: Int) =
        Stop(stretch.places[i], stretch.pictures[i], timeOf(stretch, i), stretch.before.mapValues { (_, before) -> before[i] })

    /** What has to be read before the picture's piece of this number, for its key frames. Null where that is known. */
    fun missingFor(picture: Long): Indexes? =
        if (picture >= index.all) null else index.stretchAt(picture).takeIf { known[it] == null }?.let(::indexesFrom)

    fun isKeyFrame(place: Long) = known.any { it != null && it.places.binarySearch(place) >= 0 }

    /** How long the index is that lies at a place. */
    private val sizes = HashMap<Long, Long>().also {
        for (all in sounds.values.map { sound -> sound.index } + index) for (i in all.places.indices) it[all.places[i]] = all.sizes[i]
    }

    /** The end of all indexes that lie one behind the other from [place] on. */
    fun behindIndexes(place: Long): Long {
        var end = place
        while (true) end += sizes[end]?.takeIf { it > 0 } ?: return end
    }

    /** The index of the stretch [first], those of the picture right behind it, and those of the sounds of that time. */
    private fun indexesFrom(first: Int): Indexes {
        var last = first
        while (last + 1 < known.size && known[last + 1] == null && index.isBeside(last + 1) &&
            index.places[last + 1] + index.sizes[last + 1] - index.places[first] <= AT_ONCE
        ) {
            last++
        }
        val all = (first..last).map { Triple(pictured, it, index) } + sounds.flatMap { (stream, sound) ->
            stretchesOf(sound, first, last).map { Triple(stream, it, sound.index) }
        }
        var bytes = 0L
        val sane = all.filter { (_, i, index) ->
            val isSane = index.places[i] > 0 && index.sizes[i] >= INDEX_HEAD && index.places[i] + index.sizes[i] <= length &&
                bytes + index.sizes[i] <= MOST_BYTES
            if (isSane) bytes += index.sizes[i]
            isSane
        }
        val indexes = sane.map { (stream, i, index) -> Indexes.Index(stream, i, index.places[i], index.sizes[i].toInt()) }
        return Indexes(first..last, indexes.sortedBy { it.place })
    }

    private fun stretchesOf(sound: PartedSound, first: Int, last: Int): IntRange {
        if (isByPart) return first..last
        fun at(picture: Long, moreUs: Double) = sound.index.stretchAt(((picture * pictureUs + moreUs) / sound.unitUs).toLong())
        return at(index.before[first], -APART_US)..at(index.before[last + 1], APART_US)
    }

    /** Keeps what [indexes] say, which have been read. */
    fun take(indexes: Indexes) {
        val bytes = indexes.all.associate { (it.stream to it.stretch) to it.bytes }
        val all = known.copyOf()
        for (i in indexes.stretches) {
            val places = mutableListOf<Long>()
            val pictures = mutableListOf<Long>()
            var number = index.before[i]
            val isRead = bytes[pictured to i]?.let { ix ->
                eachPieceIn(ix) { place, _, isKey ->
                    val isNear = pictures.isNotEmpty() && (number - pictures.last()) * pictureUs < APART_AT_LEAST_US
                    if (isKey && !isNear && place in maxOf(from, (places.lastOrNull() ?: 0) + 1)..<length) {
                        places += place
                        pictures += number
                    }
                    number++
                }
            } == true
            if (!isRead) places.clear().also { pictures.clear() }
            val before = buildMap {
                for ((stream, sound) in sounds) {
                    val beside = stretchesOf(sound, indexes.stretches.first, indexes.stretches.last)
                    before(places, sound, beside.map { it to bytes[stream to it] })?.let { put(stream, it) }
                }
            }
            all[i] = Stretch(places.toLongArray(), pictures.toLongArray(), before)
        }
        known = all
    }

    /** How much of a [sound] lies before each of the [places], by the indexes of its [stretches]. Null where one is broken. */
    private fun before(places: List<Long>, sound: PartedSound, stretches: List<Pair<Int, ByteArray?>>): LongArray? {
        val before = LongArray(places.size)
        var next = 0
        var units = 0L
        for ((i, bytes) in stretches) {
            val first = sound.index.before[i]
            units = first
            var isRight = true
            val isRead = bytes != null && eachPieceIn(bytes) { place, size, _ ->
                while (next < places.size && places[next] <= place) before[next++] = units
                units += if (sound.countsPieces) 1 else size
                isRight = isRight && place in 1..<length
            }
            // It has to have as much as the header says, or by it the sound would come at a wrong time.
            if (!isRead || !isRight || !isNear(1.0 * (units - first), 1.0 * (sound.index.before[i + 1] - first))) return null
        }
        return before.also { it.fill(units, next) }
    }

    /** There is no picture at [stop]. Whatever else its index says is as wrong. */
    fun forget(stop: Stop) {
        val none = Stretch(LongArray(0), LongArray(0), emptyMap())
        known = known.map { if (it != null && stop.place in it.places) none else it }.toTypedArray()
    }

    private companion object {
        /** Those of 40 minutes, as VirtualDub writes them. One request for all is quicker than one for each. */
        const val AT_ONCE = 512 * 1_024

        /** Of all that are read for one jump. Ten hours of a picture and an MP3 have as much. */
        const val MOST_BYTES = 16 * 1_024 * 1_024

        /** A sound is never further away from its picture in the file. */
        const val APART_US = 2e6
        const val APART_AT_LEAST_US = 5e5
    }
}

/**
 * A stream that Media3 has made a [track] for. Its pieces last [pieceUs] each, or it is a sound that counts bytes, and
 * then [pieceUs] is 0. [count] pieces have come.
 */
internal class PartedTrack(val track: TrackOutput, val pieceUs: Double, var count: Long = 0)

/**
 * Hands on what a film has behind its first list "movi", piece by piece. A film of more than a gigabyte goes on there in more
 * parts, "RIFF" with a list each (OpenDML), and Media3 ends before the second.
 *
 * Nothing that is wrong there is an error. The film ends where nothing more can be read.
 *
 * @param stops null where nothing says where the key frames lie. Then nobody jumps there either.
 * @param onFirst for a jump that leads to the first list after all.
 */
internal class LaterParts(
    private val tracks: Map<Int, PartedTrack>,
    private val pictured: Int,
    private val stops: Stops?,
    private val length: Long,
    private val onFirst: (timeUs: Long) -> Unit,
) {
    private class Piece(val stream: PartedTrack, val place: Long, val size: Int) {
        var left = size
    }

    private var piece: Piece? = null
    private var indexes: Indexes? = null

    /** Where it goes on once the [indexes] are read. */
    private var place: Long? = null

    /** The time of a jump that waits for them. */
    private var jumpUs: Long? = null

    /** The key frame at which a jump ends, until it is there. */
    private var landing: Stop? = null
    private var pictureUs = 0L
    private val head = ByteArray(8)

    /** Goes on at [place], behind everything that the tracks have counted. */
    fun goOnAt(place: Long) {
        this.place = place
        pictureUs = tracks[pictured]?.run { (count * pieceUs).toLong() } ?: 0
        indexes = stops?.missingFor(tracks[pictured]?.count ?: 0)
    }

    fun jump(timeUs: Long) {
        jumpUs = null
        landing = null
        when (val goal = stops?.goalOf(timeUs) ?: Goal.First) {
            is Goal.First -> onFirst(timeUs)
            is Goal.Unread -> {
                indexes = goal.indexes
                jumpUs = timeUs
            }
            is Goal.At -> {
                landing = goal.stop
                place = goal.stop.place
                pictureUs = goal.stop.timeUs
                for ((number, it) in tracks) it.beginAt(goal.stop, number)
            }
        }
    }

    private fun PartedTrack.beginAt(stop: Stop, number: Int) {
        // Where no index tells, the sound is heard with the picture beside it.
        count = when {
            number == pictured -> stop.picture
            pieceUs > 0 -> stop.before[number] ?: (stop.timeUs / pieceUs).toLong()
            else -> 0
        }
        (track as? WholeFrames)?.run { jump(if (pieceUs > 0) null else stop.before[number] ?: bytesAt(stop.timeUs)) }
    }

    fun read(input: ExtractorInput, seekPosition: PositionHolder): Int = try {
        val indexes = indexes
        val goal = if (indexes != null) indexes.next?.place else place
        when {
            goal != null && !input.goTo(goal, seekPosition) -> Extractor.RESULT_SEEK
            indexes != null -> read(input, indexes)
            else -> {
                place = null
                piece?.let { goOn(input, it) } ?: begin(input)
            }
        }
    } catch (_: EOFException) {
        Extractor.RESULT_END_OF_INPUT
    }

    /** Whether it is there. Else the place is behind a new request. */
    private fun ExtractorInput.goTo(place: Long, seekPosition: PositionHolder): Boolean {
        val ahead = place - position
        if (ahead == 0L) return true
        // A file of unknown length may end before that place, and asking for it would be an error.
        if (ahead in 1..LOOKS_AHEAD || length == C.LENGTH_UNSET.toLong() && ahead in 1..Int.MAX_VALUE) {
            skipFully(ahead.toInt())
            return true
        }
        seekPosition.position = place
        return false
    }

    private fun read(input: ExtractorInput, indexes: Indexes): Int {
        val index = indexes.next ?: return finish(indexes)
        try {
            index.bytes = ByteArray(index.size).also { input.readFully(it, 0, it.size) }
        } catch (_: EOFException) {
            // The file is shorter than it says.
        }
        indexes.read++
        return Extractor.RESULT_CONTINUE
    }

    private fun finish(indexes: Indexes): Int {
        stops?.take(indexes)
        this.indexes = null
        jumpUs?.let(::jump)
        return Extractor.RESULT_CONTINUE
    }

    /** At the head of what comes next. */
    private fun begin(input: ExtractorInput): Int {
        // They begin at even places.
        if (input.position % 2 != 0L) input.skipFully(1)
        if (!input.peekFully(head, 0, head.size, true)) return Extractor.RESULT_END_OF_INPUT
        input.resetPeekPosition()
        val number = streamOf(head)
        landing?.let { stop ->
            landing = null
            if (number != pictured) {
                stops?.forget(stop)
                jump(stop.timeUs)
                return Extractor.RESULT_CONTINUE
            }
        }
        val name = head.name(0)
        // Whatever is there by now, the film goes on behind it.
        stops?.behindIndexes(input.position)?.let { if (it > input.position) return pass(input, it) }
        // The next part, or a list in it. What is in them comes behind their own name.
        if (name == "RIFF" || name == "LIST") return Extractor.RESULT_CONTINUE.also { input.skipFully(12) }
        val at = input.position
        val size = head.number(4)
        // No piece has two gigabytes. A size that says so is broken.
        val most = Int.MAX_VALUE.toLong()
        val left = if (length == C.LENGTH_UNSET.toLong()) most else minOf(most, length - at - 8)
        if (size > left || name.any { it !in ' '..'~' }) return Extractor.RESULT_END_OF_INPUT
        val stream = tracks[number] ?: return pass(input, at + 8 + size + size % 2)
        indexes = if (number == pictured) stops?.missingFor(stream.count) else null
        if (indexes != null) {
            place = at
            return Extractor.RESULT_CONTINUE
        }
        input.skipFully(8)
        // One without anything in it stands for a picture that is the last one still, or for a sound that isn't there.
        if (size > 0) piece = Piece(stream, at, size.toInt()) else stream.count++
        return Extractor.RESULT_CONTINUE
    }

    /** Goes on at [behind], where something ends that has nothing for a viewer. */
    private fun pass(input: ExtractorInput, behind: Long): Int {
        val next = stops?.behindIndexes(behind) ?: behind
        if (length != C.LENGTH_UNSET.toLong() && next >= length) return Extractor.RESULT_END_OF_INPUT
        place = next
        // On the way, for else there would be one more request.
        if (next - input.position > LOOKS_AHEAD) indexes = stops?.missingFor(tracks[pictured]?.count ?: 0)
        return Extractor.RESULT_CONTINUE
    }

    private fun goOn(input: ExtractorInput, piece: Piece): Int {
        val stream = piece.stream
        piece.left -= stream.track.sampleData(input, piece.left, false)
        if (piece.left > 0) return Extractor.RESULT_CONTINUE
        this.piece = null
        val timeUs = if (stream.pieceUs > 0) (stream.count * stream.pieceUs).toLong() else pictureUs
        val isPicture = stream === tracks[pictured]
        if (isPicture) pictureUs = timeUs
        val isKey = !isPicture || stops?.isKeyFrame(piece.place) == true
        stream.track.sampleMetadata(timeUs, if (isKey) C.BUFFER_FLAG_KEY_FRAME else 0, piece.size, 0, null)
        stream.count++
        return Extractor.RESULT_CONTINUE
    }
}

/**
 * So much of a sound may be missing behind a jump. ffmpeg lays a piece of it before each picture that is heard with it, and for
 * those few milliseconds a jump to a key frame would begin at the one before, seconds earlier.
 */
internal const val HARDLY_ANY_US = 100_000L

/** Media3 skips as much without a new request. */
internal const val LOOKS_AHEAD = 256 * 1_024

/** "01wb" is a piece of the sound that is stream 1, and "00dc" or "00db" a picture of stream 0. Null for anything else. */
internal fun streamOf(name: ByteArray, at: Int = 0): Int? {
    val kind = name[at + 2].toInt().toChar()
    val (tens, ones) = name[at] - '0'.code to name[at + 1] - '0'.code
    return if (kind in "dw" && tens in 0..9 && ones in 0..9) 10 * tens + ones else null
}
