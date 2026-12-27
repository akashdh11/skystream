package dev.akash.cs3engine.host

import com.fasterxml.jackson.databind.ObjectMapper
import okhttp3.Headers
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer
import java.io.IOException

/**
 * On CloudStream's shared clients (`app` and `insecureApp`), so every extension request is
 * covered, and behind `CloudflareKiller` where an extension adds that:
 * - a cleared site's requests carry its clearance;
 * - a challenge is solved by the host's browser and the request sent again, the clearance it met
 *   the check with named, so the app doesn't hand that one back; one the app hands back that meets
 *   the check again is named in a second ask;
 * - a site that challenges even a clearance the browser just earned lets only the browser through:
 *   the request is sent from inside one of its pages, and so are its later ones. Behind
 *   `CloudflareKiller`, a 403 with none of a check's marks counts only if one of the site's pages
 *   gets past it;
 * - a video's requests ([ForVideo]) go to the site first even then, and to a page only after a
 *   check, which any refusal from Cloudflare is there: a page would break a segment;
 * - a check met over plain http, where a clearance for https alone stayed behind, says nothing of it: the request goes
 *   again over https before anything else is made of it.
 *
 * Block pages are left alone: no check clears them.
 *
 * What counts as a check: on the shared clients, what the app's triage recognises
 * ([isChallenge]); behind `CloudflareKiller`, which an extension adds, also any 403 from
 * Cloudflare that isn't a block page ([isRefusal]), as CloudStream's own `CloudflareKiller` treats
 * them.
 */
object ClearanceInterceptor : Interceptor {
    /** Bytes of a 403, 429 or 503 read to tell a check from a block page or the site's own error. */
    private const val PEEK = 64 * 1024L

    /** Bytes of a 200 HTML answer read to tell Anubis' or HostAdmin's check: theirs say so early. */
    private const val CHECK_PAGE_PEEK = 16 * 1024L

    /** The largest request body sent from a page, whose `fetch` takes text. */
    private const val PAGE_BODY = 1024 * 1024L

    /** Letters of a page's answer to a video read to tell whether the page broke it. */
    private const val PAGE_PEEK = 8 * 1024

    /** On what this has dealt with, so a second one on the same call leaves the answer alone. */
    private object Handled

    /**
     * Stands in front of all else in a video's client, the extension's interceptor too, and marks the call as a video's.
     * The call, for an extension may build its requests anew.
     *
     * A page hands a body over as text, which breaks a segment. So such a call asks the site itself first, also on a host
     * that lets only the browser through, and a page answers only after a check: at once on such a host, where a
     * clearance helps its page alone. An answer the page broke ([cameWhole]) is an [IOException], as from a dead site.
     */
    object ForVideo : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response {
            chain.call().tag(ForVideo::class.java) { ForVideo }
            return chain.proceed(chain.request())
        }
    }

    /** What a page answered a video with, when it isn't what the site sent. */
    private class BrokenByPage : IOException("a page's answer, and no text")

    /**
     * The last look at a request before it goes out, each time a redirect sends it on too: a clearance's cookies for https
     * alone stay off plain http, and are there again once it is back on https. A call that passes it is marked with it.
     */
    private object OnTheWire : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response =
            chain.proceed(WebClearanceStore.forTheWire(chain.request()))
    }

    /** [client] with this on it, and what this needs [OnTheWire]. */
    fun on(client: OkHttpClient.Builder): OkHttpClient.Builder =
        client.addInterceptor(this).addNetworkInterceptor(OnTheWire)

    override fun intercept(chain: Interceptor.Chain): Response {
        // OkHttp shows a web socket's request to no network interceptor.
        if (chain.request().header("Upgrade") == null) chain.call().tag(OnTheWire::class.java) { OnTheWire }
        return intercept(chain, ::isChallenge, clearing(chain))
    }

    /**
     * What gives [chain]'s requests their clearance. Where nobody of ours looks at the wire, one to plain http goes
     * without the cookies for https alone from the start.
     */
    private fun clearing(chain: Interceptor.Chain): (Request) -> Request {
        val seenOut = chain.call().tag(OnTheWire::class.java) != null
        return { request ->
            val cleared = WebClearanceStore.apply(request)
            if (seenOut) cleared else WebClearanceStore.forTheWire(cleared)
        }
    }

    /**
     * What `CloudflareKiller` does. A site's own refusal of clients, sent through Cloudflare with
     * none of its marks, is a check too (Kinolar's "Access Denied"): the browser gets through it.
     *
     * It may be on a client of the extension's own, where nobody of ours looks at the wire ([clearing]). A request there
     * that a redirect sends from https to plain http takes the cookies for https alone along, as in CloudStream: OkHttp
     * lets an interceptor see only where a request begins and where it ends.
     */
    internal fun interceptForKiller(chain: Interceptor.Chain): Response = intercept(chain, ::isRefusal, clearing(chain))

    private fun intercept(
        chain: Interceptor.Chain,
        isCheck: (Response) -> Boolean,
        cleared: (Request) -> Request,
    ): Response {
        val forVideo = chain.call().tag(ForVideo::class.java) != null
        // Straight to where the site moved, when the app knows it did.
        val asked = chain.request()
        var request = WebClearanceStore.followMove(asked)
        val firstHost = request.url.host
        val pageFirst = !forVideo && WebClearanceStore.isBrowserOnly(firstHost)
        val askedWith = if (pageFirst) WebClearanceStore.clearanceFor(firstHost) else null
        if (pageFirst) fromPage(request)?.let { return it }
        var response = try {
            chain.proceed(cleared(request))
        } catch (e: IOException) {
            // Behind `CloudflareKiller` this may be a page's broken answer: the site is there.
            if (request === asked || e is BrokenByPage) throw e
            // The site's new domain stopped answering: its own address says where it is now. Once:
            // the request sent there isn't rewritten again.
            WebClearanceStore.forgetMove(asked.url.host)
            HostHooks.event(
                ObjectMapper().writeValueAsString(mapOf("event" to "siteMoveDropped", "from" to asked.url.toString())),
            )
            request = asked
            chain.proceed(cleared(asked))
        }
        if (response.request.tag(Handled::class.java) != null) return response
        // Where only the browser gets through, a refusal with none of a check's marks is one too: a video asked the site
        // first, and any other request got nothing from its page.
        fun turnedAway(answer: Response): Boolean {
            val host = answer.request.url.host
            val onlyTheBrowser = if (forVideo) WebClearanceStore.isBrowserOnly(host) else pageFirst && host == firstHost
            return onlyTheBrowser && isRefusal(answer)
        }
        if (!turnedAway(response) && !isCheck(response)) return response
        // Only a site behind a check is a move worth following: other hosts send addresses elsewhere for
        // good for their own reasons (GitHub's raw host to github.com).
        reportMove(asked, request, response)
        if (WebClearanceStore.staysBehind(response.request)) {
            val there = WebClearanceStore.whereItHolds(response.request)
            if (there === response.request) return handled(response)
            response.close()
            response = chain.proceed(cleared(there))
            if (response.request.tag(Handled::class.java) != null) return response
            if (!turnedAway(response) && !isCheck(response)) return handled(response)
            // Sent back to plain http: the check there is its answer.
            if (WebClearanceStore.staysBehind(response.request)) return handled(response)
        }
        // The check is the site's where the request ended, after any redirect.
        val reached = response.request.url
        // The request the site answered: a redirect may have sent it on, and made a POST a GET.
        var target = response.request
        val webView = HostHooks.webView ?: return handled(response)
        val isPage = isPageLoad(target)

        // The request sent from a page, in place of [check], which ends when the page's answer is broken.
        fun askPage(check: Response): Response? = try {
            fromPage(target, forVideo)
        } catch (e: BrokenByPage) {
            check.close()
            throw e
        }

        if (forVideo && WebClearanceStore.isBrowserOnly(reached.host)) {
            val before = WebClearanceStore.clearanceFor(reached.host)
            var fromPage = askPage(response)
            if (fromPage == null) {
                // The clearance may have lapsed in the middle of a film: the page is asked again with a newer one. It is
                // solved at the site's root, for a segment is no page to show a check on.
                val root = reached.newBuilder().encodedPath("/").query(null).build().toString()
                val now = webView.solveCloudflare(root, null, false) ?: return handled(response)
                if (!now.earned && now.cookies == before?.cookies) return handled(response)
                WebClearanceStore.put(reached.host, now)
                fromPage = askPage(response) ?: return handled(response)
            }
            response.close()
            return fromPage
        }

        // [clearance] kept for the host, and the request sent again with it.
        fun sendWith(clearance: WebClearance, previous: Response): Response {
            WebClearanceStore.put(reached.host, clearance)
            // Closed first: OkHttp sends no second request on a call whose first response is open, and a
            // check marked in its headers (`cf-mitigated`) leaves its body unread.
            previous.close()
            target = WebClearanceStore.whereItHolds(target)
            return chain.proceed(cleared(target))
        }

        // Whether a page was asked already, with the clearance the app holds: it would answer the same again. With one its
        // browser earned now the page may get through, though a check that let it pass at once left it the same cookies.
        fun pageWasAsked(now: WebClearance) = pageFirst && !now.earned && now.cookies == askedWith?.cookies

        // A check met with a clearance names it, so the app solves again rather than hand back the one that just
        // failed; not on a host that lets only the browser through, where a check says nothing of its clearance. A
        // refusal names none: it may be the site's own answer, the clearance still good.
        val failed = if (isChallenge(response) && !WebClearanceStore.isBrowserOnly(reached.host)) {
            WebClearanceStore.carriedBy(target)
        } else {
            null
        }
        var clearance = webView.solveCloudflare(reached.toString(), failed, isPage) ?: return handled(response)
        var again = sendWith(clearance, response)
        if (!turnedAway(again) && !isCheck(again)) return handled(again)
        // It couldn't take the clearance along, and has proven nothing.
        if (WebClearanceStore.staysBehind(again.request)) return handled(again)
        if (isChallenge(again)) {
            if (!clearance.earned && !WebClearanceStore.isBrowserOnly(reached.host)) {
                // One the app held, not one its browser earned, proves nothing: it may have lapsed sooner than the app
                // expects. Named, the app solves again, and the clearance its browser earns decides.
                clearance = webView.solveCloudflare(reached.toString(), clearance, isPage) ?: return handled(again)
                again = sendWith(clearance, again)
                if (!isChallenge(again)) return handled(again)
            }
            if (clearance.earned) {
                // A clearance the browser earned met a check again: the site lets only the browser through.
                markBrowserOnly(reached)
            } else if (!WebClearanceStore.isBrowserOnly(reached.host)) {
                // Still one the app held: nothing is proven. Unless another request found meanwhile that the site lets
                // only the browser through.
                return handled(again)
            }
            val fromPage = if (pageWasAsked(clearance)) null else askPage(again)
            if (fromPage == null) return handled(again)
            again.close()
            return fromPage
        }
        // A 403 with none of a check's marks (behind `CloudflareKiller`) that a clearance didn't lift: the site lets
        // only the browser through if one of its pages gets past it (Kinolar's "Access Denied"). One its page meets
        // too is the site's own answer to this request, and the host stays as it was.
        if (pageWasAsked(clearance)) return handled(again)
        val fromPage = askPage(again)
        if (fromPage == null || fromPage.code >= 400 && !pageFirst) {
            fromPage?.close()
            return handled(again)
        }
        if (!clearance.earned && !WebClearanceStore.isBrowserOnly(reached.host)) {
            // Past a clearance the app held, not one its browser earned: that one may have lapsed sooner than the app
            // expects. Named, the app solves again, and the clearance its browser earns gets through, or decides.
            val earned = webView.solveCloudflare(reached.toString(), clearance, isPage)
            if (earned == null) {
                again.close()
                return fromPage
            }
            again = sendWith(earned, again)
            if (!isCheck(again)) {
                fromPage.close()
                return handled(again)
            }
            if (!earned.earned) {
                again.close()
                return fromPage
            }
        }
        markBrowserOnly(reached)
        again.close()
        return fromPage
    }

    /**
     * [reached]'s host lets only the browser through: its later requests go to its pages first, and the app keeps it.
     */
    private fun markBrowserOnly(reached: HttpUrl) {
        WebClearanceStore.markBrowserOnly(reached.host)
        HostHooks.event(
            ObjectMapper().writeValueAsString(mapOf("event" to "siteBrowserOnly", "url" to reached.toString())),
        )
    }

    /**
     * Tells the app when [response] came from another host through permanent redirects (301, 308)
     * that kept the path and query: the site may have moved. The app's site list decides whether
     * the two hosts are two sites. The move is from the address the extension [asked] for, even
     * when the [request] went where it had moved before: a later move replaces the first.
     */
    private fun reportMove(asked: Request, request: Request, response: Response) {
        val reached = response.request.url
        if (reached.host == request.url.host) return
        if (reached.encodedPath != request.url.encodedPath || reached.encodedQuery != request.url.encodedQuery) return
        var prior = response.priorResponse ?: return
        while (true) {
            if (prior.code != 301 && prior.code != 308) return
            prior = prior.priorResponse ?: break
        }
        HostHooks.event(
            ObjectMapper().writeValueAsString(
                mapOf("event" to "siteMoved", "from" to asked.url.toString(), "to" to reached.toString()),
            ),
        )
    }

    /**
     * Whether [response] is a check a browser can clear, as the app's triage tells it
     * (`lib/core/network/clearance/challenge_triage.dart`): Cloudflare's challenge or DDoS-Guard's,
     * never a block page.
     */
    internal fun isChallenge(response: Response): Boolean {
        if (response.header("cf-mitigated").equals("challenge", ignoreCase = true)) return true
        // AWS WAF (IMDb's, a 202) and Vercel (a 429) say so in headers of their own.
        if (response.header("x-amzn-waf-action").equals("challenge", ignoreCase = true) ||
            response.header("x-vercel-mitigated").equals("challenge", ignoreCase = true)
        ) {
            return true
        }
        val server = response.header("Server")?.lowercase() ?: ""
        val code = response.code
        if (code == 200) return isCheckPage(response)
        val unsure = when {
            server.contains("ddos-guard") -> code == 403 || code == 503
            server.contains("cloudflare") -> code == 403 || code == 503 || code == 429
            else -> false
        }
        if (!unsure) return false
        val body = try {
            response.peekBody(PEEK).string()
        } catch (_: Exception) {
            return false
        }
        // Block pages carry Cloudflare's detection script (`.../scripts/jsd/`) too; only the
        // challenge's own (`.../h/`) counts.
        if (body.contains("Attention Required! | Cloudflare") || body.contains("Sorry, you have been blocked") ||
            body.contains("cf-error-details")
        ) {
            return false
        }
        return body.contains("_cf_chl_opt") || body.contains("/cdn-cgi/challenge-platform/h/") ||
            body.contains("<title>Just a moment...</title>") ||
            (body.contains("ddos-guard") && body.contains("check.ddos-guard.net"))
    }

    /**
     * A 200 page that is a check all the same, as the app's `triagePage` tells it: Anubis' (its assets
     * live under `/.within.website/`) or HostAdmin's ("Verification..." with its own `ha-waf-` cookie).
     */
    private fun isCheckPage(response: Response): Boolean {
        val type = response.header("Content-Type")?.lowercase()
        if (type != null && !type.contains("html")) return false
        val body = try {
            response.peekBody(CHECK_PAGE_PEEK).string()
        } catch (_: Exception) {
            return false
        }
        if (body.contains("/.within.website/")) return true
        return body.contains("<title>Verification...</title>") &&
            response.headers("Set-Cookie").any { it.contains("ha-waf-") }
    }

    /**
     * Any 403 from Cloudflare but a block page, as CloudStream's own `CloudflareKiller` asks its browser. A 503 with
     * none of a check's marks is the origin's own (overload, maintenance); one that is a check carries them.
     */
    internal fun isRefusal(response: Response): Boolean {
        if (isChallenge(response)) return true
        if (response.code != 403) return false
        if (!(response.header("Server") ?: "").contains("cloudflare", ignoreCase = true)) return false
        val body = try {
            response.peekBody(PEEK).string()
        } catch (_: Exception) {
            return false
        }
        return !body.contains("Sorry, you have been blocked") && !body.contains("cf-error-details")
    }

    /**
     * [request] sent from inside one of its site's pages, answered as the page got it; null when it can't be. With
     * [mustBeWhole], an answer the page broke is a [BrokenByPage]; an error's text is nobody's film.
     */
    private fun fromPage(request: Request, mustBeWhole: Boolean = false): Response? {
        val webView = HostHooks.webView ?: return null
        val body = textBody(request) ?: return null
        val page = webView.fetchInPage(
            PageRequest(request.url.toString(), request.method, request.headers.toMap(), body.ifEmpty { null }),
        ) ?: return null
        if (mustBeWhole && page.status < 400 && !cameWhole(page.body)) throw BrokenByPage()
        val headers = Headers.Builder()
        for ((name, value) in page.headers) {
            // The page's fetch hands the body over decoded: its encoding and length no longer hold.
            if (name.equals("content-encoding", ignoreCase = true) || name.equals("content-length", ignoreCase = true)) continue
            runCatching { headers.addUnsafeNonAscii(name, value) }
        }
        val type = page.headers.entries.firstOrNull { it.key.equals("content-type", ignoreCase = true) }?.value
        val answered = request.newBuilder().url(page.url.toHttpUrlOrNull() ?: request.url).build()
        return Response.Builder()
            .request(handled(answered))
            .protocol(Protocol.HTTP_1_1)
            .code(page.status)
            .message("")
            .headers(headers.build())
            .body(page.body.toResponseBody(type?.toMediaTypeOrNull()))
            .build()
    }

    /**
     * Whether [body], which a page read as text, is what the site sent. Whatever its type says: sites send a playlist as
     * anything, and a key as text. What wasn't UTF-8 has a U+FFFD where it was, and no text has a NUL. A playlist plays with
     * a broken letter in a title, and a letter cut off at the very end is a range's end.
     */
    private fun cameWhole(body: String): Boolean {
        if (body.startsWith("#EXTM3U")) return true
        val start = body.take(PAGE_PEEK)
        return '\u0000' !in start && '\uFFFD' !in start.dropLast(1)
    }

    /**
     * Whether a browser would navigate to [request]: a GET that doesn't ask for JSON, and doesn't say that a script asked.
     * The app's own rule, `isPageLoad` in `packages/sky_net/lib/src/clearance/check_address.dart`.
     */
    private fun isPageLoad(request: Request): Boolean =
        request.method.equals("GET", ignoreCase = true) &&
            request.headers("Accept").none { it.contains("application/json", ignoreCase = true) } &&
            request.header("X-Requested-With") == null

    /** [request]'s body as text, "" when it has none; null when it isn't text a page's `fetch` can send. */
    private fun textBody(request: Request): String? {
        val body = request.body ?: return ""
        if (body.isOneShot() || body.isDuplex() || body.contentLength() > PAGE_BODY) return null
        val type = body.contentType()
        val text = type == null || type.type == "text" ||
            listOf("json", "xml", "javascript", "x-www-form-urlencoded").any { it in type.subtype }
        if (!text) return null
        return Buffer().also { body.writeTo(it) }.readUtf8()
    }

    private fun handled(request: Request): Request = request.newBuilder().tag(Handled::class.java, Handled).build()

    private fun handled(response: Response): Response = response.newBuilder().request(handled(response.request)).build()
}
