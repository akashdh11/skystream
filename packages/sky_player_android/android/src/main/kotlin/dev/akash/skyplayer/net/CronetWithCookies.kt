package dev.akash.skyplayer.net

import java.io.IOException
import java.net.URL
import java.net.URLConnection
import java.net.URLStreamHandlerFactory
import java.nio.ByteBuffer
import java.util.TreeMap
import java.util.concurrent.Executor
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import org.chromium.net.CronetEngine
import org.chromium.net.CronetException
import org.chromium.net.UploadDataProvider
import org.chromium.net.UrlRequest
import org.chromium.net.UrlResponseInfo

/** OkHttp's number, so that both stacks leave a circle at the same place. */
private const val MOST_HOPS = 20

/**
 * Cronet for one open: [engine], which all opens share, and the [cookies] of this one.
 *
 * Cronet keeps no cookies. When it follows a redirect by itself, it takes the headers of the first
 * request along as they were, the cookies for the first host among them, adds none for the next, and
 * turns `Origin` into `null`. So here every hop is a request of its own, with the source's headers and
 * the cookies that belong to its address. Media3's own way for a redirect that sets a cookie
 * (`setHandleSetCookieRequests`) stays off: it sends that cookie in place of the source's.
 */
internal class CronetWithCookies(
    private val engine: CronetEngine,
    private val cookies: SkyCookies,
) : CronetEngine() {
    override fun newUrlRequestBuilder(
        url: String,
        callback: UrlRequest.Callback,
        executor: Executor,
    ): UrlRequest.Builder = Builder(url, callback, executor)

    override fun getVersionString(): String = engine.versionString

    // Media3 asks for nothing else, and the engine isn't this open's to shut down.

    override fun shutdown() = notHere()

    override fun startNetLogToFile(fileName: String, logAll: Boolean) = notHere()

    override fun stopNetLog() = notHere()

    @Suppress("OVERRIDE_DEPRECATION")
    override fun getGlobalMetricsDeltas(): ByteArray = notHere()

    override fun openConnection(url: URL): URLConnection = notHere()

    override fun createURLStreamHandlerFactory(): URLStreamHandlerFactory = notHere()

    private fun notHere(): Nothing = throw UnsupportedOperationException()

    /** Notes what is asked for: each hop is built from it anew. */
    private inner class Builder(
        private val url: String,
        private val callback: UrlRequest.Callback,
        private val executor: Executor,
    ) : UrlRequest.Builder() {
        private val headers = TreeMap<String, String>(String.CASE_INSENSITIVE_ORDER)
        private var priority = UrlRequest.Builder.REQUEST_PRIORITY_MEDIUM

        /** Only a licence is asked for with a POST (`DrmUtil.java:179`), and that goes over OkHttp. */
        override fun setHttpMethod(method: String) = apply { require(method == "GET") }

        override fun addHeader(header: String, value: String) = apply { headers[header] = value }

        override fun setPriority(priority: Int) = apply { this.priority = priority }

        override fun setUploadDataProvider(
            uploadDataProvider: UploadDataProvider,
            executor: Executor,
        ): UrlRequest.Builder = notHere()

        // The engine has no cache of its own, and its callbacks have a thread of theirs.

        override fun disableCache() = this

        override fun allowDirectExecutor() = this

        override fun build(): UrlRequest = Request(url, headers, priority, callback, executor)
    }

    /** One request for Media3, and one of Cronet's for each address on its way. */
    private inner class Request(
        private var address: String,
        private val headers: TreeMap<String, String>,
        private val priority: Int,
        private val callback: UrlRequest.Callback,
        private val executor: Executor,
    ) : UrlRequest() {
        private val ownCookie = headers.remove("Cookie")
        private var hops = 0

        /** Guards the two below, so that no hop starts behind a [cancel]. */
        private val lock = Any()
        private var isOver = false

        @Volatile
        private var hop: Hop? = null

        override fun start() = go()

        override fun followRedirect() {
            val from = checkNotNull(hop)
            val target = checkNotNull(from.target)
            // A login is for the server it was sent to. OkHttp drops it there too, and for good.
            val stays = address.toHttpUrlOrNull().hasOriginOf(target.toHttpUrlOrNull())
            if (!stays) headers.remove("Authorization")
            address = target
            from.request.cancel()
            when {
                !isWebAddress(target) -> fail("A redirect out of the web", UnsupportedAddress())
                ++hops > MOST_HOPS -> fail("Too many redirects")
                else -> go()
            }
        }

        override fun cancel() {
            val running = synchronized(lock) {
                isOver = true
                hop
            }
            running?.request?.cancel()
        }

        override fun read(buffer: ByteBuffer) = checkNotNull(hop).request.read(buffer)

        override fun isDone() = synchronized(lock) { isOver } || hop?.request?.isDone == true

        /** Media3 waits for the answer without an end, so there is one at any time. */
        override fun getStatus(listener: UrlRequest.StatusListener) {
            val running = hop
            if (running != null) running.request.getStatus(listener)
            else executor.execute { listener.onStatus(UrlRequest.Status.INVALID) }
        }

        private fun go() {
            try {
                synchronized(lock) {
                    if (isOver) return
                    val next = Hop()
                    // First this, then the start: its first word may come at once.
                    hop = next
                    next.request.start()
                }
            } catch (e: RuntimeException) {
                // Its words may hold the header or the address that Cronet refused.
                fail("A request can't be made: ${e.javaClass.name}")
            }
        }

        private fun fail(why: String, cause: IOException? = null) {
            synchronized(lock) {
                isOver = true
                hop = null
            }
            executor.execute { callback.onFailed(this, null, Failure(why, cause)) }
        }

        /** One of Cronet's requests. Whatever it says once another has taken its place is passed over. */
        private inner class Hop : UrlRequest.Callback() {
            var target: String? = null

            val request: UrlRequest = engine.newUrlRequestBuilder(address, this, executor).also { builder ->
                builder.setPriority(priority)
                for ((name, value) in headers) builder.addHeader(name, value)
                cookie()?.let { builder.addHeader("Cookie", it) }
            }.build()

            private fun cookie(): String? {
                val url = address.toHttpUrlOrNull() ?: return ownCookie
                return cookies.header(url, listOfNotNull(ownCookie), ownCookie)
            }

            private fun take(info: UrlResponseInfo) {
                val url = info.url.toHttpUrlOrNull() ?: return
                val lines = info.allHeadersAsList.filter { it.key.equals("Set-Cookie", ignoreCase = true) }
                cookies.take(url, lines.map { it.value })
            }

            override fun onRedirectReceived(request: UrlRequest, info: UrlResponseInfo, newLocationUrl: String) {
                if (hop !== this) return
                take(info)
                target = newLocationUrl
                callback.onRedirectReceived(this@Request, info, newLocationUrl)
            }

            override fun onResponseStarted(request: UrlRequest, info: UrlResponseInfo) {
                if (hop !== this) return
                take(info)
                callback.onResponseStarted(this@Request, info.sayingHowItCame())
            }

            override fun onReadCompleted(request: UrlRequest, info: UrlResponseInfo, byteBuffer: ByteBuffer) {
                if (hop === this) callback.onReadCompleted(this@Request, info, byteBuffer)
            }

            override fun onSucceeded(request: UrlRequest, info: UrlResponseInfo) {
                if (hop === this) callback.onSucceeded(this@Request, info)
            }

            override fun onFailed(request: UrlRequest, info: UrlResponseInfo?, error: CronetException) {
                if (hop === this) callback.onFailed(this@Request, info, error)
            }

            override fun onCanceled(request: UrlRequest, info: UrlResponseInfo?) {
                if (hop === this) callback.onCanceled(this@Request, info)
            }
        }
    }

    private class Failure(why: String, cause: IOException?) : CronetException(why, cause)
}
