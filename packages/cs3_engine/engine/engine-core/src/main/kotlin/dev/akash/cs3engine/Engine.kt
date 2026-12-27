package dev.akash.cs3engine

import android.content.Context
import android.content.res.Resources
import com.fasterxml.jackson.databind.JsonNode
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.MainPageRequest
import com.lagradost.cloudstream3.network.WebViewResolverHost
import com.lagradost.cloudstream3.plugins.Plugin
import com.lagradost.cloudstream3.plugins.RepositoryManager
import com.lagradost.cloudstream3.ui.settings.extensions.RepositoryData
import com.lagradost.cloudstream3.utils.ExtractorLink
import dev.akash.cs3engine.host.BrokerClock
import dev.akash.cs3engine.host.ClearanceInterceptor
import dev.akash.cs3engine.host.EngineDns
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.host.NewPipeDownloader
import dev.akash.cs3engine.host.PageResolver
import dev.akash.cs3engine.host.RemoteWebViewHost
import dev.akash.cs3engine.host.WebClearance
import dev.akash.cs3engine.host.WebClearanceStore
import dev.akash.cs3engine.ui.EngineRefusal
import dev.akash.cs3engine.ui.ExtensionUi
import dev.akash.cs3engine.ui.ExtensionUiHost
import dev.akash.cs3engine.video.VideoEndpoint
import dev.akash.cs3engine.video.VideoInterceptors
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.Interceptor
import java.io.File
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/**
 * The CS3 engine. One JSON request in, one JSON response out:
 *
 *     {"id": 1, "method": "search", "params": {"provider": "Internet Archive", "query": "..."}}
 *     {"id": 1, "result": {...}}   or   {"id": 1, "error": {"type": ..., "message": ..., "trace": ...}}
 *
 * Methods: hello, loadPlugin{path,url?}, unloadPlugin{path}, providers, mainPage{provider,page?,section?},
 * search{provider,query,page?}, load{provider,url,ahead?}, loadLinks{provider,data,timeoutMs?,ahead?},
 * video{handle,endpoint?}, setRepositories{repositories},
 * setClearances{sites: [{site, cookies: {name: value}, secure?: [name], userAgent, browserOnly?}], moves?: {host: origin}},
 * webReply{rid, ...the answer}, webStarted{rid}, webCaptured{rid, url, method?}, webScript{rid, result}, webPage{rid, type, ...}.
 * setDns{on} (DNS over HTTPS, off at first), dnsReply{rid, address?}.
 * openSettings{path} (an open session, or an error: no screen, it threw, nothing showed in 3 s),
 * uiAction{session, node, action, value?} (action: click, longClick, check, text, submit, select, slide,
 * close; and focus (forward) and blur on a page node: Android's lent WebView, not counted as the person's),
 * closeUi{session, force?}, reloadPlugin{path, url?} (unload, then load: load() runs anew).
 * openPopups{path} (the extension's kept pop-ups as a screen, as its Support button opens them).
 * setLanguage{language} (the app's language: extensions' resources loaded from then on use it).
 * loadPlugin's and reloadPlugin's answers carry hasSettings.
 * loadPlugin's url is where the extension was downloaded from; extensions can look it up.
 * Provider calls also take plugin? (the extension's path) to tell same-named providers apart.
 * ahead: true says that nobody waits for the call yet (the next episode's links, while this one plays): a window its
 * extension shows meanwhile is the background's, and opens no screen ([ExtensionUi]).
 * cancel{id} ends the running request with that id, which still answers: an error of type Cancelled. It answers
 * {cancelled: true}, or false for an id that isn't running: unknown, already answered, none (a request without one
 * can't be cancelled), or not yet begun (the hosts run requests side by side, so a cancel can overtake its request,
 * which then runs to its end). A Cancelled answer to loadPlugin, reloadPlugin or unloadPlugin doesn't say whether the
 * plugin changed: providers says, or a loadPlugin (cheap once it's loaded). A load given up on that finishes later has
 * what it registered removed, and only that: a load of the file meanwhile keeps its own. A first load cancelled while
 * its code converts (desktop, iOS) answers at once; the conversion runs on, for the next load.
 * memory: the heap in whole megabytes {maxMemoryMb, totalMemoryMb, usedMemoryMb}; hello carries maxMemoryMb and
 * usedMemoryMb too. gc answers as memory, after a full collection on the JVM engines (desktop, iOS: the app asks once
 * it's idle, so the heap can shrink); on Android, System.gc() is only a hint.
 * An error from running out of memory also carries outOfMemory: true and maxMemoryMb.
 * mainPage's answer: sections, each {name, items, horizontalImages, hasNext} (horizontalImages: true when the extension
 * marked that list as one of wide pictures, stills or backdrops; hasNext: it has a page after the one asked for), or
 * {name, error} for a page that failed.
 * loadLinks's answer: links, subtitles, completed, error and errorType (its class, as an error's type), and fullScreen:
 * true when it ended with a full-screen window of its extension, one that showed during it and still shows or went
 * within [QUIET_END_MS] (a game: the app ends a Play with no links quietly; a check the extension went on from doesn't
 * count). A link's interceptor is the handle of its provider's interceptor for the video's requests ([VideoInterceptors]):
 * only links that have one carry it.
 * video's answer, for such a handle: plugin, the path of the extension that gave the interceptor. With endpoint: true also
 * port and token, those of the endpoint that fetches a video with it ([VideoEndpoint]), which is started for it. A handle
 * nobody knows, or no more, is an error.
 * load's answer: the title (name, url, type, plot, posterUrl, backgroundPosterUrl, year, tags, duration), its score
 * (out of 10; none under 0.1), contentRating, logoUrl, posterHeaders, comingSoon, actors, trailers, recommendations
 * and syncIds (mal, anilist, kitsu, simkl, imdb, tmdb); a show's showStatus, nextAiring (unixTime in seconds) and
 * seasonNames; and per episode its score, date (epoch ms) and runTime (minutes).
 *
 * Events go out unprompted, through [HostHooks.event], as they happen:
 *
 *     {"event": "repositoryAdded", "url": ..., "name": ..., "iconUrl": ..., "plugin": <the adding extension's path>}
 *     {"event": "webRequest", "rid": ..., "op": ..., "url": ..., ...}   an extension needs the app's browser:
 *         op "solve" (failed?: {name: value}, the clearance the request met the check with, which has lapsed;
 *             isPage?: false for a request that is no page load, whose address the app doesn't keep):
 *             a bot check to clear. webReply{rid, cookies, userAgent, earned?} (earned: the browser got it in this
 *             solve or moments before, not held from before; false only when said). A held one that meets the
 *             check again is named in a second solve.
 *         op "fetch" (method, headers, body): a request to send from inside one of the site's pages (one that
 *             lets only the browser through, or a refusal with no check marks, to learn whether it does).
 *             webReply{rid, status, url, headers, body}
 *         op "resolve" (headers, script, timeoutMs): a page to load hidden. webStarted once it is there: timeoutMs
 *             counts from then (false: nobody waits for it any more, close it unused). Each request it makes
 *             goes to webCaptured (true: done, close the page), each script result to webScript,
 *             and webReply{rid} when the app is done with the page.
 *         op "page" (session, node, url, headers, userAgent, interfaces: {name: [one-way methods]}, answering?: {name:
 *             [methods that answer]}, fullScreen?: in a full-screen window, serve?: {name, folder, path, file}: the app
 *             serves `folder` under an address of its own named for `name`, loads `path` below it, and reports the
 *             page's addresses back under `file`): a page shown at a node of an open screen (a web view of an
 *             extension screen on the JVM), loaded with the extension's agent. Its events come back as
 *             webPage{rid, type, ...}: started, finished (title), failed (code, text, mainFrame), message (a script's
 *             one-way call of an interface), request (method, headers), closed; each carries url and cookies
 *             [{name, value, domain}] where it has them. Two wait for their answer, which the webPage request returns:
 *             call (message: an answering call, with its id) answers {value}, {error} (it threw: Android's message),
 *             or {} (undefined; also after 30 s); dialog (kind: alert, confirm or prompt; message, defaultText, url:
 *             the page's own dialog) answers {accept, text?} (the extension's chrome client's, or cancel with none) or
 *             {show: true} (the client left it to the app). No webReply.
 *         op "navigate" (url, headers, serve?), "closePage": the page with this rid loads again, or goes.
 *         op "eval" (page, script): runs script in page `page`; webReply{rid, result} (JSON text).
 *     A webReply without the answer's fields means the app couldn't.
 *     {"event": "siteMoved", "from": ..., "to": ...}   a request reached another host through permanent
 *         redirects that kept its path and query: the site may have moved (the app decides). From is the
 *         address the extension asked for, even when its request went where it had moved before.
 *     {"event": "siteMoveDropped", "from": ...}   a moved host's new domain didn't answer: the move is
 *         dropped, and the request went to the extension's address instead.
 *     {"event": "dnsRequest", "rid": ..., "host": ...}   DNS over HTTPS is on, and a request goes to a host the engine
 *         doesn't know: dnsReply{rid, address?} says where it is, by an IPv4 address (0.0.0.0: its service blocks it).
 *         Without one, or after 5 s, the system's DNS finds it ([EngineDns]). Each setDns forgets what was said, also one
 *         that leaves it on: the person may have chosen another service.
 *     {"event": "siteBrowserOnly", "url": ...}   the site lets only the browser through: a clearance its browser
 *         earned met the check again, or its page got past a refusal the engine's request didn't. The engine
 *         sends its later requests from the site's pages first; the app keeps it for the engine's later runs.
 *     {"event": "ui", "session", "plugin", "windows": [...]}   an open screen's windows, bottom to top, after
 *         each change (the spec's tree: windows {id, kind, title?, cancelable, hidden?, fullScreen?, keepScreenOn?,
 *         orientation?, takesBack?, stepsBack?, root}).
 *     {"event": "uiClosed", "session", "plugin", "reason", "actions", "error"?}   reason: closed, restart,
 *         replaced, nothing, error (the extension crashed on the main thread; "error" says how).
 *     {"event": "restartRequested", "plugin"}   an extension asked to restart the app; the app reloads it.
 *     {"event": "uiOpened", "session", "plugin", "why": "waiting"}   a screen the engine opened by itself: the
 *         extension showed a window while the person waits on it (load, loadLinks, or 5 s after). Its ui events
 *         follow; the app shows it, and reloads nothing after. While it's open, calls' clocks stand still.
 *     {"event": "popups", "plugin", "titles"}   the extension's kept pop-ups, newest first, whenever they change
 *         (its Support button). {"event": "popupKept", "plugin", "title"} says one was kept,
 *         {"event": "popupDropped", "plugin", "reason"} that one was dismissed as if closed (reason: page), and
 *         {"event": "popupEscaped", "plugin", "why"} that one showed as Android draws it (why: thread).
 *     {"event": "pageFocusExit", "session", "node", "direction"}   focus left a page Android lent the sheet, towards
 *         forward, backward, up, down, left or right: the app moves its focus on.
 *     {"event": "openUrl", "url", "plugin"?, "session"?}   a web page an extension opened: the app opens it.
 *         Plugin is the extension whose code asked; session, the screen it has open. Likewise, on the JVM only
 *         (Android shows its own), "toast" {text} and "copy" {text} (put on the clipboard, or shared).
 *     {"event": "outOfMemory", "plugin", "where", "maxMemoryMb", "usedMemoryMb"}   the engine ran out of memory: in a
 *         call (where "call", also once its code ran on after the call timed out or was cancelled), on a thread an
 *         extension started ("thread"), or in its main-thread code ("main"). Plugin is the extension, or null when it
 *         can't be told. The heap's figures are memory's, as it was then.
 */
class Engine(
    loader: PluginLoader,
    private val context: () -> Context,
    private val platform: String,
    uiHost: ExtensionUiHost? = null,
    /** How long a screen the person waits on holds every call's clock: shorter only in tests. */
    waitingHoldLimitMs: Long = ExtensionUi.WAITING_HOLD_LIMIT_MS,
    /** How soon after its full-screen window a links call's end still ends a Play quietly: shorter only in tests. */
    private val quietEndMs: Long = QUIET_END_MS,
    /** How long a links answer waits for its links' video interceptors, all of them together: shorter only in tests. */
    private val interceptorLimitMs: Long = INTERCEPTOR_LIMIT_MS,
    /** How long a links call that has found none yet may take: shorter only in tests. */
    private val noLinksLimitMs: Long = NO_LINKS_LIMIT_MS,
) {
    private val registry = PluginRegistry(loader, context)
    private val ui = ExtensionUi(uiHost, ::emit, holdLimitMs = waitingHoldLimitMs)
    private val startedAt = System.nanoTime()
    private val loadLock = Mutex()
    private val plugins = ConcurrentHashMap<String, LoadedPlugin>()
    private val providers = ConcurrentHashMap<String, MainAPI>()
    private val homeTurns = HomeTurns()

    /** The requests [cancel] can end, by id, while they run. */
    private val running = ConcurrentHashMap<JsonNode, Running>()

    /** Conversions running, by file version: apart from the loads that asked for them ([convert]). */
    private val conversions = ConcurrentHashMap<String, Deferred<Unit>>()

    // Plugin code runs here, apart from the caller, so a call can give up on a plugin that blocks
    // its thread: a timeout only interrupts code that suspends.
    private val pluginScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    init {
        // CloudStream's app does this at startup; the library's YouTube extractors need it.
        NewPipeDownloader.install()
        // CloudStream's app names its id keys at startup too; extensions' addMalId and the like write under them.
        Mappers.nameSyncKeys()
        // Extensions that bring home rows of their own along for apps that end them after a page can leave them out here.
        System.setProperty(HOME_PAGING_PROPERTY, "true")
        // Bot checks: the app's browser clears them, and its clearances go with every request on
        // CloudStream's shared clients, which find their hosts as the app's own requests do.
        HostHooks.webView = RemoteWebViewHost
        // CloudStream's WebViewResolver loads its pages there too, on every platform.
        WebViewResolverHost.resolver = PageResolver
        com.lagradost.cloudstream3.app.baseClient =
            EngineDns.client(ClearanceInterceptor.on(com.lagradost.cloudstream3.app.baseClient.newBuilder()))
        com.lagradost.cloudstream3.insecureApp.baseClient =
            EngineDns.client(ClearanceInterceptor.on(com.lagradost.cloudstream3.insecureApp.baseClient.newBuilder()))
        RepositoryManager.onAdded = { repository, caller ->
            emit(
                "repositoryAdded",
                mapOf(
                    "url" to repository.url,
                    "name" to repository.name,
                    "iconUrl" to repository.iconUrl,
                    "plugin" to registry.pluginIn(caller, ui::rank)?.absolutePath,
                ),
            )
        }
        // An extension's restart caught outside an engine call (Android's crash guard) reloads it too.
        HostHooks.restartRequested = { error -> ui.restartRequested(registry.pluginIn(error, ui::rank)) }
        HostHooks.pluginCrashed = { error ->
            val cause = Json.rootCause(error)
            ui.pluginCrashed(registry.pluginIn(error, ui::rank), cause.message?.let { "${cause.javaClass.simpleName}: $it" } ?: cause.javaClass.simpleName)
        }
        // An extension's code that failed outside a call, which the host survived: the app hears of it when it ran out
        // of memory, as it does of a call that did.
        HostHooks.pluginFailed = { error, onMainThread ->
            if (Json.outOfMemory(error)) outOfMemory({ registry.pluginIn(error, ui::rank)?.absolutePath }, if (onMainThread) "main" else "thread")
        }
    }

    /** The plugin an uncaught [error] came from, if any (its file name); hosts use it to keep the app alive. */
    fun pluginIn(error: Throwable): String? = registry.pluginIn(error, ui::rank)?.name

    /** The extension whose code [error]'s stack passes through, if any. */
    fun pluginFileIn(error: Throwable): File? = registry.pluginIn(error, ui::rank)

    /** The extension that loaded [type], if any. */
    fun pluginFileOf(type: Class<*>): File? = registry.pluginOf(type)

    /** [file]'s own resources, when it's loaded and asked for them (its manifest's requiresResources). */
    fun pluginResources(file: File): Resources? = (plugins[file.absolutePath]?.plugin as? Plugin)?.resources

    /**
     * Tells the app what an extension asked the system for, which the app shows itself (a link it opened, and
     * the JVM's toasts and copies): with the extension's path, and the session of the screen it has open.
     */
    fun notice(type: String, plugin: File?, fields: Map<String, Any?>) {
        val about = LinkedHashMap(fields)
        if (plugin != null) {
            about["plugin"] = plugin.absolutePath
            ui.sessionOf(plugin)?.let { about["session"] = it }
        }
        emit(type, about)
    }

    suspend fun respond(requestJson: String): String {
        val request = try {
            Json.mapper.readTree(requestJson)
        } catch (e: Exception) {
            return Json.error(null, e)
        }
        val id = request.get("id")
        val params = request.path("params")
        return try {
            Json.result(id, cancellable(id) { execute(request.path("method").asText(""), params) })
        } catch (e: RequestCancelled) {
            Json.cancelled(id)
        } catch (t: Throwable) {
            val answer = Json.error(id, t)
            // Marked in the answer, and heard as an event too, as one outside a call is.
            if (Json.outOfMemory(t)) outOfMemory({ pluginOf(params) }, "call")
            answer
        }
    }

    suspend fun execute(method: String, params: JsonNode): Any? = when (method) {
        "hello" -> hello()
        "cancel" -> mapOf("cancelled" to cancel(params.get("id")))
        "memory" -> memory()
        "gc" -> {
            System.gc()
            memory()
        }
        "loadPlugin" -> loadPlugin(File(params.text("path")), params.optText("url"))
        "unloadPlugin" -> unloadPlugin(File(params.text("path")))
        "providers" -> providers.values.sortedBy { it.name }.map(::describe)
        "mainPage" -> timed {
            val api = provider(params)
            ui.call(pluginFile(api)) { mainPage(api, params.int("page", 1), params.optText("section")) }
        }
        "search" -> timed {
            val api = provider(params)
            ui.call(pluginFile(api)) { search(api, params.text("query"), params.int("page", 1)) }
        }
        "load" -> timed {
            val api = provider(params)
            val plugin = pluginFile(api)
            ui.call(plugin) { personCall(params, plugin) { load(api, params.text("url")) } }
        }
        "loadLinks" -> timed {
            val api = provider(params)
            val plugin = pluginFile(api)
            ui.call(plugin) {
                personCall(params, plugin) { loadLinks(api, params.text("data"), params.long("timeoutMs", 30_000), plugin) }
            }
        }
        "video" -> video(params.text("handle"), params.path("endpoint").asBoolean(false))
        "setRepositories" -> setRepositories(params.path("repositories"))
        "setLanguage" -> setLanguage(params.text("language"))
        "setClearances" -> setClearances(params.path("sites"), params.path("moves"))
        "webReply" -> {
            RemoteWebViewHost.reply(params.path("rid").asLong(), params)
            true
        }
        "webStarted" -> RemoteWebViewHost.started(params.path("rid").asLong())
        "webCaptured" -> RemoteWebViewHost.captured(params.path("rid").asLong(), params.text("url"), params.optText("method"))
        "webScript" -> {
            RemoteWebViewHost.scriptResult(params.path("rid").asLong(), params.path("result").asText(""))
            true
        }
        // Most events answer true at once; a page's answering call and its own dialogs wait (Phase 7c).
        "webPage" -> RemoteWebViewHost.pageEvent(params.path("rid").asLong(), params)
        "setDns" -> {
            val on = params.path("on").asBoolean()
            EngineDns.set(on)
            mapOf("on" to on)
        }
        "dnsReply" -> {
            EngineDns.reply(params.path("rid").asLong(), params.path("address").textValue())
            true
        }
        "openSettings" -> openSettings(File(params.text("path")))
        "openPopups" -> ui.openPopups(File(params.text("path")))
        "uiAction" -> ui.act(params.int("session", -1), params.int("node", -1), params.text("action"), params.value("value"))
        "closeUi" -> ui.close(params.int("session", -1), params.path("force").asBoolean(false))
        "reloadPlugin" -> reloadPlugin(File(params.text("path")), params.optText("url"))
        else -> throw IllegalArgumentException("unknown method '$method'")
    }

    private fun setClearances(sites: JsonNode, moves: JsonNode): Int {
        val clearances = sites.mapNotNull { site ->
            val name = site.path("site").asText("").ifEmpty { null } ?: return@mapNotNull null
            val agent = site.path("userAgent").asText("").ifEmpty { null } ?: return@mapNotNull null
            name to WebClearance(
                cookieMap(site.path("cookies")),
                agent,
                site.path("browserOnly").asBoolean(false),
                secure = site.path("secure").mapNotNullTo(mutableSetOf(), JsonNode::textValue),
            )
        }.toMap()
        WebClearanceStore.setSites(clearances)
        WebClearanceStore.setMoves(moves.fields().asSequence().associate { it.key to it.value.asText() })
        return clearances.size
    }

    private fun cookieMap(node: JsonNode): Map<String, String> =
        node.fields().asSequence().associate { it.key to it.value.asText() }

    private fun hello(): Map<String, Any?> = mapOf(
        "engine" to VERSION,
        "platform" to platform,
        // java.version and java.vm.info are absent on Android; java.vm.version exists everywhere.
        "vm" to listOfNotNull(System.getProperty("java.vm.name"), System.getProperty("java.vm.version")).joinToString(" ") +
            (System.getProperty("java.vm.info")?.let { " ($it)" } ?: ""),
        "uptimeMs" to elapsedMs(startedAt),
        "plugins" to plugins.size,
        "providers" to providers.size,
    ) + (memory() - "totalMemoryMb")

    /** The heap in whole megabytes: its limit, what it has of the system now, and what of that is in use. */
    private fun memory(): Map<String, Any?> {
        val runtime = Runtime.getRuntime()
        val total = runtime.totalMemory()
        return mapOf(
            "maxMemoryMb" to runtime.maxMemory() / MB,
            "totalMemoryMb" to total / MB,
            "usedMemoryMb" to (total - runtime.freeMemory()) / MB,
        )
    }

    /**
     * Runs [block], the request with [id], so that [cancel] can end it: it then ends in [RequestCancelled], and the
     * request still answers. A request with no id, or one that isn't a number or a string, can't be cancelled.
     */
    private suspend fun <T> cancellable(id: JsonNode?, block: suspend () -> T): T {
        if (id == null || !(id.isNumber || id.isTextual)) return block()
        // Settled once, by whichever comes first: the request's end or the app's cancel. That says how it answers.
        val settled = AtomicBoolean()
        val outcome = runCatching {
            coroutineScope {
                val request = Running(coroutineContext.job, settled)
                running[id] = request
                try {
                    block()
                } finally {
                    running.remove(id, request)
                }
            }
        }
        if (!settled.compareAndSet(false, true)) throw RequestCancelled()
        return outcome.getOrThrow()
    }

    /** Ends the running request with [id] ([cancellable]): false when none runs. */
    private fun cancel(id: JsonNode?): Boolean = id?.let { running[it] }?.cancel() ?: false

    /** A request [cancel] can end: its job, and the flag that settles how it answers ([cancellable]). */
    private class Running(private val job: Job, private val settled: AtomicBoolean) {
        /** Cancels it, unless it has ended already. */
        fun cancel(): Boolean {
            if (!settled.compareAndSet(false, true)) return false
            job.cancel()
            return true
        }
    }

    /** How a request [cancel] ended reaches [respond], which answers it as cancelled. */
    private class RequestCancelled : Exception()

    /** The extension a request is for, from its params: a provider call's (its plugin, or its provider's), or a load's. */
    private fun pluginOf(params: JsonNode): String? {
        (params.optText("plugin") ?: params.optText("path"))?.let { return File(it).absolutePath }
        return params.optText("provider")?.let { providers[it] }?.let(::pluginFile)?.absolutePath
    }

    /**
     * Tells the app the engine ran out of memory: in a call ([respond], or code that ran on after its call ended:
     * [reportLate]), or on one of an extension's threads or in its main-thread code ([HostHooks.pluginFailed]); [plugin]
     * finds the extension. What's in use then shows whether memory came back as the error unwound. Never fails.
     */
    private fun outOfMemory(plugin: () -> String?, where: String) {
        // Short of memory itself, this may fail: a call's answer still says what happened.
        try {
            // So may finding the extension: the app still hears, without it.
            val path = try {
                plugin()
            } catch (_: Throwable) {
                null
            }
            emit("outOfMemory", mapOf("plugin" to path, "where" to where) + (memory() - "totalMemoryMb"))
        } catch (_: Throwable) {
        }
    }

    private fun provider(params: JsonNode): MainAPI {
        val name = params.text("provider")
        // Extensions (forks, mostly) can register providers with the same name; `plugin` picks one.
        val api = when (val plugin = params.optText("plugin")) {
            null -> providers[name]
            else -> plugins[File(plugin).absolutePath]?.let { loaded ->
                // The name the app knows first: another of its providers may have taken it since.
                loaded.named[name] ?: loaded.providers.firstOrNull { it.name == name }
            }
        }
        return api ?: throw IllegalArgumentException("no loaded provider named '$name'")
    }

    /** The extension [api] came from: its calls are counted, and a person waiting on one waits on the extension. */
    private fun pluginFile(api: MainAPI): File? = api.sourcePlugin?.let(::File) ?: registry.pluginOf(api.javaClass)

    /** A provider as the app sees it. A plugin's property can throw; that must not hide its other providers. */
    private fun describe(api: MainAPI): Map<String, Any?> = try {
        Mappers.provider(api)
    } catch (t: Throwable) {
        mapOf("name" to runCatching { api.name }.getOrDefault("?"), "error" to (Json.rootCause(t).message ?: t.toString()))
    }

    // Plugins register providers into a global list, so loads must not overlap. Converting a
    // plugin's code (desktop and iOS) is most of a load and can, so it happens first.
    private suspend fun loadPlugin(file: File, url: String?): Map<String, Any?> {
        val started = System.nanoTime()
        val fingerprint = registry.fingerprint(file)
        if (plugins[file.absolutePath]?.fingerprint != fingerprint) convert(file, fingerprint)
        return loadLock.withLock { register(file, url, started) }
    }

    /**
     * Converts [file]'s code (desktop and iOS) apart from the load that asks: a load the app cancels answers at once,
     * while its conversion runs on and fills the cache for the next load (Ruling 2F-21). A load of a version that is
     * converting waits for that conversion rather than starting another.
     */
    private suspend fun convert(file: File, fingerprint: String) {
        val key = "${file.absolutePath}:$fingerprint"
        val ours = pluginScope.async(start = CoroutineStart.LAZY) { registry.convert(file) }
        val conversion = conversions.putIfAbsent(key, ours) ?: ours
        if (conversion === ours) {
            ours.invokeOnCompletion { conversions.remove(key, ours) }
            ours.start()
        } else {
            ours.cancel()
        }
        conversion.await()
    }

    private suspend fun register(file: File, url: String?, started: Long): Map<String, Any?> {
        val current = plugins[file.absolutePath]
        val loaded = if (current != null && current.fingerprint == registry.fingerprint(file)) {
            current
        } else {
            // A changed file at a loaded path is an update: drop the old version first.
            if (current != null) dropPlugin(current)
            loadBounded(file, url).also {
                plugins[file.absolutePath] = it
                providers.putAll(it.named)
            }
        }
        return mapOf(
            "plugin" to loaded.manifest.name,
            "version" to loaded.manifest.version,
            "providers" to loaded.providers.map(::describe),
            "extractors" to loaded.extractors,
            "hasSettings" to ((loaded.plugin as? Plugin)?.openSettings != null),
            "notes" to loaded.notes,
            "ms" to elapsedMs(started),
        )
    }

    /**
     * Loads [file], giving up after [LOAD_TIMEOUT_MS], or when the app cancels the request: loads hold
     * [loadLock], and a plugin stuck in its own load() would otherwise stop every other plugin loading.
     * Should it ever finish, what it registered is removed again, and only that: a load of the file
     * meanwhile, which doesn't wait for it, keeps its own (Ruling 2F-20; [discardLate]).
     */
    private suspend fun loadBounded(file: File, url: String?): LoadedPlugin {
        // Kept apart from the load's own result: cancelled while load() blocks, the load ends cancelled even when its
        // load() returns, and what it registered must still go.
        val registered = AtomicReference<LoadedPlugin?>()
        // A call of the plugin's, as its searches are: a page its load() shows in the background and waits on is
        // dropped (the spec's §7), not kept as a promotion while the load waits out its time.
        val loading = pluginScope.async { ui.call(file) { registry.load(file, url) }.also(registered::set) }
        return try {
            withTimeout(LOAD_TIMEOUT_MS) { loading.await() }
        } catch (e: CancellationException) {
            loading.cancel()
            loading.invokeOnCompletion { registered.get()?.let(::discardLate) }
            reportLate(loading, file)
            if (e !is TimeoutCancellationException) throw e
            throw TimeoutException("${file.name} did not finish loading in ${LOAD_TIMEOUT_MS / 1000} s")
        }
    }

    /**
     * Removes what [loaded] registered, a load given up on that finished late, in a coroutine of its own (Ruling 2F-22).
     * Its plugin hears it's going first, outside the lock: its beforeUnload is plugin code, which may block, and no load
     * waits on an abandoned one (Ruling 2F-20). The registry's removals then wait for [loadLock], so no other load's
     * registrations race them (CloudStream replaces its API mapping under the old list's lock, and two at once can lose
     * one). A failure is only logged: from a completion handler it would reach the thread's uncaught handler, and
     * Android's crash guard ends the app for an error that names no extension.
     */
    private fun discardLate(loaded: LoadedPlugin) {
        try {
            pluginScope.launch {
                try {
                    runCatching { loaded.plugin.beforeUnload() }
                    loadLock.withLock { registry.discard(loaded) }
                } catch (t: Throwable) {
                    logQuietly { "${loaded.file.name}: what its late load registered couldn't all be removed: $t" }
                }
            }
        } catch (t: Throwable) {
            logQuietly { "${loaded.file.name}: what its late load registered couldn't be removed: $t" }
        }
    }

    /** Logs [message], unless even that fails (short of memory): nothing may escape where this is used. */
    private inline fun logQuietly(message: () -> String) {
        try {
            HostHooks.log(message())
        } catch (_: Throwable) {
        }
    }

    private suspend fun unloadPlugin(file: File): Map<String, Any?> = loadLock.withLock {
        val current = plugins[file.absolutePath]
        if (current != null) dropPlugin(current)
        mapOf("unloaded" to (current != null))
    }

    /** Unloads [file] and loads it again, so its load() runs anew: what its settings screen saved applies. */
    private suspend fun reloadPlugin(file: File, url: String?): Map<String, Any?> {
        val started = System.nanoTime()
        return loadLock.withLock {
            plugins[file.absolutePath]?.let { dropPlugin(it) }
            register(file, url, started)
        }
    }

    /** Opens [file]'s own settings screen with the app's context (the activity, on Android). */
    private suspend fun openSettings(file: File): Map<String, Any?> {
        val loaded = plugins[file.absolutePath] ?: throw EngineRefusal("${file.name} isn't loaded")
        val settings = (loaded.plugin as? Plugin)?.openSettings
            ?: throw EngineRefusal("${file.name} has no settings screen")
        val context = context()
        return ui.openSettings(file) { settings(context) }
    }

    /** Unloads [loaded]; a provider it shadowed by name (another extension's) takes its place again. */
    private suspend fun dropPlugin(loaded: LoadedPlugin) {
        // Its open screen first: once unloaded, its code can't run what the screen still asks of it.
        ui.pluginUnloaded(loaded.file)
        // Out first, then its interceptors' handles, which would keep its code in memory: none is given after ([handle]).
        synchronized(plugins) { plugins.remove(loaded.file.absolutePath) }
        VideoInterceptors.forget(loaded.file)
        registry.unload(loaded)
        // By the names they loaded with, as [register] put them there.
        for ((name, api) in loaded.named) {
            if (!providers.remove(name, api)) continue
            plugins.values.mapNotNull { it.named[name] }.lastOrNull()?.let { providers[name] = it }
        }
    }

    /** The app's repositories, each {url, name, iconUrl?}: what plugins see as CloudStream's list. */
    private fun setRepositories(list: JsonNode): Map<String, Any?> {
        RepositoryManager.setRepositories(
            list.map { RepositoryData(it.optText("iconUrl"), it.optText("name") ?: it.text("url"), it.text("url")) },
        )
        return mapOf("repositories" to list.size())
    }

    /**
     * The app's language (a code such as "hi"): extensions' resources loaded from now on pick their strings
     * in it where they ship them (the JVM's stand-ins; Android's own resources follow the app already).
     */
    private fun setLanguage(language: String): Map<String, Any?> {
        System.setProperty("cs3.language", language)
        return mapOf("language" to language)
    }

    /** Sends the app an event (see the class comment); one that cannot be sent must not fail the plugin. */
    private fun emit(type: String, fields: Map<String, Any?>) {
        try {
            HostHooks.event(Json.mapper.writeValueAsString(mapOf("event" to type) + fields))
        } catch (t: Throwable) {
            HostHooks.log("could not send the $type event: $t")
        }
    }

    private suspend fun mainPage(api: MainAPI, page: Int, section: String?): Map<String, Any?> {
        val sections = mutableListOf<Map<String, Any?>>()
        for (data in api.mainPage.filter { section == null || it.name == section }) {
            try {
                val limit = CallLimits.own { api.getMainPageTimeoutMs } ?: MAIN_PAGE_TIMEOUT_MS
                // Its turn first: the limit is for its own request, not for the ones before it.
                val response = homeTurns.take(api, page) {
                    pluginCall(limit, api) {
                        api.getMainPage(page, MainPageRequest(data.name, data.data, data.horizontalImages))
                    }
                }
                response?.items?.forEach { list ->
                    sections += mapOf(
                        "name" to list.name,
                        "items" to list.list.map(Mappers::searchItem),
                        // The list's own: the page's says only what it was asked for with.
                        "horizontalImages" to list.isHorizontalImages,
                        // The page's: each of its lists goes on when the page does.
                        "hasNext" to response.hasNext,
                    )
                }
            } catch (e: Exception) {
                currentCoroutineContext().ensureActive()
                sections += mapOf("name" to data.name, "error" to (Json.rootCause(e).message ?: e.toString()))
            }
        }
        return mapOf("sections" to sections)
    }

    private suspend fun search(api: MainAPI, query: String, page: Int): Map<String, Any?> =
        pluginCall(CallLimits.own { api.searchTimeoutMs } ?: CALL_TIMEOUT_MS, api) {
            // The paged overload falls back to the one-argument search for older plugins.
            val result = api.search(query, page)
            mapOf("items" to result?.items.orEmpty().map(Mappers::searchItem), "hasNext" to (result?.hasNext ?: false))
        }

    /**
     * Runs [call], a title's or its links', as one the person waits on for [plugin], unless [params] say `ahead: true`.
     * Nothing else says so: a window nobody sees is worse than one too many.
     */
    private suspend fun <T> personCall(params: JsonNode, plugin: File?, call: suspend () -> T): T =
        if (params.path("ahead").booleanValue()) call() else ui.personCall(plugin, call)

    private suspend fun load(api: MainAPI, url: String): Map<String, Any?> =
        pluginCall(CallLimits.own { api.loadTimeoutMs } ?: CALL_TIMEOUT_MS, api, person = true) {
            Mappers.loadResponse(api.load(url) ?: error("${api.name} returned nothing for $url"))
        }

    /**
     * Links arrive through callbacks; whatever arrived before [timeoutMs], or before the plugin failed, is returned. One
     * that has found none by then goes on until it has, up to [noLinksLimitMs], or the extension's own limit: a site's
     * slow hosts would else end as no links at all. A failure with no links is an error. While [plugin]'s full-screen
     * window shows, the call's time stands still, and an answer that came as such a window went (`fullScreen`: within [quietEndMs]) ends a Play with no links quietly in the
     * app (Phase 7c's §4): the window was the call, a game. One the extension went on from, a check before its links,
     * leaves "No streams found" to say so. The links' video interceptors are asked for last ([addInterceptors]).
     */
    private suspend fun loadLinks(api: MainAPI, data: String, timeoutMs: Long, plugin: File?): Map<String, Any?> {
        val since = ui.now()
        val links = Collections.synchronizedList(mutableListOf<FoundLink>())
        val subtitles = Collections.synchronizedList(mutableListOf<Map<String, Any?>>())
        val call = pluginScope.async {
            api.loadLinks(data, false, { subtitles += Mappers.subtitle(it) }, { links += FoundLink(it) })
        }
        var failure: Throwable? = null
        var answered = false
        val own = CallLimits.own { api.loadLinksTimeoutMs }
        val first = minOf(timeoutMs, own ?: timeoutMs)
        val finished = try {
            val clock = BrokerClock.shared
            val still = standStill(plugin)
            var finished = clock.await(call, first, standStill = still)
            if (!finished && links.isEmpty()) {
                finished = clock.await(call, (own ?: noLinksLimitMs) - first, standStill = still, enough = { links.isNotEmpty() })
                // What comes with the first one, comes along.
                if (!finished && links.isNotEmpty()) finished = clock.await(call, REST_OF_LINKS_MS, standStill = still)
            }
            answered = finished
            if (finished) call.await()
            finished
        } catch (t: Throwable) {
            // Not every cancellation is the app's: an extension's own withTimeout ends as one, and is a failure.
            currentCoroutineContext().ensureActive()
            failure = t
            false
        } finally {
            if (!answered) reportLate(call, plugin)
            call.cancel()
        }
        val found = synchronized(links) { links.toList() }
        if (failure != null && found.isEmpty()) throw failure
        addInterceptors(api, found)
        val answer = mutableMapOf<String, Any?>(
            "links" to found.map { it.json },
            "subtitles" to synchronized(subtitles) { subtitles.distinctBy { it["url"] } },
            "completed" to finished,
            "error" to failure?.let { Json.rootCause(it).message ?: it.toString() },
            // As an error's type: an out-of-memory error the links came before is still told apart.
            "errorType" to failure?.let { Json.rootCause(it).javaClass.name },
        )
        if (plugin != null && ui.fullScreenEndedWith(plugin, since, quietEndMs)) answer["fullScreen"] = true
        return answer
    }

    /** A link an extension gave. */
    private class FoundLink(val link: ExtractorLink) {
        /** As the app reads it. Written as the link comes: one that can't be fails in the extension's own call. */
        var json = Mappers.link(link)

        /** What came of asking its provider for the video's interceptor; null until that's known. */
        @Volatile
        var outcome: Result<GivenInterceptor?>? = null
    }

    /** An interceptor for a video's requests, and the provider that gave it. */
    private class GivenInterceptor(val interceptor: Interceptor, val provider: MainAPI)

    /**
     * Puts a handle ([VideoInterceptors]) into each http(s) link of [found], up to [INTERCEPTOR_LINKS] of them, whose
     * provider has an interceptor for its video's requests. All are asked for in one go, and all together for
     * [interceptorLimitMs] at most. A link whose provider failed, or hadn't answered by then, goes without; the log says
     * why, by the error's type alone.
     */
    private suspend fun addInterceptors(api: MainAPI, found: List<FoundLink>) {
        val links = found.filter { isHttp(it.link.url) }.take(INTERCEPTOR_LINKS)
        if (links.isEmpty()) return
        val asking = pluginScope.async {
            for (link in links) {
                ensureActive()
                link.outcome = runCatching { videoInterceptor(link.link, api) }
            }
        }
        try {
            withTimeoutOrNull(interceptorLimitMs) { asking.join() }
        } finally {
            // One that blocks its thread runs on, unheard; no link is asked for after it.
            asking.cancel()
        }
        val failures = linkedSetOf<String>()
        for (link in links) {
            val outcome = link.outcome ?: Result.failure(TimeoutException())
            // Written anew, with an interceptor or none: CloudStream's player, too, reads the link's headers after it asked,
            // which may change them.
            outcome.mapCatching { given -> link.json = Mappers.link(link.link, given?.let { handle(it) }) }
                .onFailure { failures += Json.rootCause(it).javaClass.name }
        }
        for (type in failures) logQuietly { "links go without their video interceptor: $type" }
    }

    private fun isHttp(url: String) = url.startsWith("http://", ignoreCase = true) || url.startsWith("https://", ignoreCase = true)

    /**
     * The interceptor [link]'s provider has for its video's requests. The provider is the one the link names as its
     * source, as for CloudStream's player: [api], which gave the link, when that is its own name (a fork's can have the
     * same), else the last one loaded with it. An extractor's link names the extractor, and has none.
     */
    private fun videoInterceptor(link: ExtractorLink, api: MainAPI): GivenInterceptor? {
        val provider = (if (link.source == api.name) api else providers[link.source]) ?: return null
        try {
            return provider.getVideoInterceptor(link)?.let { GivenInterceptor(it, provider) }
        } catch (t: Throwable) {
            if (Json.outOfMemory(t)) outOfMemory({ pluginFile(provider)?.absolutePath }, "call")
            throw t
        }
    }

    /** A handle for [given]. Fails when its extension was unloaded meanwhile: nothing would forget that one ([dropPlugin]). */
    private fun handle(given: GivenInterceptor): String {
        val file = checkNotNull(pluginFile(given.provider))
        return synchronized(plugins) {
            check(plugins[file.absolutePath]?.providers.orEmpty().any { it === given.provider }) { "${file.name} was unloaded" }
            VideoInterceptors.register(given.interceptor, file)
        }
    }

    /** Which extension [handle] belongs to, and with [endpoint] where its video is fetched ([VideoEndpoint]), started for it. */
    private suspend fun video(handle: String, endpoint: Boolean): Map<String, Any?> {
        val plugin = VideoInterceptors.pluginOf(handle) ?: throw IllegalArgumentException("unknown video handle")
        if (!endpoint) return mapOf("plugin" to plugin.path)
        val running = withContext(Dispatchers.IO) { VideoEndpoint.running() }
        return mapOf("plugin" to plugin.path, "port" to running.port, "token" to running.token)
    }

    /**
     * Runs [api]'s plugin code, giving up after [timeoutMs] even if it blocks its thread. Time the plugin spends waiting
     * on the app's browser doesn't count ([BrokerClock]), nor, for a call the [person] waits on, the time its
     * extension's full-screen window shows (Phase 7c's §4).
     */
    private suspend fun <T> pluginCall(timeoutMs: Long, api: MainAPI, person: Boolean = false, block: suspend () -> T): T {
        val plugin = pluginFile(api)
        val call: Deferred<T> = pluginScope.async { block() }
        var answered = false
        return try {
            if (!BrokerClock.shared.await(call, timeoutMs, standStill = standStill(plugin.takeIf { person }))) {
                throw TimeoutException("Timed out waiting for $timeoutMs ms")
            }
            answered = true
            call.await()
        } finally {
            if (!answered) reportLate(call, plugin)
            call.cancel()
        }
    }

    /**
     * [call], which its caller gave up on (it timed out, or the app cancelled it), may run on in [plugin]'s code: an
     * out-of-memory error it ends with is heard all the same, as a call's. One its caller answered was the caller's.
     */
    private fun reportLate(call: Job, plugin: File?) {
        call.invokeOnCompletion { cause ->
            // A completion handler: nothing may escape it, as [discardLate] says.
            try {
                if (cause != null && Json.outOfMemory(cause)) outOfMemory({ plugin?.absolutePath }, "call")
            } catch (_: Throwable) {
            }
        }
    }

    /** While [plugin]'s full-screen window shows, the call that waits on it doesn't time out. */
    private fun standStill(plugin: File?): () -> Boolean = { plugin != null && ui.fullScreenShowing(plugin) }

    private inline fun timed(block: () -> Map<String, Any?>): Map<String, Any?> {
        val started = System.nanoTime()
        val result = block()
        return result + ("ms" to elapsedMs(started))
    }

    private fun elapsedMs(since: Long): Long = (System.nanoTime() - since) / 1_000_000

    companion object {
        const val VERSION = "0.4.0"
        /** "true" where home rows go on past their first page: extensions read it. */
        private const val HOME_PAGING_PROPERTY = "cs3engine.homePaging"
        private const val CALL_TIMEOUT_MS = 60_000L
        private const val MAIN_PAGE_TIMEOUT_MS = 30_000L
        private const val LOAD_TIMEOUT_MS = 120_000L
        private const val MB = 1024L * 1024

        /** The heap's limit in whole megabytes, as every memory figure the engine reports. */
        internal fun maxMemoryMb(): Long = Runtime.getRuntime().maxMemory() / MB

        /**
         * What a host answers [requestJson] with when [respond] failed: no engine could start (Android), or not even
         * the request's error could be written, as when a second out-of-memory error comes while writing the first.
         * [error] as [respond] writes errors; failing that, a preformatted answer that needs next to no memory. Either
         * carries the request's id, so the app's call ends.
         */
        fun answerFailure(requestJson: String, error: Throwable): String {
            val id = try {
                Json.idOf(requestJson)
            } catch (_: Throwable) {
                null
            }
            return try {
                Json.error(id, error)
            } catch (_: Throwable) {
                Json.unwritten(id, error)
            }
        }

        /** See [quietEndMs]. */
        const val QUIET_END_MS = 2_000L

        /** See [interceptorLimitMs]. */
        const val INTERCEPTOR_LIMIT_MS = 3_000L

        /** See [noLinksLimitMs]. */
        const val NO_LINKS_LIMIT_MS = 60_000L

        /** How long a links call goes on after its first link, when that came late. */
        private const val REST_OF_LINKS_MS = 3_000L

        /**
         * The most links of one answer that are asked for an interceptor: as many as the app takes
         * (`kCloudStreamMaxStreams`). Handles for more would only push out others, such as the playing stream's
         * ([VideoInterceptors.MAX]).
         */
        private const val INTERCEPTOR_LINKS = 200
    }
}
