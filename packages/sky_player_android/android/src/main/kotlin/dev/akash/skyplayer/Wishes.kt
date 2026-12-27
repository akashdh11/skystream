package dev.akash.skyplayer

/** What the viewer wants. It outlives an open, and every ExoPlayer in it. */
internal class Wishes {
    /**
     * False also once Android has paused it for good, for another player or for want of headphones, and when somebody
     * is back after so long that nothing may start by itself ([Presence]).
     */
    var plays = false

    /** Whether the engine holds it back, for as long as it would play for nobody. That is no wish of the viewer's. */
    var isHeld = false

    /** What becomes of the two. */
    val playsNow get() = plays && !isHeld
    var rate = 1.0

    /** As it was asked for. It may be more than there is. */
    var volume = 1.0

    /** How all subtitle files are to be read. Null: as each says itself. */
    var subtitleEncoding: String? = null
    var subtitleDelayMs = 0L
}
