package dev.akash.skyplayer.example

import android.graphics.Bitmap
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import dev.akash.skyplayer.SkyPlayerAndroidPlugin
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import java.lang.reflect.InvocationHandler
import java.lang.reflect.Proxy

/**
 * What the screen shows, past the engine: the number that stands in each picture of the watch party's films, and when Media3
 * has each picture shown.
 */
internal class EyeProbe(messenger: BinaryMessenger, private val plugin: SkyPlayerAndroidPlugin, private val window: () -> View) {
    private val main = Handler(Looper.getMainLooper())
    private val pictures = BasicMessageChannel(messenger, "dev.akash.skyplayer.example/pictures", StandardMessageCodec.INSTANCE)
    private var isOpen = false
    private var watched: Any? = null

    /** From now on Dart hears of each picture: which place of the film it is, and when it is due, by the clock of the system. */
    fun open() {
        main.post {
            if (!isOpen) look()
            isOpen = true
        }
    }

    /** Each open has another ExoPlayer. */
    private fun look() {
        val player = (plugin.the("players") as Map<*, *>).values.lastOrNull()
        val exo = player?.the("playback")?.the("exo")
        if (exo != null && exo !== watched) {
            watched = exo
            Class.forName("androidx.media3.exoplayer.ExoPlayer").getMethod("setVideoFrameMetadataListener", LISTENER).invoke(exo, listener)
        }
        main.postDelayed(::look, 10)
    }

    private val listener = Proxy.newProxyInstance(LISTENER.classLoader, arrayOf(LISTENER), InvocationHandler { me, method, values ->
        when (method.name) {
            "onVideoFrameAboutToBeRendered" -> {
                val picture = listOf(values[0] as Long, (values[1] as Long) / 1_000)
                main.post { pictures.send(picture) }
                null
            }
            "equals" -> me === values[0]
            "hashCode" -> System.identityHashCode(me)
            else -> "$LISTENER"
        }
    })

    /** Tells [answer] the number in the picture that stands there now. Null for none. */
    fun number(answer: (Int?) -> Unit) {
        main.post {
            val screen = pictureOf(window())
            if (screen == null || !screen.holder.surface.isValid) return@post answer(null)
            val copy = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
            PixelCopy.request(screen, copy, { answer(if (it == PixelCopy.SUCCESS) numberIn(copy) else null) }, main)
        }
    }

    /** `mkparty.sh`: 16 blocks at the bottom, a white one, a black one, and then the 14 bits, the lowest first. */
    private fun numberIn(copy: Bitmap): Int? {
        val blocks = List(16) { Color.green(copy.getPixel(WIDTH / 16 * it + WIDTH / 32, HEIGHT - HEIGHT / 18)) > 128 }
        if (!blocks[0] || blocks[1]) return null
        return blocks.drop(2).foldIndexed(0) { place, number, isOne -> if (isOne) number or (1 shl place) else number }
    }

    /** Flutter has a surface of its own. */
    private fun pictureOf(view: View): SurfaceView? = when {
        view is SurfaceView && "flutter" !in view.javaClass.name -> view
        view is ViewGroup -> (0..<view.childCount).firstNotNullOfOrNull { pictureOf(view.getChildAt(it)) }
        else -> null
    }

    private fun Any.the(name: String): Any? =
        javaClass.getDeclaredField(name).apply { isAccessible = true }.get(this)

    private companion object {
        const val WIDTH = 320
        const val HEIGHT = 180
        val LISTENER: Class<*> = Class.forName("androidx.media3.exoplayer.video.VideoFrameMetadataListener")
    }
}
