package dev.akash.skyplayer.subtitles

import androidx.media3.common.Player
import androidx.media3.common.text.Cue
import androidx.media3.common.text.CueGroup
import androidx.media3.exoplayer.ExoPlayer
import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.cs3.CueText
import dev.akash.skyplayer.net.SkySubtitle
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.tracks.OpenTracks
import java.util.concurrent.Executor

/**
 * The subtitles of one open, and who of the two shows: a file, which runs by our own clock, or the film's own,
 * which Media3 hands over as they are due. Never both. It is a file for as long as [tracks] names one.
 *
 * It outlives every ExoPlayer of the open, and [end]s with it. For the main thread.
 */
internal class OpenSubtitles(
    files: List<SkySubtitle>,
    private val tracks: OpenTracks,
    private val screen: SubtitleScreen,
    alarms: Alarms,
    private val main: Executor,
    encoding: String?,
    private var delayMs: Long,
    /** Tells Dart the tracks as they are now. Where it knows them, [told] has to follow. */
    tellDart: () -> Unit,
) {
    private var exo: ExoPlayer? = null

    /** Where the film stands while there is no ExoPlayer. */
    private var stoodAtMs = 0L

    /** The file that shows, or is on its way. Null: the film's own text shows, if any. */
    private var file: String? = null

    /** What Media3 wants to show next. Null when that has been done. */
    private var due: List<Cue>? = null

    private val playhead = object : Playhead {
        override val positionMs get() = exo?.currentPosition ?: stoodAtMs
        override val speed get() = exo?.playbackParameters?.speed ?: 1f
        override val isMoving get() = exo?.isPlaying == true
        override val isOver get() = exo?.playbackState == Player.STATE_ENDED
    }
    private val clock = SubtitleClock<CueText>(alarms, playhead) { screen.show(cuesOf(it)) }

    private val files = ExternalSubtitles(
        files,
        object : ExternalSubtitles.Host {
            override fun willAdd() = tracks.willAdd()

            override fun add(file: SubtitleMessage, wish: Int) = tracks.add(file, wish)

            override fun lost(id: String) {
                tracks.lost(id)
                tellDart()
            }

            override fun tell() = tellDart()

            override fun show(cues: SubtitleTimeline<CueText>?) {
                clock.timeline = cues
            }
        },
        alarms,
        main,
        encoding,
    )

    init {
        clock.delayMs = delayMs
    }

    /** The way to the source is there, and so is the one to its subtitle files. */
    fun ready(network: SourceNetwork) = files.ready { network.subtitle(it).createDataSource() }

    /** From now on [exo] plays. */
    fun follow(exo: ExoPlayer) {
        this.exo = exo
        exo.addListener(news)
        exo.shiftText(delayMs)
        clock.look()
    }

    /** The ExoPlayer goes. The text of a file stays, as the last picture does; the film's own went with it. */
    fun leave() {
        val old = exo ?: return
        stoodAtMs = old.currentPosition
        exo = null
        old.removeListener(news)
        clock.look()
        if (file == null) clear()
    }

    /** The viewer has gone to [positionMs], as Media3 counts, while there is no ExoPlayer to tell of it. */
    fun sought(positionMs: Long) {
        stoodAtMs = positionMs
        clock.look()
    }

    /** Dart knows the tracks, and what is to show of them. */
    fun told() {
        val chosen = tracks.file
        // It goes at once, also where the file still has to come. Media3 tells of its end later, if at all.
        if (file == null && chosen != null) clear()
        file = chosen
        files.choose(chosen)
    }

    /** The viewer has picked [id]. What showed goes now, also where Dart only hears of it with the next ExoPlayer. */
    fun picked(id: String) {
        if (id == file) return
        file = null
        files.hide()
    }

    /** As the port's `addSubtitle`. [answer] comes once. */
    fun add(file: SubtitleMessage, answer: (Boolean) -> Unit) = files.add(file, answer)

    /** Reads the files as this charset, or as each says where it is null. */
    fun setEncoding(charset: String?) = files.encoding(charset)

    /** Makes all subtitles later, or earlier where it is less than zero. */
    fun setDelay(ms: Long) {
        delayMs = ms
        clock.delayMs = ms
        exo?.shiftText(ms)
    }

    /** The open is over: nothing of it shows, and whoever waits for an answer gets it. */
    fun end() {
        leave()
        clock.timeline = null
        clear()
        files.end()
    }

    private fun clear() {
        due = null
        screen.show(emptyList())
    }

    private val news = object : Player.Listener {
        /**
         * Signs that move come as many at a time, each with all that shows then. Only the last of them is
         * drawn: the main thread of a weak box couldn't do more.
         */
        override fun onCues(cueGroup: CueGroup) {
            if (file != null) return
            val isWaiting = due != null
            due = cueGroup.cues
            if (!isWaiting) main.execute(::showDue)
        }

        override fun onEvents(player: Player, events: Player.Events) {
            if (player === exo && events.containsAny(*LEAVES_ITS_COURSE)) clock.look()
        }
    }

    private fun showDue() {
        val cues = due ?: return
        due = null
        screen.show(cues)
    }

    private companion object {
        /** Far more than are drawn, since a line may be there many times. To make them all could take a made-up file long. */
        const val MOST_TO_MAKE = 4 * MOST_LETTERS

        fun cuesOf(texts: List<CueText>): List<Cue> = buildList {
            var letters = 0
            for (text in texts) {
                if (letters >= MOST_TO_MAKE) break
                val cues = text.cues()
                letters += cues.sumOf { it.text?.length ?: 0 }
                addAll(cues)
            }
        }

        /** What the clock can't foresee. */
        val LEAVES_ITS_COURSE = intArrayOf(
            Player.EVENT_POSITION_DISCONTINUITY,
            Player.EVENT_PLAYBACK_STATE_CHANGED,
            Player.EVENT_IS_PLAYING_CHANGED,
            Player.EVENT_PLAYBACK_PARAMETERS_CHANGED,
            Player.EVENT_TIMELINE_CHANGED,
        )
    }
}
