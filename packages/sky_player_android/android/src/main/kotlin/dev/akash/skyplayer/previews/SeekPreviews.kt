package dev.akash.skyplayer.previews

import dev.akash.skyplayer.Alarms

/** What the pictures have to know of the film that plays. It is asked anew each time. */
internal interface Previewed {
    /** Whether it can have pictures. Null while nobody knows. */
    val fits: Boolean?

    /** Known where it [fits]. */
    val lengthMs: Long

    /** Whether it leaves the link to others for now. */
    val canSpare: Boolean

    /** How much of it is loaded ahead of what plays. */
    val aheadMs: Long

    /** Whether Android says that memory is low. */
    val isShortOfMemory: Boolean

    /** Whether its buffer had to shrink for want of memory. It never grows again. */
    val hasShrunk: Boolean
}

/** Makes pictures, one at a time. From the first on it holds a decoder and a connection, until [end]. */
internal interface PictureTaker {
    /** Whether no more will come: the host refuses, or nothing here decodes the film. */
    val isHopeless: Boolean

    /** Takes the picture that is nearest to [placeMs]. [done] hears of it on the main thread: null when there is none. */
    fun take(placeMs: Long, done: (Shot?) -> Unit)

    /** Lets go of everything, also in the middle of a picture. Nobody hears of that one any more. */
    fun end()
}

/**
 * The pictures on the seek bar, for one open: when one is made, and what the app is told. All of it is for the main
 * thread.
 *
 * It takes nothing from the film. A picture is begun only while that has all it wants, and where it needs the link
 * itself for longer than a moment, or waits for it, the one that is being made ends, and its connection with it.
 * There are hosts that give a viewer only one. Whatever goes wrong ends the pictures for this open, without a word.
 */
internal class SeekPreviews(
    private val film: Previewed,
    private val alarms: Alarms,
    /** Null when none can be made. */
    private val newTaker: () -> PictureTaker?,
    /** Makes a picture narrower, on another thread. */
    private val narrow: (jpeg: ByteArray, width: Int, done: (ByteArray?) -> Unit) -> Unit,
) {
    private class Ask(val positionMs: Long, val maxWidth: Int, val answer: (ByteArray?) -> Unit)

    private val store = PictureStore()

    /** Null until it is known that the film fits. */
    private var order: PictureOrder? = null

    /** Null while there is nothing to do, or the film needs the link. */
    private var taker: PictureTaker? = null

    /** The place whose picture is being made. */
    private var making: Long? = null
    private var ask: Ask? = null

    /** Where the finger was last. */
    private var finger: Long? = null
    private var isOver = false
    private var hasBegun = false

    /** At how many looks in a row the film has needed the link, or could spare it, or nothing was to be done. */
    private var needed = 0
    private var spared = 0
    private var idle = 0

    /** How many places in a row gave no picture, and how many pictures the film broke off for want of the link. */
    private var failed = 0
    private var brokenOff = 0

    private var isLooking = false
    private val look = Runnable(::looks)
    private val isLate = Runnable(::answer)
    private val takesTooLong = Runnable(::giveUp)

    /** Whether the app will ask for any. */
    var isWanted = false
        set(value) {
            if (field == value) return
            field = value
            if (value) return filmChanged()
            rest()
            order = null
            store.clear()
        }

    /** The film has something new: what it is, or that it plays. */
    fun filmChanged() {
        if (isOver || !isWanted) return
        if (film.fits != true) return rest()
        if (order == null) order = PictureOrder(film.lengthMs)
        goOn()
    }

    /**
     * The film stands. It says so at each seek, too, also where it has all that it needs. Where it [isBehind], it stands
     * by itself with enough ahead: the device has too much to do, and a second player is what it can do without.
     */
    fun filmWaits(isBehind: Boolean = false) = if (isBehind && taker != null) giveUp() else leave()

    /**
     * A load of the film has failed. Another connection of ours may be why, also one that has gone by now: a host that
     * cut the film's for it is only noticed when the film reads on. One that [isTurnedAway] gets no other from here on.
     */
    fun filmFailed(isTurnedAway: Boolean = false) {
        if (hasBegun || isTurnedAway) giveUp()
    }

    /** Nobody looks, or there is no ExoPlayer. It goes on with [filmChanged]. */
    fun rest() {
        leave()
        stopLooking()
    }

    /**
     * Answers with the picture nearest to [positionMs], at most [maxWidth] pixels wide: at once when there will be none
     * nearer, and else when that is made, but within a second. Null: there is none.
     */
    fun ask(positionMs: Long, maxWidth: Int, answer: (ByteArray?) -> Unit) {
        val before = ask
        ask = null
        alarms.cancel(isLate)
        before?.answer?.invoke(null)
        val order = order
        if (order == null || maxWidth <= 0) return answer(null)
        order.asks(positionMs)
        finger = positionMs
        ask = Ask(positionMs, maxWidth, answer)
        goOn()
        // The film comes first, and this doesn't wait for it.
        if (order.isMade(positionMs) || making == null) answer() else alarms.later(ANSWER_MS, isLate)
    }

    private fun answer() {
        val ask = ask ?: return
        this.ask = null
        alarms.cancel(isLate)
        val jpeg = order?.let { store.nearest(ask.positionMs, it.reachMs) }
        if (jpeg == null || ask.maxWidth >= PREVIEW_WIDTH) ask.answer(jpeg) else narrow(jpeg, ask.maxWidth, ask.answer)
    }

    /** No more are made for this open. What is there stays. */
    fun giveUp() {
        isOver = true
        rest()
    }

    /** Lets go of everything. Whoever waits gets nothing: a picture would be one of a film that has gone. */
    fun end() {
        order = null
        store.clear()
        giveUp()
    }

    private fun looks() {
        isLooking = false
        val canSpare = film.canSpare
        needed = if (canSpare) 0 else needed + 1
        spared = if (canSpare) spared + 1 else 0
        if (needed > 1) {
            // On such a link none would ever come to its end. A jump of the viewer's ends one, too, and tells nothing.
            if (making != null && ++brokenOff == MOST_BROKEN_OFF) return giveUp()
            leave()
        }
        goOn()
        idle = if (making == null && order?.next() == null) idle + 1 else 0
        if (idle >= IDLE_LOOKS) leave()
    }

    /** Begins with the next picture if there is one to make and the film can spare the link, and looks again later. */
    private fun goOn() {
        val order = order ?: return
        // It may be another film by now, or nobody looks. Whoever changes that says so, see [filmChanged].
        if (isOver || !isWanted || taker == null && film.fits != true) return
        // The pictures end for this film once its buffer had to shrink: a second player costs as much as was missing.
        if (film.hasShrunk) return giveUp()
        val next = order.next()
        if (next != null && making == null && film.canSpare && mayBegin() && hasRoom()) make(next)
        if (taker == null && next == null || isLooking || isOver) return
        isLooking = true
        alarms.later(LOOK_MS, look)
    }

    /** The first one waits for longer, but no buffer has to hold so much. */
    private fun mayBegin() = hasBegun || film.aheadMs >= AHEAD_MS || spared >= FULL_LOOKS

    /** No taker while Android says that memory is low. */
    private fun hasRoom() = taker != null || !film.isShortOfMemory

    private fun make(place: Long) {
        val taker = taker ?: newTaker() ?: return giveUp()
        this.taker = taker
        hasBegun = true
        making = place
        alarms.later(TAKES_MS, takesTooLong)
        taker.take(place) { if (taker === this.taker) made(place, it, taker.isHopeless) }
    }

    private fun made(place: Long, shot: Shot?, isHopeless: Boolean) {
        val order = order ?: return
        making = null
        alarms.cancel(takesTooLong)
        brokenOff = 0
        failed = if (shot == null) failed + 1 else 0
        // A place without a picture isn't tried again.
        order.made(place)
        if (shot != null) order.forget(store.put(shot, place, finger ?: place))
        if (isHopeless || failed == MOST_FAILED) return giveUp()
        if (ask?.let { order.isMade(it.positionMs) } == true) answer()
        goOn()
    }

    private fun leave() {
        val old = taker ?: return
        taker = null
        idle = 0
        if (making != null) {
            making = null
            alarms.cancel(takesTooLong)
        }
        old.end()
        // Nothing comes for a while.
        answer()
    }

    private fun stopLooking() {
        isLooking = false
        alarms.cancel(look)
        needed = 0
        spared = 0
    }

    companion object {
        /** So much a film has ahead before the first picture is made. */
        const val AHEAD_MS = 30_000L

        const val LOOK_MS = 500L

        /** A second, less what the way to Dart may take. */
        const val ANSWER_MS = 900L

        /** What takes longer has come to a stand somewhere, maybe in a decoder. The first one builds a player, too. */
        const val TAKES_MS = 20_000L

        /** A film that spares the link for so many looks has a full buffer. For a moment it does so between two loads. */
        private const val FULL_LOOKS = 4

        /** So long the decoder and the connection wait for the next ask. */
        private const val IDLE_LOOKS = 10
        private const val MOST_FAILED = 3
        private const val MOST_BROKEN_OFF = 3
    }
}
