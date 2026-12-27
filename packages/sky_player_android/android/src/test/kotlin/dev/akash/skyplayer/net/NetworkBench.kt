package dev.akash.skyplayer.net

import android.content.Context
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.SkyPlayerAndroidHooks
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import okhttp3.Dns
import okhttp3.Interceptor
import okhttp3.OkHttp
import okhttp3.OkHttpClient
import org.junit.rules.ExternalResource
import org.robolectric.util.ReflectionHelpers

/**
 * The engine's whole network between a test and a real server. OkHttp finds the made-up names
 * through [appClient].
 */
internal class NetworkBench : ExternalResource() {
    val origin = Origin()

    /** What the device's Cronet is. Null: it has none. */
    var cronet: () -> FakeCronet? = { null }

    /** The device's own DNS, which only the resolver of a DNS-over-HTTPS service asks here. */
    var systemDns: Dns = Origin.names

    /** For so long a film's server may be silent before it is asked twice. Many a test holds an answer for some seconds. */
    var leastPauseMs = 60_000L

    /** What waits for the idle minute. A test lets it pass with [passIdleTime]. */
    val waiting = CopyOnWriteArrayList<() -> Unit>()

    val context: Context get() = ApplicationProvider.getApplicationContext()

    val stacks by lazy {
        HttpStacks(context, { cronet() }, { systemDns.lookup(it) }, { appClient }, { Pauses(leastPauseMs) }) { delay, task ->
            check(delay == HttpStacks.IDLE_MS)
            waiting += task
        }
    }

    override fun before() {
        // In the app AndroidX Startup does it. OkHttp finds its list of public domains with it.
        OkHttp.initialize(context)
        // Media3 has one for the whole process: a slow server of one test would choose the quality for the next.
        ReflectionHelpers.setStaticField(DefaultBandwidthMeter::class.java, "singletonInstance", null)
    }

    override fun after() {
        SkyPlayerAndroidHooks.clientFor = null
        origin.close()
    }

    /** What the app's own client is built on, and the engine's. */
    var appClient: OkHttpClient = Origin.trust(OkHttpClient.Builder().dns(Origin.names)).build()

    /** The app gives its client with what [find] has for a handle in it. Null: nobody knows that handle. */
    fun interceptBy(find: (handle: String) -> Interceptor?) {
        SkyPlayerAndroidHooks.clientFor = { handle ->
            find(handle)?.let { appClient.newBuilder().addInterceptor(it).build() }
        }
    }

    fun open(source: SkySource, doh: DohServer? = null, diskCacheBytes: Long = 0): SourceNetwork =
        stacks.open(source, doh, diskCacheBytes)

    fun passIdleTime() {
        val due = waiting.toList()
        waiting.clear()
        for (task in due) task()
    }
}

/** Waits until something [isSo], and fails when that takes too long. */
internal fun waitUntil(what: String, isSo: () -> Boolean) {
    // Only what fails waits so long. Ten seconds were too few on a Mac that is very busy.
    val end = System.nanoTime() + TimeUnit.SECONDS.toNanos(40)
    while (!isSo()) {
        check(System.nanoTime() < end) { "Waited in vain until $what" }
        Thread.sleep(1)
    }
}

/** Reads what this gives for [address] to its end, as a loader of Media3 does. */
internal fun DataSource.Factory.read(address: String, position: Long = 0, length: Long = C.LENGTH_UNSET.toLong()) =
    createDataSource().read(address, position, length)

internal fun DataSource.read(address: String, position: Long = 0, length: Long = C.LENGTH_UNSET.toLong()): String =
    read(DataSpec.Builder().setUri(address).setPosition(position).setLength(length).build())

internal fun DataSource.read(what: DataSpec): String {
    try {
        open(what)
        return String(DataSourceUtil.readToEnd(this))
    } finally {
        DataSourceUtil.closeQuietly(this)
    }
}
