package dev.akash.skyplayer.subtitles

import android.net.Uri
import android.util.Log
import androidx.annotation.WorkerThread
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.cs3.CueText
import dev.akash.skyplayer.cs3.readSubtitles
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.errors.isCancelled
import dev.akash.skyplayer.net.SkySubtitle
import dev.akash.skyplayer.net.toSubtitle
import dev.akash.skyplayer.pigeon.SubtitleMessage
import java.io.IOException
import java.util.concurrent.Executor
import java.util.concurrent.Future
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadFactory
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** The largest file that is read. A film's subtitles have a tenth of a megabyte. */
internal const val MOST_BYTES = 10 * 1024 * 1024

/** How long somebody waits for a file, from the moment it is asked for. */
internal const val PATIENCE_MS = 30_000L

/** How often a file is asked for again when the connection fails. */
private const val TRIES_AGAIN = 3

private const val TAG = "SkySubtitles"

/**
 * The subtitle files of one open: those of its source and those that are added. It outlives every player
 * that is built for the open, and [end]s with it.
 *
 * A file is fetched when it is chosen or added, and its bytes stay, so that nothing of it is asked for
 * twice. The film doesn't notice any of it. For the main thread only; what takes long runs elsewhere, and
 * comes back over [main].
 */
internal class ExternalSubtitles(
    files: List<SkySubtitle>,
    private val host: Host,
    private val alarms: Alarms,
    private val main: Executor,
    /** The viewer's choice, or null. It counts before the one that a file names. */
    private var encoding: String? = null,
) {
    /** The player. */
    interface Host {
        /** Somebody wants a file, which is to be fetched first. Gives the number of this wish, for [add]. */
        fun willAdd(): Int

        /** [file] can be read: it goes onto the list of tracks, and is picked unless a later [wish] was. Gives its id. */
        fun add(file: SubtitleMessage, wish: Int): String

        /** The file [id] can't be had. Something else is to be picked, and [tell] does the rest. */
        fun lost(id: String)

        /** Tells Dart the tracks as they are now. Once it knows them, it calls [choose], every time. */
        fun tell()

        /** What the clock runs from now on. Null shows nothing. */
        fun show(cues: SubtitleTimeline<CueText>?)
    }

    /** What came out of a file with this [encoding]: null where that gives no cues. */
    private class Reading(val encoding: String?, val cues: SubtitleTimeline<CueText>?)

    private class Loaded(val bytes: ByteArray, val reading: Reading)

    private class Entry(val file: SkySubtitle) {
        var loaded: Loaded? = null
        var job: Job? = null
    }

    /** One file on its way. [done] hears once how it went, null for a failure, unless it is called off. */
    private inner class Job(
        private val file: SkySubtitle,
        private val bytes: ByteArray?,
        private val encoding: String?,
        val done: (Loaded?) -> Unit,
    ) : Runnable {
        val giveUp = Runnable { finish(this, null) }
        val again = Runnable { begin(this) }
        var work: Future<*>? = null

        /** How often it was asked for again. */
        var tries = 0

        override fun run() {
            val loaded = try {
                load()
            } catch (e: IOException) {
                // What the film outlives must not cost it its subtitles: nobody would ask for them again.
                if (faultOf(e) == LoadFault.CONNECTION && !isCancelled(e)) return main.execute { later(this) }
                failed(e)
            } catch (e: Exception) {
                failed(e)
            } catch (e: OutOfMemoryError) {
                failed(e)
            }
            main.execute { finish(this, loaded) }
        }

        private fun load(): Loaded? {
            val all = bytes ?: fetch(way!!(file), file.uri)?.let { unpacked(it, MOST_BYTES) } ?: return null
            val reading = Reading(encoding, readSubtitles(all, encoding ?: file.charset, file.mimeType, language = file.language))
            return Loaded(all, reading)
        }

        /** The message of what went wrong may hold the address. */
        private fun failed(e: Throwable): Loaded? {
            Log.d(TAG, "A subtitle file can't be had: ${e.javaClass.simpleName}")
            return null
        }
    }

    private val entries = LinkedHashMap<String, Entry>()
    private val jobs = LinkedHashSet<Job>()

    /** The answers for files that are on the list, while Dart doesn't know that yet. */
    private val untold = ArrayList<(Boolean) -> Unit>()

    /** The answers for files that are on their way. */
    private val asked = LinkedHashMap<Job, (Boolean) -> Unit>()
    private var chosen: String? = null
    private var isOver = false

    @Volatile
    private var way: ((SkySubtitle) -> DataSource)? = null

    /** Four at most, which end when they have had nothing to do for a while. */
    private val workers = ThreadPoolExecutor(4, 4, 5, TimeUnit.SECONDS, LinkedBlockingQueue(), ThreadFactory {
        thread(start = false, name = "SkyPlayer subtitles", block = it::run)
    }).apply { allowCoreThreadTimeOut(true) }

    /** How many files are being worked on, also such that nobody waits for any more. */
    val working: Int get() = workers.activeCount

    init {
        files.forEachIndexed { number, file -> entries["x:$number"] = Entry(file) }
    }

    /** From now on files can be fetched, from what [way] gives for each. It is asked on a worker thread. */
    fun ready(way: (SkySubtitle) -> DataSource) {
        if (isOver) return
        this.way = way
        jobs.forEach(::begin)
    }

    /** Shows the file [id], and fetches it where that hasn't been done. Null shows none. */
    fun choose(id: String?) {
        if (isOver) return
        if (id != chosen) change(id)
        // Whoever chooses has told Dart.
        val answers = untold.toList()
        untold.clear()
        answers.forEach { it(true) }
    }

    /** No file shows until the next [choose]. */
    fun hide() {
        if (!isOver && chosen != null) change(null)
    }

    private fun change(id: String?) {
        val last = chosen?.let(entries::get)
        last?.let(::callOff)
        chosen = id
        // What showed goes at once, also where the next one still has to come.
        if (last?.loaded != null && id?.let(entries::get)?.isRead() != true) host.show(null)
        showChosen()
    }

    /**
     * Adds [file] and shows it. [answer] comes exactly once: true once Dart has it on its list and it
     * shows, false when it can't be had or read, and when the open is over.
     */
    fun add(file: SubtitleMessage, answer: (Boolean) -> Unit) {
        if (isOver) return answer(false)
        val subtitle = file.toSubtitle()
        val wish = host.willAdd()
        lateinit var job: Job
        job = Job(subtitle, null, encoding) { loaded ->
            asked.remove(job)
            if (loaded?.reading?.cues == null) {
                answer(false)
            } else {
                entries[host.add(file, wish)] = Entry(subtitle).also { it.loaded = loaded }
                untold += answer
                host.tell()
            }
        }
        asked[job] = answer
        start(job)
    }

    /** Reads what shows again as this [charset], and all that comes. Null goes by what each file says. */
    fun encoding(charset: String?) {
        if (isOver || charset == encoding) return
        encoding = charset
        showChosen()
    }

    /** The open is over. Whoever still waits hears false now, and nothing comes any more. */
    fun end() {
        if (isOver) return
        isOver = true
        jobs.toList().forEach(::callOff)
        workers.shutdownNow()
        val answers = asked.values + untold
        asked.clear()
        untold.clear()
        entries.clear()
        answers.forEach { it(false) }
    }

    /** Whether it has been read as it is to be read now. */
    private fun Entry.isRead() = loaded.let { it != null && it.reading.encoding == encoding }

    private fun showChosen() {
        val id = chosen ?: return
        val entry = entries[id] ?: return
        val loaded = entry.loaded
        when {
            loaded != null && entry.isRead() -> host.show(loaded.reading.cues)
            entry.job == null -> {
                val job = Job(entry.file, loaded?.bytes, encoding) { came(id, entry, it) }
                entry.job = job
                start(job)
            }
        }
    }

    private fun came(id: String, entry: Entry, loaded: Loaded?) {
        entry.job = null
        when {
            // Nothing comes out of it, however it is read. Where it was read before, another encoding may do.
            loaded == null || loaded.reading.cues == null && entry.loaded == null -> host.lost(id)
            else -> {
                entry.loaded = loaded
                showChosen()
            }
        }
    }

    private fun start(job: Job) {
        jobs += job
        alarms.later(PATIENCE_MS, job.giveUp)
        if (way != null) begin(job)
    }

    private fun begin(job: Job) {
        job.work = workers.submit(job)
    }

    /** The connection has failed. It is tried again after one, two and four seconds, as Media3 does with a film's own. */
    private fun later(job: Job) {
        if (job !in jobs) return
        if (job.tries == TRIES_AGAIN) return finish(job, null)
        alarms.later(1_000L shl job.tries++, job.again)
    }

    private fun finish(job: Job, loaded: Loaded?) {
        if (!jobs.remove(job)) return
        alarms.cancel(job.giveUp)
        alarms.cancel(job.again)
        // Where its time is up, it is still at work.
        job.work?.cancel(true)
        job.done(loaded)
    }

    private fun callOff(job: Job) {
        jobs -= job
        alarms.cancel(job.giveUp)
        alarms.cancel(job.again)
        job.work?.cancel(true)
    }

    private fun callOff(entry: Entry) {
        entry.job?.let(::callOff)
        entry.job = null
    }
}

/** All bytes at [uri], or null where they are too many, or can't be text. */
@WorkerThread
private fun fetch(source: DataSource, uri: String): ByteArray? = try {
    val length = source.open(DataSpec.Builder().setUri(Uri.parse(uri)).setFlags(DataSpec.FLAG_ALLOW_GZIP).build())
    if (length > MOST_BYTES) null else source.readAll()
} finally {
    runCatching { source.close() }
}

private fun DataSource.readAll(): ByteArray? {
    val all = Bytes(MOST_BYTES)
    val piece = ByteArray(16 * 1024)
    var isLookedAt = false
    while (true) {
        if (Thread.interrupted()) throw InterruptedException()
        val count = read(piece, 0, piece.size)
        val isEnd = count == C.RESULT_END_OF_INPUT
        if (!isEnd && !all.add(piece, count)) return null
        // A film, or the pictures of a VobSub file, aren't loaded to their end.
        if (!isLookedAt && (isEnd || all.size >= 1024)) {
            isLookedAt = true
            if (!all.mayBeText()) return null
        }
        if (isEnd) return all.toByteArray()
    }
}
