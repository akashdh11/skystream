package dev.akash.testplugins

import android.content.Context
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.SearchResponse
import com.lagradost.cloudstream3.SubtitleFile
import com.lagradost.cloudstream3.plugins.Plugin
import com.lagradost.cloudstream3.utils.ExtractorApi
import com.lagradost.cloudstream3.utils.ExtractorLink
import com.lagradost.cloudstream3.utils.ExtractorLinkType
import com.lagradost.cloudstream3.utils.newExtractorLink
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeout
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicReference

// The engine's tests of what the app's scheduler asks of it (plan 2F). These live outside the engine's packages: an
// error's stack finds them as it finds an extension's (the registry passes over the engine's own frames).

/** A plugin with one provider, [SchedulerApi]. */
class SchedulerPlugin : Plugin() {
    override fun load(context: Context) {
        registerMainAPI(SchedulerApi())
    }
}

/**
 * Its search does what the query says: "wait" waits until it's cancelled, "oom" runs out of memory, "unwritable" fails
 * with an error that can't be written, "thread" starts a thread that runs out of memory, and "late" blocks its thread
 * until [lateRelease], then runs out of memory: code that runs on after its call ended. Its links find one, then, for
 * "oom", run out of memory; for "late" they do as its search does. "slow" takes 400 ms to find it, "hangs" finds it and
 * never ends ("slow hangs" is both), "own time" has a limit of its own that runs out then, and "nothing" never finds any.
 */
class SchedulerApi : MainAPI() {
    override var name = "Test scheduler"

    override suspend fun search(query: String): List<SearchResponse>? {
        when (query) {
            "wait" -> {
                started.complete(Unit)
                try {
                    awaitCancellation()
                } finally {
                    ended.complete(Unit)
                }
            }
            "oom" -> throw OutOfMemoryError("Java heap space")
            "unwritable" -> throw Unwritable()
            "thread" -> thread = Thread { throw OutOfMemoryError("Java heap space") }.apply { start() }
            "late" -> late()
        }
        return emptyList()
    }

    override suspend fun loadLinks(
        data: String,
        isCasting: Boolean,
        subtitleCallback: (SubtitleFile) -> Unit,
        callback: (ExtractorLink) -> Unit,
    ): Boolean {
        if (data == "late") late()
        if (data == "nothing") awaitCancellation()
        if (data.startsWith("slow")) delay(400)
        callback(newExtractorLink(name, "Server 1", "https://skystream.invalid/video.m3u8", ExtractorLinkType.M3U8))
        if (data == "oom") throw OutOfMemoryError("Java heap space")
        if (data.endsWith("hangs")) awaitCancellation()
        if (data == "own time") withTimeout(50) { awaitCancellation() }
        return true
    }

    companion object {
        /** Its waiting search has begun. */
        @JvmStatic
        var started = CompletableDeferred<Unit>()

        /** Its waiting search's code has ended. */
        @JvmStatic
        var ended = CompletableDeferred<Unit>()

        /** The thread its "thread" search started. */
        @JvmStatic
        var thread: Thread? = null

        /** An out-of-memory error from its code, as its main-thread code would fail with one. */
        fun outOfMemory(): OutOfMemoryError = OutOfMemoryError("Java heap space")

        /** Counted when a "late" call blocks. */
        @JvmStatic
        var lateBlocking = CountDownLatch(1)

        /** What a "late" call blocks on: its thread, which cancelling the call doesn't reach. */
        @JvmStatic
        var lateRelease = CountDownLatch(1)

        private fun late(): Nothing {
            lateBlocking.countDown()
            lateRelease.await()
            throw OutOfMemoryError("Java heap space")
        }
    }
}

/**
 * A plugin whose load registers a provider and an extractor; the load [gate] holds then blocks until it's released, and
 * registers a second extractor after: a load that outlives its request. Any other load goes straight through.
 */
class BlockingLoadPlugin : Plugin() {
    val api = BlockedApi()
    val extractor = BlockedExtractor()
    val lateExtractor = BlockedExtractor()

    override fun load(context: Context) {
        instances += this
        registerMainAPI(api)
        registerExtractorAPI(extractor)
        val held = gate.getAndSet(null) ?: return
        loading.countDown()
        held.await()
        registerExtractorAPI(lateExtractor)
    }

    override fun beforeUnload() {
        unloaded += this
    }

    companion object {
        /** What the next load blocks on, if anything. */
        @JvmStatic
        val gate = AtomicReference<CountDownLatch?>()

        /** Counted when a load blocks. */
        @JvmStatic
        var loading = CountDownLatch(1)

        /** Each load's plugin, in the order they began. */
        @JvmStatic
        val instances: MutableList<BlockingLoadPlugin> = Collections.synchronizedList(mutableListOf())

        /** Each unloaded plugin. */
        @JvmStatic
        val unloaded: MutableList<BlockingLoadPlugin> = Collections.synchronizedList(mutableListOf())
    }
}

/** [BlockingLoadPlugin]'s provider. */
class BlockedApi : MainAPI() {
    override var name = "Test blocked"
}

/** [BlockingLoadPlugin]'s extractors. */
class BlockedExtractor : ExtractorApi() {
    override val name = "Test blocked"
    override val mainUrl = "https://skystream.invalid"
    override val requiresReferer = false
}

/** An error whose message can't be read, so it can't be written: as an extension's own error class can be. */
class Unwritable : RuntimeException() {
    override val message: String
        get() = throw IllegalStateException("its message can't be read")
}

/** An out-of-memory error whose stack can't be read, so its extension can't be found: as can happen short of memory. */
class UnreadableOutOfMemory : OutOfMemoryError() {
    override fun getStackTrace(): Array<StackTraceElement> = throw IllegalStateException("its stack can't be read")
}

/** An out-of-memory error that can't be written either: a second one while writing the first, in effect. */
class UnwritableOutOfMemory : OutOfMemoryError() {
    override val message: String
        get() = throw IllegalStateException("its message can't be read")
}
