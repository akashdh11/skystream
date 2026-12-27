package dev.akash.skyplayer.net

import android.net.Uri
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.datasource.DataSource
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.dash.manifest.DashManifest
import androidx.media3.exoplayer.drm.ExoMediaDrm
import androidx.media3.exoplayer.drm.FrameworkMediaDrm
import androidx.media3.exoplayer.hls.HlsDataSourceFactory
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import androidx.media3.exoplayer.source.BundledExtractorsAdapter
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaExtractor
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.source.chunk.BundledChunkExtractor
import androidx.media3.exoplayer.source.chunk.ChunkExtractor
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.ParsingLoadable
import dev.akash.skyplayer.decode.PictureRest
import dev.akash.skyplayer.errors.InTurn
import dev.akash.skyplayer.errors.LoadRules
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.PatientSource
import dev.akash.skyplayer.errors.PlaysOut
import dev.akash.skyplayer.errors.SourceEnd
import dev.akash.skyplayer.errors.SourceFacts
import dev.akash.skyplayer.errors.WatchedExtractor
import dev.akash.skyplayer.errors.isNoMedia
import dev.akash.skyplayer.extract.AwayPictures
import dev.akash.skyplayer.extract.EndOrNothing
import dev.akash.skyplayer.extract.FirstPicture
import dev.akash.skyplayer.extract.FragmentIndex
import dev.akash.skyplayer.extract.HiddenCaptions
import dev.akash.skyplayer.extract.HlsExtractors
import dev.akash.skyplayer.extract.LostHlsPictures
import dev.akash.skyplayer.extract.MediaKind
import dev.akash.skyplayer.extract.MediaSniffer
import dev.akash.skyplayer.extract.ReadIndex
import dev.akash.skyplayer.extract.SkyExtractors
import dev.akash.skyplayer.extract.SkyHlsExtractors
import dev.akash.skyplayer.extract.TransportStreams
import dev.akash.skyplayer.extract.fromWholePicture
import dev.akash.skyplayer.keys.KeySource
import dev.akash.skyplayer.keys.SourceKeys
import dev.akash.skyplayer.previews.SmallestPicture
import dev.akash.skyplayer.screen.PictureTimes
import dev.akash.skyplayer.store.StoreSource
import dev.akash.skyplayer.store.StoredFilm
import dev.akash.skyplayer.store.Way

/**
 * Media3's own rule tries what a player hasn't asked about yet again and again, whatever number it is given. As with the
 * [LoadRules], the disk cache has to [forget] what is no media, or whoever opens the source next gets it from there.
 */
private class OneTry(private val forget: (Uri) -> Unit) : DefaultLoadErrorHandlingPolicy() {
    override fun getRetryDelayMsFor(loadErrorInfo: LoadErrorHandlingPolicy.LoadErrorInfo): Long {
        if (isNoMedia(loadErrorInfo.exception)) forget(loadErrorInfo.loadEventInfo.dataSpec.uri)
        return C.TIME_UNSET
    }
}

/** Where nobody waits for a picture, a server that sends whole files is asked for no more than this for a place in one. */
private const val READS_THROUGH = 4_000_000L

/** The [way] to the film that is open by another link, and its [first] connection. Until it is taken it is only tried. */
internal class NewWay(val way: Way, val first: PatientSource) {
    @Volatile
    var isTaken = false
}

/**
 * Makes what Media3 plays: for each ExoPlayer of an open a new one, all over the same [network]. What
 * goes wrong with it is the [outage]'s matter. Without one the first error of a load counts, and only somebody
 * who tells the outage of pictures may bring one. [pictures] is null unless the frame rate has to be
 * known: a manifest of DASH names it. [isForPreviews] is for one that only the pictures on the seek bar are made from.
 * [hidden] hears of captions that an HLS stream says nothing of, where anybody is there to choose them.
 */
internal class SourceFactory(
    source: SkySource,
    network: SourceNetwork,
    private val outage: Outage? = null,
    private val pictures: PictureTimes? = null,
    private val liveTargetOffsetMs: Long? = null,
    private val isForPreviews: Boolean = false,
    private val hidden: HiddenCaptions? = null,
    drm: ExoMediaDrm.Provider = FrameworkMediaDrm.DEFAULT_PROVIDER,
) {
    /** See [goOnFrom]. */
    @Volatile
    private var source = source

    @Volatile
    var network = network
        private set

    /** Only here, and only by the app's own link. */
    private val transport = source.transport

    /** Where more of the film lies than Media3 holds, if it turns out to be one file. */
    val film: StoredFilm? get() = network.film

    /** As what the source is read now. What doesn't come over the web is one long piece. */
    var kind = if (transport == Transport.WEB) source.kind else StreamKind.FILE
        private set

    /** Whether the media server refuses to send media over the session's own line. */
    @Volatile
    private var isRtspOverUdp = false

    /** What a source does about the first picture when it is prepared. To be set back when one shows it. */
    @Volatile
    var firstPicture = FirstPicture.AS_IT_COMES

    /** What reads the segments of the source that was made last. */
    @Volatile
    private var hls: LostHlsPictures? = null

    /** Whether it is a channel whose playlist names a picture of which nothing has come since it was prepared. */
    val lacksPicture: Boolean get() = kind == StreamKind.HLS && network.mayBeLive && hls?.lacksPicture == true

    /** Whether it is known by now that it has no end. Whoever finds that out says it here. */
    @Volatile
    var isLive = false

    /** How many bytes the buffer may hold. Whoever has the buffer says it here. */
    @Volatile
    var capBytes: () -> Int = { Int.MAX_VALUE }

    /** What the end of a file's data means, for the source that was made last. */
    var end = endWith(SourceFacts())
        private set

    /** Those of the source that was made last. */
    var rules: LoadRules? = null
        private set

    private val sniffer = MediaSniffer()

    /** For a film without an index: what has been read of it, by whatever ExoPlayer and over whatever link. */
    private val readIndex = ReadIndex(::readsThrough)

    /** For an MP4 that says little of itself in front: what its end has said, whatever ExoPlayer has asked for that. */
    private val fragmentIndex = FragmentIndex()

    /**
     * The way to a licence server is made when a licence is asked for, on a thread of its own. Its address and what is sent
     * there are of the same source, the first one, also after [goOnFrom].
     */
    private val keys = SourceKeys(source, { network.source(Role.LICENCE).createDataSource() }, drm)

    /** Where a film as HLS may say once, in its first part, how its pictures are read. */
    private val firstParts = FirstParts(network::forget, outage?.let { it::pause })

    /** What the source's first bytes say that it is. */
    val firstBytes: MediaKind get() = sniffer.kind

    /** Whether it is a film in any case, for its server knows its size, or sends any part of it, or by its first bytes. */
    val isFilm: Boolean get() = kind == StreamKind.FILE && transport == Transport.WEB && end.isFilm

    /** How many bytes it has, where it is one file and its server has said so. */
    val sizeBytes: Long? get() = end.facts.sizeBytes.takeIf { kind == StreamKind.FILE }

    /** Whether a playlist has come again without its beginning. */
    @Volatile
    var hasLetGo = false
        private set

    /** Whether what has no length is a channel in any case, by the way that it comes, or for it has let go of its beginning. */
    val isChannel: Boolean get() = transport != Transport.WEB || hasLetGo

    /** Whether a jump may have to read through the film to its place: see [ReadIndex]. */
    val lacksIndex: Boolean get() = kind == StreamKind.FILE && end.facts.lacksIndex

    /** Whether nobody can say that the end of the data is that of the file. */
    val isEndUnsure: Boolean get() = end.facts.isEndUnsure

    /**
     * Whether we may hang up and ask for the rest over a new connection. A part of a playlist is there again at once.
     */
    fun mayHangUp(isOtherNetwork: Boolean): Boolean = kind != StreamKind.FILE || end.mayHangUp(isOtherNetwork)

    /** By how much its own clock has jumped on before [placeMs]. */
    fun jumpedMs(placeMs: Long): Long = end.facts.jumpedMs(placeMs)

    /** Where the playlists of the texts beside the film are. */
    @Volatile
    private var textLists = emptySet<Uri>()

    /** When a playlist was read last, by Android's clock. */
    @Volatile
    var listReadAtMs: Long? = null
        private set

    /** It isn't what it was declared to be. The next one is read as [kind]. */
    fun readAs(kind: StreamKind) {
        this.kind = kind
        network.readAs(kind)
    }

    /**
     * [hidesLength] is for a file that goes on behind the length it names: see [WatchedExtractor]. What needn't be loaded
     * while the picture has a [rest] isn't.
     */
    fun create(hidesLength: Boolean = false, rest: PictureRest = PictureRest()): MediaSource {
        val end = endWith(end.facts.anew()).also { end = it }
        rules = outage?.let {
            LoadRules(kind, it, end, network::mayBeLive, { list -> list in textLists }, rest::stopsLoading, network::forget)
        }
        outage?.builtAnew()
        if (kind != StreamKind.FILE) film?.forgetLast()
        if (transport == Transport.RTSP) return session(end)
        val policy: LoadErrorHandlingPolicy = rules ?: OneTry(network::forget)
        val lost = LostHlsPictures(SkyHlsExtractors(), network::mayBeLive) { firstPicture }.also { hls = it }
        val factory: MediaSource.Factory = when (kind) {
            StreamKind.HLS -> HlsMediaSource.Factory(HlsDataSourceFactory { ofHls(hlsRole(it)).createDataSource() })
                .setPlaylistParserFactory(playlists())
                .setExtractorFactory(firstParts.over(segments(lost, end.facts)))
                .setCompositeSequenceableLoaderFactory(PictureLoads(rest))
            StreamKind.DASH -> DashMediaSource.Factory(
                DefaultDashChunkSource.Factory(chunks(), part(Role.MEDIA), /* maxSegmentsPerLoad= */ 1),
                part(Role.PLAYLIST),
            ).setManifestParser(manifests()).setCompositeSequenceableLoaderFactory(PictureLoads(rest))
            StreamKind.FILE -> ProgressiveMediaSource.Factory(orNothing(file(end)), extractors(end, hidesLength))
        }
        keys.sessions()?.let(factory::setDrmSessionManagerProvider)
        return PlaysOut(factory.setLoadErrorHandlingPolicy(policy).createMediaSource(item()), lost::prepared, rest::stopsLoading)
    }

    /** How far behind its end a channel plays is the stream's own matter, unless the app has a wish. */
    private fun item(): MediaItem = MediaItem.Builder().setUri(source.uri).apply {
        val isInPlaylist = kind == StreamKind.HLS
        if (liveTargetOffsetMs != null) setLiveConfiguration(heldAt(liveTargetOffsetMs.takeUnless { isInPlaylist }))
    }.build()

    // The disk cache keeps nothing that may be live. A timeline tells that too late for the first segment.

    private fun manifests(): ParsingLoadable.Parser<DashManifest> {
        val media3 = keys.manifests()
        return ParsingLoadable.Parser { uri, input -> media3.parse(uri, input).also { network.timeline(it.dynamic) } }
    }

    private fun playlists(): HlsPlaylistParserFactory {
        // It may name a picture that isn't there just now.
        val isAway = firstPicture != FirstPicture.AS_IT_COMES
        val read = LettingGo(firstParts.over(IndependentSegments())) { hasLetGo = true }
        val said = PictureUnsaid(read, always = isAway)
        val all = Told(SameWindow(hidden?.over(said) ?: said), texts = { textLists = it }) {
            listReadAtMs = SystemClock.elapsedRealtime()
            network.timeline(it)
        }
        if (isForPreviews) return SmallestPicture(all)
        return if (liveTargetOffsetMs == null) all else HeldBack(all, liveTargetOffsetMs * 1_000)
    }

    /** What reads the segments of a DASH stream. */
    private fun chunks(): ChunkExtractor.Factory = BundledChunkExtractor.Factory().let { pictures?.over(it) ?: it }

    /** What reads the segments of an HLS stream. Ours is the last to hand on, so it sees Media3's queue. */
    private fun segments(media3: LostHlsPictures, facts: SourceFacts): HlsExtractorFactory {
        val read = hidden?.over(media3) ?: media3
        return HlsExtractors(
            pictures?.over(read) ?: read,
            // One of them that says it is enough: a picture that a sound of its own lies beside.
            onBegin = { if (facts.lacksClock != false) facts.lacksClock = it },
            ::fromWholePicture,
        )
    }

    private fun ofHls(role: Role) = firstParts.over(role, part(role))

    /** A part of a playlist or a manifest, or these themselves. */
    private fun part(role: Role): DataSource.Factory = when (role) {
        Role.MEDIA -> patient(network.source(role), isFile = false)
        Role.PLAYLIST -> inTurn(sniffer.over(network.source(role)))
        Role.KEY -> inTurn { KeySource(network.source(role).createDataSource()) }
        else -> inTurn(network.source(role))
    }

    private fun inTurn(sources: DataSource.Factory): DataSource.Factory {
        val outage = outage ?: return sources
        return DataSource.Factory { InTurn(sources.createDataSource(), outage) }
    }

    private fun orNothing(sources: DataSource.Factory) = if (transport != Transport.WEB) sources else DataSource.Factory {
        EndOrNothing(sources.createDataSource(), fragmentIndex)
    }

    private fun file(end: SourceEnd): DataSource.Factory {
        if (transport == Transport.UDP) return patient(network.udp(), isFile = true)
        val outage = outage ?: return patient(sniffer.over(network.file({ READS_THROUGH })), isFile = true)
        val file = network.file(outage::readsThroughBytes, isStored = film != null, { mayAskTwice(outage) }, end)
        val server = patient(sniffer.over(file), isFile = true, end::goesOnByItself) { end.facts.isEndUnsure }
        val film = film ?: return server
        val way = way(server, outage, source, network, end)
        outage.hasFilm = film::hasMore
        return DataSource.Factory { StoreSource(film, way) }
    }

    /** A channel's server may count its viewers, and one that has turned us away gets one request at a time. */
    private fun mayAskTwice(outage: Outage) = !outage.isTurnedAway && !isLive && source.isLiveHint != true

    private fun way(sources: DataSource.Factory, outage: Outage, source: SkySource, network: SourceNetwork, end: SourceEnd) =
        Way(
            sources,
            outage,
            hangUp = network.filmCalls::cancel,
            sendsWhole = { end.facts.sendsWhole },
            onRest = { network.line?.loads(!it) },
            interceptor = source.interceptorHandle,
            forgets = network::forget,
        )

    /**
     * How the film that is open is got from another link, the [source], over the [network] there. A server that only sends
     * files from their start is none for that: the film goes on in the middle.
     */
    fun newWay(source: SkySource, network: SourceNetwork, outage: Outage): NewWay {
        val end = endWith(SourceFacts())
        lateinit var new: NewWay
        val mayReadThrough = { if (new.isTaken) outage.readsThroughBytes else 0 }
        val file = network.file(mayReadThrough, isStored = true, { new.isTaken && mayAskTwice(outage) }, end)
        val sources = patient(file, isFile = true)
        val way = way(sources, outage, source, network, end)
        return NewWay(way, way.source() as PatientSource).also { new = it }
    }

    /** All that is made from now on is for the film from another link. */
    fun goOnFrom(source: SkySource, network: SourceNetwork) {
        network.film = film
        network.readAs(kind)
        network.timeline(isLive = false)
        this.source = source
        this.network = network
    }

    private fun patient(
        sources: DataSource.Factory,
        isFile: Boolean,
        goesOnHere: () -> Boolean = { false },
        isEndUnsure: () -> Boolean = { false },
    ): DataSource.Factory {
        val outage = outage ?: return DataSource.Factory { NoPages(sources.createDataSource(), isFile) }
        return DataSource.Factory {
            PatientSource(sources.createDataSource(), outage, isFile, goesOnHere, isEndUnsure) { network.lastEnds.agoMs(it) }
        }
    }

    private fun endWith(facts: SourceFacts) =
        SourceEnd(source.isLiveHint, facts, { sniffer.isFilm }, ::isLive, capBytes = { capBytes() })

    /** Media3 makes one with each `prepare()`, and reads the file from its start again. */
    private fun extractors(end: SourceEnd, hidesLength: Boolean) = ProgressiveMediaExtractor.Factory {
        val facts = begins(end)
        fragmentIndex.begins()
        val own = if (transport == Transport.UDP) TransportStreams else SkyExtractors(readIndex, fragmentIndex)
        val media3 = AwayPictures(BundledExtractorsAdapter(pictures?.over(own) ?: own), network::mayBeLive)
        WatchedExtractor(media3, facts, hidesLength) { film?.lengthMs = it }
    }

    /** So many [bytes] of a film lie on the way to a place in it. What is on the device already costs nobody a wait. */
    private fun readsThrough(bytes: Long) {
        if (!isWebAddress(source.uri.toString())) return
        val toCome = bytes - bytesAhead()
        if (outage != null) outage.readsThrough(toCome) else if (toCome > READS_THROUGH) throw WholeFileInstead()
    }

    /** How much of the film its store has from where a load has just begun. */
    private fun bytesAhead(): Long {
        val film = film?.takeIf { it.lengthMs > 0 } ?: return 0
        return (film.aheadMs.toDouble() / film.lengthMs * (end.facts.sizeBytes ?: 0)).toLong()
    }

    /** What reads the source begins at its start. Nothing is known yet but what the host has said of itself. */
    private fun begins(end: SourceEnd): SourceFacts {
        outage?.builtAnew()
        return end.facts.anew().also { end.facts = it }
    }

    /** What a media server has. Media3 doesn't ask the [rules] about it: each error stops the player. */
    private fun session(end: SourceEnd): MediaSource {
        val owner = object : RtspOwner {
            override fun begins() = begins(end)

            override fun received(bytes: Long) {
                outage?.received(address = "", bytes)
            }

            override fun refusesTcp() {
                isRtspOverUdp = true
            }
        }
        return RtspSource(RtspPlace(source.uri), source.headers.userAgent, isRtspOverUdp, network::addresses, owner)
    }
}

/**
 * A channel that is to play [offsetMs] behind its end, or, where that is null, as its playlist says ([HeldBack]).
 * It plays a little faster or slower to get there, as CloudStream has it (`CS3IPlayer.kt:1103-1108`). Without the two
 * speeds Media3 leaves most HLS streams where they are (`HlsMediaSource.java`, `updateLiveConfiguration`).
 */
private fun heldAt(offsetMs: Long?) = MediaItem.LiveConfiguration.Builder()
    .setTargetOffsetMs(offsetMs ?: C.TIME_UNSET)
    .setMinPlaybackSpeed(0.97f)
    .setMaxPlaybackSpeed(1.03f)
    .build()
