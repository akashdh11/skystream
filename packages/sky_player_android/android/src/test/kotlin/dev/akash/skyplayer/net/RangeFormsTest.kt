package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.okhttp.OkHttpDataSource
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.OutageTimes
import dev.akash.skyplayer.errors.PatientSource
import java.io.EOFException
import java.io.IOException
import java.net.ConnectException
import java.net.SocketException
import java.net.SocketTimeoutException
import javax.net.ssl.SSLHandshakeException
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import org.chromium.net.NetworkException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val BYTES = 3_000
private const val PATH = "/film"

/** Servers that refuse the form of a request, and send the same in another one. */
@RunWith(RobolectricTestRunner::class)
internal class RangeFormsTest {
    @get:Rule
    val bench = NetworkBench()

    private val origin get() = bench.origin
    private var film = filmOf(BYTES)

    private fun filmOf(bytes: Int) = ByteArray(bytes) { (it % 251).toByte() }

    /** The server sends what it [takes], and else refuses with the [status], or hangs up without one. */
    private fun serves(status: Int?, takes: (from: Int?, to: Int?) -> Boolean) = origin.on(PATH) { request ->
        if (takes(request.from(), request.to())) Origin.part(film, request).build() else refusal(status)
    }

    private fun refusal(status: Int?) =
        if (status != null) MockResponse(code = status, body = "no")
        else MockResponse.Builder().onResponseStart(SocketEffect.CloseSocket()).build()

    private val hasEnd = { _: Int?, to: Int? -> to != null }

    private fun isShort(most: Int) = { from: Int?, to: Int? -> to != null && to + 1 - (from ?: 0) <= most }

    /** What was asked for since the last time, without the second try of a connection that had waited. */
    private fun asked(): List<String?> {
        val all = origin.askedFor(PATH).map { it.one("Range") }
        origin.asked.clear()
        return all.filterIndexed { index, range -> index == 0 || range != all[index - 1] }
    }

    /** One open, with sizes that suit the small [film]. */
    private fun open(mayCount: Boolean = false): DataSource {
        val web = WebSource(OkHttpDataSource.Factory(bench.appClient).createDataSource())
        return ServerDataSource(web, { _, _ -> null }, RangeForms(listOf(900, 300, 100)), { mayCount })
    }

    /** What is asked for where the server refuses it with the [status]. */
    private fun DataSource.inVain(status: Int?, position: Int = 700): List<String?> {
        serves(status) { _, _ -> false }
        assertThrows(IOException::class.java) { reads(position) }
        return asked()
    }

    private fun DataSource.reads(position: Int, length: Int? = null) {
        val spec = DataSpec(Uri.parse(origin.at(PATH)), position.toLong(), length?.toLong() ?: C.LENGTH_UNSET.toLong())
        val to = if (length == null) film.size else position + length
        val got = ArrayList<Byte>()
        try {
            assertEquals((to - position).toLong(), open(spec))
            val buffer = ByteArray(4_096)
            while (true) {
                val count = read(buffer, 0, buffer.size)
                if (count == C.RESULT_END_OF_INPUT) break
                got += buffer.take(count)
            }
        } finally {
            close()
        }
        assertArrayEquals(film.copyOfRange(position, to), got.toByteArray())
    }

    private fun refused(status: Int, reads: () -> Unit) =
        assertEquals(status, assertThrows(InvalidResponseCodeException::class.java, reads).responseCode)

    @Test
    fun `all from a place on is asked for with its end where it is refused, and at once from then on`() {
        for (status in listOf(400, 403, 416, null)) {
            serves(status, hasEnd)
            val source = open()
            source.reads(700)
            assertEquals("$status", listOf("bytes=700-", "bytes=700-799", "bytes=800-2999"), asked())
            source.reads(5)
            assertEquals("$status", listOf("bytes=5-2999"), asked())
        }
    }

    @Test
    fun `also where the file itself is, or comes before that`() {
        serves(status = 400, hasEnd)
        open().reads(0)
        assertEquals(listOf(null, "bytes=0-99", "bytes=100-2999"), asked())

        serves(status = null) { from, to -> from == null || to != null }
        val source = open()
        source.reads(0)
        source.reads(700)
        assertEquals(listOf(null, "bytes=700-", "bytes=700-799", "bytes=800-2999"), asked())
    }

    @Test
    fun `where only short parts come it is asked for one after the other`() {
        for (status in listOf(400, 403, 416, null)) {
            serves(status, isShort(300))
            val source = open()
            source.reads(2_000)
            val finds = listOf("bytes=2000-", "bytes=2000-2099", "bytes=2100-2999", "bytes=2100-2399")
            assertEquals("$status", finds + listOf("bytes=2400-2699", "bytes=2700-2999"), asked())
            source.reads(2_500)
            assertEquals("$status", listOf("bytes=2500-2799", "bytes=2800-2999"), asked())
        }
    }

    @Test
    fun `a long part with an end comes so too, and no byte more is asked for`() {
        serves(status = 400, isShort(300))
        val source = open()
        source.reads(0, length = 650)
        assertEquals(listOf("bytes=0-649", "bytes=0-99", "bytes=100-399", "bytes=400-649"), asked())
        source.reads(50, length = 200)
        assertEquals(listOf("bytes=50-249"), asked())
    }

    @Test
    fun `a dead link costs one request more, once, and is heard as it was`() {
        serves(status = 403) { _, _ -> false }
        val source = open()
        refused(403) { source.reads(700) }
        assertEquals(listOf("bytes=700-", "bytes=700-799"), asked())
        refused(403) { source.reads(700) }
        assertEquals(listOf("bytes=700-"), asked())
    }

    @Test
    fun `where it may have counted another connection, or just hung up, the small part has a second try`() {
        for ((status, mayCount) in listOf(403 to true, null to false)) {
            val source = open(mayCount)
            assertEquals("$status", listOf(2, 2, 1), List(3) { source.inVain(status).size })
            serves(status, hasEnd)
            val other = open(mayCount)
            assertEquals("$status", 2, other.inVain(status).size)
            serves(status, hasEnd)
            other.reads(700)
            assertEquals("$status", listOf("bytes=700-", "bytes=700-799", "bytes=800-2999"), asked())
        }
        assertEquals("a 400 says it at once", listOf(2, 1), open(mayCount = true).run { List(2) { inVain(400).size } })
    }

    @Test
    fun `once it has refused every form it is asked for the small part, until it sends something`() {
        val source = open()
        serves(status = 403) { from, to -> from == 700 && to != null }
        refused(403) { source.reads(700) }
        assertEquals(listOf("700-", "700-799", "800-2999", "800-1699", "800-1099", "800-899").map { "bytes=$it" }, asked())
        assertEquals(listOf("bytes=700-799"), source.inVain(403))
        serves(status = 403, hasEnd)
        source.reads(700)
        assertEquals(listOf("bytes=700-799", "bytes=800-2999"), asked())
        source.reads(5)
        assertEquals(listOf("bytes=5-2999"), asked())
    }

    @Test
    fun `one that takes short parts, and refused them for a moment, is found out after that`() {
        val source = open()
        serves(status = 403) { from, to -> from == 700 && to != null }
        refused(403) { source.reads(700) }
        asked()
        serves(status = 403, isShort(300))
        source.reads(2_000)
        val asks = listOf("2000-2099", "2100-2999", "2100-2399", "2400-2699", "2700-2999")
        assertEquals(asks.map { "bytes=$it" }, asked())
    }

    @Test
    fun `one that has sent much at once isn't asked for little forever after a single refusal`() {
        serves(status = 403, hasEnd)
        val source = open()
        source.reads(700)
        asked()
        fun refusesOnce() = serves(status = 403) { from, to -> to != null && (from != 5 || to != 2_999) }
        refusesOnce()
        source.reads(5)
        assertEquals(listOf("bytes=5-2999", "bytes=5-904", "bytes=905-2999"), asked())
        source.reads(5)
        assertEquals(listOf("bytes=5-2999", "bytes=5-904", "bytes=905-2999"), asked())
    }

    @Test
    fun `a part that says it goes on beyond what was asked for ends there all the same`() {
        origin.on(PATH) { request ->
            val from = request.from() ?: 0
            if (request.to() == null) refusal(403) else Origin.range(film, from, film.size - 1).build()
        }
        open().reads(700)
        assertEquals(listOf("bytes=700-", "bytes=700-799", "bytes=800-2999"), asked())
    }

    @Test
    fun `a server that has sent as much refuses it for another reason`() {
        for (wants in listOf<(Int?, Int?) -> Boolean>({ _, _ -> true }, hasEnd)) {
            serves(status = 403, wants)
            val source = open()
            source.reads(700)
            asked()
            serves(status = 403) { _, _ -> false }
            refused(403) { source.reads(900) }
            assertEquals(1, asked().size)
        }
    }

    @Test
    fun `what a server refuses for a moment leaves no short parts behind`() {
        serves(status = 403, hasEnd)
        val source = open()
        source.reads(2_000)
        asked()
        serves(status = 403) { _, _ -> false }
        refused(403) { source.reads(5) }
        asked()
        serves(status = 403, hasEnd)
        source.reads(5)
        assertEquals(listOf("bytes=5-2999"), asked())
    }

    @Test
    fun `one that is busy, or says what is wrong, isn't asked in another form`() {
        for (status in listOf(401, 404, 410, 429, 500, 503, 509)) {
            serves(status, hasEnd)
            refused(status) { open().reads(700) }
            assertEquals("$status", listOf("bytes=700-"), asked())
        }
    }

    @Test
    fun `the whole file in place of the small part is none`() {
        origin.on(PATH) { if (it.to() == null) refusal(403) else MockResponse.Builder().body(Buffer().write(film)).build() }
        val source = open()
        var bytes = 0
        source.addTransferListener(object : TransferListener {
            override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
            override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
            override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
            override fun onBytesTransferred(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean, bytesTransferred: Int) {
                bytes += bytesTransferred
            }
        })
        refused(403) { source.reads(700) }
        assertEquals(listOf("bytes=700-", "bytes=700-799"), asked())
        assertEquals("nobody reads through it to the place", 0, bytes)
    }

    @Test
    fun `behind its last byte the film is over in every form`() {
        serves(status = 403) { from, to -> from == BYTES || to != null }
        val source = open()
        source.reads(700)
        asked()
        source.open(DataSpec(Uri.parse(origin.at(PATH)), BYTES.toLong(), C.LENGTH_UNSET.toLong()))
        assertEquals(C.RESULT_END_OF_INPUT, source.read(ByteArray(10), 0, 10))
        assertEquals(listOf("bytes=3000-"), asked())
    }

    private fun source(host: String = "films.example", isLiveHint: Boolean? = null, cached: Long = 0) = bench.open(
        sourceOf(origin.at(PATH, host), StreamKind.FILE, isLiveHint = isLiveHint),
        diskCacheBytes = cached,
    ).file().createDataSource()

    @Test
    fun `a film comes so over the engine's own way, with and without the disk cache`() {
        film = filmOf(3 shl 20)
        for (cached in listOf(0L, 64L shl 20)) {
            serves(status = null, isShort(1 shl 20))
            source(cached = cached).reads(1_000_000)
            assertEquals("bytes=1000000-1262143", asked()[1])
        }
    }

    @Test
    fun `a channel and what the app's own servers send are asked for once`() {
        serves(status = 403, hasEnd)
        refused(403) { source(isLiveHint = true).reads(0) }
        assertEquals(listOf(null), asked())
        val own = source(host = "localhost")
        refused(403) { own.open(DataSpec(Uri.parse(origin.at(PATH, "localhost")))) }
        assertEquals(listOf(null), asked())
    }

    @Test
    fun `nobody hears of a refusal that another form has undone`() {
        val told = mutableListOf<Int?>()
        fun opens() {
            val times = OutageTimes(firstMs = 0, againMs = listOf(0))
            val outage = Outage(false, { 0 }, times).apply { onFailure = { told += it.failure.httpStatus } }
            PatientSource(source(), outage, isFile = true).run {
                open(DataSpec(Uri.parse(origin.at(PATH)), 700, C.LENGTH_UNSET.toLong()))
                close()
            }
        }
        serves(status = 403, hasEnd)
        opens()
        assertEquals(emptyList<Int?>(), told)
        serves(status = 403) { _, _ -> false }
        assertThrows(IOException::class.java) { opens() }
        assertEquals(setOf(403), told.toSet())
    }

    @Test
    fun `only a word of the server or a connection that it ends may be for the form`() {
        // Android's own Cronet has no internal number for anybody.
        fun cronet(code: Int, name: String) = object : NetworkException("Exception in CronetUrlRequest: net::$name", null) {
            override fun getErrorCode() = code
            override fun getCronetInternalErrorCode() = -1
            override fun immediatelyRetryable() = false
        }
        for ((error, may) in listOf(
            EOFException() to true,
            SocketException("Connection reset by peer") to true,
            IOException("stream was reset: PROTOCOL_ERROR") to true,
            cronet(NetworkException.ERROR_OTHER, "ERR_EMPTY_RESPONSE") to true,
            cronet(NetworkException.ERROR_OTHER, "ERR_HTTP2_PROTOCOL_ERROR") to true,
            cronet(NetworkException.ERROR_CONNECTION_RESET, "ERR_CONNECTION_RESET") to true,
            cronet(NetworkException.ERROR_CONNECTION_CLOSED, "ERR_CONNECTION_CLOSED") to true,
            SSLHandshakeException("closed").apply { initCause(EOFException()) } to false,
            ConnectException("Failed to connect") to false,
            SocketTimeoutException("timeout") to false,
            cronet(NetworkException.ERROR_HOSTNAME_NOT_RESOLVED, "ERR_NAME_NOT_RESOLVED") to false,
            cronet(NetworkException.ERROR_OTHER, "ERR_CERT_DATE_INVALID") to false,
        )) assertEquals("$error", may, mayBeForTheForm(IOException(error)))
    }
}
