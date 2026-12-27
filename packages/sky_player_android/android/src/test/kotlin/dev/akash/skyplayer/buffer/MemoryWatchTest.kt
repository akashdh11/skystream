package dev.akash.skyplayer.buffer

import android.app.ActivityManager
import android.app.Application
import android.content.ComponentCallbacks
import android.content.Context
import android.content.ContextWrapper
import androidx.test.core.app.ApplicationProvider
import java.util.concurrent.Executor
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class MemoryWatchTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private val system = app.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    private val questions = ArrayDeque<Runnable>()
    private var now = 1_000_000L
    private var heap = 0.0
    private var looks = 0

    @Test
    fun `each sign halves what may be held, down to 16 MiB`() {
        val watch = watch()
        assertEquals(64, watch.mib)
        app.onTrimMemory(5)
        app.onTrimMemory(20)
        assertEquals(64, watch.mib)
        app.onTrimMemory(10)
        assertEquals(32, watch.mib)
        now += 10_000
        app.onLowMemory()
        assertEquals(16, watch.mib)
        now += 10_000
        app.onTrimMemory(80)
        assertEquals(16, watch.mib)
    }

    @Test
    fun `signs that come together are one`() {
        val watch = watch()
        app.onTrimMemory(10)
        app.onTrimMemory(15)
        now += 1_000
        app.onLowMemory()
        assertEquals(32, watch.mib)
    }

    @Test
    fun `where Android gives no signs it asks, every ten seconds while something loads`() {
        val watch = watch(asks = true)
        assertEquals(0, questions.size)
        lowMemory(true)
        watch.somethingLoads()
        // On its own thread, never on the one that loads.
        assertEquals(64, watch.mib)
        answer()
        assertEquals(32, watch.mib)

        now += 9_999
        watch.somethingLoads()
        assertEquals(0, questions.size)
        now += 1
        lowMemory(false)
        repeat(100) { watch.somethingLoads() }
        assertEquals(1, questions.size)
        answer()
        assertEquals(32, watch.mib)

        now += 10_000
        lowMemory(true)
        watch.somethingLoads()
        answer()
        assertEquals(16, watch.mib)
    }

    @Test
    fun `where Android gives signs it doesn't ask the system`() {
        lowMemory(true)
        val watch = watch(asks = false)
        watch.somethingLoads()
        answer()
        assertEquals(64, watch.mib)
    }

    @Test
    fun `a full heap of the app's own is a sign on every Android`() {
        for (asks in listOf(false, true)) {
            heap = 0.8
            val watch = watch(asks)
            watch.somethingLoads()
            answer()
            assertEquals(64, watch.mib)
            now += 10_000
            heap = 0.9
            watch.somethingLoads()
            answer()
            assertEquals(32, watch.mib)
        }
    }

    @Test
    fun `where less can't be held nobody looks at the heap`() {
        heap = 0.9
        val watch = watch()
        repeat(4) {
            watch.somethingLoads()
            answer()
            now += 10_000
        }
        assertEquals(16, watch.mib)
        assertEquals("each look may cost a collection", 2, looks)
    }

    @Test
    fun `a question that takes long isn't asked twice`() {
        val watch = watch(asks = true)
        watch.somethingLoads()
        now += 60_000
        watch.somethingLoads()
        assertEquals(1, questions.size)
        answer()
        watch.somethingLoads()
        assertEquals(1, questions.size)
    }

    @Test
    fun `no thread to be had for the question is an answer`() {
        var asked = 0
        val watch = watch(asks = true) {
            asked++
            throw OutOfMemoryError("pthread_create (1040KB stack) failed: Try again")
        }
        watch.somethingLoads()
        assertEquals(32, watch.mib)
        // It asks again all the same.
        now += 10_000
        watch.somethingLoads()
        assertEquals(2, asked)
        assertEquals(16, watch.mib)
    }

    @Test
    fun `closed, it hears nothing any more, and nobody holds on to it`() {
        val heldBy = mutableSetOf<ComponentCallbacks>()
        val context = object : ContextWrapper(app) {
            override fun getApplicationContext() = this

            override fun registerComponentCallbacks(callback: ComponentCallbacks) {
                heldBy += callback
            }

            override fun unregisterComponentCallbacks(callback: ComponentCallbacks) {
                heldBy -= callback
            }
        }
        val watch = watch(asks = true, context)
        assertEquals(setOf(watch), heldBy)
        lowMemory(true)
        watch.somethingLoads()
        watch.close()
        assertEquals(emptySet<Any>(), heldBy)
        // The question was out already, and so was a sign.
        answer()
        watch.onTrimMemory(15)
        now += 60_000
        watch.somethingLoads()
        assertEquals(64, watch.mib)
        assertEquals(0, questions.size)
        // Once more does no harm.
        watch.close()
    }

    private val MemoryWatch.mib get() = capBytes shr 20

    private fun watch(
        asks: Boolean = false,
        context: Context = app,
        worker: Executor = Executor { questions += it },
    ) = MemoryWatch(
        context,
        ByteBudget(64 shl 20, 40_000, 60_000, 1_000, 3_000, 30_000),
        asks = asks,
        worker = worker,
        heap = { heap.also { looks++ } },
        now = { now },
    )

    private fun lowMemory(isLow: Boolean) =
        shadowOf(system).setMemoryInfo(ActivityManager.MemoryInfo().apply { lowMemory = isLow })

    private fun answer() = questions.removeFirst().run()
}
