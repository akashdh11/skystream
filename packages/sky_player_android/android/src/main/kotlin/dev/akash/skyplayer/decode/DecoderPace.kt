package dev.akash.skyplayer.decode

/**
 * How fast the device's decoder is asked to run, in pictures a second.
 *
 * A phone clocks its decoder by what it is told here, and Media3 tells it the film's own rate. After a jump, and at a
 * start in the middle, every picture from the keyframe on has to be decoded before the first can be shown, which takes
 * seconds at that pace. Until then the decoder hurries, and no longer, or the phone gets warm.
 */
internal class DecoderPace(
    /** The decoders that have broken off in a hurry, in any film. None of them is asked for one again. */
    private val brokeOff: MutableSet<String>,
) {
    /** On the way to a place whose picture nobody has seen yet. */
    var isOnTheWay = false
        private set

    /** What the decoder was last told without a hurry. */
    private var usual: Float? = null

    /** The decoder that plays, where it may hurry at all. */
    private var decoder: String? = null

    /** The decoder that hurries now. The main thread asks, once the player has failed. */
    @Volatile
    private var hurried: String? = null

    /** A new decoder knows nothing of what the last one was told. [name] is null where it may not hurry. */
    fun newDecoder(name: String?) {
        decoder = name
        usual = null
        hurried = null
    }

    fun setOut() {
        isOnTheWay = true
    }

    fun arrive() {
        isOnTheWay = false
    }

    /**
     * What to tell the decoder now, or null for nothing. [filmRate] is what Media3 would, for a film of so many
     * [pixels] at this [speed], and null while that isn't known.
     */
    fun rate(filmRate: Float?, speed: Float, pixels: Long): Float? {
        // Media3 leaves a decoder at its last rate when it has no new one. After a hurry that would be the highest.
        usual = filmRate ?: usual
        val usual = usual ?: return null
        val mayHurry = isOnTheWay && speed == 1f && pixels <= FULL_HD && usual < HURRY
        hurried = decoder?.takeIf { mayHurry && it !in brokeOff }
        return if (hurried != null) HURRY else usual
    }

    /** To be told when the decoder has failed. Tells whether it was in a hurry, which it won't be again. */
    fun brokeOff(): Boolean {
        brokeOff += hurried ?: return false
        hurried = null
        return true
    }

    private companion object {
        /**
         * Above what a decoder says of itself: a Snapdragon 778G names 56 for 1080p, which changes nothing, and is at
         * its fastest from 200 on. Not the largest number there is, which some chips can't count with.
         */
        const val HURRY = 240f
    }
}
