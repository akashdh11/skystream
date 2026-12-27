/// Drift database, repositories, preferences, secure storage,
/// TMDB/tracker/subtitle/skip API clients, the importer from v2 storage.
library;

// The generated row classes, companions and table classes stay private to the
// package: only the database itself is exported. So do the stores' row
// builders, which the stores and the v2 importer share.
export 'src/backup/backup_file.dart'
    show
        BackupFault,
        BackupFile,
        BackupFileException,
        kBackupMostBytes,
        writeBackupFile;
export 'src/db/app_database.dart' show AppDatabase, kDatabaseFileName;
export 'src/db/user_data.dart';
export 'src/db/value_free_errors.dart'
    show DataStoreException, isDataStoreFull, isNoRoom, isNoRoomIn;
export 'src/extensions/extension_ids.dart';
export 'src/extensions/removed_address.dart';
export 'src/import/import_models.dart';
export 'src/import/legacy_extension_state.dart';
export 'src/import/v2_begun.dart' show V2Begun;
export 'src/import/v2_box_reader.dart';
export 'src/import/v2_download_arrivals.dart' show v2ArrivalsAmong;
export 'src/import/v2_download_files.dart'
    show
        V2Disk,
        V2DownloadFiles,
        V2DownloadFolders,
        V2File,
        V2Look,
        V2Resume,
        V2Task,
        V2TaskEntry,
        V2TaskRecord,
        V2TaskStatus,
        isV2Part;
export 'src/import/v2_download_left.dart' show V2Left, v2LeftOf;
export 'src/import/v2_importer.dart' show V2Importer;
export 'src/import/v2_places.dart' show V2Places, v2PlacesOf;
// AniList's client and names. Its query texts, their variables and the reads
// of its answers stay inside the package (plan 3A, Ruling 3A-5).
export 'src/metadata/anilist/anilist_client.dart'
    show AniListClient, kAniListMinGap;
export 'src/metadata/anilist/anilist_failure.dart'
    show
        AniListFailure,
        AniListNotFound,
        AniListOffline,
        AniListRateLimited,
        AniListRefused,
        AniListUnreadable;
export 'src/metadata/anilist/anilist_models.dart'
    show
        AniListCharacter,
        AniListDetails,
        AniListEndpoints,
        AniListFilters,
        AniListMedia,
        AniListPage,
        AniListSection,
        AniListStreamingEpisode,
        AniListTitleLanguage,
        AniZipEpisode,
        AniZipMapping,
        aniListEpisodeOf,
        kAniListPageSize,
        numberOfEpisodes;
export 'src/metadata/anilist/anilist_seasons.dart'
    show AniListSeason, aniListSeasonBefore, aniListSeasonOf;
export 'src/metadata/anilist/plain_text.dart' show plainTextOf;
export 'src/metadata/fillers/filler_client.dart'
    show FillerClient, FillerEndpoints;
export 'src/metadata/fillers/filler_list.dart' show EpisodeKind, FillerList;
// The metadata clients' shared names. The failure classification, the log
// line and the weight rule stay inside the package (plan 3A, Ruling 3A-5).
export 'src/metadata/bounded_memo.dart' show BoundedMemo;
export 'src/metadata/metadata_support.dart'
    show MetadataCancelled, MetadataLog, skipClearanceExtra;
export 'src/metadata/request_gate.dart' show RequestGate, RequestGateHeld;
// TMDB's client. Its requests (TmdbRequest, tmdbListRequest) and the page
// limit (kTmdbMaxPage) stay inside the package (Ruling 3A-5).
export 'src/metadata/tmdb/tmdb_client.dart' show TmdbClient, tmdbCacheKey;
export 'src/metadata/tmdb/tmdb_failure.dart'
    show
        TmdbBlocked,
        TmdbFailure,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable;
export 'src/metadata/tmdb/tmdb_lists.dart'
    show TmdbFilters, TmdbList, tmdbMinVoteCount;
// The languages a request asks a title's images and videos in
// (tmdbImageLanguages, tmdbVideoLanguages) stay inside the package.
export 'src/metadata/tmdb/tmdb_logo.dart' show bestTmdbLogo;
export 'src/metadata/tmdb/tmdb_models.dart'
    show
        TmdbCacheTimes,
        TmdbCastMember,
        TmdbCompany,
        TmdbEndpoints,
        TmdbEpisode,
        TmdbGenreItem,
        TmdbListItem,
        TmdbPage,
        TmdbRef,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage,
        TmdbVideo;
export 'src/metadata/tmdb/tmdb_related.dart' show TmdbRelated, TmdbRelatedTitle;
export 'src/models/bookmark.dart';
export 'src/models/download_file.dart'
    show
        DownloadFile,
        DownloadLink,
        DownloadRoot,
        DownloadSideFile,
        inDocumentsOfToday;
export 'src/models/download_models.dart'
    show DownloadEpisode, DownloadKey, DownloadRecord, DownloadTitle;
export 'src/models/download_row.dart'
    show
        DownloadNamesake,
        DownloadRemoval,
        DownloadRow,
        DownloadRowIndex,
        V2Arrival,
        V2Finished,
        V2Waiting,
        downloadRowFor;
export 'src/models/for_you.dart' show ForYouList, ForYouTitle;
export 'src/models/history_models.dart';
export 'src/models/home_snapshot.dart';
export 'src/models/title_collection.dart';
export 'src/package_info.dart';
export 'src/portable/change_log.dart' show ChangeClock, ChangeLog;
export 'src/portable/drift_portable_records.dart' show DriftPortableRecords;
export 'src/portable/plain_addon_address.dart'
    show bodyFor, isPlainAddonAddress;
export 'src/portable/portable_fields.dart' show PortableFields;
export 'src/portable/portable_record.dart'
    show PortableId, PortableKind, PortableRecord, PortableScope;
export 'src/portable/portable_records.dart'
    show MergeOutcome, PortablePage, PortableRecords;
export 'src/prefs/pref_key.dart';
export 'src/prefs/pref_keys.dart';
export 'src/prefs/preferences.dart';
export 'src/prefs/profile_preferences.dart' show ProfilePreferences;
export 'src/prefs/setting_homes.dart'
    show SettingHome, SettingTravel, settingHomeOf, settingHomes;
export 'src/prefs/settings_file_store.dart';
export 'src/profiles/drift_profile_store.dart' show DriftProfileStore;
export 'src/profiles/every_history.dart' show EveryHistory;
export 'src/profiles/pin_lock.dart'
    show PinHash, PinLock, PinRecord, isPin, kPinLength;
export 'src/profiles/profile.dart' show Profile;
export 'src/profiles/profile_data.dart'
    show ProfileData, ProfileFiles, eraseProfile;
export 'src/profiles/profile_names.dart' show ProfileNames;
export 'src/profiles/profile_store.dart'
    show
        PinAnswer,
        PinNeeded,
        PinRight,
        PinWait,
        PinWrong,
        ProfileStore,
        ProfilesFull;
export 'src/profiles/profiles_to_erase.dart' show ProfilesToErase;
export 'src/secure/app_secrets.dart';
export 'src/secure/copies_file.dart';
export 'src/secure/key_ring_store.dart';
export 'src/secure/one_file_secure_store.dart';
export 'src/secure/secret_copies.dart';
export 'src/secure/secure_store.dart';
export 'src/stores/bookmark_store.dart' show BookmarkStore, ListedBookmark;
export 'src/stores/collection_store.dart' show CollectionStore;
export 'src/stores/download_record_store.dart'
    show DownloadRecordStore, ReaddressedDownloads, RunInWorker;
export 'src/stores/drift_http_cache_store.dart';
export 'src/stores/episode_watch_store.dart'
    show
        EpisodeMark,
        EpisodeWatchStore,
        MarksChange,
        episodeMarkKey,
        episodeMarkKeyByPlace;
export 'src/stores/extension_catalog_store.dart'
    show
        ExtensionCatalogApplied,
        ExtensionCatalogStore,
        ExtensionCatalogWrite,
        ExtensionFailureWrite,
        ExtensionPluginInstall,
        ExtensionPluginRemoval,
        ExtensionRepositoryCheck,
        ExtensionSourceMove;
export 'src/stores/extension_data_store.dart'
    show ExtensionDataStore, SettledSettings;
export 'src/stores/extension_failure_store.dart' show ExtensionFailureStore;
export 'src/stores/extension_plugin_store.dart' show ExtensionPluginStore;
export 'src/stores/extension_records.dart';
export 'src/stores/extension_repository_store.dart'
    show ExtensionRepositoryStore;
export 'src/stores/for_you_store.dart'
    show ForYouStore, kForYouKept, kForYouRow;
export 'src/stores/history_store.dart'
    show
        FinishedPlace,
        HistoryChange,
        HistoryStore,
        ReaddressedHistory,
        WatchedAddresses,
        WatchedTitle;
// The body's encoder (encodeHomeSnapshotBody) stays inside the package: its
// tests' alone (plan 3D, Ruling 3D-5).
export 'src/stores/home_snapshot_store.dart'
    show
        HomeSnapshotStore,
        kHomeSnapshotMax,
        kHomeSnapshotMaxBytes,
        kHomeSnapshotVersion;
export 'src/stores/listed_titles_store.dart'
    show
        ListedTitlesStore,
        kListedTitlesKept,
        kListedTitlesMax,
        kListedTitlesRow,
        listedMarkOf;
// Whose a Nuvio scraper's settings are, the statements of it, stays inside the
// package.
export 'src/stores/nuvio_settings_store.dart' show NuvioSettingsStore;
export 'src/stores/nuvio_shares.dart' show NuvioSettings, NuvioSettingsRow;
export 'src/stores/search_history_store.dart' show SearchHistoryStore;
export 'src/stores/tracker_sync_store.dart' show TrackerSyncStore;
// The trackers' clients and their names (plans 3H and 6E, §3). How they send, and
// the reading of an answer, stay inside the package.
export 'src/tracking/anilist_account_client.dart' show AniListAccountClient;
export 'src/tracking/anime_list_entry.dart'
    show AnimeListEntry, ListChange, ListState, listNumberOf;
export 'src/tracking/mal_client.dart' show MalClient;
export 'src/tracking/mal_models.dart' show MalEndpoints, MalSignIn;
export 'src/tracking/simkl_client.dart' show SimklClient;
export 'src/tracking/simkl_models.dart'
    show SimklAccess, SimklEndpoints, SimklIds, SimklNumbers;
export 'src/tracking/tmdb_account_client.dart'
    show TmdbAccountClient, TmdbTitleState;
export 'src/tracking/tracker_failure.dart'
    show
        TrackerAlreadyThere,
        TrackerBlocked,
        TrackerEnded,
        TrackerFailure,
        TrackerNotFound,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TrackerUnreadable,
        TrackerWrongApp;
export 'src/tracking/tracker_models.dart'
    show
        DeviceCode,
        DeviceCodeAnswer,
        DeviceCodeDeclined,
        DeviceCodeExpired,
        DeviceCodeGranted,
        DeviceCodeReadOnly,
        DeviceCodeWaiting,
        TrackerTitle,
        TrackerTokens;
export 'src/tracking/trakt_client.dart' show TraktClient;
export 'src/tracking/trakt_models.dart'
    show
        TraktEndpoints,
        TraktPlay,
        TraktPlaybackItem,
        TraktPlaybackKind,
        kTraktPlaybackMaxEntries,
        kTraktTitleMaxUnits;
