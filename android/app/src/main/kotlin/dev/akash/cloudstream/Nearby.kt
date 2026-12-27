package dev.akash.skystream

import android.content.Context
import android.net.Network
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ext.SdkExtensions
import android.util.Log
import androidx.annotation.MainThread
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.InetAddress
import java.text.BreakIterator

/**
 * The home network as the phone remote sees it (lib/features/remote/data/channel_nearby.dart), by
 * the system's own Bonjour.
 *
 * - `announce`, with `type`, `name`, `id` and `port`: null once the system has registered it. Without
 *   a network that may be when there is one. A second one takes the first one's place.
 * - `withdraw`: null.
 * - Whoever listens to [HOSTS] with a type gets the whole list at each change.
 *
 * Until then nothing is made: a TV at rest has no memory to spare.
 */
@MainThread
class Nearby(context: Context) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val context = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private var announced: Announced? = null
    private var search: Search? = null
    private var lock: WifiManager.MulticastLock? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CALLS).setMethodCallHandler(this)
        EventChannel(messenger, HOSTS).setStreamHandler(this)
    }

    /** The engine of the screen goes. The process may stay, and nobody could steer it any more. */
    fun end() {
        withdraw()
        onCancel(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "announce" -> {
                withdraw()
                val service = NsdServiceInfo().apply {
                    serviceType = call.argument<String>("type")
                    serviceName = nameOf(call.argument<String>("name").orEmpty())
                    port = call.argument<Int>("port") ?: 0
                    setAttribute(ID, call.argument<String>("id"))
                }
                val next = Announced(result)
                announced = next
                awaitsOthers()
                next.begin(service)
            }
            "withdraw" -> {
                withdraw()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun withdraw() {
        announced?.end()
        announced = null
        awaitsOthers()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val next = Search(events)
        search = next
        awaitsOthers()
        next.begin(arguments as? String ?: "")
    }

    override fun onCancel(arguments: Any?) {
        search?.end()
        search = null
        awaitsOthers()
    }

    /** Up to Android 12 the Wi-Fi drops what others ask or tell everybody, unless the app says that it listens. */
    private fun awaitsOthers() {
        val isNeeded = (announced != null || search != null) && !systemListens()
        if (isNeeded == (lock != null)) return
        lock?.release()
        lock = if (!isNeeded) null else try {
            context.getSystemService(WifiManager::class.java)?.createMulticastLock(TAG)?.apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (error: RuntimeException) {
            Log.w(TAG, "The Wi-Fi may keep things back (${error.javaClass.simpleName})")
            null
        }
    }

    private fun systemListens() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
        SdkExtensions.getExtensionVersion(Build.VERSION_CODES.TIRAMISU) >= 7

    /** Asks the system for [what]. [failed] gets the code for Dart where that can't be. */
    private fun ask(failed: (String) -> Unit, from: Context = context, what: (NsdManager) -> Unit) {
        try {
            val system = from.getSystemService(NsdManager::class.java) ?: return failed(UNAVAILABLE)
            what(system)
        } catch (error: SecurityException) {
            failed(DENIED)
        } catch (error: RuntimeException) {
            Log.w(TAG, "The home network can't be asked (${error.javaClass.simpleName})")
            failed(UNAVAILABLE)
        }
    }

    /** What is over already throws on some versions. */
    private fun stop(what: (NsdManager) -> Unit) = ask(failed = {}, what = what)

    private fun faultOf(code: Int): String {
        Log.w(TAG, "The home network has failed ($code)")
        return if (code == NsdManager.FAILURE_PERMISSION_DENIED) DENIED else UNAVAILABLE
    }

    /** This device, as others see it. */
    private inner class Announced(private var result: MethodChannel.Result?) : NsdManager.RegistrationListener {
        fun begin(service: NsdServiceInfo) =
            ask(::fails) { it.registerService(service, NsdManager.PROTOCOL_DNS_SD, this) }

        /** Whoever still waits for the first one hears of no failure: another has its place, or none is wanted. */
        fun end() {
            result?.success(null)
            result = null
            stop { it.unregisterService(this) }
        }

        private fun fails(code: String) {
            result?.error(code, null, null)
            result = null
            if (announced !== this) return
            announced = null
            awaitsOthers()
        }

        override fun onServiceRegistered(service: NsdServiceInfo) {
            main.post {
                result?.success(null)
                result = null
            }
        }

        override fun onRegistrationFailed(service: NsdServiceInfo, code: Int) {
            main.post { fails(faultOf(code)) }
        }

        override fun onServiceUnregistered(service: NsdServiceInfo) = Unit

        override fun onUnregistrationFailed(service: NsdServiceInfo, code: Int) = Unit
    }

    /** One device on one network. Two networks may both lead to it. */
    private data class Place(val name: String, val network: Network?)

    private val NsdServiceInfo.place
        get() = Place(serviceName, if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) network else null)

    /** Finds others for as long as somebody listens. */
    private inner class Search(private val events: EventChannel.EventSink) : NsdManager.DiscoveryListener {
        private val resolver: Resolver =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) Follows(::knows) else OneByOne(::knows)

        /** Who is there, whether it is known yet where, or not. */
        private val places = LinkedHashMap<Place, Map<String, Any>?>()
        private var told = emptyList<Map<String, Any>>()
        private var isOver = false

        fun begin(type: String) = ask(::fails) { it.discoverServices(type, NsdManager.PROTOCOL_DNS_SD, this) }

        fun end() {
            if (isOver) return
            isOver = true
            resolver.end()
            stop { it.stopServiceDiscovery(this) }
        }

        private fun fails(code: String) {
            if (isOver) return
            isOver = true
            resolver.end()
            events.error(code, null, null)
        }

        private fun knows(place: Place, service: NsdServiceInfo) {
            // It may have gone meanwhile.
            if (isOver || place !in places) return
            places[place] = hostOf(place.name, service)
            tell()
        }

        private fun tell() {
            val hosts = places.values.filterNotNull().distinctBy { it[ID] }
            if (hosts == told) return
            told = hosts
            events.success(hosts)
        }

        override fun onServiceFound(service: NsdServiceInfo) {
            main.post {
                if (isOver) return@post
                val place = service.place
                // One that is found again may have another address by now. It stays in the list until that is known.
                if (place !in places) places[place] = null
                resolver.find(place, service)
            }
        }

        override fun onServiceLost(service: NsdServiceInfo) {
            main.post {
                if (isOver) return@post
                places -= service.place
                resolver.leave(service.place)
                tell()
            }
        }

        override fun onStartDiscoveryFailed(type: String, code: Int) {
            main.post { fails(faultOf(code)) }
        }

        override fun onDiscoveryStarted(type: String) = Unit

        override fun onDiscoveryStopped(type: String) = Unit

        override fun onStopDiscoveryFailed(type: String, code: Int) = Unit
    }

    /** Asks where somebody is who was found. */
    private interface Resolver {
        fun find(place: Place, service: NsdServiceInfo)

        fun leave(place: Place)

        fun end()
    }

    /** From Android 14 on the system says by itself when an address changes. */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private inner class Follows(private val known: (Place, NsdServiceInfo) -> Unit) : Resolver {
        private val followed = HashMap<Place, NsdManager.ServiceInfoCallback>()

        override fun find(place: Place, service: NsdServiceInfo) {
            if (place in followed) return
            val news = object : NsdManager.ServiceInfoCallback {
                override fun onServiceUpdated(service: NsdServiceInfo) = known(place, service)

                override fun onServiceInfoCallbackRegistrationFailed(code: Int) {
                    faultOf(code)
                    followed -= place
                }

                override fun onServiceLost() = Unit

                override fun onServiceInfoCallbackUnregistered() = Unit
            }
            followed[place] = news
            ask(failed = { followed -= place }) { it.registerServiceInfoCallback(service, context.mainExecutor, news) }
        }

        override fun leave(place: Place) {
            val news = followed.remove(place) ?: return
            stop { it.unregisterServiceInfoCallback(news) }
        }

        override fun end() = followed.keys.toList().forEach(::leave)
    }

    /**
     * Before Android 14 an app may ask for one at a time. And before 13 whoever asks for a device that has been switched off
     * never gets an answer, and can't take the question back either: from then on it needs another NsdManager, which every
     * new context has. Nor does the system say it when somebody comes back at once with another port, so whoever has answered
     * is asked again after a while.
     */
    private inner class OneByOne(private val known: (Place, NsdServiceInfo) -> Unit) : Resolver {
        /** The last question about each. */
        private val questions = HashMap<Place, Question>()
        private val waiting = ArrayDeque<Question>()
        private var asked: Question? = null
        private var from = context

        override fun find(place: Place, service: NsdServiceInfo) {
            leave(place)
            asks(Question(place, service))
            next()
        }

        private fun asks(question: Question) {
            questions[question.place] = question
            waiting += question
        }

        private fun asksLater(question: Question) {
            main.postDelayed({ if (questions[question.place] === question) find(question.place, question.service) }, AGAIN_MS)
        }

        override fun leave(place: Place) {
            questions -= place
            waiting.removeAll { it.place == place }
        }

        override fun end() {
            questions.clear()
            waiting.clear()
            asked = null
        }

        @Suppress("DEPRECATION")
        private fun next() {
            if (asked != null) return
            val question = waiting.removeFirstOrNull() ?: return
            asked = question
            main.postDelayed({ if (asked === question) isStuck() }, ANSWER_MS)
            ask(failed = { goesOn(question) }, from) { it.resolveService(question.service, question) }
        }

        private fun isStuck() {
            from = context.createConfigurationContext(context.resources.configuration)
            asked = null
            next()
        }

        private fun goesOn(after: Question) {
            if (asked !== after) return
            asked = null
            next()
        }

        private inner class Question(
            val place: Place,
            val service: NsdServiceInfo,
            private val isSecond: Boolean = false,
        ) : NsdManager.ResolveListener {
            override fun onServiceResolved(service: NsdServiceInfo) {
                main.post {
                    known(place, service)
                    asksLater(this)
                    goesOn(this)
                }
            }

            /** It may be an older search that has left its question behind. */
            override fun onResolveFailed(service: NsdServiceInfo, code: Int) {
                main.post {
                    faultOf(code)
                    if (asked !== this) return@post
                    if (questions[place] === this) {
                        if (isSecond) asksLater(this) else asks(Question(place, this.service, isSecond = true))
                    }
                    if (code == NsdManager.FAILURE_ALREADY_ACTIVE) isStuck() else goesOn(this)
                }
            }
        }
    }

    companion object {
        const val CALLS = "skystream/nearby"
        const val HOSTS = "skystream/nearby/hosts"
        const val DENIED = "denied"
        const val UNAVAILABLE = "unavailable"
        const val ANSWER_MS = 5_000L
        const val AGAIN_MS = 5_000L
        private const val ID = "id"
        private const val TAG = "SkyStream nearby"

        /** A name has 63 bytes at the most, and the system may need four for a number behind it. */
        private const val NAME_BYTES = 59

        /** What fits of [name], in whole letters. */
        fun nameOf(name: String): String {
            if (name.toByteArray().size <= NAME_BYTES) return name
            val letters = BreakIterator.getCharacterInstance().apply { setText(name) }
            var end = 0
            while (true) {
                val next = letters.next()
                if (next == BreakIterator.DONE || name.substring(0, next).toByteArray().size > NAME_BYTES) break
                end = next
            }
            return name.substring(0, end).trimEnd()
        }

        /** Null: it doesn't say who it is, or where. */
        private fun hostOf(name: String, service: NsdServiceInfo): Map<String, Any>? {
            val id = service.attributes[ID]?.toString(Charsets.UTF_8) ?: return null
            val address = addressOf(service) ?: return null
            return mapOf(ID to id, "name" to name, "address" to address, "port" to service.port)
        }

        /** IPv4 where there is one, and one that only holds on this link as the last. */
        private fun addressOf(service: NsdServiceInfo): String? {
            val all = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) service.hostAddresses
            else {
                @Suppress("DEPRECATION")
                listOfNotNull(service.host)
            }
            return all.minByOrNull(::rankOf)?.hostAddress
        }

        private fun rankOf(address: InetAddress) =
            if (address is Inet4Address) 0 else if (!address.isLinkLocalAddress) 1 else 2
    }
}
