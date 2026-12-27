package dev.akash.skyplayer.net

/** A source as the tests need it. */
internal fun sourceOf(
    uri: String,
    kind: StreamKind = StreamKind.FILE,
    headers: Map<String, String> = emptyMap(),
    licenceHeaders: Map<String, String> = emptyMap(),
    isLocal: Boolean = false,
    handle: String? = null,
    isLiveHint: Boolean? = null,
    drm: DrmKind = DrmKind.NONE,
    licenceUri: String? = null,
    clearKeys: Map<String, String> = emptyMap(),
) = SkySource(
    uri = uri,
    kind = kind,
    isLocal = isLocal,
    headers = sourceHeaders(uri, headers),
    licenceHeaders = licenceHeaders(headers, licenceHeaders),
    licenceUri = licenceUri,
    drm = drm,
    clearKeys = clearKeys,
    subtitles = emptyList(),
    interceptorHandle = handle,
    isLiveHint = isLiveHint,
)
