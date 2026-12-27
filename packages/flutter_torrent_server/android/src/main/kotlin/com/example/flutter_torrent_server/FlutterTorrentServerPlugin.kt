package com.example.flutter_torrent_server

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import torrServer.TorrServer
import org.json.JSONObject
import java.security.SecureRandom

/** How long a stop is waited for: as long as Dart gives a shutdown (`shutDownLimit`). */
private const val STOP_LIMIT_MS = 10_000L

/** FlutterTorrentServerPlugin */
class FlutterTorrentServerPlugin internal constructor(
    private val shared: SharedTorrServer,
    private val hold: ExternalHold,
    /** Asks Android for [ExternalPlayerService]; throws when it refuses. */
    private val startService: (Context) -> Unit,
    /** Runs a body on the main thread, that many ms from now. */
    private val onMain: (Long, () -> Unit) -> Unit,
) : FlutterPlugin, MethodCallHandler {
    constructor() : this(
        SharedTorrServer.instance,
        ExternalHold.instance,
        { context -> ExternalPlayerService.start(context) },
        { delayMs, body -> Handler(Looper.getMainLooper()).postDelayed(body, delayMs) },
    )

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var cacheDir: String

    /** 0 while this engine has no server. Written on [SharedTorrServer.goThread]'s thread. */
    @Volatile private var serverPort: Long = 0
    @Volatile private var authToken: String = ""

    /** This plugin's engine, as [SharedTorrServer.owner] and [ExternalHold] name it. */
    private val engine = Any()

    /**
     * Per-launch secret for the embedded server's privileged endpoints.
     *
     * The server binds 127.0.0.1 only, so this is not about the network: on
     * Android every app holding INTERNET can open a socket to another app's
     * loopback. Without a token any of them could read the user's torrent
     * list.
     */
    private fun newAuthToken(): String {
        val bytes = ByteArray(32)
        SecureRandom().nextBytes(bytes)
        return bytes.joinToString("") { "%02x".format(it) }
    }

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "flutter_torrent_server")
        channel.setMethodCallHandler(this)
        context = flutterPluginBinding.applicationContext
        cacheDir = context.cacheDir.absolutePath + "/torrent_tmp"
        File(cacheDir).mkdirs()
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        try {
            handle(call, result)
        } catch (error: Throwable) {
            // A thread the system has no memory for is an Error, which Flutter
            // doesn't catch.
            result.error("PLUGIN_ERROR", error.message, null)
        }
    }

    private fun handle(call: MethodCall, result: Result) {
        when (call.method) {
            "start" -> shared.goThread {
                answer(result, "START_ERROR") {
                    // Every start asks the Go server: it returns the running
                    // server's port, or starts one again after a stop. It
                    // takes its usual port when that is free and another when
                    // it isn't (another app's TorrServer). A second engine in
                    // this process gets the running port with its own token.
                    if (authToken.isEmpty()) authToken = newAuthToken()
                    serverPort = TorrServer.startTorrentServer(cacheDir, authToken)
                    shared.owner = engine
                    shared.address = ServerAddress(serverPort, authToken)
                    mapOf("port" to serverPort, "token" to authToken)
                }
            }
            "stop" -> stop(result)
            // Whether an external player plays from the server now. A hold is
            // answered with whether it stands.
            "externalPlayer" -> {
                if (call.argument<Boolean>("holds") == true) {
                    hold.begin(
                        engine,
                        wordsOf(call),
                        startService = { startService(context) },
                        tellDart = { channel.invokeMethod("externalPlayerEnded", null) },
                        answer = { stands -> result.success(stands) },
                    )
                } else {
                    hold.release(engine)
                    result.success(true)
                }
            }
            "addTorrent" -> {
                val link = call.argument<String>("link")
                if (link == null) {
                    result.error("INVALID_ARGS", "Link is null", null)
                    return
                }
                val added = hold.adding(engine)
                shared.add {
                    var hash: String? = null
                    answer(result, "ADD_ERROR") {
                        // It waits for the torrent's metadata, which takes
                        // minutes on a cold magnet; TorrServer answers 504
                        // when its own 5 minutes run out, and 310 s lets that
                        // answer come first.
                        val sent = post(
                            JSONObject().put("action", "add").put("link", link),
                            readTimeout = 310_000,
                        )
                        shared.whileWaiting(sent) { JSONObject(sent.answer()) }
                            .optString("hash")
                            .also { hash = it }
                    }
                    onMain(0) { added(hash) }
                }
            }
            "getTorrentStatus" -> {
                val hash = call.argument<String>("hash")
                if (hash == null) {
                    result.error("INVALID_ARGS", "Hash is null", null)
                    return
                }
                shared.call {
                    answer(result, "STATUS_ERROR") {
                        val sent = post(
                            JSONObject().put("action", "get").put("hash", hash),
                            readTimeout = 5_000,
                        )
                        jsonToMap(JSONObject(sent.answer()))
                    }
                }
            }
            "getPlatformVersion" -> {
                 result.success("Android ${android.os.Build.VERSION.RELEASE}")
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    /**
     * Answers [result], on the main thread, with what [body] gives. Whatever
     * it throws is an error answer: a library Go can't load throws an Error,
     * and one that left its thread would end the app.
     */
    private fun answer(result: Result, errorCode: String, body: () -> Any?) {
        val outcome = runCatching(body)
        onMain(0) {
            outcome.fold(
                { value -> result.success(value) },
                { error -> result.error(errorCode, error.message, null) },
            )
        }
    }

    /** Stops TorrServer and answers when it has, or after [STOP_LIMIT_MS]. */
    private fun stop(result: Result) {
        // Both answers come on the main thread; the first one counts.
        var waiting = true
        fun once(answer: () -> Unit) {
            if (waiting) answer()
            waiting = false
        }
        shared.goThread {
            val error = runCatching { stopTorrServer() }.exceptionOrNull()
            onMain(0) {
                once {
                    if (error == null) result.success(null)
                    else result.error("STOP_ERROR", error.message, null)
                }
            }
        }
        onMain(STOP_LIMIT_MS) { once { result.success(null) } }
    }

    /**
     * Stops the server this engine started and forgets its port, on
     * [SharedTorrServer.goThread]'s thread.
     */
    private fun stopTorrServer() {
        // Another app may listen on it by now.
        serverPort = 0
        shared.stopServerOf(engine)
    }

    /** Sends [body] to TorrServer's `/torrents`. */
    private fun post(body: JSONObject, readTimeout: Int) =
        ServerAddress(serverPort, authToken).post("torrents", body, readTimeout)

    /** The notification's words, which Dart hands over in the app's language. */
    private fun wordsOf(call: MethodCall): HoldWords? {
        return HoldWords(
            channel = call.argument("channel") ?: return null,
            title = call.argument("title") ?: return null,
            text = call.argument("text") ?: return null,
            stop = call.argument("stop") ?: return null,
        )
    }

    private fun jsonToMap(json: JSONObject): Map<String, Any?> {
        val map = mutableMapOf<String, Any?>()
        val keys = json.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            val value = json.get(key)
            if (value is JSONObject) {
                map[key] = jsonToMap(value)
            } else if (value is org.json.JSONArray) {
                map[key] = jsonArrayToList(value)
            } else {
                map[key] = value
            }
        }
        return map
    }

    private fun jsonArrayToList(array: org.json.JSONArray): List<Any?> {
        val list = mutableListOf<Any?>()
        for (i in 0 until array.length()) {
            val value = array.get(i)
            if (value is JSONObject) {
                list.add(jsonToMap(value))
            } else if (value is org.json.JSONArray) {
                list.add(jsonArrayToList(value))
            } else {
                list.add(value)
            }
        }
        return list
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        // The process outlives its engine (Back on a TV ends the activity),
        // and the Dart side, which would have stopped TorrServer a minute
        // after its last torrent, goes with it. What an external player plays
        // from stays up until its hold ends.
        if (!hold.keepsServerOf(engine)) shared.goThread { stopTorrServer() }
    }
}
