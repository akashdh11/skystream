package dev.akash.skyplayer.store

import android.os.MemoryFile
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.util.PriorityQueue

/**
 * Where the store keeps the film's bytes: in slots of the same size, outside the Java heap. Who takes one gives it back.
 * Whoever uses it holds the store's lock.
 */
internal abstract class Room(val slotBytes: Int, private val mostSlots: Int) : Closeable {
    /** How much goes in at the most. */
    val bytes = mostSlots.toLong() * slotBytes

    private val free = PriorityQueue<Int>()
    private var made = 0

    /** Null: there is no more. */
    fun take(): Int? = free.poll() ?: if (made < mostSlots) made++ else null

    /** What is in [slot] isn't needed any more. */
    fun give(slot: Int) {
        free += slot
        letGo(slot)
    }

    protected open fun letGo(slot: Int) = Unit

    /** @throws IOException when there is no room after all */
    abstract fun write(slot: Int, at: Int, bytes: ByteArray, count: Int)

    abstract fun read(slot: Int, at: Int, bytes: ByteArray, offset: Int, count: Int)
}

/**
 * One file in [folder]. It is taken out of the folder as soon as it is open, so Android has its room back when it is
 * closed, and also when the app is killed.
 *
 * Not over a `FileChannel`: that closes itself when Media3 interrupts whoever reads.
 */
internal class FileRoom(folder: File, slotBytes: Int, mostSlots: Int) : Room(slotBytes, mostSlots) {
    private val file: RandomAccessFile

    init {
        folder.mkdirs()
        // What an app that was killed in the next few lines has left there.
        folder.listFiles()?.forEach(File::delete)
        val place = File.createTempFile("film", null, folder)
        try {
            file = RandomAccessFile(place, "rw")
        } finally {
            place.delete()
        }
    }

    override fun write(slot: Int, at: Int, bytes: ByteArray, count: Int) {
        goTo(slot, at)
        file.write(bytes, 0, count)
    }

    override fun read(slot: Int, at: Int, bytes: ByteArray, offset: Int, count: Int) {
        goTo(slot, at)
        file.readFully(bytes, offset, count)
    }

    private fun goTo(slot: Int, at: Int) = file.seek(slot.toLong() * slotBytes + at)

    override fun close() = file.close()
}

/** Slots that are made when they are written to, and let go of as soon as nobody needs them. */
internal abstract class LooseRoom<T : Any>(slotBytes: Int, mostSlots: Int) : Room(slotBytes, mostSlots) {
    private val slots = HashMap<Int, T>()

    override fun write(slot: Int, at: Int, bytes: ByteArray, count: Int) =
        put(slots.getOrPut(slot, ::make), at, bytes, count)

    override fun read(slot: Int, at: Int, bytes: ByteArray, offset: Int, count: Int) =
        get(slots.getValue(slot), at, bytes, offset, count)

    override fun letGo(slot: Int) {
        slots.remove(slot)?.let(::end)
    }

    override fun close() {
        slots.values.forEach(::end)
        slots.clear()
    }

    protected abstract fun make(): T
    protected abstract fun put(memory: T, at: Int, bytes: ByteArray, count: Int)
    protected abstract fun get(memory: T, at: Int, bytes: ByteArray, offset: Int, count: Int)
    protected open fun end(memory: T) = Unit
}

/** Memory that Java doesn't count. A `ByteBuffer.allocateDirect` would lie in Java's heap on Android. */
internal class MemoryRoom(slotBytes: Int, mostSlots: Int) : LooseRoom<MemoryFile>(slotBytes, mostSlots) {
    override fun make() = MemoryFile(null, slotBytes)

    override fun put(memory: MemoryFile, at: Int, bytes: ByteArray, count: Int) = memory.writeBytes(bytes, 0, at, count)

    override fun get(memory: MemoryFile, at: Int, bytes: ByteArray, offset: Int, count: Int) {
        memory.readBytes(bytes, at, offset, count)
    }

    override fun end(memory: MemoryFile) = memory.close()
}

/** In Java's heap, and small: what is left where the storage fails. The film then comes as without a store. */
internal open class HeapRoom(slotBytes: Int, mostSlots: Int) : LooseRoom<ByteArray>(slotBytes, mostSlots) {
    override fun make() = ByteArray(slotBytes)

    override fun put(memory: ByteArray, at: Int, bytes: ByteArray, count: Int) {
        bytes.copyInto(memory, at, 0, count)
    }

    override fun get(memory: ByteArray, at: Int, bytes: ByteArray, offset: Int, count: Int) {
        memory.copyInto(bytes, offset, at, at + count)
    }
}
