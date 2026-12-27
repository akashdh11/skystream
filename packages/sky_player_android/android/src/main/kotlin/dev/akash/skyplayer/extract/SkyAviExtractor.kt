package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractor
import androidx.media3.extractor.ForwardingExtractorInput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingSeekMap
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.TrackOutput
import dev.akash.skyplayer.decode.OldSoundHeader
import dev.akash.skyplayer.decode.withOldSound
import java.io.EOFException

/**
 * [media3], Media3's AVI extractor, with every stream of pictures that the file has. By itself it knows a few names of
 * formats and throws the other streams away, and the film plays as sound without a word.
 *
 * It reads the file's header in one piece. In that piece such a stream gets a name that Media3 knows, and on its way out
 * the stream gets its own again.
 *
 * The sound goes out in [WholeFrames], however the file has cut it. One of a format that Media3 doesn't know comes the
 * same way as such pictures.
 *
 * A film of more than a gigabyte goes on in more parts behind the end that Media3 knows, and [LaterParts] reads them.
 *
 * A recording whose program died before it came back to the sizes in its file plays from its start up to its last whole
 * piece. It has no length that can be believed, and nothing in it can be sought.
 */
internal class SkyAviExtractor(media3: Extractor) : ForwardingExtractor(media3) {
    /** By the number of the stream, which is also its track's. */
    private var pictures: Map<Int, OldPicture> = emptyMap()

    private var sounds: Map<Int, SoundPieces> = emptyMap()

    /** The first stream of pictures, and where its key frames lie. */
    private var pictured = -1
    private var keyFrames = KeyFrames()

    /** How long a piece of each stream of pictures lasts. */
    private var pieceUs: List<Double> = emptyList()
    private val pictureUs get() = pieceUs.getOrElse(pictured) { 0.0 }
    private var hasIndex = false

    /** Null where the file's header says how long the film is. */
    private var untold: UntoldLength? = null
    private var layerTwo: Set<Int> = emptySet()
    private val whole = mutableListOf<WholeFrames>()

    /** By the numbers of their streams. */
    private val tracks = mutableMapOf<Int, PartedTrack>()

    /** Where the first part of the file ends by its own size, and all of it. */
    private var partEnd = 0L
    private var fileLength = C.LENGTH_UNSET.toLong()

    /** What the header says of all parts, where the file is longer than the first. */
    private var parts: PartedHeader? = null

    /** Where the next part begins, or null for a film of one. */
    private var nextAt: Long? = null
    private var stops: Stops? = null
    private var points: FromKeyFrames? = null

    /** Whoever reads what comes behind the first list, once it goes on there. */
    private var later: LaterParts? = null

    /** Where a jump goes that was meant to end there, and doesn't. */
    private var backAt: Long? = null

    /** How many pieces the first list has of each stream: by its index, or else those that have come. */
    private val pieces = LongArray(100)
    private val firstPictures get() = pieces.getOrElse(pictured) { 0 }
    private var isIndexed = false
    private var lastPieceAt = 0L

    override fun init(output: ExtractorOutput) = super.init(NamingOutput(output))

    override fun seek(position: Long, timeUs: Long) {
        backAt = null
        later = null
        if (position == 0L || stops == null) return jump(position, timeUs)
        // It may find that this leads to the first list after all, and then nobody reads behind that.
        laterParts().also { later = it }.jump(timeUs)
    }

    /** To a place in the first list. */
    private fun jump(position: Long, timeUs: Long) {
        for (sound in whole) sound.jump(bytes = if (position == 0L) 0 else null)
        if (!isIndexed) pieces.fill(0)
        lastPieceAt = 0
        super.seek(position, timeUs)
    }

    private fun laterParts() = LaterParts(tracks, pictured, stops, fileLength) { timeUs ->
        val place = points?.inFirst(timeUs)?.first?.position ?: 0
        later = null
        backAt = place
        jump(place, timeUs)
    }

    /** Whether nobody has come back to the size of the list "movi", or to that of the next one behind it. */
    private var isBrokenOff = false

    /** Whether such a recording has a whole piece. One without any is no film that has ended. */
    private var hasPieces = false

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
        later?.let { return it.read(input, seekPosition) }
        backAt?.let {
            seekPosition.position = it
            if (input.position != it) return Extractor.RESULT_SEEK
            backAt = null
        }
        val result = try {
            super.read(HeaderInput(input), seekPosition)
        } catch (e: EOFException) {
            if (!isBrokenOff || !hasPieces) throw e
            return Extractor.RESULT_END_OF_INPUT
        }
        // Media3 ends where the first list does. No list ends behind two gigabytes, and a recording may go on there all the same.
        val goesOnAt = when (result) {
            Extractor.RESULT_END_OF_INPUT -> nextAt ?: input.position.takeIf { isBrokenOff }
            // Behind the last piece there are only indexes, and nobody needs a request for each of them.
            Extractor.RESULT_SEEK -> nextAt?.takeIf { seekPosition.position.let { stops?.behindIndexes(it) ?: it } >= moviEnd }
            else -> null
        } ?: return result
        for ((number, track) in tracks) track.count = pieces.getOrElse(number) { 0 }
        later = laterParts().also { it.goOnAt(goesOnAt) }
        return Extractor.RESULT_CONTINUE
    }

    /** Where the film's list "movi" begins and ends, and how long the index is that comes next. */
    private var moviAt = 0L
    private var moviEnd = 0L
    private var indexSize = 0L

    /** Whether what is read next is the film's header. */
    private var isHeaderNext = false

    private inner class HeaderInput(input: ExtractorInput) : ForwardingExtractorInput(input) {
        override fun readFully(target: ByteArray, offset: Int, length: Int) {
            // Before anything is read: where the connection breaks during a look, this is asked again.
            if (isHeaderNext) isBrokenOff = isListOpen(length)
            if (offset == 0 && length >= 8 && length.toLong() == indexSize) {
                nextAt = nextPartBehind(length)
                isBrokenOff = nextAt?.let { headAt((it - super.getPosition()).toInt() + 12) }?.run { isMovi() && isOpen() } == true
            }
            super.readFully(target, offset, length)
            isHeaderNext = length == 12 && target.name(0) == "LIST" && target.name(8) == "hdrl"
            if (offset != 0 || length < 8) return
            // Whatever else is read in one piece doesn't begin with the header of the whole film, or with an index.
            when {
                target.name(0) == "avih" -> {
                    fileLength = this.length
                    giveRates(target, length)
                    val isInParts = partEnd > super.getPosition() + length && fileLength >= partEnd + A_PART && !isBrokenOff
                    parts = if (isInParts) PartedHeader(target, length) else null
                    pictures = oldPicturesIn(target, length) { at -> KNOWN.toByteArray().copyInto(target, at) }
                    // All of these are read before the next line gives some of them another number.
                    sounds = soundsIn(target, length, isInParts)
                    nameOldSounds(target, length, sounds)
                    pictured = streamsIn(target, length).indexOfFirst { it.kind == "vids" }
                    pieceUs = streamsIn(target, length).map { if (it.kind == "vids") target.lastsUs(it) else 0.0 }
                    keyFrames = KeyFrames(pictureUs)
                    untold = giveLengths(target, length)
                    layerTwo = layerTwoIn(target, length) { at -> target.putNumberOf(LAYER_THREE, at) }
                    // Media3 would look for the index first, behind all of the film.
                    if (isBrokenOff && length > FLAGS_AT) target[FLAGS_AT] = (target[FLAGS_AT].toInt() and HAS_INDEX.inv()).toByte()
                    hasIndex = length > FLAGS_AT && target[FLAGS_AT].toInt() and HAS_INDEX != 0
                }
                length == 8 -> indexSize = if (target.name(0) == "idx1") target.number(4) else 0
                length.toLong() == indexSize -> {
                    val count = readIndex(target, length, moviAt, position - length - 8, sounds, pictured, keyFrames)
                    untold?.pictures = count
                    for (at in 0..length - INDEX_ENTRY step INDEX_ENTRY) streamOf(target, at)?.let { pieces[it]++ }
                    isIndexed = true
                }
            }
        }

        override fun peekFully(target: ByteArray, offset: Int, length: Int) {
            super.peekFully(target, offset, length)
            if (offset != 0 || length != 12) return
            val at = super.getPosition()
            if (at == 0L && target.name(0) == "RIFF") partEnd = 8 + target.number(4)
            if (target.isMovi() && (moviAt == 0L || at == moviAt)) {
                moviAt = at
                moviEnd = at + 8 + target.number(4)
                // Without an index nothing comes behind the list but the next part.
                if (!hasIndex && parts != null && partEnd >= moviEnd) nextAt = partEnd
                if (isBrokenOff && target.isOpen()) target.put(4, Int.MAX_VALUE)
            } else if (moviAt in 1..<at) {
                // Where the connection breaks right behind the head of a piece this comes twice.
                if (!isIndexed && at > lastPieceAt) streamOf(target)?.let { pieces[it]++ }
                lastPieceAt = at
                if (isBrokenOff) lookAt(target, at)
            }
        }

        /** At the [head] of what comes next in a recording that was broken off. */
        private fun lookAt(head: ByteArray, at: Long) {
            if (head.name(0) == "RIFF" || head.name(0) == "LIST") {
                // The file's next part, or its list. Media3 goes on behind the head of one, and to the end of anything else.
                "LIST".toByteArray().copyInto(head)
                "movi".toByteArray().copyInto(head, 8)
                return
            }
            val left = if (this.length == C.LENGTH_UNSET.toLong()) Int.MAX_VALUE.toLong() else this.length - at - 8
            // The piece at which the program died, or no piece at all.
            if (head.number(4) > minOf(left, Int.MAX_VALUE.toLong())) throw EOFException()
            if (head.number(4) > 0) hasPieces = true
        }

        /** Whether nobody has written the size of the list "movi" that comes somewhere behind the next [length] bytes. */
        private fun isListOpen(length: Int): Boolean {
            var ahead = length.toLong()
            while (ahead <= length + LOOKS_AHEAD) {
                val head = headAt(ahead.toInt()) ?: return false
                if (head.isMovi()) return head.isOpen()
                ahead += 8 + head.number(4)
            }
            return false
        }

        /** Where the file's next part begins: behind the [length] bytes of the index, or where the first one says that it ends. */
        private fun nextPartBehind(length: Int): Long? {
            val at = super.getPosition()
            return longArrayOf(at + length, partEnd).firstOrNull {
                val isThere = this.length == C.LENGTH_UNSET.toLong() || it + A_PART <= this.length
                isThere && it in at + length..at + length + LOOKS_AHEAD &&
                    headAt((it - at).toInt())?.run { name(0) == "RIFF" && name(8) == "AVIX" } == true
            }
        }

        /** The next twelve bytes from [ahead] on, or null where the file has ended by then. They still have to be read. */
        private fun headAt(ahead: Int): ByteArray? {
            val head = ByteArray(12)
            try {
                resetPeekPosition()
                advancePeekPosition(ahead)
                super.peekFully(head, 0, head.size)
                return head
            } catch (_: EOFException) {
                return null
            } finally {
                resetPeekPosition()
            }
        }
    }

    private inner class NamingOutput(output: ExtractorOutput) : ForwardingExtractorOutput(output) {
        private val oldTracks = mutableMapOf<Int, OldSoundTrack>()

        override fun track(id: Int, type: Int): TrackOutput {
            val track = super.track(id, type)
            if (type == C.TRACK_TYPE_AUDIO) {
                val old = sounds[id]?.old
                val named = when {
                    id in layerTwo -> LayerTwoTrack(track)
                    old != null -> OldSoundTrack(track, old).also { oldTracks[id] = it }
                    else -> track
                }
                return WholeFrames(named, sounds[id]).also {
                    whole += it
                    tracks[id] = PartedTrack(it, sounds[id]?.pieceUs ?: 0.0)
                }
            }
            if (type != C.TRACK_TYPE_VIDEO) return track
            val named = pictures[id]?.let { NamingTrack(track, it) } ?: track
            return named.also { tracks[id] = PartedTrack(it, pieceUs.getOrElse(id) { 0.0 }) }
        }

        override fun seekMap(seekMap: SeekMap) {
            // It comes once, before the first picture. If one can jump the index has been read.
            val partsUs = parts?.takeIf { nextAt != null }?.let { (it.picturesIn(firstPictures, pictured) * pictureUs).toLong() } ?: 0
            val saidUs = (untold?.lengthUs ?: seekMap.durationUs).let { if (partsUs > 0) maxOf(it, partsUs) else it }
            if (!isBrokenOff) stops = nextAt?.let(::stopsFrom)
            val lengthUs = sounds.values.mapNotNull { it.oldLengthUs }.maxOrNull()?.let { maxOf(it, saidUs) } ?: saidUs
            for ((id, track) in oldTracks) track.begins(isThere = !seekMap.isSeekable || sounds[id]?.hasPieces == true)
            if (isBrokenOff) return super.seekMap(SeekMap.Unseekable(C.TIME_UNSET))
            if (!seekMap.isSeekable) return super.seekMap(SeekMap.Unseekable(lengthUs))
            val beside = if (nextAt != null) sounds.values else null
            super.seekMap(FromKeyFrames(seekMap, keyFrames, lengthUs, beside, stops).also { points = it })
        }
    }

    private fun stopsFrom(next: Long): Stops? {
        val header = parts?.takeIf { pictureUs > 0 } ?: return null
        val index = header.pictureIndex(firstPictures, pictured) ?: return null
        return Stops(pictured, index, pictureUs, header.soundIndexes(sounds), next, firstPictures, fileLength)
    }

    /**
     * Media3 jumps to the first place that one of the streams names for a time. Where that is the sound's it takes the
     * next picture for the key frame before that place, though it may lie seconds behind it: the picture would come too
     * early until the next jump. So a jump goes back to that key frame.
     *
     * For a stream without a piece in the index it names a place before the file, which is the first of all. Then the
     * picture's times tell.
     *
     * In a film of several parts it takes the bytes of a sound in the first list for all that there are, and names places long
     * before the right one. So there it isn't asked, and the [sounds] tell. Behind that list the [stops] do.
     */
    private class FromKeyFrames(
        media3: SeekMap,
        private val keyFrames: KeyFrames,
        private val lengthUs: Long,
        private val sounds: Collection<SoundPieces>?,
        private val stops: Stops?,
    ) : ForwardingSeekMap(media3) {
        override fun getDurationUs(): Long = lengthUs

        override fun getSeekPoints(timeUs: Long): SeekMap.SeekPoints = when (val goal = stops?.goalOf(timeUs)) {
            is Goal.At -> goal.stop.point().let { SeekMap.SeekPoints(it, goal.next?.point() ?: it) }
            // The loader opens the file there, and so an index costs no request before it. Its time says that nothing is nearer.
            is Goal.Unread -> SeekMap.SeekPoints(SeekPoint(timeUs, goal.indexes.next?.place ?: inFirst(timeUs).first.position))
            else -> inFirst(timeUs)
        }

        private fun Stop.point() = SeekPoint(timeUs, place)

        fun inFirst(timeUs: Long): SeekMap.SeekPoints {
            sounds?.let { keyFrames.around(timeUs, it) }?.let { return it }
            val points = super.getSeekPoints(timeUs)
            if (points.first.position < 0) return SeekMap.SeekPoints(keyFrames.until(timeUs))
            val place = keyFrames.places[keyFrames.places.lastUntil(points.first.position) ?: return points]
            return SeekMap.SeekPoints(SeekPoint(points.first.timeUs, place), points.second)
        }
    }

    private class NamingTrack(track: TrackOutput, private val picture: OldPicture) : ForwardingTrackOutput(track) {
        override fun format(format: Format) = super.format(
            format.buildUpon()
                .setSampleMimeType(picture.mimeType)
                .setCodecs(picture.codecs)
                // AVI has no times. They are made of the packets' numbers, and whoever decodes has to know that.
                .setContainerMimeType(MimeTypes.VIDEO_AVI)
                .setInitializationData(picture.initializationData)
                .build(),
        )
    }

    private class LayerTwoTrack(track: TrackOutput) : ForwardingTrackOutput(track) {
        override fun format(format: Format) =
            super.format(format.buildUpon().setSampleMimeType(MimeTypes.AUDIO_MPEG_L2).build())
    }

    /**
     * Says what it is only once the index is known. Media3 has told of the track by then, but a film would wait for a sound that
     * is only in its header until all of it is there. Such a one becomes something that nobody plays.
     */
    private class OldSoundTrack(track: TrackOutput, private val old: OldSoundHeader) : ForwardingTrackOutput(track) {
        private var format = Format.Builder().build()

        override fun format(format: Format) {
            this.format = format
        }

        fun begins(isThere: Boolean) =
            super.format(if (isThere) format.withOldSound(old) else format.buildUpon().setSampleMimeType(NOTHING).build())
    }

    private companion object {
        /** A name that Media3 knows, of a format that has B-frames and key frames as all of these do. */
        const val KNOWN = "XVID"
        const val NOTHING = "application/x-nothing"

        /** The head of a part and that of its list. */
        const val A_PART = 24
    }
}

/**
 * The streams of pictures in [header], what is in an AVI file's list "hdrl", by their numbers. Those of a format that
 * isn't old stay out: Media3 knows them. [onTag] gets the place where each stream's name stands.
 */
internal fun oldPicturesIn(header: ByteArray, size: Int = header.size, onTag: (at: Int) -> Unit = {}): Map<Int, OldPicture> {
    val pictures = mutableMapOf<Int, OldPicture>()
    for ((number, it) in streamsIn(header, size).withIndex()) {
        if (it.kind != "vids" || it.formatEnd - it.formatAt < BITMAP_HEADER) continue
        if (tagIn(header, it.formatAt) in MEDIA3S_OWN) continue
        pictures[number] = oldPictureIn(header, it.formatAt, it.formatEnd)
        onTag(it.formatAt + TAG_AT)
    }
    return pictures
}

/**
 * The streams of sound in [header] that are of MPEG's layer 2. Media3 plays it, but not by the number that it has in an
 * AVI: the film would be silent without a word. [onTag] gets the place of that number.
 */
internal fun layerTwoIn(header: ByteArray, size: Int = header.size, onTag: (at: Int) -> Unit = {}): Set<Int> {
    val sounds = mutableSetOf<Int>()
    for ((number, it) in streamsIn(header, size).withIndex()) {
        if (it.kind != "auds" || it.formatEnd - it.formatAt < 2) continue
        if (header[it.formatAt] != LAYER_TWO || header[it.formatAt + 1] != 0.toByte()) continue
        sounds += number
        onTag(it.formatAt)
    }
    return sounds
}

/**
 * The streams of sound in [header] that are old, by their numbers. Media3 knows none of them, and the film would be silent
 * without a word.
 */
internal fun oldSoundsIn(header: ByteArray, size: Int = header.size): Map<Int, OldSoundHeader> {
    val sounds = mutableMapOf<Int, OldSoundHeader>()
    for ((number, it) in streamsIn(header, size).withIndex()) {
        if (it.kind != "auds" || it.headerEnd - it.headerAt < STREAM_HEADER) continue
        sounds[number] = OldSoundHeader.of(header.copyOfRange(it.formatAt, it.formatEnd)) ?: continue
    }
    return sounds
}

/**
 * Gives the old ones of these [sounds] in [header] the number of one that Media3 knows, and a length that it can reckon with.
 * It has always thrown them away before it read theirs, so nobody has noticed what stands there: a program may have written
 * no rate at all, and Media3 divides by that, or the count of the bytes for that of the blocks, and a film of a minute would
 * last for hours. When a block is heard [SoundPieces] tells, and by the index also how long all of them last.
 */
private fun nameOldSounds(header: ByteArray, size: Int, sounds: Map<Int, SoundPieces>) {
    val streams = streamsIn(header, size)
    fun lengthUs(it: StreamPlaces) =
        (header.lastsUs(it) * header.number(it.headerAt + LENGTH_AT)).takeIf { us -> us.isFinite() } ?: 0.0
    val pictureUs = streams.filter { it.kind == "vids" && it.headerEnd - it.headerAt >= STREAM_HEADER }.maxOfOrNull(::lengthUs) ?: 0.0
    for ((number, it) in streams.withIndex()) {
        val old = sounds[number]?.old ?: continue
        val saidUs = lengthUs(it)
        val lengthUs = if (pictureUs == 0.0 || saidUs in pictureUs / 2..pictureUs * 2) saidUs else pictureUs
        header.putNumberOf(LAYER_THREE, it.formatAt)
        header.put(it.headerAt + SCALE_AT, 1_000)
        header.put(it.headerAt + RATE_AT, 1_000_000)
        // Not less than a microsecond for each piece, or Media3 divides by nothing at a jump.
        header.put(it.headerAt + LENGTH_AT, (lengthUs / 1_000).toInt().coerceAtLeast(1_000))
        header.put(it.headerAt + SAMPLE_SIZE_AT, old.block)
    }
}

/**
 * Gives a rate to each stream in [header] that has none. Media3 divides by it, and the film would fail.
 *
 * Pictures last as long as the film's own header says, or 40 ms. For a sound the words of its format tell how long its bytes
 * last, and one whose pieces are counted has frames of 1152 samples as a rule. Where that is wrong only jumps are.
 */
internal fun giveRates(header: ByteArray, size: Int = header.size) {
    for (it in streamsIn(header, size)) {
        if (it.kind != "vids" && it.kind != "auds" || it.headerEnd - it.headerAt < STREAM_HEADER) continue
        if (header.number(it.headerAt + SCALE_AT) > 0 && header.number(it.headerAt + RATE_AT) > 0) continue
        val sample = header.number(it.headerAt + SAMPLE_SIZE_AT)
        fun said(at: Int) = if (it.formatEnd - it.formatAt >= at + 4) header.number(it.formatAt + at) else 0
        val pictureUs = header.number(8).takeIf { us -> us in 1..1_000_000 } ?: 40_000
        val (scale, rate) = when {
            it.kind == "auds" && sample > 0 && said(8) in 1..Int.MAX_VALUE -> sample to said(8)
            it.kind == "auds" && said(4) in 1..Int.MAX_VALUE -> 1_152L to said(4)
            else -> pictureUs to 1_000_000L
        }
        header.put(it.headerAt + SCALE_AT, scale.toInt())
        header.put(it.headerAt + RATE_AT, rate.toInt())
    }
}

/** What the [header] of a film in parts says of all of them, before anything in it is changed for Media3. */
private class PartedHeader(header: ByteArray, size: Int) {
    private val lengths = mutableMapOf<Int, Long>()
    private val indexes = mutableMapOf<Int, SuperIndex>()
    private val counted = mutableSetOf<Int>()

    /** How many pictures "dmlh" counts. ffmpeg adds the frames of an MP3 to them. */
    private var all = 0L

    init {
        for ((number, it) in streamsIn(header, size).withIndex()) {
            if (it.headerEnd - it.headerAt < STREAM_HEADER) continue
            val sample = if (it.kind == "auds") header.number(it.headerAt + SAMPLE_SIZE_AT).coerceAtLeast(1) else 1
            if (header.number(it.headerAt + SAMPLE_SIZE_AT) == 0L) counted += number
            lengths[number] = header.number(it.headerAt + LENGTH_AT) * sample
            superIndexIn(header, it.superAt, it.superEnd, sample)?.let { index -> indexes[number] = index }
        }
        header.eachChunk(0, size) { name, from, end ->
            if (name != "LIST" || end - from < 4 || header.name(from) != "odml") return@eachChunk
            header.eachChunk(from + 4, end) { part, at, partEnd -> if (part == "dmlh" && partEnd - at >= 4) all = header.number(at) }
        }
    }

    /** The one of the picture, if it fits to its length and goes on behind the [first] ones, which are in the first part. */
    fun pictureIndex(first: Long, pictured: Int): SuperIndex? {
        val length = lengths[pictured] ?: return null
        return indexes[pictured]?.takeIf { it.all > first && (length <= first || isNear(it.all.toDouble(), length.toDouble())) }
    }

    /** Those of the [sounds] that fit to theirs. By another one a sound would come too early or too late. */
    fun soundIndexes(sounds: Map<Int, SoundPieces>): Map<Int, PartedSound> = buildMap {
        for ((number, sound) in sounds) {
            val index = indexes[number] ?: continue
            val length = lengths.getValue(number)
            if (sound.unitUs <= 0 || length > 0 && !isNear(index.all.toDouble(), length.toDouble())) continue
            // An old one goes by its bytes, and those nobody counts here.
            if (sound.old != null && number in counted) continue
            put(number, PartedSound(index, sound.unitUs, sound.countsPieces))
        }
    }

    /** How many pictures all parts have, where the first one has the [first] of them. */
    fun picturesIn(first: Long, pictured: Int): Long {
        val length = lengths[pictured] ?: 0
        return pictureIndex(first, pictured)?.all ?: if (length > first) length else maxOf(first, all)
    }
}

/** How long a picture lasts, or a piece of a sound. No number where the [stream]'s header has none. */
private fun ByteArray.lastsUs(stream: StreamPlaces) =
    1e6 * number(stream.headerAt + SCALE_AT) / number(stream.headerAt + RATE_AT)

/**
 * The length of a film of which not all is said: by its [pictures] in the index, each of which lasts [pictureUs], and at
 * least [saidUs], what the rest of its header says. Of a picture that has its own length [pictureUs] is 0.
 */
internal class UntoldLength(private val pictureUs: Double, private val saidUs: Double) {
    var pictures = 0

    val lengthUs: Long get() = maxOf(pictures * pictureUs, saidUs).toLong().takeIf { it > 0 } ?: C.TIME_UNSET
}

/**
 * Gives a length to each stream in [header] that says it has none: the program that wrote it never came back to its header.
 * Media3 divides by it, and the film fails at its first picture, or at a jump.
 *
 * A stream whose pieces are counted has the right times by any length that lasts whole seconds: Media3 rounds a length to
 * a microsecond, and adds that up. One whose bytes are counted needs the film's, since its pieces share it out among them.
 * These are no lengths for a viewer to see.
 *
 * @return what is known of the film's length, or null where each stream has its own.
 */
internal fun giveLengths(header: ByteArray, size: Int = header.size): UntoldLength? {
    val streams = streamsIn(header, size).filter {
        (it.kind == "vids" || it.kind == "auds") && it.headerEnd - it.headerAt >= STREAM_HEADER &&
            header.number(it.headerAt + SCALE_AT) > 0 && header.number(it.headerAt + RATE_AT) > 0
    }
    val without = streams.filter { header.number(it.headerAt + LENGTH_AT) == 0L }
    if (without.isEmpty()) return null
    val firstUs = if (size >= MAIN_HEADER) 1.0 * header.number(8) * header.number(8 + 16) else 0.0
    val saidUs = maxOf(firstUs, streams.maxOf { header.lastsUs(it) * header.number(it.headerAt + LENGTH_AT) })
    for (it in without) {
        // Where nothing at all is known of a sound each of its pieces is taken for a frame. Mostly it is one.
        val countsBytes = it.kind == "auds" && header.number(it.headerAt + SAMPLE_SIZE_AT) > 0 &&
            (saidUs > 0 || bytesPerSecondIn(header, it) != null)
        if (!countsBytes) header.put(it.headerAt + SAMPLE_SIZE_AT, 0)
        // One that is too short does no harm where bytes are counted: a jump goes by the pictures then.
        val length = if (countsBytes) {
            (saidUs.takeIf { us -> us > 1e6 } ?: SHORT_US) / header.lastsUs(it)
        } else {
            minOf(header.number(it.headerAt + RATE_AT), MOST_PIECES).toDouble()
        }
        header.put(it.headerAt + LENGTH_AT, length.coerceIn(1.0, Int.MAX_VALUE.toDouble()).toInt())
    }
    return UntoldLength(without.firstOrNull { it.kind == "vids" }?.let(header::lastsUs) ?: 0.0, saidUs)
}

/** Where a stream's header "strh", its format "strf" and its super index "indx" lie. A part that it hasn't has no length. */
private class StreamPlaces {
    var kind = ""
    var headerAt = 0
    var headerEnd = 0
    var formatAt = 0
    var formatEnd = 0
    var superAt = 0
    var superEnd = 0
}

private fun streamsIn(header: ByteArray, size: Int): List<StreamPlaces> {
    val streams = mutableListOf<StreamPlaces>()
    header.eachChunk(0, size) { name, from, end ->
        if (name != "LIST" || end - from < 4 || header.name(from) != "strl") return@eachChunk
        val stream = StreamPlaces().also { streams += it }
        header.eachChunk(from + 4, end) { part, at, partEnd ->
            if (part == "strh" && partEnd - at >= 4) {
                stream.kind = header.name(at)
                stream.headerAt = at
                stream.headerEnd = partEnd
            } else if (part == "strf") {
                stream.formatAt = at
                stream.formatEnd = partEnd
            } else if (part == "indx") {
                stream.superAt = at
                stream.superEnd = partEnd
            }
        }
    }
    return streams
}

/** Places in the file, one behind the other. An AVI has four bytes for each of them. */
internal class PlacesInFile {
    private var all = IntArray(512)
    private var count = 0
    private var isInOrder = true

    val size get() = count

    operator fun get(number: Int): Long = all[number].toLong() and 0xffffffffL

    fun add(place: Long) {
        if (count == all.size) all = all.copyOf(2 * count)
        if (count > 0 && place <= this[count - 1]) isInOrder = false
        all[count++] = place.toInt()
    }

    /** The number of the last one that is at [place] or before it. Null for none, and where the index is in disorder. */
    fun lastUntil(place: Long): Int? {
        if (!isInOrder) return null
        var low = 0
        var high = count
        while (low < high) {
            val middle = (low + high) / 2
            if (this[middle] <= place) low = middle + 1 else high = middle
        }
        return (low - 1).takeIf { it >= 0 }
    }
}

/** The key frames of the film's picture, by the [index][readIndex]. Each picture lasts [lastsUs]. */
internal class KeyFrames(private val lastsUs: Double = 0.0) {
    val places = PlacesInFile()

    /** Which of all pictures each of them is. */
    private val numbers = PlacesInFile()

    fun add(place: Long, number: Int) {
        places.add(place)
        numbers.add(number.toLong())
    }

    /** The last one that has begun at [timeUs], or the start of the file. */
    fun until(timeUs: Long): SeekPoint {
        val which = if (lastsUs > 0) numbers.lastUntil((timeUs / lastsUs).toLong()) else null
        return if (which == null) SeekPoint.START else point(which)
    }

    private fun point(which: Int) = SeekPoint((numbers[which] * lastsUs).toLong(), places[which])

    /**
     * The last one from which on [hardly anything][HARDLY_ANY_US] is missing at [timeUs], and the next one. Mostly a sound lies a
     * bit before its picture in the file. Null where there is none.
     */
    fun around(timeUs: Long, sounds: Collection<SoundPieces>): SeekMap.SeekPoints? {
        // Times are rounded down.
        val last = (if (lastsUs > 0) numbers.lastUntil(((timeUs + 1) / lastsUs).toLong()) else null) ?: return null
        val which = (last downTo 1).firstOrNull { i -> sounds.all { it.timeUsBehind(places[i]) <= timeUs + HARDLY_ANY_US } } ?: 0
        return SeekMap.SeekPoints(point(which), point(minOf(which + 1, places.size - 1)))
    }
}

/**
 * The pieces of a sound. Its file either [countsPieces], and each has a frame or more, or none where there is no sound.
 * Or it counts bytes, [bytesPerSecond] of them, and a piece may be of any length. Media3 takes these for equally long
 * too, but the first one often holds half a second: the sound would come too early. And some files say how many pieces
 * there are where they should say how many bytes, and by that the whole sound lasts a blink.
 *
 * One that is [old] goes by its blocks, each of which lasts [blockUs], and [BlockCount] counts them.
 *
 * A counted piece lasts [pieceUs]. Its place is kept only in a film that [isInParts].
 */
internal class SoundPieces(
    private val bytesPerSecond: Double?,
    val countsPieces: Boolean,
    val old: OldSoundHeader? = null,
    val blockUs: Double = 0.0,
    val pieceUs: Double = 0.0,
    private val isInParts: Boolean = false,
) {
    private val places = PlacesInFile()

    /** How long a byte lasts, or a piece of a sound that counts those. 0 where nobody knows. */
    val unitUs: Double get() = if (bytesPerSecond != null) 1e6 / bytesPerSecond else pieceUs

    private var sizes = LongArray(512)
    private var count = 0

    /** Whether the index has one with something in it. */
    var hasPieces = false
        private set

    /** How many bytes of the sound lie before each piece. Nobody asks before all of the index is read. */
    private val before by lazy {
        val blocks = BlockCount(old?.block ?: 1)
        LongArray(count) { blocks.before(sizes[it]) }
    }

    /** How long all pieces of an old one last. Null for others, and where no index tells. */
    val oldLengthUs: Long?
        get() = if (old != null && hasPieces) timeUsOf(before[count - 1] + sizes[count - 1]) else null

    fun add(place: Long, size: Long) {
        if (size > 0) hasPieces = true
        if (bytesPerSecond != null || isInParts) places.add(place)
        if (bytesPerSecond == null) return
        if (count == sizes.size) sizes = sizes.copyOf(2 * count)
        sizes[count++] = size
    }

    /**
     * How many bytes of the sound come before the piece whose own lie at [place], behind its name and its size. Null where
     * that says nothing of its time, or isn't known.
     */
    fun bytesBefore(place: Long): Long? {
        if (bytesPerSecond == null) return null
        val number = places.lastUntil(place - 8)?.takeIf { places[it] == place - 8 } ?: return null
        return before[number]
    }

    /** When the first piece is heard that lies behind [place]. */
    fun timeUsBehind(place: Long): Long {
        val number = (places.lastUntil(place) ?: return 0) + 1
        return if (bytesPerSecond == null) (number * pieceUs).toLong() else timeUsOf(before[minOf(number, count - 1)]) ?: 0
    }

    /** How many bytes come before [timeUs], if all of them are there. An old sound goes on with a whole block. */
    fun bytesAt(timeUs: Long): Long? = bytesPerSecond?.let { (it * timeUs / 1e6).toLong() }?.let { it - it % (old?.block ?: 1) }

    /** When the sound goes on behind its first [bytes]. */
    fun timeUsOf(bytes: Long): Long? = bytesPerSecond?.let { (1e6 * bytes / it).toLong() }
}

/**
 * Counts the bytes of a sound with [block] of them in each block, one piece of the file after the other.
 *
 * Mostly the file cuts such a sound between its blocks. Then one piece that came short, in a film that was joined or is
 * damaged, would make every block behind it noise, as loud as can be. So the next piece of whole blocks begins with one all the
 * same, and what came short counts as a whole one. Where a file cuts the sound anywhere a piece of such a size says nothing.
 * There the first one isn't of whole blocks, or most aren't, or there are more than some of them in a row that aren't.
 *
 * Counting may begin behind the sound's first [bytes]. Where they end in the middle of a block the file cuts anywhere.
 */
internal class BlockCount(private val block: Int, private var bytes: Long = 0) {
    private var isCutBetween = if (bytes % block == 0L) null else false
    private var whole = 0
    private var others = 0

    /** So many of the last pieces were of whole blocks, and so many came since the last one that surely was one. */
    private var wholeInARow = 0
    private var inDoubt = 0

    /** How many bytes of the sound lie before the next piece, which has [size]. */
    fun before(size: Long): Long {
        if (size > 0) {
            val isWhole = size % block == 0L
            if (isWhole) whole++ else others++
            wholeInARow = if (isWhole) wholeInARow + 1 else 0
            if (isCutBetween == null) isCutBetween = isWhole
            val isLikely = inDoubt <= MOST_SHORT && whole > others || wholeInARow >= SURELY_WHOLE
            if (isWhole && isCutBetween == true && isLikely) bytes += (-bytes).mod(block)
            inDoubt = if (isWhole && bytes % block == 0L) 0 else inDoubt + 1
        }
        return bytes.also { bytes += size }
    }

    private companion object {
        const val MOST_SHORT = 2
        const val SURELY_WHOLE = 4
    }
}

/** The streams of sound in [header], what is in an AVI file's list "hdrl", by their numbers. */
internal fun soundsIn(header: ByteArray, size: Int = header.size, isInParts: Boolean = false): Map<Int, SoundPieces> {
    val sounds = mutableMapOf<Int, SoundPieces>()
    val old = oldSoundsIn(header, size)
    for ((number, it) in streamsIn(header, size).withIndex()) {
        if (it.kind != "auds" || it.headerEnd - it.headerAt < STREAM_HEADER) continue
        val words = old[number]
        if (words != null) {
            val (scale, rate, sample) =
                listOf(SCALE_AT, RATE_AT, SAMPLE_SIZE_AT).map { at -> header.number(it.headerAt + at).toDouble() }
            val blockUs = words.blockUs(1e6 * scale / rate * if (sample > 0) words.block / sample else 1.0)
            sounds[number] = SoundPieces(1e6 * words.block / blockUs, countsPieces = false, words, blockUs)
            continue
        }
        val countsPieces = header.number(it.headerAt + SAMPLE_SIZE_AT) == 0L
        // Media3 would share out the length of all parts among the pieces of the first. Then even a wrong rate is nearer.
        val bytesPerSecond = bytesPerSecondIn(header, it)
            ?: saidPerSecondIn(header, it).takeIf { said -> isInParts && !countsPieces && said > 0 }
        val pieceUs = if (countsPieces) header.lastsUs(it).takeIf { us -> us.isFinite() } ?: 0.0 else 0.0
        sounds[number] = SoundPieces(bytesPerSecond, countsPieces, pieceUs = pieceUs, isInParts = isInParts)
    }
    return sounds
}

/** Null where pieces are counted, and where the numbers can't be right. */
private fun bytesPerSecondIn(header: ByteArray, sound: StreamPlaces): Double? {
    val (scale, rate, sample) =
        listOf(SCALE_AT, RATE_AT, SAMPLE_SIZE_AT).map { at -> header.number(sound.headerAt + at).toDouble() }
    val bytesPerSecond = rate * sample / scale
    // Its format says it once more. Where the two aren't the same the header's numbers are wrong: some give the samples of a
    // frame as its bytes.
    val said = saidPerSecondIn(header, sound)
    val isRight = bytesPerSecond > 0 && bytesPerSecond.isFinite() &&
        (said == 0.0 || isNear(bytesPerSecond, said))
    return bytesPerSecond.takeIf { isRight }
}

/** What a sound's format says. 0 for nothing. */
private fun saidPerSecondIn(header: ByteArray, sound: StreamPlaces) =
    if (sound.formatEnd - sound.formatAt >= 12) header.number(sound.formatAt + 8).toDouble() else 0.0

internal fun isNear(one: Double, other: Double) = one in other * 0.95..other * 1.05

/**
 * How long a block lasts. [saidUs] is what the stream's header says, or nonsense. The words of the format round it so much
 * that a long film would be seconds off at its end.
 */
private fun OldSoundHeader.blockUs(saidUs: Double): Double {
    samples?.let { return 1e6 * it / rate }
    val aboutUs = 1e6 * block / bytesPerSecond
    return if (isNear(saidUs, aboutUs)) saidUs else aboutUs
}

/**
 * Tells the [sounds] where their pieces lie, and the [keyFrames] of the stream [pictured], by the film's [index], which
 * lies at [indexAt].
 *
 * A piece ends where the next one begins, of whatever stream, or the index. So a size that reaches over that is a broken
 * number, and the right one is known: by the broken one a film of minutes would last for days.
 *
 * @return how many pictures that stream has.
 */
internal fun readIndex(
    index: ByteArray,
    size: Int,
    moviAt: Long,
    indexAt: Long,
    sounds: Map<Int, SoundPieces>,
    pictured: Int,
    keyFrames: KeyFrames,
): Int {
    if (size < INDEX_ENTRY) return 0
    var pictures = 0
    // Places count from the name of the list "movi", or from the start of the file, as Media3 has it.
    val start = if (index.number(8) > moviAt) 0 else moviAt + 8
    for (at in 0..size - INDEX_ENTRY step INDEX_ENTRY) {
        // "01wb" is a piece of the sound that is stream 1, and "00dc" or "00db" a picture of stream 0.
        val stream = 10 * (index[at] - '0'.code) + (index[at + 1] - '0'.code)
        val place = start + index.number(at + 8)
        when (index[at + 2]) {
            'w'.code.toByte() -> {
                val next = if (at + 2 * INDEX_ENTRY <= size) start + index.number(at + INDEX_ENTRY + 8) else indexAt
                val said = index.number(at + 12)
                sounds[stream]?.add(place, if (next >= place + 8) minOf(said, next - place - 8) else said)
            }
            'd'.code.toByte() -> if (stream == pictured) {
                if (index[at + 4].toInt() and KEY_FRAME != 0) keyFrames.add(place, pictures)
                pictures++
            }
        }
    }
    return pictures
}

private const val INDEX_ENTRY = 16
private const val KEY_FRAME = 0x10

/** The numbers of MPEG's sounds in an AVI. */
private const val LAYER_TWO: Byte = 0x50
private const val LAYER_THREE: Byte = 0x55

/** The size of an `AVISTREAMHEADER` without its frame, which some files leave out, and what stands in it where. */
private const val STREAM_HEADER = 48
private const val SCALE_AT = 20
private const val RATE_AT = 24
private const val LENGTH_AT = 32
private const val SAMPLE_SIZE_AT = 44

/** "avih", its size, and as much of the film's own header as says how many pictures there are. */
private const val MAIN_HEADER = 8 + 20

/** Where that header says whether there is an index. */
private const val FLAGS_AT = 8 + 12
private const val HAS_INDEX = 0x10

/** For a film of which nobody says how long it is, or of which that can't be. */
private const val SHORT_US = 10e6

/** Media3 multiplies a length with the number of a piece. More than that might be too much. */
private const val MOST_PIECES = 1_000_000L

/** Names of formats that aren't old, as `StreamFormatChunk` has them. */
private val MEDIA3S_OWN = setOf("H264", "avc1", "AVC1", "MJPG", "mjpg")

/** Whether the list begins here that has the film's pieces. */
private fun ByteArray.isMovi() = name(0) == "LIST" && name(8) == "movi"

/** Whether its size is still what programs write there until they know it. */
private fun ByteArray.isOpen() = number(4).let { it == 0L || it == 0xffffffffL }

internal fun ByteArray.name(at: Int) = String(this, at, 4, Charsets.ISO_8859_1)

internal fun ByteArray.number(at: Int): Long {
    var value = 0L
    for (i in 3 downTo 0) value = value shl 8 or (this[at + i].toLong() and 0xff)
    return value
}

/** One of eight bytes, for a place behind four gigabytes. */
internal fun ByteArray.place(at: Int): Long = number(at + 4) shl 32 or number(at)

private fun ByteArray.put(at: Int, value: Int) {
    for (i in 0..3) this[at + i] = (value shr 8 * i).toByte()
}

/** A sound's number has two bytes. */
private fun ByteArray.putNumberOf(sound: Byte, at: Int) {
    this[at] = sound
    this[at + 1] = 0
}

private fun ByteArray.eachChunk(from: Int, end: Int, block: (name: String, from: Int, end: Int) -> Unit) {
    var at = from
    while (at + 8 <= end) {
        val body = at + 8
        val next = body + number(at + 4)
        block(name(at), body, minOf(next, end.toLong()).toInt())
        // They begin at even places.
        at = minOf(next + (next and 1), end.toLong()).toInt()
    }
}
