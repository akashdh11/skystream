package dev.akash.skystream.downloads

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Dart's side of one engine, played. */
private class PlayedDart : BinaryMessenger {
    private val codec = StandardMethodCodec.INSTANCE
    private var handler: BinaryMessenger.BinaryMessageHandler? = null

    /** What Kotlin has said, and what it waits for. */
    val heard = mutableListOf<Pair<String, Any?>>()
    val answers = mutableListOf<(ByteBuffer?) -> Unit>()

    override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)

    override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?,
    ) {
        assertEquals(DOWNLOADS_CHANNEL, channel)
        val call = codec.decodeMethodCall(message!!.apply { rewind() })
        heard += call.method to call.arguments
        answers += { callback?.reply(it?.apply { rewind() }) }
    }

    override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
    ) {
        this.handler = handler
    }

    val isHeard get() = handler != null

    fun success(value: Any? = null) = answers.removeAt(0)(codec.encodeSuccessEnvelope(value))

    fun error() = answers.removeAt(0)(codec.encodeErrorEnvelope("x", null, null))

    fun silent() = answers.removeAt(0)(null)

    /** Says something to Kotlin. [answer] hears the value, or the error's code. */
    fun say(method: String, form: Any? = null, answer: (Any?) -> Unit = {}) {
        val message = codec.encodeMethodCall(MethodCall(method, form)).apply { rewind() }
        handler!!.onMessage(message) { reply ->
            answer(
                try {
                    reply?.let { codec.decodeEnvelope(it.apply { rewind() }) } ?: "done"
                } catch (error: io.flutter.plugin.common.FlutterException) {
                    error.code
                }
            )
        }
    }
}

private class Heard : HeadlessWords {
    val all = mutableListOf<Any>()

    override fun ready() { all += "ready" }

    override fun noBrief() { all += "noBrief" }

    override fun needs(need: Need) { all += need }

    override fun notice(form: Map<*, *>) { all += form }

    override fun left() { all += "left" }
}

@RunWith(RobolectricTestRunner::class)
class ChannelsTest {
    private val dart = PlayedDart()
    private val heard = Heard()

    @Test fun whatTheEngineSaysIsHeardAndAnswered() {
        HeadlessChannel(dart, heard)
        var answers = 0
        val until = 1_800_000_000_000L
        val notice = mapOf("now" to mapOf("kind" to "loading", "title" to "A title", "share" to 3))
        for ((what, form) in listOf(
            "need" to mapOf("need" to "atWork"),
            "ready" to null,
            "need" to mapOf("need" to "allWait", "until" to until, "forNetwork" to false),
            "need" to mapOf("need" to "allWait", "forNetwork" to true),
            "need" to mapOf("need" to "allWait", "until" to 5, "forNetwork" to false),
            "need" to mapOf("need" to "nothingLeft"),
            "need" to mapOf("need" to "something of a later version"),
            "notice" to notice,
            "noBrief" to null,
            "left" to null,
        )) {
            dart.say(what, form) { answers++ }
        }
        assertEquals(10, answers)
        assertEquals(
            listOf(
                Need.AtWork, "ready", Need.AllWait(until, false), Need.AllWait(null, true),
                Need.AllWait(5, false), Need.NothingLeft, notice, "noBrief", "left",
            ),
            heard.all,
        )
    }

    @Test fun whatKotlinSaysHasTheFormThatDartReads() {
        val channel = HeadlessChannel(dart, heard)
        channel.looks(Look.off)
        channel.network(false)
        channel.pauseAll { }
        channel.answers { }
        channel.leave()
        assertEquals(
            listOf(
                "looks" to mapOf("at" to "off"), "network" to mapOf("isThere" to false),
                "pauseAll" to null, "answers" to null, "leave" to null,
            ),
            dart.heard,
        )
    }

    @Test fun anAnswerIsOnlyOneWhenDartGaveIt() {
        val channel = HeadlessChannel(dart, heard)
        val pauses = mutableListOf<Boolean>()
        var answered = 0
        repeat(3) { channel.pauseAll { pauses += it } }
        dart.success()
        dart.error()
        dart.silent()
        assertEquals(listOf(true, false, false), pauses)
        repeat(3) { channel.answers { answered++ } }
        dart.success()
        dart.error()
        dart.silent()
        assertEquals(1, answered)
        channel.leave()
        dart.silent()
        assertEquals("One that doesn't listen has closed nothing.", emptyList<Any>(), heard.all)
        channel.leave()
        dart.success()
        assertEquals(listOf<Any>("left"), heard.all)
    }

    @Test fun nothingIsHeardOfAnEngineThatWasDestroyed() {
        val channel = HeadlessChannel(dart, heard)
        channel.leave()
        channel.close()
        dart.success()
        channel.looks(Look.app)
        assertTrue(heard.all.isEmpty())
        assertEquals(1, dart.heard.size)
        assertEquals(false, dart.isHeard)
    }

    @Test fun theAppAsksAndIsTold() {
        val asked = mutableListOf<(Boolean) -> Unit>()
        val door = AppDoor(open = { asked += it }, stopAll = { it(false) })
        door.bind(dart)
        val said = mutableListOf<Any?>()
        dart.say("open") { said += it }
        assertTrue("It waits until one is ready.", said.isEmpty())
        asked.removeAt(0)(true)
        dart.say("open") { said += it }
        asked.removeAt(0)(false)
        dart.say("stopAll") { said += it }
        assertEquals(listOf("done", "notNow", false), said)
        door.tell(true)
        assertEquals("engine" to mapOf("isThere" to true), dart.heard.single())
        door.letGo(dart)
        door.tell(false)
        assertEquals(1, dart.heard.size)
        assertEquals(false, dart.isHeard)
    }

    /** Dart's entry is found by its name alone, and nothing else would notice a file that moved. */
    @Test fun theEntryStandsWhereKotlinLooksForIt() {
        val root = generateSequence(File("").absoluteFile) { it.parentFile }
            .first { File(it, "pubspec.yaml").exists() }
        val file = File(root, "lib/" + HeadlessEngine.LIBRARY.removePrefix("package:skystream/"))
        val text = file.readText()
        assertTrue(
            Regex("""@pragma\('vm:entry-point'\)\s+Future<void> ${HeadlessEngine.ENTRY}\(""")
                .containsMatchIn(text)
        )
        assertNull(Regex("""^part of""", RegexOption.MULTILINE).find(text))
    }
}
