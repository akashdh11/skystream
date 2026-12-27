package dev.akash.skyplayer.store

/** A place in a [Room], and how many bytes follow there without a break. */
internal class Spot(val slot: Int, val at: Int, val count: Int)

/**
 * The bytes of the film from [from] up to [to], that one not included, in slots of a [room]. Whoever uses it holds the
 * store's lock. It says where bytes go and where they are, and moves none itself.
 */
internal class Stretch(private val room: Room, var mostBytes: Long = Long.MAX_VALUE) {
    private val slots = ArrayDeque<Int>()

    /** Where in the film the first slot begins. */
    private var base = 0L

    var from = 0L
        private set
    var to = 0L
        private set

    val bytes get() = to - from

    /** The room that it takes. */
    val heldBytes get() = slots.size.toLong() * room.slotBytes

    operator fun contains(place: Long) = place in from..<to

    /** From now on it is about the film from [place] on. */
    fun begin(place: Long) {
        clear()
        base = place
        from = place
        to = place
    }

    fun clear() {
        slots.forEach(room::give)
        slots.clear()
        from = to
        base = to
    }

    /** Where the next bytes go. Null: there is no room. */
    fun end(): Spot? {
        if (bytes >= mostBytes) return null
        val used = to - base
        if (used == slots.size.toLong() * room.slotBytes) slots += room.take() ?: return null
        val at = (used % room.slotBytes).toInt()
        return Spot(slots.last(), at, room.slotBytes - at)
    }

    /** So many bytes were written at [end]. */
    fun wrote(count: Int) {
        to += count
    }

    fun spot(place: Long): Spot? {
        if (place !in this) return null
        val inside = place - base
        val at = (inside % room.slotBytes).toInt()
        val count = minOf((room.slotBytes - at).toLong(), to - place).toInt()
        return Spot(slots[(inside / room.slotBytes).toInt()], at, count)
    }

    /** What lies before [place] isn't needed any more. Only whole slots go. */
    fun dropBefore(place: Long) {
        while (slots.isNotEmpty() && base + room.slotBytes <= minOf(place, to)) {
            room.give(slots.removeFirst())
            base += room.slotBytes
        }
        from = maxOf(from, base)
    }

    /** No more than [most] bytes stay, and at least one slot. What is farthest ahead goes. */
    fun cutTo(most: Long) {
        while (slots.size > maxOf(1, (most / room.slotBytes).toInt())) room.give(slots.removeLast())
        to = minOf(to, base + slots.size.toLong() * room.slotBytes)
        from = minOf(from, to)
    }
}
