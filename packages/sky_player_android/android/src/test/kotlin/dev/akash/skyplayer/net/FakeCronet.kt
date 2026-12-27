package dev.akash.skyplayer.net

import java.io.IOException
import java.net.URL
import java.net.URLConnection
import java.net.URLStreamHandlerFactory
import java.nio.ByteBuffer
import java.util.AbstractMap.SimpleImmutableEntry
import java.util.TreeMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import okhttp3.Headers.Companion.toHeaders
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import org.chromium.net.CronetEngine
import org.chromium.net.CronetException
import org.chromium.net.UploadDataProvider
import org.chromium.net.UrlRequest
import org.chromium.net.UrlResponseInfo

/**
 * In place of Google's Cronet, which can't run in a JVM. It asks a real server, through OkHttp.
 *
 * Where our wrapper counts on Cronet it does the same: callbacks come one after the other on the
 * executor, a redirect waits to be followed, a cancelled request says so and nothing more, and a
 * header that can't be sent throws from `start`. A request that follows a redirect by itself does it
 * as Chromium does: it takes all its headers along, the first host's cookies too, but its `Origin`
 * becomes `null`. An address of another kind is no request that it can make. It says that it speaks [protocol].
 */
internal class FakeCronet(var protocol: String = "http/1.1") : CronetEngine() {
    val requests = CopyOnWriteArrayList<FakeRequest>()

    /** Opens when the engine is shut down. */
    val shutDown = CountDownLatch(1)
    val isShutDown get() = shutDown.count == 0L

    /** Runs before a request to this address is made, and before one starts, on the thread that does it. */
    @Volatile
    var beforeBuild: (String) -> Unit = {}

    @Volatile
    var beforeStart: (FakeRequest) -> Unit = {}

    private val network = Executors.newCachedThreadPool { Thread(it, NETWORK).apply { isDaemon = true } }
    private val http =
        Origin.trust(OkHttpClient.Builder().dns(Origin.names)).followRedirects(false).build()

    override fun newUrlRequestBuilder(url: String, callback: UrlRequest.Callback, executor: Executor) =
        Builder(url, callback, executor)

    override fun shutdown() {
        check(requests.all { it.isDone }) { "Cannot shutdown with running requests." }
        shutDown.countDown()
    }

    override fun getVersionString() = "fake"

    override fun startNetLogToFile(fileName: String, logAll: Boolean) = Unit

    override fun stopNetLog() = Unit

    @Suppress("OVERRIDE_DEPRECATION")
    override fun getGlobalMetricsDeltas() = ByteArray(0)

    override fun openConnection(url: URL): URLConnection = throw UnsupportedOperationException()

    override fun createURLStreamHandlerFactory(): URLStreamHandlerFactory = throw UnsupportedOperationException()

    inner class Builder(
        private val url: String,
        private val callback: UrlRequest.Callback,
        private val executor: Executor,
    ) : UrlRequest.Builder() {
        private val headers = TreeMap<String, String>(String.CASE_INSENSITIVE_ORDER)

        override fun setHttpMethod(method: String): Builder = throw UnsupportedOperationException()

        override fun addHeader(header: String, value: String) = apply { headers[header] = value }

        override fun disableCache() = this

        override fun setPriority(priority: Int) = this

        override fun setUploadDataProvider(provider: UploadDataProvider, executor: Executor): Builder =
            throw UnsupportedOperationException()

        override fun allowDirectExecutor() = this

        override fun build(): UrlRequest {
            check(!isShutDown) { "Engine is shut down." }
            beforeBuild(url)
            return FakeRequest(url, headers, callback, executor).also { requests += it }
        }
    }

    inner class FakeRequest(
        val url: String,
        private val headers: TreeMap<String, String>,
        private val callback: UrlRequest.Callback,
        private val executor: Executor,
    ) : UrlRequest() {
        private var started = false
        private var over = false
        private var next: String? = null
        private var hops = 0
        private var response: Response? = null

        @Synchronized
        override fun start() {
            check(!started) { "Already started." }
            check(Thread.currentThread().name != NETWORK) { "Started on the network thread." }
            beforeStart(this)
            for ((name, value) in headers) {
                require(value.none { it == '\n' || it == '\r' }) { "Invalid header with headername: $name" }
            }
            started = true
            network.execute { ask(url) }
        }

        @Synchronized
        override fun followRedirect() {
            val target = checkNotNull(next) { "No redirect to follow." }
            next = null
            if (over) return
            if (++hops > 20) fail(IOException("net::ERR_TOO_MANY_REDIRECTS")) else network.execute { ask(target) }
        }

        @Synchronized
        override fun read(buffer: ByteBuffer) {
            require(buffer.isDirect) { "Not a direct buffer." }
            if (over) return
            val source = checkNotNull(response).body.byteStream()
            network.execute {
                try {
                    val bytes = ByteArray(buffer.remaining())
                    val count = source.read(bytes)
                    if (count < 0) {
                        say(last = true) { callback.onSucceeded(this, it) }
                    } else {
                        say {
                            buffer.put(bytes, 0, count)
                            callback.onReadCompleted(this, it, buffer)
                        }
                    }
                } catch (e: IOException) {
                    fail(e)
                }
            }
        }

        @Synchronized
        override fun cancel() {
            if (!started || over) return
            say(last = true) { callback.onCanceled(this, it) }
            network.execute { response?.close() }
        }

        @Synchronized
        override fun isDone() = over

        override fun getStatus(listener: UrlRequest.StatusListener) = executor.execute {
            listener.onStatus(if (isDone) Status.INVALID else Status.WAITING_FOR_RESPONSE)
        }

        private fun ask(address: String) {
            val url = address.toHttpUrlOrNull() ?: return fail(IOException("net::ERR_UNKNOWN_URL_SCHEME"))
            try {
                val request = Request.Builder().url(url).headers(headers.toHeaders())
                if (headers["Accept-Encoding"] == null) request.header("Accept-Encoding", "identity")
                val answer = http.newCall(request.build()).execute()
                response = answer
                val target = answer.header("Location")?.takeIf { answer.code in 300..399 }
                if (target == null) say { callback.onResponseStarted(this, it) } else redirect(url, answer, target)
            } catch (e: IOException) {
                fail(e)
            }
        }

        private fun redirect(from: HttpUrl, answer: Response, target: String) {
            val to = from.resolve(target)
            val isSameServer = from.host == to?.host && from.port == to.port
            if (headers["Origin"] != null && !isSameServer) headers["Origin"] = "null"
            val address = to?.toString() ?: target
            synchronized(this) { next = address }
            say { callback.onRedirectReceived(this, it, address) }
        }

        private fun fail(e: IOException) =
            say(last = true) { callback.onFailed(this, it, object : CronetException("net::ERR_FAILED", e) {}) }

        /** Speaks on the executor. Nothing is said after the [last] word. */
        private fun say(last: Boolean = false, word: (UrlResponseInfo) -> Unit) {
            val info = Info(url, response)
            synchronized(this) {
                if (over) return
                over = last
            }
            executor.execute {
                if (!last && isDone) return@execute
                try {
                    word(info)
                } catch (e: Exception) {
                    if (!last) fail(IOException(e))
                }
            }
        }
    }

    private inner class Info(private val asked: String, private val response: Response?) : UrlResponseInfo() {
        private val headers = response?.headers?.map { SimpleImmutableEntry(it.first, it.second) }.orEmpty()

        /** The address that answered: for a redirect the one that redirects. */
        override fun getUrl() = response?.request?.url?.toString() ?: asked
        override fun getUrlChain() = listOf(url)
        override fun getHttpStatusCode() = response?.code ?: 0
        override fun getHttpStatusText() = response?.message.orEmpty()
        override fun getAllHeadersAsList(): List<Map.Entry<String, String>> = headers
        override fun getAllHeaders(): Map<String, List<String>> =
            headers.groupByTo(TreeMap(String.CASE_INSENSITIVE_ORDER), { it.key }, { it.value })
        override fun wasCached() = false
        override fun getNegotiatedProtocol() = protocol
        override fun getProxyServer() = ""
        override fun getReceivedByteCount() = 0L
    }

    private companion object {
        const val NETWORK = "fake-cronet"
    }
}
