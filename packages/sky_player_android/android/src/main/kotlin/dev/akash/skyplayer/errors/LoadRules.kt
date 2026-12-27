package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.FallbackOptions
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.FallbackSelection
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.LoadErrorInfo
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.PageInstead
import dev.akash.skyplayer.net.StreamKind
import java.io.IOException
import kotlin.math.abs

/** How often Media3 may go on after an error that counts, on a file's way to its index. */
private const val MOST_WAYS_ROUND = 4

/** A server that wants to be left alone for no longer than this is asked again as if it had said nothing. */
private const val AT_ONCE_MS = 1_000L

/**
 * Without so many parts in a row a channel goes on. Whoever sees it at its edge has no more before them, so where that
 * doesn't help, only a new playlist may.
 */
private const val MOST_PARTS_LEFT_OUT = 3

/** A part that begins no farther than this from the end of another one is the next one. */
private const val NEXT_MS = 500L

/**
 * What Media3 asks about each load that fails, for one media source: whether to take another quality or
 * server, and when to try again. The first is Media3's own rule. The second is the [outage]'s.
 *
 * The number of tries has no limit, so Media3 doesn't tell the player of an error that is still tried
 * again. It stands still instead, and the outage has to notice.
 *
 * Where we have hung up ourselves ([HungUp]) it is asked for again at once, and the outage hears nothing.
 *
 * Only for the film itself. A subtitle file that can't be had is no outage. Nor is a part of the picture while nobody
 * needs that, as [stopsPicture] tells: it isn't tried again, and begins anew when somebody looks.
 */
internal class LoadRules(
    private val kind: StreamKind,
    private val outage: Outage,
    private val end: SourceEnd,
    private val mayBeLive: () -> Boolean,
    /** Whether that is the playlist of a text. Media3 doesn't say of a playlist what it is for. */
    private val isTextList: (Uri) -> Boolean,
    /** Whether a picture that nobody sees isn't loaded: [PictureLoads][dev.akash.skyplayer.net.PictureLoads]. */
    private val stopsPicture: () -> Boolean = { false },
    /** Takes an address out of the disk cache: `SourceNetwork.forget`. */
    private val forget: (Uri) -> Unit,
) : DefaultLoadErrorHandlingPolicy() {
    /** Which loads have failed, by Media3's numbers. */
    private val addresses = HashMap<Long, String>()

    /** How often such a load has ended because we hung up. Media3 counts that as a try. */
    private val hangUps = HashMap<Long, Int>()

    /** Up to where parts were left out in a row, and how many. And how many had come by then: with the next it is over. */
    private class Gap(val endMs: Long, val parts: Int, val come: Int)

    /** The last one of each kind of track. */
    private val gaps = HashMap<Int, Gap>()

    /** From which places Media3 was let on after an error that counts. */
    private val waysRound = ArrayList<Long>()

    /**
     * The first error that counted before there was a picture, where Media3 was let on after it. What
     * comes after that may only be a consequence.
     */
    @Volatile
    var firstFailure: Failure? = null
        private set

    /** A DASH manifest keeps Media3's number: it counts stale ones with it too (`DashMediaSource.java:757`). */
    override fun getMinimumLoadableRetryCount(dataType: Int) =
        if (kind == StreamKind.DASH && dataType == C.DATA_TYPE_MANIFEST) DEFAULT_MIN_LOADABLE_RETRY_COUNT
        else Int.MAX_VALUE

    override fun isEligibleForFallback(exception: IOException) =
        exception.has<PageInstead>() || super.isEligibleForFallback(exception)

    /**
     * While it plays, a server that had no time is asked for the same once more first, at once. Another quality would stay
     * for a minute, and most of a film may be loaded by then. Before the first picture
     * another quality is there sooner, and also where the server says that it wants to be left alone for a while.
     *
     * One that refuses may only not have this quality, so another one is taken at once, without a word to anybody. When it
     * has refused the last one, too, it refuses the film. From then on that one is asked for, in its turn.
     */
    override fun getFallbackSelectionFor(options: FallbackOptions, info: LoadErrorInfo): FallbackSelection? {
        forgetPage(info)
        if (isNotNeeded(info)) return null
        val error = info.exception
        if (error.has<HungUp>() || failureOf(error).isRefusal && outage.isRefused) return null
        val isFirst = info.errorCount - (hangUps[info.loadEventInfo.loadTaskId] ?: 0) == 1
        val isAskedAgain = outage.wasReady && isFirst && faultOf(error) == LoadFault.CONNECTION &&
            (retryAfterMs(error, System.currentTimeMillis()) ?: 0) <= AT_ONCE_MS
        if (isAskedAgain) return null
        // Nobody asks [outage] about a load that goes on in another quality.
        return super.getFallbackSelectionFor(options, info)?.also { outage.onFailure(failedLoad(info, error)) }
    }

    override fun getRetryDelayMsFor(info: LoadErrorInfo): Long {
        forgetPage(info)
        val error = info.exception
        if (isCancelled(error) || isNotNeeded(info)) return C.TIME_UNSET
        if (kind == StreamKind.FILE) return ofFile(info, error)
        if (!error.has<HungUp>()) return again(info, error) ?: C.TIME_UNSET
        val load = info.loadEventInfo.loadTaskId
        hangUps[load] = (hangUps[load] ?: 0) + 1
        return 0
    }

    /** In HLS a picture has the kind of whatever may be more than one thing. */
    private fun isNotNeeded(info: LoadErrorInfo): Boolean {
        val type = info.mediaLoadData.trackType
        return (type == C.TRACK_TYPE_VIDEO || type == C.TRACK_TYPE_DEFAULT) && stopsPicture()
    }

    override fun onLoadTaskConcluded(loadTaskId: Long) {
        hangUps -= loadTaskId
        addresses.remove(loadTaskId)?.let(outage::concluded)
    }

    /** Or every later try would read the same from the disk. Nothing has been tried again so far. */
    private fun forgetPage(info: LoadErrorInfo) {
        if (isNoMedia(info.exception)) forget(Uri.parse(addressOf(info)))
    }

    private fun addressOf(info: LoadErrorInfo) =
        outage.addressOf(info.exception) ?: info.loadEventInfo.dataSpec.uri.toString()

    private fun again(info: LoadErrorInfo, error: IOException): Long? {
        // It is left out, and must not be missing. Or what has to come before it can't be had: an MP4's list of tracks.
        val spec = info.loadEventInfo.dataSpec
        if (error.has<LeftOut>() || outage.gapAt(spec.uri.toString(), spec.position) != null) return null
        val what = info.mediaLoadData
        val come = outage.partsOf(what.trackType)
        val gap = gaps[what.trackType]?.takeIf { it.come == come && abs(it.endMs - what.mediaStartTimeMs) < NEXT_MS }
        val before = gap?.parts ?: 0
        val load = failedLoad(info, error, followsGap = before > 0)
        addresses[info.loadEventInfo.loadTaskId] = load.address
        outage.failed(load)?.let { return it }
        gaps -= what.trackType
        if (!mayBeLeftOut(info, load, before)) return null
        gaps[what.trackType] = Gap(what.mediaEndTimeMs, before + 1, come)
        outage.leaveOut(load, error)
        return 0
    }

    /**
     * Whether the stream goes on without this part, with the [before] ones in front of it left out already. Media3 asks
     * for it once more then, gets nothing, and takes the next one, as if the playlist had a gap there (`EXT-X-GAP`). It
     * counts that as loaded, too. `SkyLoadControl` sees to it that more comes where the player stands all the same.
     *
     * - A text's always. When its loader stops, the film's soon stops too, for it doesn't get ahead of it
     *   (`CompositeSequenceableLoader.continueLoading`), until the text's last line is over and Media3 switches it off.
     * - A channel's that the server refuses or doesn't have. Media3 would stop, and a new playlist begins some parts
     *   before its end: for whoever is there already with the very same part. `HlsExtractors` sees to it that the first
     *   part after that isn't left out, so a server that refuses the channel altogether is still told. And that soon:
     *   one that refuses two parts in a row doesn't only lack them.
     *
     * Not one of which something has come: an MP4's reader would take the next one's start for its rest. Nor one of
     * DASH, where a part may be asked for before it is there.
     */
    private fun mayBeLeftOut(info: LoadErrorInfo, load: FailedLoad, before: Int): Boolean {
        val isWhole = info.mediaLoadData.dataType == C.DATA_TYPE_MEDIA && info.loadEventInfo.bytesLoaded == 0L
        // An MP4's list of tracks may lie in a file of its own. Without that no part of it can be read.
        val isPart = load.address == info.loadEventInfo.dataSpec.uri.toString()
        if (kind != StreamKind.HLS || !isWhole || !isPart || load.fault == LoadFault.FINAL) return false
        if (load.isText) return end.facts.lacksClock != true
        val isLacking = load.mayBePast && load.fault == LoadFault.ANSWER && load.failure.httpStatus != null
        val most = if (load.failure.isRefusal) 1 else MOST_PARTS_LEFT_OUT
        return isLacking && before < most && outage.wasReady && !outage.isRefused
    }

    private fun failedLoad(info: LoadErrorInfo, error: IOException, followsGap: Boolean = false): FailedLoad {
        val what = info.mediaLoadData
        val isMedia = what.dataType in listOf(C.DATA_TYPE_MEDIA, C.DATA_TYPE_MEDIA_INITIALIZATION)
        val dataSpec = info.loadEventInfo.dataSpec
        return failedLoad(
            dataSpec, error, isFile = kind == StreamKind.FILE,
            mayBePast = kind != StreamKind.FILE && isMedia && mayBeLive(),
            isText = what.trackType == C.TRACK_TYPE_TEXT || isTextList(dataSpec.uri),
            address = addressOf(info),
            trackType = what.trackType,
            followsGap = followsGap,
        )
    }

    private fun ofFile(info: LoadErrorInfo, error: IOException): Long {
        val afterMs = when {
            error === outage.hasCounted -> null
            // Nothing more comes. The player asks SourceEnd what that means.
            isPastTheEnd(error) -> null
            // Media3 would begin at the start again, with the old extractor and its old times. The clock
            // would come out doubled, or stand still. So the buffer plays out, and the player prepares anew. Of a film
            // [PatientSource] has done what can be done.
            end.facts.startsAnew && end.facts.hasTracks && faultOf(error) == LoadFault.CONNECTION -> {
                if (!error.has<HungUp>()) outage.noted(failureOf(error))
                null
            }
            error.has<HungUp>() -> 0
            else -> again(info, error)
        }
        return afterMs ?: if (goesRound(info, error)) 0 else C.TIME_UNSET
    }

    /**
     * Before the first picture an error that counts may only be one on the way to a film's index. Our
     * Matroska reader learns by Media3's next try that it has to do without. A start further on is another
     * matter: it can't be had, and Media3 would go somewhere else.
     */
    private fun goesRound(info: LoadErrorInfo, error: IOException): Boolean {
        val place = info.loadEventInfo.dataSpec.position
        val isOnTheWay = !outage.wasReady && place != 0L && info.mediaLoadData.mediaStartTimeMs == 0L
        if (!isOnTheWay || faultOf(error) == LoadFault.FINAL) return false
        // Without a length it begins at the start again, and the reader goes there once more.
        val most = if (end.facts.knowsLength) 1 else 2
        if (waysRound.size == MOST_WAYS_ROUND || waysRound.count { it == place } == most) return false
        waysRound += place
        if (firstFailure == null) firstFailure = failureOf(error)
        return true
    }
}
