package dev.akash.skyplayer.session

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Log
import dev.akash.skyplayer.net.DohServer
import dev.akash.skyplayer.net.SkyDns
import java.io.ByteArrayOutputStream
import java.io.FileInputStream
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.math.max
import okhttp3.Call
import okhttp3.Dns
import okhttp3.OkHttpClient
import okhttp3.Request

/**
 * The title's picture, for the notification and the lock screen.
 *
 * It is fetched here and handed on as it is, small: with its address Media3 would fetch it in its full size,
 * and the system and its log would get to see that. One that can't be had is missed by nobody.
 */
internal class Artwork(
    private val post: (Runnable) -> Unit,
    private val timeoutMs: Long = 10_000,
    /** It is there. */
    private val onNews: () -> Unit,
) {
    var picture: ByteArray? = null
        private set
    private var address: String? = null
    private var fetching: Fetching? = null

    /** From now on it is that at [address]. [doh] is the resolver the viewer has chosen. */
    fun show(address: String?, doh: DohServer?) {
        if (address == this.address) return
        end()
        this.address = address ?: return
        val next = Fetching(address, doh)
        fetching = next
        thread(name = "SkyPlayer artwork") {
            val picture = next.fetch() ?: return@thread
            post {
                if (fetching === next) {
                    this.picture = picture
                    onNews()
                }
            }
        }
    }

    fun end() {
        address = null
        fetching?.end()
        fetching = null
        // It would be the last episode's.
        picture = null
    }

    private inner class Fetching(private val address: String, private val doh: DohServer?) {
        @Volatile
        private var isOver = false

        @Volatile
        private var call: Call? = null

        fun end() {
            isOver = true
            call?.cancel()
        }

        /** What goes wrong is told by its name alone: the words may hold the address. */
        fun fetch(): ByteArray? = try {
            small(read())
        } catch (e: Exception) {
            missing(e)
        } catch (e: OutOfMemoryError) {
            missing(e)
        }

        private fun missing(e: Throwable): ByteArray? {
            if (!isOver) Log.d("SkyPlayer", "The picture for the notification can't be had: ${e.javaClass.name}")
            return null
        }

        private fun read(): ByteArray {
            val uri = Uri.parse(address)
            // The app may have it already.
            if (uri.scheme == "file") return FileInputStream(uri.path).use(::readAll)
            val client = CLIENT.newBuilder().callTimeout(timeoutMs, TimeUnit.MILLISECONDS)
            if (doh != null) client.dns(SkyDns.over(doh, Dns.SYSTEM))
            val call = client.build().newCall(Request.Builder().url(address).build())
            this.call = call
            if (isOver) throw IOException("Nobody wants it any more")
            return call.execute().use {
                if (!it.isSuccessful) throw IOException("The server says ${it.code}")
                it.body.byteStream().let(::readAll)
            }
        }
    }

    private companion object {
        val CLIENT by lazy { OkHttpClient() }

        /** Twice what a notification shows on a dense screen. */
        const val SIDE = 512

        /** A poster has a few hundred kB. */
        const val MOST_BYTES = 8 * 1024 * 1024

        fun readAll(stream: InputStream): ByteArray {
            val all = ByteArrayOutputStream()
            val piece = ByteArray(16 * 1024)
            while (true) {
                val read = stream.read(piece)
                if (read < 0) return all.toByteArray()
                all.write(piece, 0, read)
                if (all.size() > MOST_BYTES) throw IOException("It is too large")
            }
        }

        /** [bytes] as a picture of at most [SIDE] by [SIDE], or null when it is none. */
        fun small(bytes: ByteArray): ByteArray? {
            val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, size)
            val side = max(size.outWidth, size.outHeight)
            if (side <= 0) return null
            val read = BitmapFactory.Options().apply {
                inSampleSize = Integer.highestOneBit(max(1, side / SIDE))
            }
            val large = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, read) ?: return null
            val scale = SIDE.toFloat() / max(large.width, large.height)
            val small = if (scale >= 1) large else Bitmap.createScaledBitmap(
                large, max(1, (large.width * scale).toInt()), max(1, (large.height * scale).toInt()), true,
            )
            return ByteArrayOutputStream().also { small.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
        }
    }
}
