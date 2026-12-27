package dev.akash.skyplayer

import dev.akash.skyplayer.buffer.OpenBuffers
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.StreamKind

/** What the parts around an ExoPlayer know of a stream that Media3 plays as a channel. For the main thread. */
internal interface LiveSigns {
    /** It is a film, whatever Media3 takes it for. */
    val isFilm: Boolean

    /** Whether it is read as one file. What was taken for one may turn out to be a playlist. */
    val isFile: Boolean

    /** Nothing but a channel comes this way, or lets go of its beginning. */
    val isChannel: Boolean

    /**
     * Whether nobody can say that the end of its data is its own: its server names no size, and has only closed the
     * connection.
     */
    val isEndUnsure: Boolean

    /**
     * By how much the clock in it has jumped on by itself before [placeMs], as where another programme begins. That is no film
     * that comes fast.
     */
    fun jumpedMs(placeMs: Long): Long

    /** When its playlist was read last, by [MainClock.nowMs]. Null where it has none. */
    val listReadAtMs: Long?

    /**
     * Whether nothing more was let in at some moment since this was asked last. Then what is loaded goes on with the
     * picture, as the end of a channel does, and tells nothing of the stream.
     */
    fun hasRested(): Boolean

    /** How much of it is kept behind the last that Media3 has loaded. */
    val storedMs: Long get() = 0

    /** It is known by now that it has no end. */
    fun isLive()
}

internal class SourceSigns(private val sources: SourceFactory, private val buffers: OpenBuffers) : LiveSigns {
    override val isFilm: Boolean get() = sources.isFilm
    override val isFile: Boolean get() = sources.kind == StreamKind.FILE
    override val isChannel: Boolean get() = sources.isChannel
    override val isEndUnsure: Boolean get() = sources.isEndUnsure
    override val listReadAtMs: Long? get() = sources.listReadAtMs

    override fun jumpedMs(placeMs: Long): Long = sources.jumpedMs(placeMs)

    override fun hasRested(): Boolean = buffers.hasRested()

    override val storedMs: Long get() = sources.film?.aheadMs ?: 0

    override fun isLive() {
        sources.isLive = true
    }
}
