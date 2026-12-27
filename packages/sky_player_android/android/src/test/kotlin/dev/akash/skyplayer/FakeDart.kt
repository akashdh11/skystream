package dev.akash.skyplayer

import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.SkyPlayerHostApi
import dev.akash.skyplayer.pigeon.SnapshotMessage
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.embedding.engine.dart.PlatformMessageHandler
import java.nio.ByteBuffer
import org.robolectric.Shadows.shadowOf

private const val CHANNEL = "dev.flutter.pigeon.sky_player_platform_interface"

/**
 * Plays Dart's part: a Flutter engine that is real down to its native half, where the messages of
 * both sides end here. What the plugin gets and gives goes through Flutter's own code.
 */
internal class FakeDart {
    /** All that reached Dart, in order: a [Said] or an [Answer]. */
    val heard = mutableListOf<Any>()
    val snapshots get() = heard.filterIsInstance<Said>().map { it.message }.filterIsInstance<SnapshotMessage>()

    /** What a player said, a [SnapshotMessage] or an [EventMessage], and the player it named. */
    data class Said(val playerId: Long, val message: Any)

    /**
     * The answer to a call. [reply] holds the result alone, or an error's code, message and details.
     * It is null when nobody listened.
     */
    data class Answer(val method: String, val reply: List<Any?>?)

    /**
     * What Dart replies to a message: nothing if it takes it, or an error's code, message and
     * details. If this throws, the message can't be sent at all.
     */
    var reply: () -> List<Any?> = { emptyList() }

    private val jni = Jni()
    val engine = FlutterEngine(ApplicationProvider.getApplicationContext(), null, jni, null, false)

    /** The method each call asked for, by its number. */
    private val calls = mutableListOf<String>()

    /** Has Dart call [method] of the bridge, and gives the answers it got: one, if all is well. */
    fun call(method: String, vararg arguments: Any?): List<Answer> {
        val before = heard.size
        calls += method
        val message = SkyPlayerHostApi.codec.encodeMessage(arguments.toList())!!
        message.flip()
        jni.handlePlatformMessage("$CHANNEL.SkyPlayerHostApi.$method", message, calls.lastIndex, 0)
        shadowOf(Looper.getMainLooper()).idle()
        return heard.drop(before).filterIsInstance<Answer>()
    }

    /** Has Dart make a player, and gives its id. */
    fun create(): Long = call("create").single().reply!!.single() as Long

    /** Dart starts anew in the same engine, as after a hot restart. */
    fun restart() = jni.listeners.forEach { it.onPreEngineRestart() }

    private inner class Jni : FlutterJNI() {
        val listeners = mutableListOf<FlutterEngine.EngineLifecycleListener>()
        private var messenger: PlatformMessageHandler? = null

        override fun isAttached() = true

        override fun addEngineLifecycleListener(listener: FlutterEngine.EngineLifecycleListener) {
            listeners += listener
        }

        override fun setPlatformMessageHandler(handler: PlatformMessageHandler?) {
            super.setPlatformMessageHandler(handler)
            messenger = handler
        }

        override fun dispatchPlatformMessage(
            channel: String,
            message: ByteBuffer?,
            position: Int,
            responseId: Int,
        ) {
            if (!channel.startsWith(CHANNEL)) return
            message!!.flip()
            val (playerId, said) = SkyPlayerHostApi.codec.decodeMessage(message) as List<*>
            heard += Said(playerId as Long, said!!)
            val answer = SkyPlayerHostApi.codec.encodeMessage(reply())!!
            answer.flip()
            messenger!!.handlePlatformMessageResponse(responseId, answer)
        }

        override fun invokePlatformMessageResponseCallback(
            responseId: Int,
            message: ByteBuffer,
            position: Int,
        ) {
            message.flip()
            heard += Answer(calls[responseId], SkyPlayerHostApi.codec.decodeMessage(message) as List<*>)
        }

        override fun invokePlatformMessageEmptyResponseCallback(responseId: Int) {
            heard += Answer(calls[responseId], null)
        }

        override fun dispatchEmptyPlatformMessage(channel: String, responseId: Int) = Unit

        override fun cleanupMessageData(messageData: Long) = Unit
    }
}
