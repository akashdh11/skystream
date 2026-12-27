package dev.akash.skystream

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMethodCodec
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A messenger that keeps what is sent through it, as the engine's would send it. */
private class RecordingMessenger : BinaryMessenger {
    val sent = mutableListOf<Pair<String, ByteBuffer?>>()

    override fun send(channel: String, message: ByteBuffer?) {
        sent.add(channel to message)
    }

    override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
        sent.add(channel to message)
    }

    override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
}

@RunWith(RobolectricTestRunner::class)
class MemoryTrimTest {
    @Test fun aTrimGoesOnItsOwnChannelAsTrimWithTheLevel() {
        val messenger = RecordingMessenger()
        MemoryTrim.send(messenger, 80)
        assertEquals(1, messenger.sent.size)
        val (channel, message) = messenger.sent.single()
        assertEquals("skystream/memory_trim", channel)
        // The codec writes the call and leaves the buffer at its end, as the engine reads it.
        val call = StandardMethodCodec.INSTANCE.decodeMethodCall(message!!.flip() as ByteBuffer)
        assertEquals("trim", call.method)
        assertEquals(80, call.arguments)
    }

    @Test fun eachTrimIsSentOnceInOrder() {
        val messenger = RecordingMessenger()
        for (level in listOf(20, 40, 5)) MemoryTrim.send(messenger, level)
        val levels = messenger.sent.map {
            StandardMethodCodec.INSTANCE.decodeMethodCall(it.second!!.flip() as ByteBuffer).arguments
        }
        assertEquals(listOf(20, 40, 5), levels)
    }

    @Test fun noMessengerSendsNothing() = MemoryTrim.send(null, 80)

    @Test fun itIsNotThePlayersChannel() = assertEquals("skystream/memory_trim", MemoryTrim.CHANNEL)
}
