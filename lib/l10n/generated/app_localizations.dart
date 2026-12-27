import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_as.dart';
import 'app_localizations_az.dart';
import 'app_localizations_be.dart';
import 'app_localizations_bg.dart';
import 'app_localizations_bn.dart';
import 'app_localizations_cs.dart';
import 'app_localizations_de.dart';
import 'app_localizations_el.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_gu.dart';
import 'app_localizations_he.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_hr.dart';
import 'app_localizations_hu.dart';
import 'app_localizations_id.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_kn.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_lv.dart';
import 'app_localizations_mk.dart';
import 'app_localizations_ml.dart';
import 'app_localizations_mr.dart';
import 'app_localizations_nl.dart';
import 'app_localizations_pa.dart';
import 'app_localizations_pl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_ro.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_sv.dart';
import 'app_localizations_ta.dart';
import 'app_localizations_te.dart';
import 'app_localizations_tr.dart';
import 'app_localizations_uk.dart';
import 'app_localizations_ur.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('ar', 'apc'),
    Locale('as'),
    Locale('az'),
    Locale('be'),
    Locale('bg'),
    Locale('bn'),
    Locale('cs'),
    Locale('de'),
    Locale('el'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('gu'),
    Locale('he'),
    Locale('hi'),
    Locale('hr'),
    Locale('hu'),
    Locale('id'),
    Locale('it'),
    Locale('ja'),
    Locale('kn'),
    Locale('ko'),
    Locale('lv'),
    Locale('mk'),
    Locale('ml'),
    Locale('mr'),
    Locale('nl'),
    Locale('pa'),
    Locale('pl'),
    Locale('pt'),
    Locale('pt', 'BR'),
    Locale('ro'),
    Locale('ru'),
    Locale('sv'),
    Locale('ta'),
    Locale('te'),
    Locale('tr'),
    Locale('uk'),
    Locale('ur'),
    Locale('vi'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SkyStream'**
  String get appTitle;

  /// No description provided for @languageName.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageName;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @explore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get explore;

  /// Explore: the button of the page when the app has no TMDB key or TMDB refused it. It shows anime from AniList instead.
  ///
  /// In en, this message translates to:
  /// **'Explore anime'**
  String get exploreAnime;

  /// No description provided for @library.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @extensions.
  ///
  /// In en, this message translates to:
  /// **'Extensions'**
  String get extensions;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @factoryReset.
  ///
  /// In en, this message translates to:
  /// **'Full reset'**
  String get factoryReset;

  /// No description provided for @startupError.
  ///
  /// In en, this message translates to:
  /// **'Startup error'**
  String get startupError;

  /// No description provided for @general.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get general;

  /// No description provided for @recordWatchHistory.
  ///
  /// In en, this message translates to:
  /// **'Record watch history'**
  String get recordWatchHistory;

  /// Title of the Settings > General switch that chooses between full screen and windowed. Desktop only: a phone, a tablet and an Android TV never see this row.
  ///
  /// In en, this message translates to:
  /// **'Full screen mode'**
  String get fullScreenMode;

  /// No description provided for @defaultHomeScreen.
  ///
  /// In en, this message translates to:
  /// **'Default home screen'**
  String get defaultHomeScreen;

  /// No description provided for @player.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get player;

  /// No description provided for @defaultPlayer.
  ///
  /// In en, this message translates to:
  /// **'Default player'**
  String get defaultPlayer;

  /// No description provided for @leftGesture.
  ///
  /// In en, this message translates to:
  /// **'Left gesture'**
  String get leftGesture;

  /// No description provided for @rightGesture.
  ///
  /// In en, this message translates to:
  /// **'Right gesture'**
  String get rightGesture;

  /// No description provided for @doubleTapToSeek.
  ///
  /// In en, this message translates to:
  /// **'Double tap to seek'**
  String get doubleTapToSeek;

  /// No description provided for @swipeToSeek.
  ///
  /// In en, this message translates to:
  /// **'Swipe to seek'**
  String get swipeToSeek;

  /// No description provided for @seekDuration.
  ///
  /// In en, this message translates to:
  /// **'Seek duration'**
  String get seekDuration;

  /// No description provided for @defaultResizeMode.
  ///
  /// In en, this message translates to:
  /// **'Default resize mode'**
  String get defaultResizeMode;

  /// No description provided for @hardwareDecoding.
  ///
  /// In en, this message translates to:
  /// **'Hardware decoding'**
  String get hardwareDecoding;

  /// No description provided for @network.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get network;

  /// No description provided for @dnsOverHttps.
  ///
  /// In en, this message translates to:
  /// **'DNS over HTTPS'**
  String get dnsOverHttps;

  /// No description provided for @dohProvider.
  ///
  /// In en, this message translates to:
  /// **'DoH provider'**
  String get dohProvider;

  /// No description provided for @githubProxy.
  ///
  /// In en, this message translates to:
  /// **'GitHub proxy'**
  String get githubProxy;

  /// No description provided for @githubProxySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Route extension downloads through jsDelivr to bypass ISP blocks.'**
  String get githubProxySubtitle;

  /// No description provided for @manageExtensions.
  ///
  /// In en, this message translates to:
  /// **'Manage extensions'**
  String get manageExtensions;

  /// No description provided for @resetDataKeepExtensions.
  ///
  /// In en, this message translates to:
  /// **'Reset data (keep extensions)'**
  String get resetDataKeepExtensions;

  /// No description provided for @developer.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get developer;

  /// No description provided for @developerOptions.
  ///
  /// In en, this message translates to:
  /// **'Developer options'**
  String get developerOptions;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @openSourceLicences.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get openSourceLicences;

  /// No description provided for @openSourceLicencesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SkyStream is free software under the GNU GPL v3'**
  String get openSourceLicencesSubtitle;

  /// The GPL notice on the licence page: copyright, the licence, no warranty, where the source is.
  ///
  /// In en, this message translates to:
  /// **'Copyright © 2025–2026 SkyStream contributors.\nSkyStream is free software: you can redistribute it and modify it under the terms of the GNU General Public License, version 3. It comes with ABSOLUTELY NO WARRANTY. Its source code is at github.com/akashdh11/skystream.'**
  String get appLegalese;

  /// No description provided for @enabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get enabled;

  /// No description provided for @disabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get disabled;

  /// No description provided for @discord.
  ///
  /// In en, this message translates to:
  /// **'Discord'**
  String get discord;

  /// No description provided for @discordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Join our server'**
  String get discordSubtitle;

  /// No description provided for @telegram.
  ///
  /// In en, this message translates to:
  /// **'Telegram'**
  String get telegram;

  /// No description provided for @telegramSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Join our channel'**
  String get telegramSubtitle;

  /// No description provided for @developedBy.
  ///
  /// In en, this message translates to:
  /// **'Developed by {name}'**
  String developedBy(String name);

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @viewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get viewDetails;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearAll;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @confirmDownload.
  ///
  /// In en, this message translates to:
  /// **'Confirm download'**
  String get confirmDownload;

  /// No description provided for @downloadNow.
  ///
  /// In en, this message translates to:
  /// **'Download now'**
  String get downloadNow;

  /// No description provided for @downloadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Download unavailable'**
  String get downloadUnavailable;

  /// No description provided for @selectAnotherSource.
  ///
  /// In en, this message translates to:
  /// **'Select another source'**
  String get selectAnotherSource;

  /// No description provided for @watchHistoryCleared.
  ///
  /// In en, this message translates to:
  /// **'Watch history cleared'**
  String get watchHistoryCleared;

  /// No description provided for @downloadingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Downloading update…'**
  String get downloadingUpdate;

  /// No description provided for @updateAvailableTag.
  ///
  /// In en, this message translates to:
  /// **'Update available: {tag}'**
  String updateAvailableTag(String tag);

  /// No description provided for @selectProviderToStart.
  ///
  /// In en, this message translates to:
  /// **'Select a provider to start watching'**
  String get selectProviderToStart;

  /// No description provided for @continueWatching.
  ///
  /// In en, this message translates to:
  /// **'Continue watching'**
  String get continueWatching;

  /// No description provided for @noInternetConnection.
  ///
  /// In en, this message translates to:
  /// **'No internet connection'**
  String get noInternetConnection;

  /// No description provided for @goToDownloads.
  ///
  /// In en, this message translates to:
  /// **'Go to Downloads'**
  String get goToDownloads;

  /// No description provided for @selectProvider.
  ///
  /// In en, this message translates to:
  /// **'Select provider'**
  String get selectProvider;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search movies, series…'**
  String get searchHint;

  /// Header above the list of the user's previously submitted search queries.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get recentSearches;

  /// Tooltip and screen-reader label for the button that deletes one recent search.
  ///
  /// In en, this message translates to:
  /// **'Remove {query} from search history'**
  String removeFromSearchHistory(String query);

  /// No description provided for @noResultsFound.
  ///
  /// In en, this message translates to:
  /// **'No results found.'**
  String get noResultsFound;

  /// No description provided for @popularMovies.
  ///
  /// In en, this message translates to:
  /// **'Popular movies'**
  String get popularMovies;

  /// No description provided for @popularTVShows.
  ///
  /// In en, this message translates to:
  /// **'Popular TV shows'**
  String get popularTVShows;

  /// No description provided for @newMovies.
  ///
  /// In en, this message translates to:
  /// **'New movies'**
  String get newMovies;

  /// No description provided for @newTVShows.
  ///
  /// In en, this message translates to:
  /// **'New TV shows'**
  String get newTVShows;

  /// No description provided for @featuredMovies.
  ///
  /// In en, this message translates to:
  /// **'Featured movies'**
  String get featuredMovies;

  /// No description provided for @featuredTVShows.
  ///
  /// In en, this message translates to:
  /// **'Featured TV shows'**
  String get featuredTVShows;

  /// No description provided for @downloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloads;

  /// No description provided for @bookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarks;

  /// No description provided for @noDownloadsYet.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet'**
  String get noDownloadsYet;

  /// No description provided for @deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAll;

  /// No description provided for @completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// No description provided for @statusFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get statusFinished;

  /// No description provided for @statusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get statusFailed;

  /// No description provided for @statusCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get statusCanceled;

  /// No description provided for @statusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get statusPaused;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @hindi.
  ///
  /// In en, this message translates to:
  /// **'Hindi (हिंदी)'**
  String get hindi;

  /// No description provided for @kannada.
  ///
  /// In en, this message translates to:
  /// **'Kannada (ಕನ್ನಡ)'**
  String get kannada;

  /// No description provided for @unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get unknown;

  /// No description provided for @on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get on;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @resetDataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Clear settings, bookmarks, and history, keep extensions'**
  String get resetDataSubtitle;

  /// No description provided for @factoryResetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all data, settings, and extensions'**
  String get factoryResetSubtitle;

  /// No description provided for @developerOptionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Debug tools & local play'**
  String get developerOptionsSubtitle;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @sec.
  ///
  /// In en, this message translates to:
  /// **'sec'**
  String get sec;

  /// No description provided for @min.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get min;

  /// Tooltip on the player's rewind button, which Tooltip also publishes as the button's screen-reader label - so it names the action rather than showing a signed amount. {count} is the viewer's configured seek step: the picker offers 5, 10, 15, 20, 30, 60 and 120, so nothing here may hardcode ten. Counted in seconds at every step, including 60 and 120, because seconds are what the seek toast, the seek burst and the D-pad chain already count in; the settings row is the only place that says "2 min". Keep it to two or three words plus the number - it sits under a 48 dp glyph in a crowded transport row.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Rewind {count} second} other{Rewind {count} seconds}}'**
  String playerRewindSeconds(int count);

  /// Tooltip on the player's fast-forward button, and its screen-reader label. The mirror of playerRewindSeconds in every respect: same {count}, same unit, same length budget.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Forward {count} second} other{Forward {count} seconds}}'**
  String playerForwardSeconds(int count);

  /// No description provided for @builtInPlayer.
  ///
  /// In en, this message translates to:
  /// **'Built-in player'**
  String get builtInPlayer;

  /// No description provided for @customNotSet.
  ///
  /// In en, this message translates to:
  /// **'Custom (not set)'**
  String get customNotSet;

  /// No description provided for @left.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get left;

  /// No description provided for @right.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get right;

  /// No description provided for @size.
  ///
  /// In en, this message translates to:
  /// **'Size: {size}'**
  String size(int size);

  /// No description provided for @background.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get background;

  /// No description provided for @customDohUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom DoH URL'**
  String get customDohUrlLabel;

  /// No description provided for @enterCustomDohUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter your own DoH URL'**
  String get enterCustomDohUrl;

  /// No description provided for @resetDataDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset data?'**
  String get resetDataDialogTitle;

  /// No description provided for @resetDataDialogContent.
  ///
  /// In en, this message translates to:
  /// **'This will clear settings, bookmarks, and history. Your installed extensions will not be deleted.'**
  String get resetDataDialogContent;

  /// No description provided for @factoryResetDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Full reset?'**
  String get factoryResetDialogTitle;

  /// No description provided for @factoryResetDialogContent.
  ///
  /// In en, this message translates to:
  /// **'This will delete everything: bookmarks, history, settings, and all extensions. This cannot be undone.'**
  String get factoryResetDialogContent;

  /// No description provided for @synopsis.
  ///
  /// In en, this message translates to:
  /// **'Synopsis'**
  String get synopsis;

  /// No description provided for @noDescription.
  ///
  /// In en, this message translates to:
  /// **'No description available.'**
  String get noDescription;

  /// No description provided for @videoAlreadyDownloadedPrompt.
  ///
  /// In en, this message translates to:
  /// **'This video is already downloaded. What would you like to do?'**
  String get videoAlreadyDownloadedPrompt;

  /// No description provided for @playNow.
  ///
  /// In en, this message translates to:
  /// **'Play now'**
  String get playNow;

  /// No description provided for @upNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get upNext;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @downloadPaused.
  ///
  /// In en, this message translates to:
  /// **'Download paused'**
  String get downloadPaused;

  /// No description provided for @downloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get downloading;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @remaining.
  ///
  /// In en, this message translates to:
  /// **'Remaining'**
  String get remaining;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @subtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get subtitles;

  /// No description provided for @options.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get options;

  /// No description provided for @noSubtitlesFound.
  ///
  /// In en, this message translates to:
  /// **'No subtitle tracks found'**
  String get noSubtitlesFound;

  /// No description provided for @playbackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeed;

  /// No description provided for @resetDelay.
  ///
  /// In en, this message translates to:
  /// **'Reset delay'**
  String get resetDelay;

  /// No description provided for @resetToDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get resetToDefault;

  /// No description provided for @fontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get fontSize;

  /// No description provided for @textColor.
  ///
  /// In en, this message translates to:
  /// **'Text color'**
  String get textColor;

  /// No description provided for @backgroundColor.
  ///
  /// In en, this message translates to:
  /// **'Background color'**
  String get backgroundColor;

  /// No description provided for @searchSubtitleNameHint.
  ///
  /// In en, this message translates to:
  /// **'Search subtitle name…'**
  String get searchSubtitleNameHint;

  /// No description provided for @removeRepoConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {repoName}?'**
  String removeRepoConfirm(String repoName);

  /// No description provided for @addRepository.
  ///
  /// In en, this message translates to:
  /// **'Add repository'**
  String get addRepository;

  /// No description provided for @installed.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get installed;

  /// No description provided for @repositories.
  ///
  /// In en, this message translates to:
  /// **'Repositories'**
  String get repositories;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// Title of the dialog that confirms installing a repository's copy of a plugin the user installed from another repository.
  ///
  /// In en, this message translates to:
  /// **'Install {pluginName} from this repository?'**
  String installFromThisRepositoryTitle(String pluginName);

  /// Body of the same dialog. {source} is the web address of the repository the installed copy came from, {version} the version this repository lists, {repoName} this repository's name.
  ///
  /// In en, this message translates to:
  /// **'The copy you have came from {source}. This installs version {version} from {repoName} in its place, and from then on its updates come from {repoName} only.'**
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  );

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get error;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @movies.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get movies;

  /// No description provided for @series.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get series;

  /// No description provided for @anime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get anime;

  /// Live channels, the one name for them. Search: the first pill beside the field, and a row of its menu, while a search asks for live channels and not for films and shows. Home: a kind in the provider picker's row of kinds. Keep it short.
  ///
  /// In en, this message translates to:
  /// **'Live TV'**
  String get liveStreams;

  /// No description provided for @debug.
  ///
  /// In en, this message translates to:
  /// **'DEBUG'**
  String get debug;

  /// No description provided for @startOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get startOver;

  /// No description provided for @goBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get goBack;

  /// Button on the app-wide error screen that tears the widget tree down and rebuilds it. Recovery action, not a device reboot and not a retry of one request; sits next to goBack.
  ///
  /// In en, this message translates to:
  /// **'Restart app'**
  String get restartApp;

  /// No description provided for @resolving.
  ///
  /// In en, this message translates to:
  /// **'Resolving…'**
  String get resolving;

  /// No description provided for @downloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get downloaded;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @streamUrl.
  ///
  /// In en, this message translates to:
  /// **'Stream URL'**
  String get streamUrl;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pausedAt.
  ///
  /// In en, this message translates to:
  /// **'Paused at {time}'**
  String pausedAt(String time);

  /// No description provided for @confirmClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove all items from your watch history?'**
  String get confirmClearHistory;

  /// No description provided for @seasonWithNumber.
  ///
  /// In en, this message translates to:
  /// **'Season {number}'**
  String seasonWithNumber(Object number);

  /// No description provided for @starting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get starting;

  /// No description provided for @percentWatched.
  ///
  /// In en, this message translates to:
  /// **'{percent}% watched'**
  String percentWatched(int percent);

  /// No description provided for @sub.
  ///
  /// In en, this message translates to:
  /// **'Sub'**
  String get sub;

  /// No description provided for @dub.
  ///
  /// In en, this message translates to:
  /// **'Dub'**
  String get dub;

  /// No description provided for @playEpisode.
  ///
  /// In en, this message translates to:
  /// **'{label} S{season} E{episode}'**
  String playEpisode(String label, Object season, Object episode);

  /// No description provided for @playEpisodeOnly.
  ///
  /// In en, this message translates to:
  /// **'{label} E{episode}'**
  String playEpisodeOnly(String label, int episode);

  /// No description provided for @debugTools.
  ///
  /// In en, this message translates to:
  /// **'Debug tools'**
  String get debugTools;

  /// No description provided for @playLocalVideo.
  ///
  /// In en, this message translates to:
  /// **'Play local video file'**
  String get playLocalVideo;

  /// No description provided for @playLocalVideoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Play any video from device'**
  String get playLocalVideoSubtitle;

  /// No description provided for @streamUrlSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Play from network URL'**
  String get streamUrlSubtitle;

  /// No description provided for @streamTorrent.
  ///
  /// In en, this message translates to:
  /// **'Stream torrent'**
  String get streamTorrent;

  /// No description provided for @streamTorrentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Select a local torrent file to play'**
  String get streamTorrentSubtitle;

  /// No description provided for @enterVideoUrlHint.
  ///
  /// In en, this message translates to:
  /// **'Enter video URL (http, magnet, etc.)'**
  String get enterVideoUrlHint;

  /// No description provided for @networkStream.
  ///
  /// In en, this message translates to:
  /// **'Network stream'**
  String get networkStream;

  /// No description provided for @removedFromHistory.
  ///
  /// In en, this message translates to:
  /// **'Removed {title} from history'**
  String removedFromHistory(String title);

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @removeFromHistory.
  ///
  /// In en, this message translates to:
  /// **'Remove from history'**
  String get removeFromHistory;

  /// No description provided for @live.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get live;

  /// No description provided for @volume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volume;

  /// Tooltip on the minus button of the player's speed and volume dialog.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get decrease;

  /// Tooltip on the plus button of the player's speed and volume dialog.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get increase;

  /// No description provided for @brightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get brightness;

  /// No description provided for @fit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get fit;

  /// No description provided for @zoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get zoom;

  /// No description provided for @stretch.
  ///
  /// In en, this message translates to:
  /// **'Stretch'**
  String get stretch;

  /// No description provided for @cloudflare.
  ///
  /// In en, this message translates to:
  /// **'Cloudflare'**
  String get cloudflare;

  /// No description provided for @google.
  ///
  /// In en, this message translates to:
  /// **'Google'**
  String get google;

  /// No description provided for @adguard.
  ///
  /// In en, this message translates to:
  /// **'AdGuard'**
  String get adguard;

  /// No description provided for @dnsWatch.
  ///
  /// In en, this message translates to:
  /// **'DNS.Watch'**
  String get dnsWatch;

  /// No description provided for @quad9.
  ///
  /// In en, this message translates to:
  /// **'Quad9'**
  String get quad9;

  /// No description provided for @dnsSb.
  ///
  /// In en, this message translates to:
  /// **'DNS.SB'**
  String get dnsSb;

  /// No description provided for @canadianShield.
  ///
  /// In en, this message translates to:
  /// **'Canadian Shield'**
  String get canadianShield;

  /// No description provided for @tmdb.
  ///
  /// In en, this message translates to:
  /// **'TMDB'**
  String get tmdb;

  /// No description provided for @selectSourceForPlayer.
  ///
  /// In en, this message translates to:
  /// **'Select source for {playerName}'**
  String selectSourceForPlayer(String playerName);

  /// No description provided for @goToExtensions.
  ///
  /// In en, this message translates to:
  /// **'Go to Extensions'**
  String get goToExtensions;

  /// No description provided for @availableSources.
  ///
  /// In en, this message translates to:
  /// **'Available sources'**
  String get availableSources;

  /// No description provided for @seasons.
  ///
  /// In en, this message translates to:
  /// **'Seasons'**
  String get seasons;

  /// No description provided for @episodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get episodes;

  /// No description provided for @selectSourceToPlay.
  ///
  /// In en, this message translates to:
  /// **'Pick a source in \'Available sources\' to play.'**
  String get selectSourceToPlay;

  /// How many episodes a title has, among its facts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} Episode} other{{count} Episodes}}'**
  String episodeCountOnly(int count);

  /// No description provided for @noEpisodesFound.
  ///
  /// In en, this message translates to:
  /// **'No episodes found'**
  String get noEpisodesFound;

  /// No description provided for @local.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get local;

  /// No description provided for @remote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get remote;

  /// No description provided for @torrent.
  ///
  /// In en, this message translates to:
  /// **'Torrent'**
  String get torrent;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @lock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lock;

  /// No description provided for @sources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get sources;

  /// No description provided for @tracks.
  ///
  /// In en, this message translates to:
  /// **'Tracks'**
  String get tracks;

  /// No description provided for @content.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get content;

  /// No description provided for @stats.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get stats;

  /// No description provided for @resize.
  ///
  /// In en, this message translates to:
  /// **'Resize'**
  String get resize;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// Tooltip on the player control that plays the episode before this one.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @pip.
  ///
  /// In en, this message translates to:
  /// **'PiP'**
  String get pip;

  /// No description provided for @rotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get rotate;

  /// No description provided for @windowed.
  ///
  /// In en, this message translates to:
  /// **'Windowed'**
  String get windowed;

  /// No description provided for @fullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get fullscreen;

  /// No description provided for @movieDetails.
  ///
  /// In en, this message translates to:
  /// **'Movie details'**
  String get movieDetails;

  /// No description provided for @showDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get showDetails;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Tagline'**
  String get tagline;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @releaseDate.
  ///
  /// In en, this message translates to:
  /// **'Release date'**
  String get releaseDate;

  /// No description provided for @firstAirDate.
  ///
  /// In en, this message translates to:
  /// **'First air date'**
  String get firstAirDate;

  /// No description provided for @originalLanguage.
  ///
  /// In en, this message translates to:
  /// **'Original language'**
  String get originalLanguage;

  /// No description provided for @originCountry.
  ///
  /// In en, this message translates to:
  /// **'Origin country'**
  String get originCountry;

  /// No description provided for @budgetLabel.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get budgetLabel;

  /// No description provided for @revenueLabel.
  ///
  /// In en, this message translates to:
  /// **'Revenue'**
  String get revenueLabel;

  /// No description provided for @paused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// No description provided for @watched.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get watched;

  /// No description provided for @watching.
  ///
  /// In en, this message translates to:
  /// **'Watching'**
  String get watching;

  /// No description provided for @lastWatched.
  ///
  /// In en, this message translates to:
  /// **'Last watched'**
  String get lastWatched;

  /// No description provided for @movie.
  ///
  /// In en, this message translates to:
  /// **'Movie'**
  String get movie;

  /// No description provided for @director.
  ///
  /// In en, this message translates to:
  /// **'Director'**
  String get director;

  /// No description provided for @creator.
  ///
  /// In en, this message translates to:
  /// **'Creator'**
  String get creator;

  /// No description provided for @showMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get showMore;

  /// No description provided for @showLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @serverError.
  ///
  /// In en, this message translates to:
  /// **'Server error. Please try again later.'**
  String get serverError;

  /// No description provided for @generalError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get generalError;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @skipIntro.
  ///
  /// In en, this message translates to:
  /// **'Skip intro'**
  String get skipIntro;

  /// No description provided for @skipOutro.
  ///
  /// In en, this message translates to:
  /// **'Skip outro'**
  String get skipOutro;

  /// No description provided for @skipRecap.
  ///
  /// In en, this message translates to:
  /// **'Skip recap'**
  String get skipRecap;

  /// No description provided for @goLive.
  ///
  /// In en, this message translates to:
  /// **'Go live'**
  String get goLive;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @trying.
  ///
  /// In en, this message translates to:
  /// **'Trying'**
  String get trying;

  /// No description provided for @failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get failed;

  /// No description provided for @selected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get selected;

  /// No description provided for @playing.
  ///
  /// In en, this message translates to:
  /// **'Playing'**
  String get playing;

  /// No description provided for @pending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pending;

  /// No description provided for @openSubtitles.
  ///
  /// In en, this message translates to:
  /// **'OpenSubtitles'**
  String get openSubtitles;

  /// No description provided for @subDl.
  ///
  /// In en, this message translates to:
  /// **'SubDL'**
  String get subDl;

  /// No description provided for @subSource.
  ///
  /// In en, this message translates to:
  /// **'SubSource'**
  String get subSource;

  /// Player settings row: the quality tier to prefer on a connection the viewer does not pay for by the byte. Named for the two transports a viewer recognises; the branch behind it is metered vs unmetered, so it also covers a VPN tunnel and offline playback. Its pair is mobileQualityPreference. Also the title of the dialog the row opens.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi & wired quality preference'**
  String get unmeteredQualityPreference;

  /// No description provided for @mobileQualityPreference.
  ///
  /// In en, this message translates to:
  /// **'Mobile quality preference'**
  String get mobileQualityPreference;

  /// No description provided for @anyNoPreference.
  ///
  /// In en, this message translates to:
  /// **'Any (no preference)'**
  String get anyNoPreference;

  /// No description provided for @accounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accounts;

  /// No description provided for @connectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get connectionFailed;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @apiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get apiKey;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @openSubtitlesAuthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your account credentials for higher limits and ad-free subtitles.'**
  String get openSubtitlesAuthSubtitle;

  /// No description provided for @subDlAuthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your SubDL API key directly, or fetch it using your account credentials below.'**
  String get subDlAuthSubtitle;

  /// No description provided for @subSourceAuthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SubSource works out-of-the-box, but you can add a personal official API key to override the default for better reliability.'**
  String get subSourceAuthSubtitle;

  /// Note under the Wi-Fi & Wired and Mobile quality preference pickers: sources are sorted by the preference, and a source offering several qualities (HLS) plays at it or the nearest below.
  ///
  /// In en, this message translates to:
  /// **'Quality is not guaranteed. Sources are sorted by this preference, and a source that offers several qualities plays at it, or the nearest below. Playback depends on what the provider actually offers.'**
  String get qualityNotGuaranteed;

  /// No description provided for @keepSourcesOriginalOrder.
  ///
  /// In en, this message translates to:
  /// **'Keep sources in original order'**
  String get keepSourcesOriginalOrder;

  /// No description provided for @openLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get openLink;

  /// No description provided for @diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagnostics;

  /// No description provided for @viewLogs.
  ///
  /// In en, this message translates to:
  /// **'View logs'**
  String get viewLogs;

  /// No description provided for @viewLogsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View application activity & errors'**
  String get viewLogsSubtitle;

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear image and video cache'**
  String get clearCache;

  /// No description provided for @clearCacheSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Frees up storage used by cached images and videos'**
  String get clearCacheSubtitle;

  /// No description provided for @clearCacheDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear cache?'**
  String get clearCacheDialogTitle;

  /// No description provided for @clearCacheDialogContent.
  ///
  /// In en, this message translates to:
  /// **'This deletes cached images and video files. Your downloads, settings, history and extensions stay.'**
  String get clearCacheDialogContent;

  /// No description provided for @clearCacheNow.
  ///
  /// In en, this message translates to:
  /// **'Clear cache'**
  String get clearCacheNow;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Cache cleared'**
  String get cacheCleared;

  /// No description provided for @calculating.
  ///
  /// In en, this message translates to:
  /// **'Calculating…'**
  String get calculating;

  /// No description provided for @playerControls.
  ///
  /// In en, this message translates to:
  /// **'Player controls'**
  String get playerControls;

  /// No description provided for @playerControlsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show or hide player control buttons'**
  String get playerControlsSubtitle;

  /// No description provided for @showPip.
  ///
  /// In en, this message translates to:
  /// **'Picture-in-Picture button'**
  String get showPip;

  /// No description provided for @showResize.
  ///
  /// In en, this message translates to:
  /// **'Resize button'**
  String get showResize;

  /// No description provided for @showRotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate button'**
  String get showRotate;

  /// No description provided for @showPlaybackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed button'**
  String get showPlaybackSpeed;

  /// Player Controls toggle for the volume button. Does not disable volume gestures or keyboard shortcuts.
  ///
  /// In en, this message translates to:
  /// **'Volume button'**
  String get showVolume;

  /// Player Controls toggle for previous and next episode transport buttons. The Episodes tab in Options remains available.
  ///
  /// In en, this message translates to:
  /// **'Previous / next episode buttons'**
  String get showEpisodeNavigation;

  /// Playback was requested with neither a link nor any already-resolved sources.
  ///
  /// In en, this message translates to:
  /// **'Nothing to play.'**
  String get playerNothingToPlay;

  /// The extension gave no sources, for {error}: one of the lines for that, such as "It took too long to answer" or "Something went wrong".
  ///
  /// In en, this message translates to:
  /// **'Could not load sources: {error}'**
  String playerCouldNotLoadSources(String error);

  /// Source resolution was abandoned because the viewer left the player before it finished.
  ///
  /// In en, this message translates to:
  /// **'Cancelled.'**
  String get playerResolutionCancelled;

  /// The extension answered, but with nothing playable for this title.
  ///
  /// In en, this message translates to:
  /// **'No sources found.'**
  String get playerNoStreamsFound;

  /// Why an encrypted stream will never open on this device. Naming the scheme matters: only Android's player has Widevine.
  ///
  /// In en, this message translates to:
  /// **'This source uses Widevine DRM, which needs a licence module this player does not have.'**
  String get playerDrmWidevine;

  /// Why an encrypted stream will never open. Naming the scheme matters: PlayReady is permanently out of reach.
  ///
  /// In en, this message translates to:
  /// **'This source uses PlayReady DRM, which needs a licence module this player does not have.'**
  String get playerDrmPlayReady;

  /// Why an encrypted stream will not open: the licence server was asked, and refused, or what came back was not a key that works.
  ///
  /// In en, this message translates to:
  /// **'This source needs a decryption key from a licence server, and the server did not provide a usable one.'**
  String get playerDrmLicenceServer;

  /// Why an encrypted stream will not open: nothing says where its key is, or the key that came with it is not the right one.
  ///
  /// In en, this message translates to:
  /// **'This source is encrypted and no usable decryption key was provided.'**
  String get playerDrmUnknown;

  /// A failure during setup that carries no better explanation. {error} is a raw, untranslated engine message.
  ///
  /// In en, this message translates to:
  /// **'Playback failed: {error}'**
  String playerPlaybackFailed(String error);

  /// Every candidate has been tried and failed, with no single reason worth naming. {count} is how many were tried.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{The only source would not play.} other{None of the {count} sources would play.}}'**
  String playerNoSourcesPlayable(int count);

  /// Every candidate has been tried and failed. {reason} is why the last one gave up - one of the playerReason* or playerDrm* strings.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{The only source would not play – {reason}} other{None of the {count} sources would play – {reason}}}'**
  String playerNoSourcesPlayableWithReason(int count, String reason);

  /// Progress note while a magnet is being seeded, before the engine has anything to open.
  ///
  /// In en, this message translates to:
  /// **'Preparing torrent…'**
  String get playerPreparingTorrent;

  /// Under 'Preparing torrent…' while a torrent gets ready: peers connected out of those known, the download speed (for example '1.4 MB/s') and how much of the torrent is loaded (for example '24 MB').
  ///
  /// In en, this message translates to:
  /// **'{connected}/{total} peers · {speed} · {loaded} loaded'**
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  );

  /// Why one source gave up. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'torrent could not be prepared'**
  String get playerReasonTorrentNotPrepared;

  /// Why one source gave up. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'source has no playable address'**
  String get playerReasonNoPlayableAddress;

  /// Why one source gave up. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'live feed dropped repeatedly'**
  String get playerReasonLiveFeedDropped;

  /// Why one source gave up. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'the video ended too early'**
  String get playerReasonStreamEndedEarly;

  /// Why one source gave up, when the engine reported a failure but described it in no way. A lowercase fragment, used like the other playerReason strings.
  ///
  /// In en, this message translates to:
  /// **'playback error'**
  String get playerReasonPlaybackError;

  /// Why one source gave up: it played and then went quiet. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'the source stopped responding'**
  String get playerReasonSourceStoppedResponding;

  /// Why one source gave up: it never produced a frame at all. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'the source never started'**
  String get playerReasonSourceNeverStarted;

  /// Why one source gave up: the device lost connectivity while it was playing. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'the network dropped'**
  String get playerReasonNetworkDropped;

  /// Badge on a candidate whose health probe answered. Sits beside the existing trying and failed badges in the startup source list.
  ///
  /// In en, this message translates to:
  /// **'Reachable'**
  String get playerSourceReachable;

  /// Why one source gave up: the engine reported the end of the media without ever showing a frame. A lowercase fragment: it is shown alone when there is only one source, or after a dash in playerNoSourcesPlayableWithReason.
  ///
  /// In en, this message translates to:
  /// **'the video ended before it played'**
  String get playerReasonStreamEndedBeforePlaying;

  /// Headline on the card that replaces the frozen last frame when playback runs out with nothing queued behind it: a film, the last episode of a series, or an episode whose automatic advance the viewer declined during the credits. Below it sit startOver and close, plus a next-episode action when one was declined.
  ///
  /// In en, this message translates to:
  /// **'You\'ve finished {title}'**
  String playerFinished(String title);

  /// Status pill over a picture that has stopped moving while the player recovers the same source: from the moment it first re-issues its request, or checks the source after a failure, until the position moves again or another source is opened.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get playerReconnecting;

  /// Status pill over the last picture while the device reports no network and the player waits for it to come back; also the start-up view's status line when nothing has played yet.
  ///
  /// In en, this message translates to:
  /// **'Waiting for network…'**
  String get playerWaitingForNetwork;

  /// Tooltip for the button that reveals peer and download figures for a torrent source.
  ///
  /// In en, this message translates to:
  /// **'Torrent stats'**
  String get torrentStats;

  /// Video fit mode that presents the picture at its native size. Sits alongside fit, zoom and stretch.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get original;

  /// Fallback name for an audio or subtitle track the stream left unnamed. {id} is the engine's track number.
  ///
  /// In en, this message translates to:
  /// **'Track {id}'**
  String playerTrackNumber(int id);

  /// Label for the control that shifts subtitles earlier or later against the picture.
  ///
  /// In en, this message translates to:
  /// **'Subtitle delay'**
  String get subtitleDelay;

  /// A source the viewer picked by hand failed, so the session it interrupted was put back. Shown as a brief notice over the video.
  ///
  /// In en, this message translates to:
  /// **'That source would not play. Restored the previous one.'**
  String get playerSourceRestoredPrevious;

  /// A file picked out of a torrent pack has no seeded bytes yet, so the torrent server cannot serve it.
  ///
  /// In en, this message translates to:
  /// **'That file is not ready to play yet.'**
  String get playerTorrentFileNotReady;

  /// Tooltip for the button that lists the files inside the torrent being played, so another one can be opened.
  ///
  /// In en, this message translates to:
  /// **'Torrent files'**
  String get torrentFiles;

  /// Section heading over the audio tracks in the track sheet. Sits above the subtitles heading.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get audio;

  /// The engine answered the track query with an empty audio list, which is not the same as the query failing.
  ///
  /// In en, this message translates to:
  /// **'No audio tracks reported'**
  String get noAudioTracksReported;

  /// Opens the device file picker to add a subtitle from storage as a track.
  ///
  /// In en, this message translates to:
  /// **'Load subtitle file'**
  String get loadSubtitleFile;

  /// Opens the online subtitle search from the track sheet. Sits directly under loadSubtitleFile, hence the short wording.
  ///
  /// In en, this message translates to:
  /// **'Search online'**
  String get searchSubtitlesOnline;

  /// Title of the dialog that picks which language the online subtitle search asks for.
  ///
  /// In en, this message translates to:
  /// **'Subtitle language'**
  String get subtitleLanguage;

  /// The online subtitle search itself failed rather than one provider within it. {error} is a raw, untranslated message.
  ///
  /// In en, this message translates to:
  /// **'Search failed: {error}'**
  String subtitleSearchFailed(String error);

  /// The online subtitle search has not been run yet, so there is nothing to list.
  ///
  /// In en, this message translates to:
  /// **'Search for a title to find subtitles for it.'**
  String get subtitleSearchPrompt;

  /// The online subtitle search ran and matched nothing. Names both things worth changing, because the language filter is the usual culprit.
  ///
  /// In en, this message translates to:
  /// **'No subtitles found. Try another title or language, or check the connection.'**
  String get noSubtitlesFoundTryAnother;

  /// Label under the seed and peer counts on the torrent stats card, shown as "12 / 34".
  ///
  /// In en, this message translates to:
  /// **'Seeds / peers'**
  String get seedsPeers;

  /// Under the subtitle preview in Subtitle Settings. A change takes effect at once, and the same settings are on the player's Subtitle style page (subtitleStyle), opened from its Subtitles tab, for changing them while watching.
  ///
  /// In en, this message translates to:
  /// **'Changes show at once. While a video plays, Subtitle style in the player\'s Subtitles tab changes them too.'**
  String get subtitleAppearanceNote;

  /// The subtitle font size row, and the title of the dialog it opens.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// The subtitle glyph colour row, and the title of the dialog it opens.
  ///
  /// In en, this message translates to:
  /// **'Text colour'**
  String get subtitleTextColour;

  /// Puts every subtitle appearance setting - size, text colour, background, outline, position, bold, font, text opacity and encoding - back to what a fresh install uses.
  ///
  /// In en, this message translates to:
  /// **'Reset subtitle appearance'**
  String get resetSubtitleAppearance;

  /// What resetSubtitleAppearance will actually do, named rather than left to be discovered.
  ///
  /// In en, this message translates to:
  /// **'Back to white text at size 22'**
  String get resetSubtitleAppearanceSubtitle;

  /// The caption drawn in the appearance preview. A pangram-style phrase in the reader's own script is worth more than a translation of this one.
  ///
  /// In en, this message translates to:
  /// **'The quick brown fox'**
  String get subtitlePreviewSample;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get colorWhite;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get colorYellow;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get colorCyan;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get colorGreen;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Magenta'**
  String get colorMagenta;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get colorRed;

  /// A caption colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get colorBlack;

  /// A caption background colour the viewer can pick. Named, not shown as a hex value.
  ///
  /// In en, this message translates to:
  /// **'Dark grey'**
  String get colorDarkGrey;

  /// The row in the player's Subtitles tab that opens a page of every subtitle look setting, and that page's title. Style here is how subtitles look: size, colours, outline, position, font.
  ///
  /// In en, this message translates to:
  /// **'Subtitle style'**
  String get subtitleStyle;

  /// How see-through the box behind subtitle text is. A row of the player's Subtitle style page, shown only while the box is on.
  ///
  /// In en, this message translates to:
  /// **'Background opacity'**
  String get subtitleBackgroundOpacity;

  /// How thick the dark edge drawn around each subtitle letter is. A row of the player's Subtitle style page and of Subtitle Settings, and the title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Outline'**
  String get subtitleOutline;

  /// Outline choice: no edge around the letters. What a fresh install uses, where the letters have a box.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get subtitleOutlineNone;

  /// Outline choice: a thin edge around the letters. What is used without a box behind them, until somebody chooses.
  ///
  /// In en, this message translates to:
  /// **'Thin'**
  String get subtitleOutlineThin;

  /// Outline choice: a medium edge around the letters.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get subtitleOutlineNormal;

  /// Outline choice: a thick edge around the letters.
  ///
  /// In en, this message translates to:
  /// **'Thick'**
  String get subtitleOutlineThick;

  /// How high subtitles sit above the bottom of the picture. A row of the player's Subtitle style page and of Subtitle Settings, and the title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get subtitlePosition;

  /// Position choice: subtitles in their usual place at the bottom of the picture, not lifted.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get subtitlePositionBottom;

  /// Position choice: subtitles lifted from the bottom by {percent} percent of the picture's height, for example "+10%".
  ///
  /// In en, this message translates to:
  /// **'+{percent}%'**
  String subtitlePositionRaised(int percent);

  /// Whether subtitle letters are bold. A row of the player's Subtitle style page and of Subtitle Settings, and the title of its dialog; its choices are the existing Off and On.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get subtitleBold;

  /// The typeface subtitles are drawn in. A row of the player's Subtitle style page and of Subtitle Settings, and the title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get subtitleFont;

  /// Font choice: the device's own typeface for subtitles. What a fresh install uses.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get subtitleFontDefault;

  /// Font choice: a typeface with serifs, such as Times New Roman.
  ///
  /// In en, this message translates to:
  /// **'Serif'**
  String get subtitleFontSerif;

  /// Font choice: a typeface whose letters are all the same width, such as Courier.
  ///
  /// In en, this message translates to:
  /// **'Monospace'**
  String get subtitleFontMonospace;

  /// How see-through subtitle letters are. A row of the player's Subtitle style page and of Subtitle Settings, and the title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Text opacity'**
  String get subtitleTextOpacity;

  /// An opacity as a percentage, for example "75%": the value of the opacity rows and the choices in their dialog.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String subtitlePercent(int percent);

  /// The character set subtitle files that are not Unicode are read in. Only old files need it: a wrong one shows letters as gibberish. A row of the player's Subtitle style page and of Subtitle Settings, and the title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Encoding'**
  String get subtitleEncoding;

  /// Encoding choice and the default: Unicode files are read as Unicode, and any other file as Western.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get subtitleEncodingAuto;

  /// Encoding choice: the Windows-1250 code page, for Polish, Czech, Slovak, Hungarian, Croatian, Romanian and the like.
  ///
  /// In en, this message translates to:
  /// **'Central European'**
  String get subtitleEncodingCentralEuropean;

  /// Encoding choice: the Windows-1251 code page, for Russian, Ukrainian, Bulgarian, Serbian and the like.
  ///
  /// In en, this message translates to:
  /// **'Cyrillic'**
  String get subtitleEncodingCyrillic;

  /// Encoding choice: the Windows-1252 code page, for English, French, German, Spanish and the like.
  ///
  /// In en, this message translates to:
  /// **'Western'**
  String get subtitleEncodingWestern;

  /// Encoding choice: the Windows-1253 code page.
  ///
  /// In en, this message translates to:
  /// **'Greek'**
  String get subtitleEncodingGreek;

  /// Encoding choice: the Windows-1254 code page.
  ///
  /// In en, this message translates to:
  /// **'Turkish'**
  String get subtitleEncodingTurkish;

  /// Encoding choice: the Windows-1255 code page.
  ///
  /// In en, this message translates to:
  /// **'Hebrew'**
  String get subtitleEncodingHebrew;

  /// Encoding choice: the Windows-1256 code page, for Arabic, Persian and Urdu.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get subtitleEncodingArabic;

  /// Encoding choice: the Windows-1257 code page, for Estonian, Latvian and Lithuanian.
  ///
  /// In en, this message translates to:
  /// **'Baltic'**
  String get subtitleEncodingBaltic;

  /// Encoding choice: the Windows-1258 code page.
  ///
  /// In en, this message translates to:
  /// **'Vietnamese'**
  String get subtitleEncodingVietnamese;

  /// What a screen reader says for the minus button beside a value stepped with Left/Right in the player's side panel - a subtitle size, a delay, a colour.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get stepperDecrease;

  /// What a screen reader says for the plus button beside a value stepped with Left/Right in the player's side panel - a subtitle size, a delay, a colour.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get stepperIncrease;

  /// Marks the source row the player is actually on, in the side panel's Sources tab.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get playerNowPlaying;

  /// Shown above the source list when the quality filter matched no source and was dropped.
  ///
  /// In en, this message translates to:
  /// **'Nothing matched your quality preference, so every source is listed.'**
  String get playerQualityFilterDropped;

  /// Seeder count badge on a torrent source row.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} seeder} other{{count} seeders}}'**
  String playerSeeders(int count);

  /// Side-panel tab listing the video files inside the torrent being played.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get playerFiles;

  /// Compact episode number for a series with seasons.
  ///
  /// In en, this message translates to:
  /// **'S{season} E{episode}'**
  String playerSeasonEpisode(int season, int episode);

  /// An episode's short label ("E{episode}"), used in the player and on the title page's episode rows.
  ///
  /// In en, this message translates to:
  /// **'E{episode}'**
  String playerEpisodeNumber(int episode);

  /// Episode runtime, in minutes, on a side-panel episode row.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String playerRuntimeMinutes(int count);

  /// Label for the stepper that shifts the audio track earlier or later against the picture. Sits beside subtitleDelay.
  ///
  /// In en, this message translates to:
  /// **'Audio delay'**
  String get audioDelay;

  /// Note above online subtitle results when the ID lookup returned nothing and the search fell back to matching the title text. Must not claim the ID was wrong: some providers answer an empty list when no key is configured.
  ///
  /// In en, this message translates to:
  /// **'Nothing matched this title\'s ID. Showing title matches instead.'**
  String get subtitleSearchTitleFallback;

  /// Note above online subtitle results when the episode-scoped search returned nothing and the search widened to the whole season. Distinct from subtitleSearchTitleFallback: it must warn that the list covers other episodes too, because the viewer has to pick their own episode's file by name, and it must not mention an ID (the season pass is reached with no ID in play).
  ///
  /// In en, this message translates to:
  /// **'No subtitles for this episode. These are for the whole season, so check the episode number in the file name.'**
  String get subtitleSearchSeasonFallback;

  /// Centre of the sources sheet while scrapers are still running.
  ///
  /// In en, this message translates to:
  /// **'Searching scrapers…'**
  String get sourcesSearching;

  /// Sources were found but the quality/provider/verified filters hide all of them. The user has to relax a filter, not fix anything.
  ///
  /// In en, this message translates to:
  /// **'No sources match the current filters.'**
  String get sourcesEmptyFiltered;

  /// Every scraper threw. Nothing at this layer can tell being offline from the scrapers being broken, so both are named, connection first.
  ///
  /// In en, this message translates to:
  /// **'Every scraper failed. Check your connection or update your scrapers.'**
  String get sourcesEmptyAllFailed;

  /// Some scrapers threw and the rest found nothing, so the empty list is not a verdict. {failed} is always at least 1 and always less than {total}.
  ///
  /// In en, this message translates to:
  /// **'No sources found. {failed} of {total} scrapers failed.'**
  String sourcesEmptySomeFailed(int failed, int total);

  /// Every scraper answered and none of them has this title. The one case where nothing is broken and there is nothing to fix.
  ///
  /// In en, this message translates to:
  /// **'None of your scrapers have this title.'**
  String get sourcesEmptyNothingFound;

  /// Player settings row: whether a video starts with a subtitle showing. A default for newly opened media only - it never stops the viewer choosing a track from the player's Subtitles menu. Also the title of the dialog the row opens.
  ///
  /// In en, this message translates to:
  /// **'Subtitles by default'**
  String get subtitleDefault;

  /// One of two choices for subtitleDefault, and the shipped default. 'Auto' means the app does not interfere: whatever subtitle the source and the player select is what plays.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get subtitleDefaultAuto;

  /// Explanatory line under the 'Auto' choice in the subtitleDefault dialog. 'Your subtitle language' is the preference set in the player's own subtitle search, not the app language.
  ///
  /// In en, this message translates to:
  /// **'A video starts with the subtitle its source selects, preferring your subtitle language when the source offers it.'**
  String get subtitleDefaultAutoDetail;

  /// Explanatory line under the 'Off' choice in the subtitleDefault dialog. The second sentence is load-bearing: Off is a default, not a lock, and the row must not read as 'subtitles are disabled'. The choice itself reuses the existing 'off' key.
  ///
  /// In en, this message translates to:
  /// **'A video starts with no subtitle. You can still turn one on from the Subtitles menu in the player.'**
  String get subtitleDefaultOffDetail;

  /// Player settings row: the language whose audio track a video starts on, when the video has one. A default for newly opened media only - it never stops the viewer choosing a track from the player's Audio menu. Also the title of the dialog the row opens, which lists Auto and then the languages by their English names.
  ///
  /// In en, this message translates to:
  /// **'Audio language'**
  String get audioLanguage;

  /// The first choice in the audioLanguage dialog, and the shipped default. 'Auto' means the app does not interfere: whatever audio track the source selects is what plays.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get audioLanguageAuto;

  /// Explanatory line under the 'Auto' choice in the audioLanguage dialog.
  ///
  /// In en, this message translates to:
  /// **'A video starts with the audio its source selects.'**
  String get audioLanguageAutoDetail;

  /// Title of the player setting controlling how much of a network stream is held in memory ahead of and behind playback.
  ///
  /// In en, this message translates to:
  /// **'Network buffer'**
  String get networkBuffer;

  /// Startup screen status while the plugin is still being asked for this title's links. {plugin} is the plugin's name, a proper noun.
  ///
  /// In en, this message translates to:
  /// **'Getting sources from {plugin}…'**
  String playerGettingLinks(String plugin);

  /// Status on one row of the source list: its reachability check is running.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get playerSourceChecking;

  /// Status on the row of the source list the player is opening right now, before its first picture.
  ///
  /// In en, this message translates to:
  /// **'Opening…'**
  String get playerSourceOpening;

  /// Reachability column of the source list, for a link nobody has checked: the check only looks at the top few links, and cannot look at torrents or local files at all. Deliberately not 'Unknown', which reads as a verdict that something is wrong.
  ///
  /// In en, this message translates to:
  /// **'Not checked'**
  String get playerSourceNotChecked;

  /// Why one source gave up: it was opened without having been checked, the reachability check then got no answer from it, and the player went back to a source the check had vouched for. Matches the row's "Unknown": no answer is not proof the link is dead. A lowercase fragment, like the other playerReason strings: shown after the source's name.
  ///
  /// In en, this message translates to:
  /// **'no answer from the link'**
  String get playerReasonNoAnswer;

  /// Status on a row of the source list for a link that was opened and would not play, or stopped playing. It may still be reachable - the reachability column says so separately.
  ///
  /// In en, this message translates to:
  /// **'Unplayable'**
  String get playerSourceUnplayable;

  /// Reachability column of the source list, beside 'Reachable', for a link whose server answered but ignores byte ranges: it plays, but only from its start, so the viewer cannot jump ahead and a resume starts over. Keep it as short as 'Reachable'.
  ///
  /// In en, this message translates to:
  /// **'Can\'t seek'**
  String get playerSourceCannotSeek;

  /// Reachability column of the source list, for a link that answered with a web page - a link generator, a login or a missing-file page - rather than anything that plays. Keep it as short as 'Reachable'.
  ///
  /// In en, this message translates to:
  /// **'Not a video'**
  String get playerSourceNotVideo;

  /// Title of the Nuvio source card on a TMDB details screen. Sits beside the 'Available sources' card, which is the SkyStream plugin system; the two are peers. 'Nuvio' is the name of the third-party scraper project and is never translated.
  ///
  /// In en, this message translates to:
  /// **'Nuvio plugins'**
  String get nuvioPlugins;

  /// Title of the Stremio source card on an add-on details screen. Sits in the same place, and is drawn the same way, as the Nuvio card on a TMDB details screen. 'Stremio' is the name of the third-party add-on ecosystem and is never translated.
  ///
  /// In en, this message translates to:
  /// **'Stremio add-ons'**
  String get stremioAddons;

  /// Sources panel: the tooltip of the button in the header that opens the search among the sources. Its partner is addonSourcesCloseSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search sources'**
  String get addonSourcesSearchTooltip;

  /// Sources panel: the tooltip of the button in the header while the search is open. It puts the search field away and empties it.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get addonSourcesCloseSearchTooltip;

  /// Sources panel: what the empty search field says can be typed: the name of an add-on, of a provider inside one, or a quality such as 1080p.
  ///
  /// In en, this message translates to:
  /// **'Add-on, provider, quality…'**
  String get addonSourcesSearchHint;

  /// Name of CloudStream, the app whose extensions SkyStream runs; a proper noun, never translated. Shown on the CloudStream screen and on badges marking its providers.
  ///
  /// In en, this message translates to:
  /// **'CloudStream'**
  String get cloudStream;

  /// Search: tag on a section of SkyStream extensions' results; the app's name, never translated.
  ///
  /// In en, this message translates to:
  /// **'SkyStream'**
  String get searchTagSkyStream;

  /// Search: tag on a section of a Stremio add-on's results; a proper noun, never translated.
  ///
  /// In en, this message translates to:
  /// **'Stremio'**
  String get searchTagStremio;

  /// Search: tag on Nuvio's section, whose results open Nuvio's sources; a proper noun, never translated.
  ///
  /// In en, this message translates to:
  /// **'Nuvio'**
  String get searchTagNuvio;

  /// Title of the screen, and of its Settings tile, for managing CloudStream extensions.
  ///
  /// In en, this message translates to:
  /// **'CloudStream extensions'**
  String get cloudStreamExtensions;

  /// Subtitle of the Settings tile that opens the CloudStream screen. ".cs3" is a file extension; keep it.
  ///
  /// In en, this message translates to:
  /// **'Install and manage CloudStream (.cs3) extensions'**
  String get cloudStreamExtensionsSubtitle;

  /// Explains the CloudStream screen's switch while it is on.
  ///
  /// In en, this message translates to:
  /// **'Providers from installed extensions appear on Home, in search and in the provider list.'**
  String get cloudStreamOn;

  /// Explains the CloudStream screen's switch while it is off.
  ///
  /// In en, this message translates to:
  /// **'Off: no CloudStream extension is loaded, and their providers are hidden everywhere. Nothing is uninstalled.'**
  String get cloudStreamOff;

  /// Beside how many extensions are installed: how many of them have a newer version.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} update available} other{{count} updates available}}'**
  String cloudStreamUpdatesAvailable(int count);

  /// Confirms removing a CloudStream repository.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get cloudStreamRemove;

  /// Under an installed CloudStream extension: the providers (sites) it adds, by name (proper nouns), separated by commas.
  ///
  /// In en, this message translates to:
  /// **'Providers: {names}'**
  String cloudStreamProviders(String names);

  /// Tooltip of the button that installs a newer version of a CloudStream extension.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get cloudStreamUpdate;

  /// A CloudStream extension, by name (a proper noun), was uninstalled.
  ///
  /// In en, this message translates to:
  /// **'Removed {name}'**
  String cloudStreamUninstalled(String name);

  /// No description provided for @clearanceVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get clearanceVerify;

  /// Above search results, while every bot check the search met is still being tried in a hidden page.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Checking {count} site automatically…} other{Checking {count} sites automatically…}}'**
  String checksCheckingAll(int count);

  /// Part of the summary above search results: sites whose bot check wants a person.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} site needs you} other{{count} sites need you}}'**
  String checksNeedYou(int count);

  /// Part of the summary above search results: sites whose bot check cleared.
  ///
  /// In en, this message translates to:
  /// **'{count} cleared'**
  String checksCleared(int count);

  /// Part of the summary above search results: sites still being checked automatically.
  ///
  /// In en, this message translates to:
  /// **'{count} checking'**
  String checksChecking(int count);

  /// Part of the summary above search results: sites that were unreachable, blocked, or sent the browser elsewhere.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} couldn\'t be checked} other{{count} couldn\'t be checked}}'**
  String checksFailed(int count);

  /// Above search results, while Verify gets a site's check.
  ///
  /// In en, this message translates to:
  /// **'Opening {site}\'s check…'**
  String checksOpening(String site);

  /// Shows each site that needs a person, one after another.
  ///
  /// In en, this message translates to:
  /// **'Verify all'**
  String get checksVerifyAll;

  /// Tooltip: opens the list of sites being checked.
  ///
  /// In en, this message translates to:
  /// **'Show the sites'**
  String get checksShow;

  /// Tooltip: closes the list of sites being checked.
  ///
  /// In en, this message translates to:
  /// **'Hide the sites'**
  String get checksHide;

  /// A site's row: the automatic try wants a person.
  ///
  /// In en, this message translates to:
  /// **'Needs a quick check from you'**
  String get checkStateNeedsYou;

  /// A site's row: its check cleared.
  ///
  /// In en, this message translates to:
  /// **'Cleared'**
  String get checkStateCleared;

  /// A site's row: its check cleared, and its extensions are searching again.
  ///
  /// In en, this message translates to:
  /// **'Cleared · searching again…'**
  String get checkStateSearchingAgain;

  /// A site's row: its page didn't load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the site'**
  String get checkStateUnreachable;

  /// A site's row: a block page, which no check clears.
  ///
  /// In en, this message translates to:
  /// **'Blocked by the site; try without a VPN'**
  String get checkStateBlocked;

  /// A site's row: after its check, the site sent the browser to another site.
  ///
  /// In en, this message translates to:
  /// **'Sends the browser to {host}; the extension may need updating'**
  String checkStateSentElsewhere(String host);

  /// A site's row: the person pressed Done, but the check is still there.
  ///
  /// In en, this message translates to:
  /// **'Still not cleared'**
  String get checkStateStillNotCleared;

  /// A site's row: Android System WebView is too old for its check; nothing is tried until it's updated.
  ///
  /// In en, this message translates to:
  /// **'Update Android System WebView to clear this site\'s check'**
  String get checkStateOutdated;

  /// A site's row: Android System WebView is too old for its check, and this Android version can't update it.
  ///
  /// In en, this message translates to:
  /// **'This device\'s browser is too old for this site\'s check'**
  String get checkStateTooOld;

  /// A site's row: its check passed, but the site still refuses requests; SkyStream sends it nothing for ten minutes, and nothing tries by itself after that.
  ///
  /// In en, this message translates to:
  /// **'The check passed, but this site still refuses SkyStream. Try again in a few minutes.'**
  String get checkStateIneffective;

  /// A site's row: its check came back after every clearance, even after a fresh start.
  ///
  /// In en, this message translates to:
  /// **'This site keeps asking. Try later, or without a VPN.'**
  String get checkStateKeepsAsking;

  /// Button on an outdated-WebView row: opens Android System WebView in the Play Store.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get checkUpdateWebView;

  /// A site's row: undo "Don't open this automatically".
  ///
  /// In en, this message translates to:
  /// **'Ask again'**
  String get checkAskAgain;

  /// A site's row: its check won't open the sheet by itself, at the person's request.
  ///
  /// In en, this message translates to:
  /// **'Won\'t open by itself'**
  String get checkQuietNote;

  /// After a site's name: the site it moved from.
  ///
  /// In en, this message translates to:
  /// **'moved from {site}'**
  String checkMovedFrom(String site);

  /// In a site's row, when the engine couldn't say which CloudStream extension met its check.
  ///
  /// In en, this message translates to:
  /// **'A CloudStream extension'**
  String get checkCloudStreamExtension;

  /// Under a spinner: the one site the screen waits on is being checked automatically.
  ///
  /// In en, this message translates to:
  /// **'Checking {site} automatically… {seconds} s'**
  String checkLineChecking(String site, int seconds);

  /// Home, or under a spinner: the one site the screen waits on needs a person.
  ///
  /// In en, this message translates to:
  /// **'{site} needs a quick check'**
  String checkLineNeedsYou(String site);

  /// In an extension's settings sheet, in place of a part SkyStream can't draw yet (a web page).
  ///
  /// In en, this message translates to:
  /// **'This part can\'t be shown in SkyStream yet.'**
  String get extensionSheetCantShow;

  /// The × of an extension's own window: asks it to close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get extensionSheetClose;

  /// Takes the place of extensionSheetClose when an extension's own window still stands three seconds after it was asked to close: ends it whether the extension answers or not.
  ///
  /// In en, this message translates to:
  /// **'Force close'**
  String get extensionSheetForceClose;

  /// Tooltip of an extension's settings sheet's menu button.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get extensionSheetMore;

  /// In an extension's settings sheet, when the extension's code failed on the person's action.
  ///
  /// In en, this message translates to:
  /// **'The extension didn\'t take that: {error}'**
  String extensionSheetError(String error);

  /// In an extension's screen, the hint of a text field that the extension names in no way (no label, no description and no hint of its own): what the empty field shows, and what a screen reader calls it.
  ///
  /// In en, this message translates to:
  /// **'Type here'**
  String get extensionSheetFieldHint;

  /// A toast titled with an extension's name: the extension put text on the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get extensionCopied;

  /// Action of a toast showing a link an extension opened while its screen wasn't open: opens the link in the browser.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get extensionOpenLink;

  /// Player toast when a volume swipe that started under 100% stops at 100%: going past it into the boost takes a second swipe.
  ///
  /// In en, this message translates to:
  /// **'Swipe up again to go past 100%'**
  String get swipeAgainToBoost;

  /// Details page: a show still airing new episodes.
  ///
  /// In en, this message translates to:
  /// **'Ongoing'**
  String get showStatusOngoing;

  /// Details page: a show that has finished airing.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get showStatusCompleted;

  /// Explore, in Anime mode: the title of the row of anime not yet released, and of the page its View all opens.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// Episode card: an episode not out yet, with its air date.
  ///
  /// In en, this message translates to:
  /// **'Airs {date}'**
  String episodeAirsOn(String date);

  /// Season chip for a season with its own name.
  ///
  /// In en, this message translates to:
  /// **'Season {number}: {name}'**
  String seasonNumberAndName(Object number, String name);

  /// Details page: the cast as one line, when there are no photos.
  ///
  /// In en, this message translates to:
  /// **'Cast: {names}'**
  String castLine(String names);

  /// Cast card: a main character.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get actorRoleMain;

  /// Cast card: a supporting character.
  ///
  /// In en, this message translates to:
  /// **'Supporting'**
  String get actorRoleSupporting;

  /// Cast card: a background (minor) character.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get actorRoleBackground;

  /// Player side panel: the tab that chooses which of an HLS stream's qualities plays (Auto, or a height such as 1080p).
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get playerQuality;

  /// Player's Quality tab: the row that lets the player choose, following the device and the viewer's quality preference.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get playerQualityAuto;

  /// Player's Quality tab: the Auto row while Auto is on, naming the quality it plays now.
  ///
  /// In en, this message translates to:
  /// **'Auto · {height}'**
  String playerQualityAutoPlaying(String height);

  /// Player settings, network buffer: the choice that sizes the buffer for each video by itself. It is the default.
  ///
  /// In en, this message translates to:
  /// **'Auto (recommended)'**
  String get networkBufferAuto;

  /// Player settings, network buffer dialog: the line under the Auto choice, saying how Auto sizes the buffer.
  ///
  /// In en, this message translates to:
  /// **'Sized for each video from its bitrate and this device\'s memory.'**
  String get networkBufferAutoHint;

  /// Developer options: the switch that writes playback-quality (QoE) events to the app log. "QoE" stays as it is.
  ///
  /// In en, this message translates to:
  /// **'QoE log'**
  String get devQoeLog;

  /// Developer options: the line under the QoE log switch.
  ///
  /// In en, this message translates to:
  /// **'Writes playback timings to the app log'**
  String get devQoeLogSubtitle;

  /// Player, live stream: the button that jumps back to the live edge.
  ///
  /// In en, this message translates to:
  /// **'Go to live'**
  String get playerGoLive;

  /// Player, live stream: spoken label for how far behind the live edge playback is, such as "0:42 behind live".
  ///
  /// In en, this message translates to:
  /// **'{time} behind live'**
  String playerBehindLive(String time);

  /// Developer page: the window size Flutter sees, to check TV density normalisation. The page draws it as one left-to-right run in every language, so a translation into a right-to-left language needs its own bidi isolates, or its words and numbers come out in the wrong order.
  ///
  /// In en, this message translates to:
  /// **'Display: {width} × {height} dp at {ratio}×'**
  String devDisplayReadout(int width, int height, String ratio);

  /// Desktop title bar (Windows and Linux): the button that minimises the window.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowMinimize;

  /// Desktop title bar: the button that maximises the window.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get windowMaximize;

  /// Desktop title bar: the maximise button's name while the window is maximised; it restores the window to the size it had.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowRestore;

  /// Desktop title bar: the pin button, a toggle that keeps the window above all others.
  ///
  /// In en, this message translates to:
  /// **'Stay on top'**
  String get windowStayOnTop;

  /// macOS menu bar: the title of the Window menu, which holds Minimize, Zoom and Stay on Top. The menu before it carries the app's name, which is not translated.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get menuWindow;

  /// macOS menu bar, Window menu: the item that keeps the window above all others. Shown while the window does not stay on top.
  ///
  /// In en, this message translates to:
  /// **'Stay on Top'**
  String get menuStayOnTop;

  /// macOS menu bar, Window menu: the item that lets the window go behind others again. Shown in place of Stay on Top while the window stays on top.
  ///
  /// In en, this message translates to:
  /// **'Disable Stay on Top'**
  String get menuDisableStayOnTop;

  /// Migration screen, shown while the data of the previous version is imported into this one: the heading.
  ///
  /// In en, this message translates to:
  /// **'Updating your library'**
  String get migrationTitle;

  /// Migration screen: the line under the heading. It says that this happens once after an update, and that the person's history, bookmarks, downloads and settings come with them.
  ///
  /// In en, this message translates to:
  /// **'This happens once after an update. Your history, bookmarks, downloads and settings come with you.'**
  String get migrationBody;

  /// Migration screen: which of the import's steps is running, such as "Step 3 of 6". It counts steps and never rows, and a screen reader reads it out each time it changes.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {steps}'**
  String migrationProgress(int step, int steps);

  /// Migration screen, shown before the import runs again when it did not finish on either of the last two launches: the heading.
  ///
  /// In en, this message translates to:
  /// **'Updating your library didn\'t finish the last two times.'**
  String get migrationStalled;

  /// Start-up failure screen, shown when the library on the device was written by a newer version of the app than this one: the heading. The app name stays as it is.
  ///
  /// In en, this message translates to:
  /// **'This library is from a newer version of SkyStream'**
  String get storageNewerTitle;

  /// Start-up failure screen, library from a newer version: tells the person to install the latest version to open it, and that nothing on the device has been changed. The screen has no Retry. The app name stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Install the latest SkyStream to open it. Nothing on this device has been changed.'**
  String get storageNewerBody;

  /// Toast on the first screen after a safe start: the app started without extensions because its last two starts failed. The app name stays as it is.
  ///
  /// In en, this message translates to:
  /// **'SkyStream started without extensions after two failed starts.'**
  String get safeStartNotice;

  /// Shown where extensions would be, such as on an extension system's page, while this launch leaves them out (safe start): the app's last starts failed, and extensions load again on the next launch. "Launch" is one start of the app.
  ///
  /// In en, this message translates to:
  /// **'Extensions are off for this launch, because the app didn\'t start properly. They load again next time.'**
  String get extensionsOffThisLaunch;

  /// An extension system's page (Settings > a system): the button that checks this system's repositories for updates now, and installs them. While it runs it can't be pressed.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// Stremio's extension page: the button that adds a Stremio add-on by its address, and the title of the form it opens. An add-on is a Stremio extension.
  ///
  /// In en, this message translates to:
  /// **'Add add-on'**
  String get addAddon;

  /// An extension system's page: the menu item that switches a plugin or a Stremio add-on on.
  ///
  /// In en, this message translates to:
  /// **'Switch on'**
  String get switchOn;

  /// An extension system's page: the menu item that switches a plugin or a Stremio add-on off, without uninstalling it.
  ///
  /// In en, this message translates to:
  /// **'Switch off'**
  String get switchOff;

  /// An extension system's page: the line under a repository whose last check for updates failed, when the app did not keep why (it was checked by an older version).
  ///
  /// In en, this message translates to:
  /// **'Its last check failed'**
  String get catalogLastCheckFailed;

  /// An extension system's page: why adding or checking a repository failed. The address answered, but not with a repository, a manifest or an add-on the app can read.
  ///
  /// In en, this message translates to:
  /// **'That address isn\'t a repository'**
  String get catalogErrorNotARepository;

  /// An extension system's page: why adding, checking or installing failed. No answer came: the network failed, it timed out, or the site refused.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach it'**
  String get catalogErrorUnreachable;

  /// An extension system's page: why adding or checking failed. The site shows a bot check (such as a CAPTCHA) that only a person can pass.
  ///
  /// In en, this message translates to:
  /// **'Its site wants a check: open it and pass the check'**
  String get catalogErrorNeedsPerson;

  /// An extension system's page: why adding, checking or installing failed. The repository, its list or the plugin's download is over the app's size limit.
  ///
  /// In en, this message translates to:
  /// **'It\'s too large to load'**
  String get catalogErrorTooLarge;

  /// An extension system's page: why installing failed. The plugin's downloaded file is broken, unsafe, or is another plugin.
  ///
  /// In en, this message translates to:
  /// **'The download isn\'t a usable plugin'**
  String get catalogErrorBadArchive;

  /// An extension system's page: why adding or installing failed. The plugin needs a version or a format this app does not read.
  ///
  /// In en, this message translates to:
  /// **'It doesn\'t work with this version of the app'**
  String get catalogErrorIncompatible;

  /// An extension system's page, the form that adds one: the address given is already one of the system's repositories or add-ons.
  ///
  /// In en, this message translates to:
  /// **'It\'s already added'**
  String get catalogErrorAlreadyAdded;

  /// CloudStream's extension page: why installing failed. CloudStream is switched off, so nothing can be installed. "CloudStream" stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Switch CloudStream on first'**
  String get catalogErrorSystemOff;

  /// An extension system's page: why installing failed. The repository no longer offers the plugin.
  ///
  /// In en, this message translates to:
  /// **'Its repository no longer lists it'**
  String get catalogErrorNotListed;

  /// Nuvio's extension page: why a repository's check failed. Two of its scrapers would be saved under file names that differ only in capital letters.
  ///
  /// In en, this message translates to:
  /// **'Two of its scrapers share a file name'**
  String get catalogErrorNameClash;

  /// An extension system's page: why adding, checking or installing failed, when the app has no better reason to give. The same line says why something couldn't be loaded when no better reason is known: on Explore's page, under "Couldn't load Explore"; on a grid page (a whole list of titles as posters, as View all or a catalog opens it), under "Couldn't load this list"; and wherever an extension or a provider gave no answer, as on Home, in Search, and on a title's page, its sources and its episodes.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get catalogErrorUnexpected;

  /// An extension system's page: what a repository is called where its address gives no name to show. An address can hold a password or a key, so it is never shown whole.
  ///
  /// In en, this message translates to:
  /// **'Repository'**
  String get repositoryGeneric;

  /// Stremio's extension page: what an add-on is called where its address gives no name to show. An add-on is a Stremio extension.
  ///
  /// In en, this message translates to:
  /// **'Add-on'**
  String get addonGeneric;

  /// A system's extension page, the line that says what a check has just brought: repositories the app added because a collection (a repository that lists other repositories) or an extension brought them. It stands alone or after other parts, such as "2 updated · 1 new", with a middle dot between.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} new repository} other{{count} new repositories}}'**
  String extensionsNewRepositoriesCount(int count);

  /// Search: what the Search tab says when no extension that can be searched is installed, so there is nothing to search. Under it is the Extensions button, which opens the extensions in Settings.
  ///
  /// In en, this message translates to:
  /// **'Add extensions to search them'**
  String get searchNoExtensions;

  /// Search: the line in one extension's section of the results when that extension failed to load, so it could not be searched.
  ///
  /// In en, this message translates to:
  /// **'It couldn\'t load'**
  String get searchSectionLoadFailed;

  /// Why an extension gave no answer, said under its name (in Search, one extension's section): it did not answer within the time it was given.
  ///
  /// In en, this message translates to:
  /// **'It took too long to answer'**
  String get extensionFailedTimeout;

  /// Why an extension gave no answer, said under its name (in Search, one extension's section): its website shows a bot check (such as a CAPTCHA) that only a person can pass.
  ///
  /// In en, this message translates to:
  /// **'Its site wants a check'**
  String get extensionFailedCheck;

  /// Why an extension gave no answer, said under its name (in Search, one extension's section): it could not reach its website, as when the device is offline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect'**
  String get extensionFailedOffline;

  /// Why an extension gave no answer, said under its name (in Search, one extension's section): it was stopped before it answered, as when it was reloaded or switched off while it searched. A Retry button sits beside it only when the extension can be asked again; when it is switched off, removed, loading again or failed to load, the line stands alone.
  ///
  /// In en, this message translates to:
  /// **'It stopped before answering'**
  String get extensionCutShort;

  /// The title page of a title that a SkyStream or CloudStream extension listed, when that extension is not installed any more, or is switched off, or CloudStream is. Under it is the Extensions button, which opens the extensions in Settings.
  ///
  /// In en, this message translates to:
  /// **'This title\'s extension isn\'t installed, or it\'s switched off'**
  String get titleMissing;

  /// The title page, when the extension that listed the title is installed and switched on, but failed to load, so the title can't be asked for. Under it is the Extensions button, which opens the extensions in Settings.
  ///
  /// In en, this message translates to:
  /// **'Its extension couldn\'t load'**
  String get titleExtensionFailed;

  /// The title page, while the extension that listed the title is installed and switched on but has not finished loading yet, as just after the app starts. The title loads once it has.
  ///
  /// In en, this message translates to:
  /// **'Waiting for its extension to load'**
  String get titleWaiting;

  /// The title page of a Stremio title, when no add-on (a Stremio extension) gave its details: its name, its picture and its episodes.
  ///
  /// In en, this message translates to:
  /// **'No add-on could describe this title'**
  String get titleNotDescribed;

  /// The sources panel, which opens from a title's Play button or an episode: the line in one group of sources (the title's own extension's, or a system such as Stremio or Nuvio) when every one of its extensions answered and none had a source to play. Other groups may have some.
  ///
  /// In en, this message translates to:
  /// **'No sources found'**
  String get noStreamsFound;

  /// In a title's sources panel, while a picked torrent is turned into a direct link by the person's debrid service (Real-Debrid, AllDebrid or TorBox), until the service says which step it is at. "Debrid" is the kind of service, kept as a name.
  ///
  /// In en, this message translates to:
  /// **'Checking debrid…'**
  String get checkingDebrid;

  /// The title page of a film or series from TMDB (The Movie Database) when the app has no TMDB key to ask TMDB with; also shown under an anime's details when its sources need one. The key's setting comes later; release builds carry one.
  ///
  /// In en, this message translates to:
  /// **'This title needs a TMDB key'**
  String get titleNeedsTmdbKey;

  /// The title page when TMDB (The Movie Database) refused the app's TMDB key, so the title's details, or an anime's sources, can't be had. Explore, in TMDB mode, shows it too, as the heading of its page when TMDB refused the key, with a line under it saying Anime needs no key.
  ///
  /// In en, this message translates to:
  /// **'TMDB refused the key'**
  String get titleTmdbKeyRefused;

  /// The title page of a film, series or anime from TMDB or AniList when that service no longer has the title.
  ///
  /// In en, this message translates to:
  /// **'There are no details for this title'**
  String get titleNoDetails;

  /// Under an anime's details on its title page, where Play would be, when the anime from AniList has no matching TMDB title: its sources are found by TMDB's ids.
  ///
  /// In en, this message translates to:
  /// **'This anime isn\'t linked to TMDB, so no sources can be found'**
  String get titleNotLinked;

  /// A grid page (a whole list of titles as posters, as View all or a catalog opens it), when its list came back with no titles at all.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show here'**
  String get gridEmpty;

  /// A grid page (a whole list of titles as posters, as View all or a catalog opens it), when its list could not be loaded. Under it is one line saying why, such as "Couldn't connect", then a Retry button. Explore's filters show it too, in the Genre tab, when the list of genres couldn't be loaded, over a Retry line.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this list'**
  String get gridLoadFailed;

  /// A grid page (a whole list of titles as posters, as View all or a catalog opens it), at the end of the titles shown so far, when the next part of the list could not be loaded. The titles already shown stay. A Retry button sits beside it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load more'**
  String get gridMoreFailed;

  /// A grid page (a whole list of titles as posters, as View all or a catalog opens it), when its list can't be shown at all, as when nothing in the app can provide it yet. It has no button: the person leaves with Back.
  ///
  /// In en, this message translates to:
  /// **'This list isn\'t available'**
  String get gridUnavailable;

  /// Home and Search: the title of both provider pickers. Home's lists the providers that can fill Home. Search's lists the providers a search can ask alone, and opens from the provider pill beside the search field. On Home it is also the provider pill's label when no provider is chosen, and a button in Home's empty and failure states; both open Home's picker.
  ///
  /// In en, this message translates to:
  /// **'Choose provider'**
  String get chooseProvider;

  /// Home, the first time the app runs: the heading, when no provider is installed. A provider is an extension that brings titles to watch. Also on a title's page, where the sources would be, when none is installed that could have the title.
  ///
  /// In en, this message translates to:
  /// **'Add a provider to start watching'**
  String get homeFirstRunTitle;

  /// Home, the first time the app runs: the line under the heading. "SkyStream" is the app's name and stays as it is. A repository is a list of extensions a person adds by its address.
  ///
  /// In en, this message translates to:
  /// **'SkyStream doesn\'t include any content. Providers bring it, from repositories you add.'**
  String get homeFirstRunBody;

  /// Home, the first time the app runs: the first of two numbered steps, under the explainer. A repository is a list of extensions.
  ///
  /// In en, this message translates to:
  /// **'Add a repository'**
  String get homeStepAddRepository;

  /// Home, the first time the app runs: the second of two numbered steps. Home then shows the installed provider by itself. A provider is an extension that brings titles to watch.
  ///
  /// In en, this message translates to:
  /// **'Install a provider'**
  String get homeStepInstallProvider;

  /// Home, when providers are installed and none is chosen: the line under "Select a provider to start watching". "Extensions" is the name of the app's page where extensions are installed.
  ///
  /// In en, this message translates to:
  /// **'Pick a provider to fill Home, or install one from Extensions.'**
  String get homeSelectBody;

  /// Home, when Home shows no provider: the heading. It must not say the person chose this: the app may have set it.
  ///
  /// In en, this message translates to:
  /// **'Nothing on Home'**
  String get homeNothingTitle;

  /// Home, when Home shows no provider: the line under the heading. "Explore" is the name of the app's tab for browsing titles. It must not say the person chose this.
  ///
  /// In en, this message translates to:
  /// **'No provider is showing here. Choose one, or find something in Explore.'**
  String get homeNothingBody;

  /// Home, when Home shows no provider: a button that goes to the Explore tab, where titles can be browsed.
  ///
  /// In en, this message translates to:
  /// **'Explore titles'**
  String get exploreTitles;

  /// Home, when the chosen provider can't be shown: the heading. The placeholder is the provider's name.
  ///
  /// In en, this message translates to:
  /// **'{provider} isn\'t available'**
  String homeUnavailableTitle(String provider);

  /// Home, when the chosen provider can't be shown: the line under the heading, saying why it might be and that it stays chosen.
  ///
  /// In en, this message translates to:
  /// **'It may have been removed or switched off, or it failed to load. Home keeps it chosen.'**
  String get homeUnavailableBody;

  /// Home, when the chosen provider's titles could not be loaded and nothing is shown: the heading. The placeholder is the provider's name. Under it is one line saying why.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load {provider}'**
  String homeLoadFailedTitle(String provider);

  /// Home, when the device has no connection and Home has nothing saved to show: the heading. A Retry button sits under it. Search, when nothing was found and the device has no connection: the heading in place of the results, with a Retry button under it. Explore, when its page couldn't be loaded and the device has no connection: the line under "Couldn't load Explore". A View all page, when its list couldn't be loaded and the device has no connection: the line under "Couldn't load this list".
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get youreOffline;

  /// A page, or the player, that has nothing to show because the Wi-Fi wants a sign-in first, as a hotel's or a train's does. It stands in the place of what failed. Also said by itself, without wifiSignInBody.
  ///
  /// In en, this message translates to:
  /// **'This Wi-Fi needs a sign-in'**
  String get wifiSignInTitle;

  /// Under wifiSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing loads until you have signed in.'**
  String get wifiSignInBody;

  /// Button under wifiSignInTitle. It opens the sign-in page of the Wi-Fi in the browser, or the device's own Wi-Fi settings.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Wi-Fi'**
  String get wifiSignInOpen;

  /// Short message after a press on wifiSignInOpen, when neither the page nor the settings opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the sign-in page. Open your device\'s Wi-Fi settings.'**
  String get wifiSignInNotOpened;

  /// Home, when the chosen provider loaded and gave no titles at all. The placeholder is the provider's name.
  ///
  /// In en, this message translates to:
  /// **'{provider} has nothing to show'**
  String homeProviderEmpty(String provider);

  /// Home, a short status line above the titles when the device is offline and Home shows the titles it saved before. The middle dot separates two parts. A Retry button sits beside it.
  ///
  /// In en, this message translates to:
  /// **'Offline · showing saved titles'**
  String get homeOfflineSaved;

  /// Home, a short status line above the titles when Home could not load newer titles and shows the ones it saved before. The middle dot separates two parts. A Retry button sits beside it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update · showing saved titles'**
  String get homeUpdateFailedSaved;

  /// Home's provider picker, the list of providers that can fill Home: the line under its title, "Choose provider". Home shows the titles of one provider at a time, the one picked here.
  ///
  /// In en, this message translates to:
  /// **'Home shows one provider at a time'**
  String get homeOneProviderAtATime;

  /// Home's provider picker: the second line of its first choice, "None", which leaves Home showing no provider's titles.
  ///
  /// In en, this message translates to:
  /// **'Show nothing on Home'**
  String get homeShowNothing;

  /// Home's and Search's provider pickers: the hint in each picker's search field while the field is empty. Typing there narrows that picker's list of providers by their names.
  ///
  /// In en, this message translates to:
  /// **'Search providers'**
  String get searchProviders;

  /// A card's menu, which a long press, a right click, the card's More options button or the Menu key opens on a title's poster: the action that bookmarks the title, so it is kept in Bookmarks.
  ///
  /// In en, this message translates to:
  /// **'Add to bookmarks'**
  String get addToBookmarks;

  /// A card's menu, on a title that is bookmarked: the action that removes its bookmark. The Delete key picks it too.
  ///
  /// In en, this message translates to:
  /// **'Remove from bookmarks'**
  String get removeFromBookmarks;

  /// A short message that pops up when a title could not be bookmarked from its card's menu, as when the extension that lists it could not load it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add to bookmarks'**
  String get bookmarkAddFailed;

  /// The name of the round ⋯ button a pointer over a title's card shows: its tooltip, and what a screen reader calls it. It opens the card's menu of actions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// In a card's menu on a device with a keyboard: the hint at the end of the first action, View details, naming the Enter key, which picks it. Keep it in Latin letters, as keyboards print it.
  ///
  /// In en, this message translates to:
  /// **'Enter'**
  String get keyHintEnter;

  /// In a card's menu on a device with a keyboard: the hint at the end of the remove action, naming the Delete key, which picks it. Keep it in Latin letters, as keyboards print it: "Del" is the key's own short label.
  ///
  /// In en, this message translates to:
  /// **'Del'**
  String get keyHintDelete;

  /// Home's hero, and Explore's: which title of its few it shows, as "2 of 7". A screen reader hears it after the title's name, and a large window shows it under the next titles. The first placeholder is the title's place, the second how many titles there are.
  ///
  /// In en, this message translates to:
  /// **'{number} of {count}'**
  String homeSlidePosition(int number, int count);

  /// Home's hero, and Explore's, on a large window: the name and tooltip of the round button that stops the titles from changing on their own.
  ///
  /// In en, this message translates to:
  /// **'Pause slideshow'**
  String get homePauseSlideshow;

  /// Home's hero, and Explore's, on a large window: the name and tooltip of the same round button while the titles are paused. It lets them change on their own again.
  ///
  /// In en, this message translates to:
  /// **'Play slideshow'**
  String get homePlaySlideshow;

  /// Home's hero: the name and tooltip of the round info button beside Play and the bookmark button. It opens the title's page. Explore's hero shows it as its one button, with these words on it, which opens the title's page too.
  ///
  /// In en, this message translates to:
  /// **'More info'**
  String get homeMoreInfo;

  /// A card's menu, which a long press, a right click, the card's More options button or the Menu key opens on a title's poster: the first action, which opens the title's page. In sentence case, as the other actions of the menu are.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get viewDetailsAction;

  /// Home, Continue watching: the heading of the alert that its Clear all opens, which asks before the whole watch history is cleared. Under it are Cancel and Clear all.
  ///
  /// In en, this message translates to:
  /// **'Clear watch history?'**
  String get clearWatchHistoryTitle;

  /// The line under "Clear watch history?" in the alert that Clear all opens, on Home and in Library's History, saying what is removed and what stays. "History" is the name of Library's tab with everything that was watched, finished titles too. "Continue watching" is the name of Home's row of titles started and not finished.
  ///
  /// In en, this message translates to:
  /// **'This removes everything you\'ve watched from History and Continue watching. Bookmarks and downloads stay.'**
  String get clearWatchHistoryBody;

  /// Home, Continue watching: under a card's title, and in the header of its menu, how much of a film or an episode is left to watch, in whole minutes. The placeholder is the number of minutes. It may sit between other parts of the header, after a middle dot.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min left'**
  String homeMinutesLeft(int minutes);

  /// Home, Continue watching: under the title of a live TV channel's card, before the provider's name and a middle dot, as "Live channel · Lumen".
  ///
  /// In en, this message translates to:
  /// **'Live channel'**
  String get homeLiveChannel;

  /// A Continue watching card's menu, on Home: the action that takes the title out of the watch history, so it leaves Continue watching. The Delete key picks it too. In sentence case, as the menu's other action is.
  ///
  /// In en, this message translates to:
  /// **'Remove from history'**
  String get removeFromHistoryAction;

  /// Home's "Synced from Trakt" row: in a synced card's menu, after View details, the action that removes the title's progress from the person's Trakt account, after a confirm. The Delete key picks it too. In sentence case, as the menu's other action is. "Trakt" is a service's name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Remove from Trakt'**
  String get removeFromTraktAction;

  /// Home: the title of the row of titles the person paused on any device, as their Trakt account lists them, between Continue watching and the provider rows. "Trakt" is a service's name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Synced from Trakt'**
  String get syncedFromTrakt;

  /// Home's "Synced from Trakt" row: the heading of the alert that a synced card's Remove from Trakt opens, which asks before the title's progress is removed from the person's Trakt account. The placeholder is the title's name. Under it are Cancel and Remove. "Trakt" is a service's name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Remove {title} from Trakt?'**
  String removeFromTraktTitle(String title);

  /// Home's "Synced from Trakt" row: the line under "Remove … from Trakt?" in the alert that a synced card's Remove from Trakt opens, saying what is removed, the title's progress on every device that syncs with the person's Trakt account, and what stays, the watch history on this device. "Trakt" is a service's name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'This removes its progress from your Trakt account, on every device that syncs with it. Your history on this device stays.'**
  String get removeFromTraktBody;

  /// Home's "Synced from Trakt" row: a short error, in a toast, when Trakt didn't remove a title the person asked to remove from their Trakt account, as when the device is offline. The title stays in the row. "Trakt" is a service's name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove from Trakt'**
  String get syncedRemoveFailed;

  /// Search: the line under the heading of a section's View all page, a grid of every title one provider found for a search, the heading being the provider's name. The placeholder is the search's query, as the person typed it, in curly quotation marks.
  ///
  /// In en, this message translates to:
  /// **'Results for “{query}”'**
  String searchResultsFor(String query);

  /// Search: the second pill beside the search field while a search asks every provider, and the first row of the list of providers it opens.
  ///
  /// In en, this message translates to:
  /// **'All providers'**
  String get searchScopeAll;

  /// Search: the second pill beside the search field while a search asks one provider alone; it opens the list of providers. The placeholder is that provider's name, as its extension gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'Only {provider}'**
  String searchOnlyProvider(String provider);

  /// Search: the name and tooltip of the × button at the end of the search field, which empties the field and keeps the results of the last search shown.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get searchClearQuery;

  /// Search: in a provider's status chip, after the provider's name, while its search still runs: the one character of an ellipsis, …, the same in every language.
  ///
  /// In en, this message translates to:
  /// **'…'**
  String get searchChipPending;

  /// Search: in a provider's status chip, after the provider's name, when its search found nothing: a middle dot, then "none". Its section isn't shown.
  ///
  /// In en, this message translates to:
  /// **'· none'**
  String get searchChipNone;

  /// Search: in a provider's status chip, after the provider's name, when its search failed and running it again can't help, as when the provider isn't loaded: "failed" alone, with no Retry.
  ///
  /// In en, this message translates to:
  /// **'failed'**
  String get searchChipFailed;

  /// Search: in a provider's status chip, after the provider's name, when its search failed: "failed", a middle dot, then "Retry". The chip is a button that runs that provider's search again.
  ///
  /// In en, this message translates to:
  /// **'failed · Retry'**
  String get searchChipFailedRetry;

  /// Search: in a provider's status chip, after the provider's name, when its search stopped before it finished, with some titles found: how many titles, a middle dot, then "Retry". The chip is a button that runs that provider's search again. The placeholder is the number of titles.
  ///
  /// In en, this message translates to:
  /// **'{count} · Retry'**
  String searchChipCutShortRetry(int count);

  /// Search: what a screen reader says for a provider's status chip when its search found titles: the provider's name, then how many titles. The first placeholder is the provider's name, as its extension gives it, never translated; the second the number of titles.
  ///
  /// In en, this message translates to:
  /// **'{provider}, {count, plural, =1{{count} result} other{{count} results}}'**
  String searchChipLabelResults(String provider, int count);

  /// Search: what a screen reader says for a provider's status chip while its search still runs. The placeholder is the provider's name, as its extension gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'{provider}, searching'**
  String searchChipLabelSearching(String provider);

  /// Search: what a screen reader says for a provider's status chip when its search found nothing. The placeholder is the provider's name, as its extension gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'{provider}, nothing found'**
  String searchChipLabelNone(String provider);

  /// Search: what a screen reader says for a provider's status chip when its search failed and can't be run again, as when the provider isn't loaded. The placeholder is the provider's name, as its extension gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'{provider}, couldn\'t search'**
  String searchChipLabelFailed(String provider);

  /// Search: what a screen reader says for a provider's status chip when its search failed. The chip is a button that runs the search again, which the last words say. The placeholder is the provider's name, as its extension gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'{provider}, couldn\'t search. Retry'**
  String searchChipLabelFailedRetry(String provider);

  /// Search: what a screen reader says for a provider's status chip when its search stopped before it finished, with some titles found: the provider's name, how many titles so far, then that the chip, a button, runs the search again. The first placeholder is the provider's name, as its extension gives it, never translated; the second the number of titles.
  ///
  /// In en, this message translates to:
  /// **'{provider}, {count, plural, =1{{count} result} other{{count} results}} so far. Retry'**
  String searchChipLabelCutShortRetry(String provider, int count);

  /// Search: in a provider's section of results, after the provider's name in its header, in lighter text: how many titles the section holds. The placeholder is the number of titles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} result} other{{count} results}}'**
  String searchSectionResults(int count);

  /// Search: under a title's poster in a section of results, the word for a live stream's type, alone or before its year, as "Movie" and "Series" are for theirs. Sentence case, not a badge's capitals.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get searchTypeLive;

  /// Search: under a title's poster in a section of results: its type, a middle dot, then its year, as in "Series · 2025". The first placeholder is the type's word (Movie, Series, Anime or Live), already translated; the second the year in digits, as it is.
  ///
  /// In en, this message translates to:
  /// **'{type} · {year}'**
  String searchHitCaption(String type, String year);

  /// Search: the title of the empty state under the search field before any search, while there are no recent searches and no suggestions to show. It invites the person to search across the providers of their extensions.
  ///
  /// In en, this message translates to:
  /// **'Search your providers'**
  String get searchIdleTitle;

  /// Search: the title of the empty state when a search found nothing in any provider searched. The placeholder is the search's query, as the person typed it, in curly quotation marks.
  ///
  /// In en, this message translates to:
  /// **'No results for “{query}”'**
  String searchNoResultsFor(String query);

  /// Search: the button of the empty state when a search narrowed to one provider found nothing there: it runs the same search across every provider.
  ///
  /// In en, this message translates to:
  /// **'Search all providers'**
  String get searchAllProviders;

  /// Search: the title of the empty state when a search found no results and a provider's search failed, as when its site took too long or couldn't be reached. A line under it may say why, and a Retry button runs the failed searches again.
  ///
  /// In en, this message translates to:
  /// **'Search didn\'t work'**
  String get searchFailedTitle;

  /// Search: the heading over the titles TMDB suggests for what the person is typing, in the panel under the search field, below their recent searches. The panel sets it in capitals.
  ///
  /// In en, this message translates to:
  /// **'Suggestions'**
  String get searchSuggestions;

  /// Search: the button beside the Recent searches heading in the panel under the search field, and the confirming button of the question it asks: it removes every recent search.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get searchClearRecents;

  /// Search: the title of the question asked before every recent search is removed. Its buttons are Cancel and Clear.
  ///
  /// In en, this message translates to:
  /// **'Clear recent searches?'**
  String get searchClearRecentsTitle;

  /// Search: the line under the question asked before every recent search is removed. Search and Explore's search share one list of recent searches, so clearing it clears both.
  ///
  /// In en, this message translates to:
  /// **'They\'re cleared from Search and from Explore\'s search too.'**
  String get searchClearRecentsBody;

  /// Search: what a screen reader says, and the tooltip, for the arrow at the end of a suggested title in the panel under the search field. It puts the title in the search field without searching, so the person can change it first. The placeholder is the suggested title, as TMDB gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'Put {title} in the search field'**
  String searchFillSuggestion(String title);

  /// Search on a TV: the line at the end of the recent searches, in the panel beside the on-screen letter grid. Selecting it asks whether to remove every recent search, as the Clear button beside the Recent searches heading does elsewhere.
  ///
  /// In en, this message translates to:
  /// **'Clear recent searches'**
  String get clearRecentSearches;

  /// Search on a TV: a caption under the search field, shown while pressing the remote's Back button would empty the field and clear the search's results instead of leaving Search.
  ///
  /// In en, this message translates to:
  /// **'Back clears the search'**
  String get searchBackClears;

  /// The on-screen letter grid a TV types with, one key at a time, using the remote: the word on the key that types a space, and what a screen reader says for it. Keep it short: the key is as wide as three letters.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get letterGridSpace;

  /// The on-screen letter grid a TV types with, one key at a time, using the remote: what a screen reader says for the key that deletes the last letter typed. The key shows a symbol, not this word.
  ///
  /// In en, this message translates to:
  /// **'Backspace'**
  String get letterGridBackspace;

  /// The on-screen letter grid a TV types with, one key at a time, using the remote: what a screen reader says for the key that opens the device's own keyboard, for the letters and scripts the grid doesn't have. The key shows a symbol, not this word.
  ///
  /// In en, this message translates to:
  /// **'System keyboard'**
  String get letterGridKeyboard;

  /// Explore: the button in the header that opens the filters, and the title of the sheet or panel it opens, where a genre, a year, a rating and the language are picked. How many filters are on is drawn after it by the app, not written in this text.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get exploreFilters;

  /// Explore: what a screen reader says for the Filters button in the header while filters are on. The placeholder is how many of the genre, the year and the rating are on, 1 to 3.
  ///
  /// In en, this message translates to:
  /// **'Filters, {count} active'**
  String exploreFiltersActive(int count);

  /// Explore's filters: the first tab of the sheet or panel the Filters button opens, listing the genres titles can be filtered by.
  ///
  /// In en, this message translates to:
  /// **'Genre'**
  String get exploreGenre;

  /// Explore's filters: the second tab of the sheet or panel the Filters button opens, listing the years titles can be filtered by.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get exploreYear;

  /// Explore's filters: the third tab of the sheet or panel the Filters button opens, listing the least ratings, in stars, titles can be filtered by.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get exploreRating;

  /// Explore's filters, in Anime mode: the last tab of the sheet or panel the Filters button opens, which picks the language anime titles are shown in: English, Romaji or Native.
  ///
  /// In en, this message translates to:
  /// **'Title language'**
  String get exploreTitleLanguage;

  /// Explore's filters: the first line of the Genre tab, which takes the genre filter off.
  ///
  /// In en, this message translates to:
  /// **'Any genre'**
  String get exploreAnyGenre;

  /// Explore's filters: the first line of the Year tab, which takes the year filter off.
  ///
  /// In en, this message translates to:
  /// **'Any year'**
  String get exploreAnyYear;

  /// Explore's filters: the first line of the Rating tab, which takes the rating filter off.
  ///
  /// In en, this message translates to:
  /// **'Any rating'**
  String get exploreAnyRating;

  /// Explore: a line of the filters' Rating tab, and the chip under the header while that rating is picked: titles rated this many stars or more, out of 10. The placeholder is a whole number of stars, 5 to 9.
  ///
  /// In en, this message translates to:
  /// **'{rating}+ stars'**
  String exploreRatingAtLeast(int rating);

  /// Explore, in TMDB mode: the chip under the header while the Explore language isn't English, naming the language titles are filtered by, the one they were made in. Its × sets English again. The placeholder is the language's name in English, as "Kannada", never translated.
  ///
  /// In en, this message translates to:
  /// **'Language: {language}'**
  String exploreLanguageChip(String language);

  /// Explore, in Anime mode: the chip under the header naming the language anime titles are shown in. It has no ×: the language is changed in the filters' last tab. "Lang" is short for language, to keep the chip short. The placeholder is the language's word, English, Romaji or Native, already translated.
  ///
  /// In en, this message translates to:
  /// **'Title lang: {language}'**
  String exploreTitleLanguageChip(String language);

  /// Explore: the button that takes off the genre, the year and the rating at once, at the end of the chips under the header and at the foot of the filters' sheet or panel. The language stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get exploreClear;

  /// Explore's filters: the button at the foot of the sheet or panel that closes it. What was picked applies as it closes.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get exploreDone;

  /// Explore: what a screen reader says for the × on a filter's chip under the header, which takes that filter off.
  ///
  /// In en, this message translates to:
  /// **'Remove filter'**
  String get exploreRemoveFilter;

  /// Explore, in Anime mode: a line of the filters' Title language tab, and the word in the title language's chip under the header, for anime titles in Japanese written in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Romaji'**
  String get exploreTitleRomaji;

  /// Explore, in Anime mode: a line of the filters' Title language tab, and the word in the title language's chip under the header, for anime titles in their own script, as Japanese is written.
  ///
  /// In en, this message translates to:
  /// **'Native'**
  String get exploreTitleNative;

  /// Explore, in TMDB mode: the title of the row of TV shows trending on TMDB (The Movie Database) this week, and of the page its View all opens.
  ///
  /// In en, this message translates to:
  /// **'Trending TV shows'**
  String get exploreTrendingTvShows;

  /// Explore, in TMDB mode: the title of the row of TV shows with an episode airing today, and of the page its View all opens.
  ///
  /// In en, this message translates to:
  /// **'Airing today'**
  String get exploreAiringToday;

  /// Explore, in Anime mode: the title of the row of anime trending on AniList right now, and of the page its View all opens. A page of TMDB's films and series trending today, which a link can open though no row shows it, takes it as its title too, so it must not say anime.
  ///
  /// In en, this message translates to:
  /// **'Trending right now'**
  String get exploreAnimeTrending;

  /// Explore, in Anime mode: the title of the row of anime that started airing most recently, still airing or finished, and of the page its View all opens.
  ///
  /// In en, this message translates to:
  /// **'Recently started'**
  String get exploreAnimeAiredRecently;

  /// Explore, in Anime mode: the title of the row of the best-rated anime of this season, and of the page its View all opens. Anime is scheduled by seasons, each a quarter of the year.
  ///
  /// In en, this message translates to:
  /// **'Top of the season'**
  String get exploreAnimeTopSeason;

  /// Explore, in Anime mode: the title of the row of the best-rated anime of the season before this one, and of the page its View all opens.
  ///
  /// In en, this message translates to:
  /// **'Best of last season'**
  String get exploreAnimeBestLastSeason;

  /// Explore, in TMDB mode, when the app has no TMDB (The Movie Database) key: the heading of the page. The line under it says Anime needs none, and its button opens Anime mode.
  ///
  /// In en, this message translates to:
  /// **'Explore needs a TMDB key'**
  String get exploreNeedsTmdbKey;

  /// Explore, in TMDB mode, when the app has no TMDB key or TMDB refused it: the line under the heading. Anime mode's titles come from AniList, which needs no key; the button under the line opens it.
  ///
  /// In en, this message translates to:
  /// **'Movies and series come from TMDB. Anime and Stremio need no key.'**
  String get exploreNeedsTmdbKeyHint;

  /// Explore: the line in place of a row's titles when the row couldn't be loaded, under the row's title and before a Retry button. Where the reason is known, such as no connection or no answer in time, its own line shows instead.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this row'**
  String get exploreRowFailed;

  /// Explore: the heading of the page when it couldn't be loaded. Under it is one line saying why, such as "You're offline", then a Retry button.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load Explore'**
  String get exploreLoadFailed;

  /// Explore, on a desktop: the end of the line shown when the pointer rests on a title's poster in a TMDB row, after its type and year: its rating, a star then the score out of 10, as "★ 7.4". The placeholder is the score with one decimal, as it is.
  ///
  /// In en, this message translates to:
  /// **'★ {score}'**
  String exploreRated(String score);

  /// Under an anime's details on its title page, where Play would be, when TMDB (The Movie Database) couldn't be reached because a network or a region blocks it, so the anime opened from AniList's own details: its sources are found by TMDB's ids. Worded as "This anime isn't linked to TMDB, so no sources can be found" is.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach TMDB, so no sources can be found'**
  String get titleTmdbUnreachable;

  /// Badge on a source's card in the sources list: a torrent the person's debrid service already holds, so it starts at once. One short word: it stands beside the quality and 'Torrent'.
  ///
  /// In en, this message translates to:
  /// **'Cached'**
  String get sourcesCached;

  /// Badge on a source's card in the sources list: picking it opens another app, such as a streaming service's, instead of playing here. Keep it about as short as 'Torrent'.
  ///
  /// In en, this message translates to:
  /// **'Opens app'**
  String get sourcesOpensApp;

  /// Library: the name of its third tab, beside Downloads and Bookmarks: the titles the person has watched. One short word: three tabs share a narrow phone's width.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get libraryHistory;

  /// Library, on its Downloads tab while nothing is downloaded: the line under the heading "No downloads yet".
  ///
  /// In en, this message translates to:
  /// **'Movies and episodes you download play here, even offline.'**
  String get libraryNoDownloadsHint;

  /// Library, on its Bookmarks tab while nothing is bookmarked: the heading. A line on how to bookmark and the button "Explore titles" are under it.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet'**
  String get libraryNoBookmarks;

  /// Library, on its Bookmarks tab while nothing is bookmarked: the line under the heading "No bookmarks yet".
  ///
  /// In en, this message translates to:
  /// **'Bookmark a title from its details page and it shows up here.'**
  String get libraryNoBookmarksHint;

  /// Library, on its History tab while nothing has been watched: the heading.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get libraryNoHistory;

  /// Library, on its History tab while nothing has been watched: the line under the heading "Nothing here yet".
  ///
  /// In en, this message translates to:
  /// **'What you watch shows up here.'**
  String get libraryNoHistoryHint;

  /// Library, on its Downloads tab when the list of downloads couldn't be read from the device: the heading, over a Retry button.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your downloads'**
  String get libraryDownloadsFailed;

  /// Library, on its Bookmarks tab when the bookmarks couldn't be read from the device: the heading, over a Retry button.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your bookmarks'**
  String get libraryBookmarksFailed;

  /// Library, on its History tab when the watch history couldn't be read from the device: the heading, over a Retry button.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your history'**
  String get libraryHistoryFailed;

  /// Home's hero: what a screen reader calls the bookmark button, before it says that the button is on or off, and on a desktop the words on the button too, beside Play. It stays the same while the round button's tooltip changes between Add to bookmarks and Remove from bookmarks. As short as can be.
  ///
  /// In en, this message translates to:
  /// **'Bookmark'**
  String get bookmark;

  /// Settings, General, on desktops only: the line under "Full screen mode", on and off alike, since the switch beside it says which. "TV layout" is the player's layout for a television: large controls that a remote or the arrow keys can reach. The rest of the app stays as it is.
  ///
  /// In en, this message translates to:
  /// **'The app fills the screen and the player uses its TV layout, for a computer plugged into a television.'**
  String get settingsFullScreenLine;

  /// Settings, the list of its sections: the line under General, naming what is inside: the app's language, the tab it starts in, and whether it records what is watched.
  ///
  /// In en, this message translates to:
  /// **'Language, start tab, watch history'**
  String get settingsGeneralLine;

  /// Settings, General, Language: the first choice, which follows the device's own language. The line under it is that language by its own name, such as "English".
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get settingsSystemDefault;

  /// Settings, General: the line under Record watch history while it is on. "Continue watching" is the row of that name on Home, which is made from the history. The switch beside it says that it is on; while it is off the line is "Disabled".
  ///
  /// In en, this message translates to:
  /// **'Powers Continue watching'**
  String get settingsWatchHistoryOn;

  /// Search: in a provider's status chip, after the provider's name, while the site its titles come from is being checked for bots, or needs the person to pass its check: until then its search can't bring any. As short as "failed".
  ///
  /// In en, this message translates to:
  /// **'site check'**
  String get searchChipSiteCheck;

  /// Search: what a screen reader says for a provider's status chip while the site its titles come from is being checked for bots, or needs the person to pass its check. The placeholder is the provider's name, as its extension gives it, never translated.
  ///
  /// In en, this message translates to:
  /// **'{provider}, waiting for a site check'**
  String searchChipLabelSiteCheck(String provider);

  /// Search, and a title's Available sources: a site's row, while its bot check is tried automatically. As checkStateChecking, without the seconds.
  ///
  /// In en, this message translates to:
  /// **'Checking automatically…'**
  String get searchCheckStateChecking;

  /// Search, and a title's Available sources: a site's row, from the press on Verify until its check's page has closed. As checkStateOpening, without the seconds.
  ///
  /// In en, this message translates to:
  /// **'Opening the check…'**
  String get searchCheckStateOpening;

  /// On the best source's card in the sources list, in the place where other cards say Play: pressing it opens the source in another app, such as a streaming service's.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get sourcesOpen;

  /// At the end of a torrent's card in the sources list, where other cards show how the test of their source went: it plays from other people's devices (peer to peer), so there is nothing to test. As short as in English: most languages write P2P.
  ///
  /// In en, this message translates to:
  /// **'P2P'**
  String get sourcesPeerToPeer;

  /// Why an extension gave no answer, said under or beside its name: its website shows a page that refuses the connection itself, which nobody can pass. VPNs and some networks meet such pages. The placeholder is the website's host.
  ///
  /// In en, this message translates to:
  /// **'{host} blocked this connection; try without a VPN'**
  String extensionFailedBlocked(String host);

  /// Why an extension gave no answer, said under or beside its name: its website answered with an error number of the web (HTTP), such as 503. The placeholders are the website's host and the number, as it is.
  ///
  /// In en, this message translates to:
  /// **'{host} answered with error {status}'**
  String extensionFailedHttp(String host, String status);

  /// Why an extension gave nothing, said under or beside its name: it has no links for titles of this kind (for films, say, when it only has shows), or doesn't know the title's ids, so it was not asked. No failure: there is no Retry button beside it.
  ///
  /// In en, this message translates to:
  /// **'It doesn\'t handle this kind of title'**
  String get extensionNotHandled;

  /// The title of the sources panel when only one system is on. The placeholder is its name, "Stremio" or "Nuvio", as it is. "Sources" alone is the title when both are on.
  ///
  /// In en, this message translates to:
  /// **'{system} Sources'**
  String sourcesOfSystem(String system);

  /// In the sources panel, which lists every source of a film or an episode. While Stremio's add-ons are asked for sources. A count can follow it, as in "Asking add-ons… 1/3".
  ///
  /// In en, this message translates to:
  /// **'Asking add-ons…'**
  String get sourcesAsking;

  /// In the sources panel, which lists every source of a film or an episode. While add-ons and scrapers are both asked for sources. A count can follow it, as in "Searching for sources… 3/7".
  ///
  /// In en, this message translates to:
  /// **'Searching for sources…'**
  String get sourcesSearchingLinks;

  /// In the sources panel, which lists every source of a film or an episode. What came of asking the add-ons: how many sources, and how many add-ons gave any.
  ///
  /// In en, this message translates to:
  /// **'{links, plural, =1{{links} source} other{{links} sources}} from {addons, plural, =1{{addons} add-on} other{{addons} add-ons}}'**
  String sourcesFromAddons(int links, int addons);

  /// In the sources panel, which lists every source of a film or an episode. How many sources were found, while they are being tested. The count can be 0.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} source found} other{{count} sources found}}'**
  String sourcesFound(int count);

  /// In the sources panel, which lists every source of a film or an episode. How many sources there are, or how many one add-on or scraper gave, beside its name.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} source} other{{count} sources}}'**
  String sourcesCount(int count);

  /// In the sources panel, which lists every source of a film or an episode. How many sources there are, and how many of them a test found not to work.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} source} other{{count} sources}}, {unavailable} unavailable'**
  String sourcesCountUnavailable(int count, int unavailable);

  /// In the sources panel, which lists every source of a film or an episode. How many sources a test found to work, when none failed.
  ///
  /// In en, this message translates to:
  /// **'{count} working'**
  String sourcesWorking(int count);

  /// In the sources panel, which lists every source of a film or an episode. How many sources a test found to work, and how many not.
  ///
  /// In en, this message translates to:
  /// **'{working} working, {unavailable} unavailable'**
  String sourcesWorkingUnavailable(int working, int unavailable);

  /// In the sources panel, which lists every source of a film or an episode. The line that opens and closes the list of sources a test found not to work.
  ///
  /// In en, this message translates to:
  /// **'{count} unavailable'**
  String sourcesUnavailable(int count);

  /// In the sources panel, which lists every source of a film or an episode. The heading over the best source, drawn in capitals in languages that have them.
  ///
  /// In en, this message translates to:
  /// **'Top pick'**
  String get sourcesTopPick;

  /// In the sources panel, which lists every source of a film or an episode. The heading over the sources after the best one.
  ///
  /// In en, this message translates to:
  /// **'Ready to play ({count})'**
  String sourcesReady(int count);

  /// In the sources panel, which lists every source of a film or an episode. A chip that leaves only the sources a test found to work. As short as "1080p+".
  ///
  /// In en, this message translates to:
  /// **'Tested'**
  String get sourcesTested;

  /// In the sources panel, which lists every source of a film or an episode. A chip that leaves only the sources that play straight from a web address, beside "Torrent" and "Opens app". One short word.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get sourcesDirect;

  /// In the sources panel, which lists every source of a film or an episode. Beside the name of an add-on or a scraper that answered and has none.
  ///
  /// In en, this message translates to:
  /// **'No sources for this title'**
  String get sourcesNoneForTitle;

  /// In the sources panel, which lists every source of a film or an episode. Beside the name of an add-on or a scraper that has not answered yet.
  ///
  /// In en, this message translates to:
  /// **'Waiting…'**
  String get sourcesWaiting;

  /// On a source's card in the sources panel: its server refused the test of it. The placeholder is the error number of the web (HTTP), as it is.
  ///
  /// In en, this message translates to:
  /// **'Blocked ({status})'**
  String sourcesBlocked(int status);

  /// On a source's card in the sources panel: its server no longer has it. The placeholder is the error number of the web (HTTP), as it is.
  ///
  /// In en, this message translates to:
  /// **'Not found ({status})'**
  String sourcesNotFound(int status);

  /// On a source's card in the sources panel: its server could not be reached when the source was tested.
  ///
  /// In en, this message translates to:
  /// **'Unreachable'**
  String get sourcesUnreachable;

  /// On a source's card in the sources panel: its server took too long to answer when the source was tested.
  ///
  /// In en, this message translates to:
  /// **'Timed out'**
  String get sourcesTimedOut;

  /// In the sources panel, which lists every source of a film or an episode. The button under "No sources match the current filters.", which switches every chip off.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get sourcesClearFilters;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when nobody could be asked: some add-ons have only lists of titles, and those can be on. A button under it opens Extensions.
  ///
  /// In en, this message translates to:
  /// **'No add-on or scraper that finds sources is switched on. Add one in Extensions.'**
  String get sourcesEmptyNoneOn;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when the title has no ID that add-ons or scrapers can be asked by. Worded as "This anime isn't linked to TMDB, so no sources can be found" is.
  ///
  /// In en, this message translates to:
  /// **'This title has no TMDB or IMDb ID, so no sources can be found'**
  String get sourcesEmptyNoId;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when the add-ons are for other kinds of title, for shows say, and this is a film.
  ///
  /// In en, this message translates to:
  /// **'None of your add-ons have sources for this kind of title.'**
  String get sourcesEmptyNotHandledAddons;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when the scrapers are for other kinds of title, for shows say, and this is a film.
  ///
  /// In en, this message translates to:
  /// **'None of your scrapers have sources for this kind of title.'**
  String get sourcesEmptyNotHandledScrapers;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when the add-ons and the scrapers are for other kinds of title, for shows say, and this is a film.
  ///
  /// In en, this message translates to:
  /// **'None of your add-ons or scrapers have sources for this kind of title.'**
  String get sourcesEmptyNotHandledBoth;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when every add-on answered and has none.
  ///
  /// In en, this message translates to:
  /// **'No add-on returned sources for this title.'**
  String get sourcesEmptyNothingFoundAddons;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when every add-on and scraper answered and has none.
  ///
  /// In en, this message translates to:
  /// **'No add-on or scraper returned sources for this title.'**
  String get sourcesEmptyNothingFoundBoth;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when no add-on answered, each for a reason of its own.
  ///
  /// In en, this message translates to:
  /// **'Every add-on failed. Check your connection or update your add-ons.'**
  String get sourcesEmptyAllFailedAddons;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when no add-on and no scraper answered, each for a reason of its own.
  ///
  /// In en, this message translates to:
  /// **'Every add-on and scraper failed. Check your connection or update your extensions.'**
  String get sourcesEmptyAllFailedBoth;

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when some add-ons failed and the others have none.
  ///
  /// In en, this message translates to:
  /// **'No sources found. {failed} of {total} add-ons failed.'**
  String sourcesEmptySomeFailedAddons(int failed, int total);

  /// In the sources panel, which lists every source of a film or an episode. Shown in place of the sources when some add-ons and scrapers failed and the others have none.
  ///
  /// In en, this message translates to:
  /// **'No sources found. {failed} of {total} add-ons and scrapers failed.'**
  String sourcesEmptySomeFailedBoth(int failed, int total);

  /// A short message that pops up once a title's bookmark was removed: on Library's Bookmarks tab, where off a TV the button "Undo" follows it, and from the menu of a title's card elsewhere, where nothing on the card shows it.
  ///
  /// In en, this message translates to:
  /// **'Removed from bookmarks'**
  String get bookmarkRemoved;

  /// Library: the button of a short message such as "Removed from bookmarks". It brings back what was just removed.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get libraryUndo;

  /// Library: the text of a message whose heading is a title's name. A bookmark or a title of the watch history was pressed, and nothing installed knows how to open it. The buttons are "Close", "Remove" and "Search", which searches for the title's name.
  ///
  /// In en, this message translates to:
  /// **'This title can\'t be opened from here.'**
  String get libraryCantOpen;

  /// Library: a message when a bookmark, a title of the watch history or the whole history could not be removed, as when the device is out of space. Nothing was removed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove it. Try again.'**
  String get libraryRemoveFailed;

  /// Library: the text of a message whose heading is a title's name. A bookmark or a title of the watch history was pressed soon after the app started, and the extension that opens it may still be loading. The button is "Close".
  ///
  /// In en, this message translates to:
  /// **'Extensions are still loading. Try again in a moment.'**
  String get libraryStillLoading;

  /// Library, on its History tab: the name of the list, in the bar over it, beside a button "Clear all".
  ///
  /// In en, this message translates to:
  /// **'Watch history'**
  String get historyTitle;

  /// Library, on its History tab: a line over the titles that were watched, or under "Nothing here yet", while the person has switched Record watch history off in Settings.
  ///
  /// In en, this message translates to:
  /// **'Watch history is off, so nothing new is added.'**
  String get historyOff;

  /// Library, Downloads: the name of the list, in the bar over it, beside its buttons, while anything in it is not finished.
  ///
  /// In en, this message translates to:
  /// **'Download queue'**
  String get libraryDownloadQueue;

  /// Library, Downloads: the heading over the downloads that are not finished, those that failed too. The other heading is "Downloaded".
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get libraryInProgress;

  /// Library, Downloads: how many are downloading now. One part of the line beside "In progress", whose parts are joined by a dot.
  ///
  /// In en, this message translates to:
  /// **'{count} downloading'**
  String libraryCountDownloading(int count);

  /// Library, Downloads: how many wait for their turn. A part of the line beside "In progress".
  ///
  /// In en, this message translates to:
  /// **'{count} queued'**
  String libraryCountQueued(int count);

  /// Library, Downloads: how many have stopped by themselves and go on by themselves, as when there is no network. A part of the line beside "In progress".
  ///
  /// In en, this message translates to:
  /// **'{count} waiting'**
  String libraryCountWaiting(int count);

  /// Library, Downloads: how many the person has paused. A part of the line beside "In progress".
  ///
  /// In en, this message translates to:
  /// **'{count} paused'**
  String libraryCountPaused(int count);

  /// Library, Downloads: how many have failed. A part of the line beside "In progress", and of the line under the name of a show, after its number of episodes.
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String libraryCountFailed(int count);

  /// Library, Downloads: how many episodes of a show are finished, while others are not. A part of the line under its name, after its number of episodes.
  ///
  /// In en, this message translates to:
  /// **'{count} done'**
  String libraryCountDone(int count);

  /// Library, Downloads: how one download stands: it waits for its turn.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get libraryStatusQueued;

  /// Library, Downloads: how one download stands: its turn has come, and nothing has arrived yet.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get libraryStatusStarting;

  /// Library, Downloads: how one download stands: it has stopped by itself, as when there is no network, and goes on by itself.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get libraryStatusWaiting;

  /// Library, Downloads: why a download failed or waits, after "Failed" and a dot: the device is full.
  ///
  /// In en, this message translates to:
  /// **'Not enough space'**
  String get libraryReasonNoSpace;

  /// Library, Downloads: why a download failed or waits, after "Failed" and a dot: there is no network, or the site cut the connection.
  ///
  /// In en, this message translates to:
  /// **'The connection was lost'**
  String get libraryReasonConnection;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: the app may not save files there.
  ///
  /// In en, this message translates to:
  /// **'No access to the folder'**
  String get libraryReasonNoAccess;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: the site refuses the link.
  ///
  /// In en, this message translates to:
  /// **'The link no longer works'**
  String get libraryReasonLink;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: it was one of several episodes started at once, and no source has a link for it.
  ///
  /// In en, this message translates to:
  /// **'No source found'**
  String get libraryReasonNoLink;

  /// Library, Downloads: how a download stands whose link no longer works, while the app looks for another one. Also in its dialog.
  ///
  /// In en, this message translates to:
  /// **'Finding a new link'**
  String get libraryFindsLink;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: a live or a protected stream, say.
  ///
  /// In en, this message translates to:
  /// **'This kind can\'t be saved'**
  String get libraryReasonUnsupported;

  /// Library, Downloads: on the row of a finished download whose file is not there any more, on two lines at most, and in a message when it is played.
  ///
  /// In en, this message translates to:
  /// **'File not found. It was moved or deleted.'**
  String get libraryFileGone;

  /// Library, Downloads: on the row of a finished download whose folder cannot be read now, on two lines at most, and in a message when it is played. The file may still be there.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach its folder. Is the card or drive connected?'**
  String get libraryFileOutOfReach;

  /// Library, Downloads: which episode of a show a download is, as "S2 E5: The Ash Road". {number} is "S2 E5", or "E5" without a season.
  ///
  /// In en, this message translates to:
  /// **'{number}: {name}'**
  String libraryEpisodeNamed(String number, String name);

  /// Library, Downloads: the name of the arrow on a show that shows its downloaded episodes under it.
  ///
  /// In en, this message translates to:
  /// **'Show episodes'**
  String get libraryShowEpisodes;

  /// Library, Downloads: the name of the arrow on a show that hides its downloaded episodes again.
  ///
  /// In en, this message translates to:
  /// **'Hide episodes'**
  String get libraryHideEpisodes;

  /// Library, Downloads: how much of a download has arrived, and how large it is, as "800 MB / 6.4 GB".
  ///
  /// In en, this message translates to:
  /// **'{received} / {total}'**
  String libraryArrived(String received, String total);

  /// As libraryArrived, when how large it is can only be guessed: "800 MB / about 6.4 GB". Keep it short: it shares a phone's line with the speed.
  ///
  /// In en, this message translates to:
  /// **'{received} / about {total}'**
  String libraryArrivedAbout(String received, String total);

  /// A size in gigabytes, of 1,000 megabytes each.
  ///
  /// In en, this message translates to:
  /// **'{size} GB'**
  String librarySizeGb(String size);

  /// A size in megabytes.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String librarySizeMb(String size);

  /// How large a download will be, when that can only be guessed: "About 1.9 GB".
  ///
  /// In en, this message translates to:
  /// **'About {size}'**
  String librarySizeAbout(String size);

  /// Settings on a wide window or a TV, the list of its sections: the caption over the first group: General, the player and the subtitles, so how the app looks and plays. On a phone the title of Settings stands there instead.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get settingsGroupPreferences;

  /// Settings, the list of its sections: the caption over the last group: the app's own data, the developer options, and About.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get settingsGroupApp;

  /// Settings, the list of its sections: the line under SkyStream's extensions, naming what is inside. A repository is a list of extensions that a person adds by its address.
  ///
  /// In en, this message translates to:
  /// **'Repositories and their extensions'**
  String get settingsSkystreamLine;

  /// Settings, the list of its sections: the line under Nuvio's plugins, naming what is inside: scrapers, small programs that look for links to play a title from.
  ///
  /// In en, this message translates to:
  /// **'Scrapers that find sources'**
  String get settingsNuvioLine;

  /// Settings, the list of its sections: the line under Stremio's add-ons, naming what they bring: lists of titles to browse, links to play, and subtitles.
  ///
  /// In en, this message translates to:
  /// **'Catalogs, sources and subtitles'**
  String get settingsStremioLine;

  /// Settings, the list of its sections: the line under App data & developer, naming what is inside.
  ///
  /// In en, this message translates to:
  /// **'Developer options'**
  String get settingsAppLine;

  /// Settings, the list of its sections: the line under About, naming what is inside: who makes the app, its Discord and Telegram, and the version. "Developer" is a person.
  ///
  /// In en, this message translates to:
  /// **'Developer, community, version'**
  String get settingsAboutLine;

  /// A short message at the edge of the screen, in Settings, when a change couldn't be written to the device's storage, as when it is full: the change is in effect now, and is lost once the app is closed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save this. It stays until you close the app.'**
  String get settingsNotSaved;

  /// Settings, a section and its page: SkyStream's own extensions, which provide what there is to watch, and the repositories they come from. 'SkyStream' is the app's name and is never translated.
  ///
  /// In en, this message translates to:
  /// **'SkyStream providers'**
  String get settingsSkystream;

  /// Settings, a section and its page: what the app keeps on the device, resetting it, and the developer options.
  ///
  /// In en, this message translates to:
  /// **'App data & developer'**
  String get settingsApp;

  /// What a link is called when its provider gave it no name of its own: its place among the links the provider sent, counted from 1.
  ///
  /// In en, this message translates to:
  /// **'Source {number}'**
  String sourceNumber(int number);

  /// Library, Downloads: the button that lets the person pick several downloads, and the same in the menu of one.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get librarySelect;

  /// Library, Downloads, while picking: how many are picked. A heading, and a screen reader hears it when it changes.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String librarySelectedCount(int count);

  /// Library, Downloads, while picking: what a screen reader says of a show of which some episodes are picked, and not all.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {count} selected'**
  String librarySelectedOf(int selected, int count);

  /// Library, Downloads, while picking: picks every download.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get librarySelectAll;

  /// Library, Downloads, while picking: picks none of the downloads any more, once all are picked.
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get libraryDeselectAll;

  /// Library, Downloads, while picking: the name of the × that ends the picking and changes nothing.
  ///
  /// In en, this message translates to:
  /// **'Cancel selection'**
  String get libraryCancelSelection;

  /// Library, Downloads, while picking: in the menu of a download, ends the picking and changes nothing.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get librarySelectDone;

  /// Library, Downloads, while picking: deletes the picked downloads, after a question.
  ///
  /// In en, this message translates to:
  /// **'Delete selected'**
  String get libraryDeleteSelected;

  /// Library, Downloads, while picking: in the menu of a download, deletes the picked ones, after a question. How many there are.
  ///
  /// In en, this message translates to:
  /// **'Delete {count}'**
  String libraryDeleteCount(int count);

  /// The question before one download is deleted.
  ///
  /// In en, this message translates to:
  /// **'Delete this download?'**
  String get libraryDeleteOne;

  /// The question before several episodes of one show are deleted. Never fewer than 2.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete {count} episode?} other{Delete {count} episodes?}}'**
  String libraryDeleteEpisodes(int count);

  /// The question before several downloads are deleted. Never fewer than 2.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete {count} download?} other{Delete {count} downloads?}}'**
  String libraryDeleteDownloads(int count);

  /// Under the question before a download is deleted: the name of the film, or of the show and its episode. What it frees can follow.
  ///
  /// In en, this message translates to:
  /// **'{name} will be deleted from this device.'**
  String libraryDeleteOneBody(String name);

  /// Under the question before downloads are deleted, and before one without a name is. What it frees can follow.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{It will be deleted from this device.} other{They will be deleted from this device.}}'**
  String libraryDeleteManyBody(int count);

  /// After what will be deleted: how much room that makes on the device, as 1.9 GB.
  ///
  /// In en, this message translates to:
  /// **'That frees {size}.'**
  String libraryDeleteFrees(String size);

  /// Under the question before a download is deleted that isn't finished: the name of the film, or of the show and its episode.
  ///
  /// In en, this message translates to:
  /// **'What has arrived of {name} will be deleted.'**
  String libraryDeletePartBody(String name);

  /// Under the question before downloads are deleted of which none is finished, and before such a one without a name is.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{What has arrived of it will be deleted.} other{What has arrived of them will be deleted.}}'**
  String libraryDeletePartsBody(int count);

  /// The question before downloads are only taken out of the list, since their files are gone or can't be reached. No file is deleted.
  ///
  /// In en, this message translates to:
  /// **'Remove from the list?'**
  String get libraryRemoveQuestion;

  /// Under 'Remove from the list?': why there is nothing to delete. How many downloads it is about.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Its file isn\'t there any more.} other{Their files aren\'t there any more.}}'**
  String libraryRemoveGone(int count);

  /// Under 'Remove from the list?': the card or drive with the file isn't there, so the file is left alone. How many downloads it is about.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Its file can\'t be reached now, so it stays where it is.} other{Their files can\'t be reached now, so they stay where they are.}}'**
  String libraryRemoveOutOfReach(int count);

  /// A question's heading after the system didn't let the app delete a download: the name of the film, or of the show and its episode.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete {name}'**
  String libraryRefusedOne(String name);

  /// A question's heading after the system didn't let the app delete some downloads, or one without a name.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t delete {count} download} other{Couldn\'t delete {count} downloads}}'**
  String libraryRefusedMany(int count);

  /// Under 'Couldn't delete …': what became of the files, whatever the reason was, and what can be done. The buttons are Keep and Remove.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Its file stays where it is. Remove it from the list only?} other{Their files stay where they are. Remove them from the list only?}}'**
  String libraryRefusedBody(int count);

  /// The button beside Remove under 'Couldn't delete …': the download stays in the list.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get libraryKeep;

  /// A short message after a delete: how many of the picked downloads were left alone, since their card or drive isn't there.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} download stays in the list. Its folder can\'t be reached now.} other{{count} downloads stay in the list. Their folders can\'t be reached now.}}'**
  String libraryStayOutOfReach(int count);

  /// A short message, when a delete ends after the person has left Library: how many downloads are in the list again.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} download couldn\'t be deleted and stays in the list.} other{{count} downloads couldn\'t be deleted and stay in the list.}}'**
  String libraryStayRefused(int count);

  /// A short message when downloads can't be taken out of the list yet, since the app is still taking over those of its earlier version.
  ///
  /// In en, this message translates to:
  /// **'That can\'t be removed yet. Try again in a moment.'**
  String get libraryRemoveLater;

  /// What a screen reader says once downloads have been deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get libraryDeleted;

  /// The button that stops a download that isn't finished and deletes what has arrived of it.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get libraryCancelDownload;

  /// The question before a download that isn't finished is stopped and deleted.
  ///
  /// In en, this message translates to:
  /// **'Cancel this download?'**
  String get libraryCancelQuestion;

  /// Under the question before a download is cancelled: how much of it has arrived, as 612 MB, and goes.
  ///
  /// In en, this message translates to:
  /// **'{size} of it will be deleted.'**
  String libraryCancelBody(String size);

  /// The title of the dialog of a download that has failed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get libraryDownloadFailed;

  /// A short message when downloads that were paused or had failed did not go on. Nothing has changed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t start the download. Try again.} other{Couldn\'t start {count} downloads. Try again.}}'**
  String libraryStartFailed(int count);

  /// In the dialog of a download that waits for its turn.
  ///
  /// In en, this message translates to:
  /// **'It starts when another download is done.'**
  String get libraryQueuedHint;

  /// In the dialog of a download that has stopped for a while, for no reason that is known.
  ///
  /// In en, this message translates to:
  /// **'It goes on by itself.'**
  String get libraryWaits;

  /// In the dialog of a download that waits for a network.
  ///
  /// In en, this message translates to:
  /// **'No connection. It goes on by itself.'**
  String get libraryWaitsNetwork;

  /// In the dialog of a download that waits because its site has turned it away for now.
  ///
  /// In en, this message translates to:
  /// **'The site is busy. It goes on by itself.'**
  String get libraryWaitsBusy;

  /// In the dialog of a download that stands still when the person leaves the app: a stream on an iPhone, or an episode on a phone or TV whose link the open app still has to find. It goes on when they come back.
  ///
  /// In en, this message translates to:
  /// **'It downloads only while SkyStream is open.'**
  String get libraryOnlyWhileOpen;

  /// Why a download failed: the card or drive of its folder is of an old kind (FAT32).
  ///
  /// In en, this message translates to:
  /// **'This drive can\'t hold files over 4 GB'**
  String get libraryReasonTooLarge;

  /// How fast a download arrives, in kilobytes a second.
  ///
  /// In en, this message translates to:
  /// **'{size} KB/s'**
  String librarySpeedKb(String size);

  /// How fast a download arrives, in megabytes a second.
  ///
  /// In en, this message translates to:
  /// **'{size} MB/s'**
  String librarySpeedMb(String size);

  /// How long a download will still take, an hour or more.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String libraryTimeHours(String hours, String minutes);

  /// How long a download will still take, a minute or more.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String libraryTimeMinutes(String minutes);

  /// How long a download will still take, less than a minute.
  ///
  /// In en, this message translates to:
  /// **'Under a minute'**
  String get libraryTimeSoon;

  /// Library, Downloads: the button over the list that pauses every download that isn't finished. It is a pause icon with this as its tooltip where there is no room. It turns into "Resume all" once nothing is left to pause.
  ///
  /// In en, this message translates to:
  /// **'Pause all'**
  String get libraryPauseAll;

  /// Library, Downloads: the button over the list that goes on with every paused download, in the place of "Pause all".
  ///
  /// In en, this message translates to:
  /// **'Resume all'**
  String get libraryResumeAll;

  /// Library, Downloads: the button of a download whose file is gone or whose link no longer works. It opens the title's page at that movie or episode, where a new link can be picked.
  ///
  /// In en, this message translates to:
  /// **'Download again'**
  String get libraryDownloadAgain;

  /// Library, Downloads: the state of a download that waits for the network and goes on by itself. One short line of a row, in the place of "Waiting".
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get libraryWaitingNetwork;

  /// Library, Downloads: the state of a download that waits because its site takes no more downloads now. It goes on by itself. One short line of a row, in the place of "Waiting".
  ///
  /// In en, this message translates to:
  /// **'The site is busy'**
  String get libraryWaitingBusy;

  /// Library, Downloads, under the bar of a running download, after its size and speed: how long it still takes. {time} is one of "1 h 12 min", "4 min" and "Under a minute".
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String libraryTimeLeft(String time);

  /// Why one source gave up: the player of this platform can't play such a link at all, for example an rtmp:// address on Android. A lowercase fragment, used like the other playerReason strings.
  ///
  /// In en, this message translates to:
  /// **'this kind of source doesn\'t play on this device'**
  String get playerReasonUnsupported;

  /// Home's hero, and Explore's, on a large window: the name and tooltip of the round button with an arrow back, which shows the title before this one.
  ///
  /// In en, this message translates to:
  /// **'Previous slide'**
  String get homePreviousSlide;

  /// Home's hero, and Explore's, on a large window: the name and tooltip of the round button with an arrow forward, which shows the title after this one.
  ///
  /// In en, this message translates to:
  /// **'Next slide'**
  String get homeNextSlide;

  /// A short message that pops up once a title was bookmarked from its card's menu, since nothing on the card shows it.
  ///
  /// In en, this message translates to:
  /// **'Added to bookmarks'**
  String get bookmarkAdded;

  /// Home's "Synced from Trakt" row: a short message that pops up once Trakt removed a title's progress from the person's Trakt account. The placeholder is the title's name. "Trakt" is a service's name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Removed {title} from Trakt'**
  String syncedRemoved(String title);

  /// Explore: the title of the picker that the control at the start of the header opens, where a person picks what Explore shows, films and series or anime.
  ///
  /// In en, this message translates to:
  /// **'Explore source'**
  String get exploreSource;

  /// Explore: the name of the source that shows films and series, in the header and in its picker. On a phone it is the page's title, so keep it short. Also the heading of Explore's search on a TV.
  ///
  /// In en, this message translates to:
  /// **'Movies & shows'**
  String get exploreSourceMovies;

  /// Explore: the line under Movies & shows in the source picker. TMDB is the short name of The Movie Database and stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Movies and series from TMDB'**
  String get exploreSourceMoviesFrom;

  /// Explore: the line under Anime in the source picker. AniList is the name of a service and stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Anime from AniList'**
  String get exploreSourceAnimeFrom;

  /// Explore: what a screen reader says for the control at the start of the header, which opens the source picker. The placeholder is the source shown, Movies & shows, Anime or Stremio add-ons.
  ///
  /// In en, this message translates to:
  /// **'Explore source: {source}'**
  String exploreSourceNamed(String source);

  /// Explore's filters: what a screen reader says after the name of a tab, Genre, Year, Rating or Language, while something is picked in it. The eye sees a dot there.
  ///
  /// In en, this message translates to:
  /// **'filter on'**
  String get exploreFilterOn;

  /// Home's and Search's provider pickers: the one line shown in place of the list when no provider has the name typed in the picker's search field, or none of the chosen kind has it.
  ///
  /// In en, this message translates to:
  /// **'No provider matches'**
  String get searchProvidersNone;

  /// Home's header: the name and tooltip of the round button beside the provider pill. It asks the chosen provider for Home again.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get homeRefresh;

  /// Explore: the line in the large box at the top of the page, where a few titles take turns, when they couldn't be loaded. A Retry button is under it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load these titles'**
  String get exploreHeroFailed;

  /// Explore: the line in the large box at the top of the page, where a few titles take turns, when none matches the genre, the year and the rating picked. A Clear button, which takes them off, is under it.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches these filters'**
  String get exploreNothingMatches;

  /// Explore: the line in the large box at the top of the page, where a few titles take turns, when there are none to show and no filter is the reason.
  ///
  /// In en, this message translates to:
  /// **'Nothing here right now'**
  String get exploreNothingHere;

  /// Settings, the list of its sections: the caption over the second group: the accounts a person signs in to, the services the app works with, and the network.
  ///
  /// In en, this message translates to:
  /// **'Accounts & network'**
  String get settingsGroupAccounts;

  /// The title of a panel on a TV, over a web address in large letters. A TV has no browser, so the person types the address into another device.
  ///
  /// In en, this message translates to:
  /// **'Open this address on your phone or computer'**
  String get settingsLinkElsewhere;

  /// The title of a small window over a web address and a Copy button: a link was pressed, and nothing on this device opens it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this address'**
  String get settingsLinkNotOpened;

  /// Library, Downloads: which episode a download is, and whether it is the dub or the sub, as "S2 E5 (Dub)". {voice} is "Sub" or "Dub".
  ///
  /// In en, this message translates to:
  /// **'{episode} ({voice})'**
  String libraryEpisodeVoice(String episode, String voice);

  /// Title page: what an episode is called that has a number and no name of its own.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String titleEpisodeNumber(int number);

  /// Title page: what an episode is called that has neither a name nor a number.
  ///
  /// In en, this message translates to:
  /// **'Episode'**
  String get titleEpisodeNoName;

  /// Title page: the button under a season's last episode shown, which opens the next ones. {range} is their numbers, as 21–40.
  ///
  /// In en, this message translates to:
  /// **'Episodes {range}'**
  String titleEpisodesInRange(String range);

  /// Title page, for a screen reader alone: a rating as a star and a number show it, "Rated 8.4".
  ///
  /// In en, this message translates to:
  /// **'Rated {score}'**
  String titleSpokenRating(String score);

  /// Title page, for a screen reader alone: how long an episode or a film is, where the page shows "52 min".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} minute} other{{count} minutes}}'**
  String titleSpokenMinutes(int count);

  /// Title page, for a screen reader alone: how much of an episode is left, where the page shows "21 min left".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} minute left} other{{count} minutes left}}'**
  String titleSpokenMinutesLeft(int count);

  /// A toast once the app's own player has closed again: it had played instead of the person's other player, which isn't on this device. {player} is its name, as VLC.
  ///
  /// In en, this message translates to:
  /// **'{player} isn\'t installed, so the built-in player played this.'**
  String titlePlayerNotInstalled(String player);

  /// A toast once the app's own player has closed again: it had played instead of the person's other player, which is there and couldn't be started for this source.
  ///
  /// In en, this message translates to:
  /// **'{player} couldn\'t open this, so the built-in player played it.'**
  String titlePlayerFailed(String player);

  /// A toast after Play in another player, which was started: the link needs something of the request that this player isn't known to send.
  ///
  /// In en, this message translates to:
  /// **'{player} may not play this one.'**
  String titlePlayerMayFail(String player);

  /// In the sources panel, which lists every source of a film or an episode. The name of the round button that asks every add-on and scraper again and starts a new list. A screen reader says it, and a mouse shows it.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get sourcesRefresh;

  /// In the sources panel, which lists every source of a film or an episode. The button beside the count of sources. It opens a list of the add-ons and scrapers that were asked, and what each answered. Short: it stands on one line with the count.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get sourcesDetails;

  /// In the sources panel, which lists every source of a film or an episode. What the button 'Details' says while the details are open: it closes them. Short.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get sourcesDetailsHide;

  /// In the sources panel, which lists every source of a film or an episode. The heading of the details when only Stremio's add-ons were asked. The placeholder is how many there are.
  ///
  /// In en, this message translates to:
  /// **'Add-on status · {count}'**
  String sourcesStatusAddons(int count);

  /// In the sources panel, which lists every source of a film or an episode. The heading of the details when only Nuvio's scrapers were asked. Nuvio is a name and stays as it is. The placeholder is how many there are.
  ///
  /// In en, this message translates to:
  /// **'Nuvio scrapers · {count}'**
  String sourcesStatusScrapers(int count);

  /// In the sources panel, which lists every source of a film or an episode. The heading of the details when both add-ons and scrapers were asked. The placeholder is how many there are together.
  ///
  /// In en, this message translates to:
  /// **'Add-ons and scrapers · {count}'**
  String sourcesStatusBoth(int count);

  /// In the sources panel, which lists every source of a film or an episode. In the details: the IDs of the title that the add-ons and scrapers were asked by, as "tt0816692, tmdb:157336". The placeholder is the IDs with commas between them.
  ///
  /// In en, this message translates to:
  /// **'Tried ids: {ids}'**
  String sourcesTriedIds(String ids);

  /// In the sources panel, which lists every source of a film or an episode. The button in the details that copies them, for whoever helps with a problem. Also, for a screen reader, what can be done with a title's name: it copies that. Short.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get sourcesCopy;

  /// In the sources panel, which lists every source of a film or an episode. Shown for a moment after the details were copied.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics copied'**
  String get sourcesCopied;

  /// In the sources panel, which lists every source of a film or an episode. The button beside 'Retry' when no sources were found. It opens the details, which say what each add-on and scraper answered.
  ///
  /// In en, this message translates to:
  /// **'Why?'**
  String get sourcesWhy;

  /// In the sources panel, which lists every source of a film or an episode. Shown for a moment after a press on a source that its add-on gave without an address. 'Link' is that address.
  ///
  /// In en, this message translates to:
  /// **'This source has no usable link.'**
  String get sourcesNoLink;

  /// In the sources panel, which lists every source of a film or an episode. Shown for a moment after a press on a source that opens another app, when that app didn't open. The placeholder is the source's title, which names its add-on, as "WatchHub".
  ///
  /// In en, this message translates to:
  /// **'Could not open {name}.'**
  String sourcesOpenFailed(String name);

  /// Title page: the chip, beside 'Season 1' and 'Season 2', that shows a series' special episodes, which belong to no season.
  ///
  /// In en, this message translates to:
  /// **'Specials'**
  String get seasonSpecials;

  /// iOS, on the lock screen and in the Dynamic Island: what stands under the name of a movie or a show while it is being downloaded, beside the system's own progress. For an episode its number comes before it, as "S2 E5 · Downloading". One or two words.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get libraryNoticeRunning;

  /// iOS, a notification: the movie or the show whose name is its title has been downloaded. For an episode its number comes before it, as "S2 E5 · Downloaded". One or two words.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get libraryNoticeFinished;

  /// iOS, a notification: the download of the movie or the show whose name is its title has stopped, and goes on, or says why it can't, once the app is opened. For an episode its number comes before it, as "S2 E5 · Stopped. Open SkyStream to go on."
  ///
  /// In en, this message translates to:
  /// **'Stopped. Open SkyStream to go on.'**
  String get libraryNoticeStopped;

  /// The name of a button in the player with the state it is in: "Resize: Fit", "Speed: 1.25x", "Volume: Off". Shown as its tooltip and above the focused button on a TV, and read out by a screen reader. The placeholders are the button's name and the state, both translated already.
  ///
  /// In en, this message translates to:
  /// **'{name}: {state}'**
  String playerNameAndState(String name, String state);

  /// Several people who watch the same film at the same moment, each at home. The name of the player's button for it, shown as its tooltip and above the focused button on a TV, and of what it opens. A screen reader reads it out.
  ///
  /// In en, this message translates to:
  /// **'Watch party'**
  String get watchParty;

  /// Watch party (people watch the same film at the same moment, each at home): a row of the title page's menu, and a button in the player.
  ///
  /// In en, this message translates to:
  /// **'Start a watch party'**
  String get partyStart;

  /// Watch party (people watch the same film at the same moment, each at home): what it is, over the button that starts one.
  ///
  /// In en, this message translates to:
  /// **'Everyone plays it from their own extensions. You share the moment, the pause and the chat.'**
  String get partyAbout;

  /// Watch party (people watch the same film at the same moment, each at home): over the code of eight letters that the others type to come in.
  ///
  /// In en, this message translates to:
  /// **'Code to join'**
  String get partyCode;

  /// Watch party (people watch the same film at the same moment, each at home): a button: sends the code through another app of the phone.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get partyShare;

  /// Watch party (people watch the same film at the same moment, each at home): the message that Share sends to a friend. 'Join with a code' is partyJoin.
  ///
  /// In en, this message translates to:
  /// **'Watch {title} with me in SkyStream. Open Settings, choose Join with a code, and type {code}.'**
  String partyInvitation(String title, String code);

  /// Watch party (people watch the same film at the same moment, each at home): the heading over the people in it.
  ///
  /// In en, this message translates to:
  /// **'Here now'**
  String get partyHere;

  /// Watch party (people watch the same film at the same moment, each at home): in the player: the button beside the people's pictures. It shows the code and who is there.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get partyInvite;

  /// Watch party (people watch the same film at the same moment, each at home): in the player: the button that goes from the people back to what they write.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get partyChat;

  /// Watch party (people watch the same film at the same moment, each at home): in the list of the people: this device's own name.
  ///
  /// In en, this message translates to:
  /// **'{name} (you)'**
  String partyYou(String name);

  /// Watch party (people watch the same film at the same moment, each at home): what somebody is called who gave no name.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get partyGuest;

  /// Watch party (people watch the same film at the same moment, each at home): under the name of the one who picks the film.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get partyHost;

  /// Watch party (people watch the same film at the same moment, each at home): under somebody's name: their device has the film.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get partyReady;

  /// Watch party (people watch the same film at the same moment, each at home): under somebody's name: their device looks for the film in their own extensions.
  ///
  /// In en, this message translates to:
  /// **'Looking for a source'**
  String get partyLooking;

  /// Watch party (people watch the same film at the same moment, each at home): under somebody's name: none of their extensions has the film.
  ///
  /// In en, this message translates to:
  /// **'No source found'**
  String get partyNoSource;

  /// Watch party (people watch the same film at the same moment, each at home): under somebody's name: they left the film or the app for a while.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get partyAway;

  /// Watch party (people watch the same film at the same moment, each at home): the main button: the film begins on everybody's device.
  ///
  /// In en, this message translates to:
  /// **'Start together'**
  String get partyTogether;

  /// Watch party (people watch the same film at the same moment, each at home): what the others read before it begins.
  ///
  /// In en, this message translates to:
  /// **'The host starts the film.'**
  String get partyHostStarts;

  /// Watch party (people watch the same film at the same moment, each at home): a button for who has closed the film while the others go on.
  ///
  /// In en, this message translates to:
  /// **'Back to the film'**
  String get partyComeBack;

  /// Watch party (people watch the same film at the same moment, each at home): the film wasn't found on this device. A button to find sources stands under it.
  ///
  /// In en, this message translates to:
  /// **'None of your extensions has it. Pick a source yourself, and it joins the others.'**
  String get partyMissing;

  /// Watch party (people watch the same film at the same moment, each at home): the film is there, and has several sources to choose from. The button for that stands under it.
  ///
  /// In en, this message translates to:
  /// **'Pick a source, and it joins the others.'**
  String get partyByHand;

  /// Watch party (people watch the same film at the same moment, each at home): a switch that only the host has.
  ///
  /// In en, this message translates to:
  /// **'Everyone can pause'**
  String get partyEveryone;

  /// Watch party (people watch the same film at the same moment, each at home): a button.
  ///
  /// In en, this message translates to:
  /// **'Leave the party'**
  String get partyLeave;

  /// Watch party (people watch the same film at the same moment, each at home): the label of a field. The others see it.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get partyName;

  /// Watch party (people watch the same film at the same moment, each at home): a row in Settings, and the heading of what it opens.
  ///
  /// In en, this message translates to:
  /// **'Join with a code'**
  String get partyJoin;

  /// Watch party (people watch the same film at the same moment, each at home): the line under the row partyJoin.
  ///
  /// In en, this message translates to:
  /// **'Watch together with somebody who started a watch party'**
  String get partyJoinLine;

  /// Watch party (people watch the same film at the same moment, each at home): the button that takes the code.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get partyJoinNow;

  /// Watch party (people watch the same film at the same moment, each at home): under the field for the code: what was typed can't be one.
  ///
  /// In en, this message translates to:
  /// **'A code has eight letters and numbers.'**
  String get partyCodeWrong;

  /// Watch party (people watch the same film at the same moment, each at home): until this device is in it.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get partyConnecting;

  /// Watch party (people watch the same film at the same moment, each at home): its connection broke. Also over the film, for as long as it lasts.
  ///
  /// In en, this message translates to:
  /// **'Connecting again…'**
  String get partyAgain;

  /// Watch party (people watch the same film at the same moment, each at home): why this device can't come in.
  ///
  /// In en, this message translates to:
  /// **'No party has this code. It may be over.'**
  String get partyNotThere;

  /// Watch party (people watch the same film at the same moment, each at home): why this device can't come in: ten people are in it.
  ///
  /// In en, this message translates to:
  /// **'This party is full.'**
  String get partyFull;

  /// Watch party (people watch the same film at the same moment, each at home): why this device can't come in: many wrong codes were typed.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Try again in an hour.'**
  String get partyTooMany;

  /// Watch party (people watch the same film at the same moment, each at home): the server takes nobody at the moment.
  ///
  /// In en, this message translates to:
  /// **'Watch parties aren\'t available right now. Try again later.'**
  String get partyClosed;

  /// Watch party (people watch the same film at the same moment, each at home): there is no network, or the server doesn't answer.
  ///
  /// In en, this message translates to:
  /// **'The party can\'t be reached. Check your connection.'**
  String get partyOffline;

  /// Watch party (people watch the same film at the same moment, each at home): it ended while this device was in it.
  ///
  /// In en, this message translates to:
  /// **'The party is over.'**
  String get partyOver;

  /// Watch party (people watch the same film at the same moment, each at home): the hint in the field for writing to the others.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get partyMessage;

  /// Watch party (people watch the same film at the same moment, each at home): the button that sends what was written.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get partySend;

  /// Watch party (people watch the same film at the same moment, each at home): in place of the messages until somebody writes.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get partyNoMessages;

  /// Watch party (people watch the same film at the same moment, each at home): among the messages, and for a moment over the film.
  ///
  /// In en, this message translates to:
  /// **'{name} paused for everyone'**
  String partyPaused(String name);

  /// Watch party (people watch the same film at the same moment, each at home): among the messages.
  ///
  /// In en, this message translates to:
  /// **'You paused for everyone'**
  String get partyYouPaused;

  /// Watch party (people watch the same film at the same moment, each at home): over the film while it stands, because it still loads on somebody's device.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name}'**
  String partyWaitingFor(String name);

  /// Watch party (people watch the same film at the same moment, each at home): the same for several devices.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Waiting for one person} other{Waiting for {count} people}}'**
  String partyWaitingForMany(int count);

  /// Watch party (people watch the same film at the same moment, each at home): what a screen reader reads out for the row of the people's pictures.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One person here} other{{count} people here}}'**
  String partyPeople(int count);

  /// Watch party (people watch the same film at the same moment, each at home): for a moment over the film, after somebody else pressed Pause.
  ///
  /// In en, this message translates to:
  /// **'Only the host can pause'**
  String get partyOnlyHostPauses;

  /// Watch party (people watch the same film at the same moment, each at home): for a moment over the film, after somebody else tried to jump to another place.
  ///
  /// In en, this message translates to:
  /// **'Only the host can skip back or ahead'**
  String get partyOnlyHostJumps;

  /// Watch party (people watch the same film at the same moment, each at home): for a moment over the film, after somebody else picked another episode.
  ///
  /// In en, this message translates to:
  /// **'Only the host can pick what plays'**
  String get partyOnlyHostPicks;

  /// Watch party (people watch the same film at the same moment, each at home): a short message after its sheet was closed. Its button opens the sheet again.
  ///
  /// In en, this message translates to:
  /// **'You\'re still in the watch party.'**
  String get partyGoesOn;

  /// Watch party (people watch the same film at the same moment, each at home): a row for the host: everybody watches this title instead of the one before.
  ///
  /// In en, this message translates to:
  /// **'Switch to {title}'**
  String partySwitch(String title);

  /// Watch party (people watch the same film at the same moment, each at home): for a moment over the film: the host picked another film or episode, and the server takes no more today. The party goes on with what plays.
  ///
  /// In en, this message translates to:
  /// **'Another film can\'t be chosen right now.'**
  String get partyNoSwitch;

  /// The name of the player's Options button when the film has subtitles: the button opens the sources, sound, subtitles and episodes, and its name says which subtitles are on. Shown as its tooltip and above the focused button on a TV, and read out by a screen reader. The placeholder is the name of the subtitles, as "English", or "Off".
  ///
  /// In en, this message translates to:
  /// **'Options, subtitles: {track}'**
  String playerOptionsSubtitles(String track);

  /// The name of the player's seek bar, read out by a screen reader before where the film is. Nothing shows it.
  ///
  /// In en, this message translates to:
  /// **'Seek bar'**
  String get playerSeekBar;

  /// The hours of a time a screen reader reads out in the player, before its minutes and seconds: "1 hour 31 minutes 4 seconds".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} hour} other{{count} hours}}'**
  String playerSpokenHours(int count);

  /// The minutes of a time a screen reader reads out in the player: see playerSpokenHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} minute} other{{count} minutes}}'**
  String playerSpokenMinutes(int count);

  /// The seconds of a time a screen reader reads out in the player: see playerSpokenHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} second} other{{count} seconds}}'**
  String playerSpokenSeconds(int count);

  /// Where a film is, read out by a screen reader on the player's seek bar: "31 minutes 4 seconds of 52 minutes 10 seconds". Both placeholders are translated already.
  ///
  /// In en, this message translates to:
  /// **'{time} of {length}'**
  String playerSpokenPlace(String time, String length);

  /// What a screen reader offers over a film in the player while the controls are hidden: a double tap shows them. Nothing shows it.
  ///
  /// In en, this message translates to:
  /// **'Show controls'**
  String get playerShowControls;

  /// On the player's skip button while the credits run and another episode follows: a press ends this episode and offers the next one.
  ///
  /// In en, this message translates to:
  /// **'Next episode'**
  String get playerNextEpisode;

  /// On the card of the next episode, over its title: it starts by itself in so many seconds, 15 to 1. 's' is the sign for seconds; a language that has none writes its shortest word.
  ///
  /// In en, this message translates to:
  /// **'Next episode in {count} s'**
  String playerNextEpisodeIn(int count);

  /// Read out by a screen reader once, as the card of the next episode comes up: nobody has to press anything for it to play. {count} is always 15. Nothing shows it.
  ///
  /// In en, this message translates to:
  /// **'Starts by itself after {count} seconds'**
  String playerNextStartsAfter(int count);

  /// On the card of the next episode, as one ends, with Skip filler episodes on: how many episodes lie between the two that aren't played.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Skips {count} filler episode} other{Skips {count} filler episodes}}'**
  String playerNextSkips(int count);

  /// A short message at the edge of the screen, in Settings, when a change couldn't be kept and the setting is what it was before.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save this.'**
  String get settingsNotSavedUndone;

  /// Settings, the list of its sections: the line under Player, naming what is inside: what a finger does on the picture, how a film plays, which quality is looked for, and the buttons over the picture.
  ///
  /// In en, this message translates to:
  /// **'Gestures, playback, quality, buttons'**
  String get settingsPlayerLine;

  /// Settings, Player: the caption over the rows that say what a finger does on the picture while a film plays. Phones and tablets only.
  ///
  /// In en, this message translates to:
  /// **'Touch gestures'**
  String get settingsPlayerGestures;

  /// Settings, Player: the caption over the rows on how a film plays: the length of a jump, the buffer, the language of the sound.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get settingsPlayerPlayback;

  /// Settings, Player: the caption over the row that opens the page of the buttons over the picture.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get settingsPlayerControls;

  /// Settings, Player: how loud the player's own volume goes, from 100% to 200% of what was recorded.
  ///
  /// In en, this message translates to:
  /// **'Maximum volume'**
  String get settingsMaximumVolume;

  /// Settings, Player: the line under Maximum volume when it is over 100%, which makes the sound louder than it was recorded.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · louder than the original'**
  String settingsVolumeLouder(int percent);

  /// Settings, Player: the line under Maximum volume at 100%: the sound is never made louder than it was recorded.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · no boost'**
  String settingsVolumeNoBoost(int percent);

  /// Settings, Player: beside the scale of Maximum volume, what it does.
  ///
  /// In en, this message translates to:
  /// **'Above 100% the player makes the sound louder than it was recorded. Quiet films get louder, loud ones can distort.'**
  String get settingsMaximumVolumeHelp;

  /// Settings, Player: whether links whose quality isn't the preferred one are hidden from the list of links to a film.
  ///
  /// In en, this message translates to:
  /// **'Quality filter mode'**
  String get settingsQualityFilter;

  /// Settings, Player, Quality filter mode: nothing is hidden; the preferred quality only comes first.
  ///
  /// In en, this message translates to:
  /// **'Show all (sort only)'**
  String get settingsQualityFilterAll;

  /// Settings, Player, Quality filter mode: the line under "Show all (sort only)". A source is a link to a film.
  ///
  /// In en, this message translates to:
  /// **'Sources are sorted by your quality preference but none are hidden.'**
  String get settingsQualityFilterAllLine;

  /// Settings, Player, Quality filter mode: links of a lower quality than the preferred one are not listed.
  ///
  /// In en, this message translates to:
  /// **'Hide sources below preference'**
  String get settingsQualityFilterHideBelow;

  /// Settings, Player, Quality filter mode: the line under "Hide sources below preference".
  ///
  /// In en, this message translates to:
  /// **'Only sources at or above your preferred quality are shown. Falls back to all sources if nothing qualifies.'**
  String get settingsQualityFilterHideBelowLine;

  /// Settings, Player, Quality filter mode: links of a higher quality than the preferred one are not listed, which saves data.
  ///
  /// In en, this message translates to:
  /// **'Hide sources above preference'**
  String get settingsQualityFilterHideAbove;

  /// Settings, Player, Quality filter mode: the line under "Hide sources above preference".
  ///
  /// In en, this message translates to:
  /// **'Only sources at or below your preferred quality are shown (data-saver mode). Falls back to all sources if nothing qualifies.'**
  String get settingsQualityFilterHideAboveLine;

  /// Settings, Player, Quality filter mode: the note under the choices. The two rows Wi-Fi & wired quality preference and Mobile quality preference set the quality that the filter compares with.
  ///
  /// In en, this message translates to:
  /// **'The quality preference (Wi-Fi / Mobile) controls which tier is used as the threshold for this filter.'**
  String get settingsQualityFilterNote;

  /// Settings, the list of its sections: the line under Subtitles, naming what is inside: whether a video starts with a subtitle, how large and in which colour subtitles are drawn, and where they stand in the picture.
  ///
  /// In en, this message translates to:
  /// **'Default, size, colour, position'**
  String get settingsSubtitlesLine;

  /// Settings, Subtitles: the caption over the rows that change how subtitles look: size, colour, background, outline, position.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsSubtitlesAppearance;

  /// Settings, Subtitles: what a screen reader says for the picture with a line of subtitles over the rows. It shows how the subtitles will look.
  ///
  /// In en, this message translates to:
  /// **'Subtitle preview'**
  String get settingsSubtitlesPreview;

  /// What is inside the Network section, under its title in the list of Settings.
  ///
  /// In en, this message translates to:
  /// **'DNS over HTTPS, GitHub proxy'**
  String get settingsNetworkLine;

  /// The line under the switch DNS over HTTPS.
  ///
  /// In en, this message translates to:
  /// **'Looks up site addresses over an encrypted connection, in the whole app and its extensions.'**
  String get settingsDnsLine;

  /// The line of the row that names the DNS over HTTPS service, while that service doesn't answer. The app goes on with the device's own DNS.
  ///
  /// In en, this message translates to:
  /// **'{service} · doesn\'t answer, so your device\'s DNS is used'**
  String settingsDnsSilent(String service);

  /// Under the field for the address of a DNS over HTTPS service: it is empty, or no such address.
  ///
  /// In en, this message translates to:
  /// **'Enter an address that starts with https://'**
  String get settingsDnsAddressNeeded;

  /// Under the same field: the server can't be reached, or takes too long.
  ///
  /// In en, this message translates to:
  /// **'{host} doesn\'t answer.'**
  String settingsDnsNoAnswer(String host);

  /// Under the same field: something else is at that address, such as a website.
  ///
  /// In en, this message translates to:
  /// **'{host} answers, but not as a DNS over HTTPS server.'**
  String settingsDnsNotDns(String host);

  /// Under the same field: the server is there, and turned the question down.
  ///
  /// In en, this message translates to:
  /// **'{host} refuses to answer this app.'**
  String settingsDnsRefused(String host);

  /// Under a DNS service in the list to choose from: its host, and that it gives no address for places that serve advertisements.
  ///
  /// In en, this message translates to:
  /// **'{host} · blocks ads'**
  String settingsDnsBlocksAds(String host);

  /// A button: keeps an address although it didn't work when it was tried.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get settingsSaveAnyway;

  /// A row of Settings: the folder that new downloads go into. Also the title of the window that asks for one.
  ///
  /// In en, this message translates to:
  /// **'Download location'**
  String get libraryFolder;

  /// Its first choice: the system's own folder for downloads.
  ///
  /// In en, this message translates to:
  /// **'This device\'s Downloads folder'**
  String get libraryFolderUsual;

  /// Its second choice, and a button: it opens the system's window for choosing a folder.
  ///
  /// In en, this message translates to:
  /// **'Another folder'**
  String get libraryFolderOther;

  /// Under 'Another folder', while none has been chosen.
  ///
  /// In en, this message translates to:
  /// **'On a card, a drive or elsewhere'**
  String get libraryFolderOtherHint;

  /// Under the choices for the download location.
  ///
  /// In en, this message translates to:
  /// **'Videos go into a folder called Skystream there. What you have already downloaded stays where it is.'**
  String get libraryFolderNote;

  /// While a folder that was just chosen is tried.
  ///
  /// In en, this message translates to:
  /// **'Checking whether the app can save there…'**
  String get libraryFolderTrying;

  /// Why a folder that was just chosen isn't taken: its drive is full.
  ///
  /// In en, this message translates to:
  /// **'There is no room left in that folder.'**
  String get libraryFolderFull;

  /// The same: the person or the system has said no.
  ///
  /// In en, this message translates to:
  /// **'The app isn\'t allowed to save there. You can change that in your device\'s settings.'**
  String get libraryFolderNotAllowed;

  /// The same: whatever the person allows, the app can't write there.
  ///
  /// In en, this message translates to:
  /// **'The app can\'t save in that folder. Please choose another one.'**
  String get libraryFolderUnwritable;

  /// The same: it isn't there, or its drive doesn't answer.
  ///
  /// In en, this message translates to:
  /// **'That folder can\'t be reached. Is its drive or card still in?'**
  String get libraryFolderGone;

  /// The system has no window for choosing a folder, as many TVs.
  ///
  /// In en, this message translates to:
  /// **'This device has no way to choose a folder.'**
  String get libraryFolderNoWindow;

  /// A row of Settings: how many downloads run at the same time.
  ///
  /// In en, this message translates to:
  /// **'Parallel downloads'**
  String get libraryParallel;

  /// Its value, from 1 to 10.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One at a time} other{{count} at a time}}'**
  String libraryParallelCount(int count);

  /// A row of Settings: over how many connections one download comes.
  ///
  /// In en, this message translates to:
  /// **'Connections per download'**
  String get libraryConnections;

  /// Its value, from 1 to 8.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One connection} other{{count} connections}}'**
  String libraryConnectionsCount(int count);

  /// Under the choices for the connections of a download.
  ///
  /// In en, this message translates to:
  /// **'More connections can be faster. Some sites allow only one.'**
  String get libraryConnectionsNote;

  /// Search: the first pill beside the search field while a search asks for films and shows, and the first row of its menu. The menu's other row is Live TV (liveStreams).
  ///
  /// In en, this message translates to:
  /// **'Movies & shows'**
  String get searchMoviesAndShows;

  /// Search: what a screen reader says for each of the two pills beside the search field. The placeholder is what the pill reads: Movies & shows or Live TV on the first, All providers or Only Nimbus on the second.
  ///
  /// In en, this message translates to:
  /// **'Search in: {what}'**
  String searchIn(String what);

  /// Search: the first part of the line that says how a search stands: how many providers it asks. More parts follow, each after a middle dot, as in "8 providers · 7 answered · 1 failed". The placeholder is the number of providers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider} other{{count} providers}}'**
  String searchStatusProviders(int count);

  /// Search: a part of the line that says how a search stands, after "8 providers" and a middle dot: how many of them have answered, with titles or with none. The placeholder is that number; it may be 0.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} answered} other{{count} answered}}'**
  String searchStatusAnswered(int count);

  /// Search: a part of the line that says how a search stands, after "8 providers" and a middle dot, once every one of them has answered: "8 providers · all answered". The placeholder, which isn't shown, is the number of providers: with one, "1 provider · answered".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{answered} other{all answered}}'**
  String searchStatusAllAnswered(int count);

  /// Search: the last part of the line that says how a search stands, after a middle dot: how many providers couldn't search. The placeholder is that number.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} failed} other{{count} failed}}'**
  String searchStatusFailed(int count);

  /// Search: the last part of the line that says how a search stands, after a middle dot: how many providers wait for a check for bots by the site their titles come from. The placeholder is that number.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} site check} other{{count} site checks}}'**
  String searchStatusSiteChecks(int count);

  /// Search, while it asks one provider alone, whose name the pill above says: the line over the grey boxes where its titles will be, until it answers. Also the main button of a film's or a series' page while the person's extensions are asked who has it.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searchOneSearching;

  /// Search, while it asks one provider alone: the same line while the site its titles come from is being checked for bots, or needs the person to pass its check. Until then no title can come. Also the heading in the middle of the page, for one provider or for all, when nothing was found and a site still needs the person: under the box that says 2 sites need you.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a site check'**
  String get searchOneSiteCheck;

  /// Search, once it asked one provider alone: the line over its titles when its search stopped before it finished: how many titles it found until then. A Retry button follows on the same line. The placeholder is the number of titles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} result} other{{count} results}} so far'**
  String searchOneSoFar(int count);

  /// A grid page of one Stremio add-on's catalog, when the person has switched the add-on off or removed it since. The button gridManageAddons is under it.
  ///
  /// In en, this message translates to:
  /// **'This add-on is off or no longer installed'**
  String get gridAddonGone;

  /// The button under gridAddonGone, exploreNoAddons and exploreNoCatalogs, over titleNoAddonHasIt, and in the header of Explore's Stremio page: it opens the Stremio add-ons' settings, where an add-on can be switched on or installed.
  ///
  /// In en, this message translates to:
  /// **'Manage add-ons'**
  String get gridManageAddons;

  /// Explore: the line under Stremio add-ons in the source picker.
  ///
  /// In en, this message translates to:
  /// **'Catalogs from your add-ons'**
  String get exploreSourceStremioFrom;

  /// Explore: a button beside Explore anime while Movies & shows needs a TMDB key: it shows the catalogs of the person's Stremio add-ons.
  ///
  /// In en, this message translates to:
  /// **'Explore Stremio'**
  String get exploreStremio;

  /// Explore's Stremio page: how many add-ons its rows come from, before the number of their catalogs: 3 add-ons · 22 catalogs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} add-on} other{{count} add-ons}}'**
  String exploreAddonCount(int count);

  /// Explore's Stremio page: how many catalogs its rows show, after the add-on's name or the number of add-ons: Cinemeta · 4 catalogs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} catalog} other{{count} catalogs}}'**
  String exploreCatalogCount(int count);

  /// Explore's Stremio page: the notice above the rows while the person's Stremio add-ons only list titles, and none finds a source to play.
  ///
  /// In en, this message translates to:
  /// **'None of your add-ons has sources yet. Install one that does to play anything.'**
  String get exploreNoStreams;

  /// Explore's Stremio page: the heading in place of the page while no Stremio add-on is switched on.
  ///
  /// In en, this message translates to:
  /// **'No add-ons yet'**
  String get exploreNoAddons;

  /// Explore's Stremio page: the line under exploreNoAddons. Cinemeta is the name of an add-on and stays as it is. A Manage add-ons button is under it.
  ///
  /// In en, this message translates to:
  /// **'Install Cinemeta for catalogs, then an add-on that has sources.'**
  String get exploreNoAddonsHint;

  /// Explore's Stremio page: the heading in place of the page while none of the add-ons that are switched on has a catalog.
  ///
  /// In en, this message translates to:
  /// **'No catalogs to browse'**
  String get exploreNoCatalogs;

  /// Explore's Stremio page: the line under exploreNoCatalogs. Cinemeta is the name of an add-on and stays as it is. A Manage add-ons button is under it.
  ///
  /// In en, this message translates to:
  /// **'None of your add-ons has one. Cinemeta does.'**
  String get exploreNoCatalogsHint;

  /// Explore's Stremio page: the heading in place of the page when every catalog came back with no title. A Retry button is under it.
  ///
  /// In en, this message translates to:
  /// **'Your catalogs are empty right now'**
  String get exploreCatalogsEmpty;

  /// Explore's search, once it has run: no title matches what the person typed. A heading, over exploreSearchNoneHint.
  ///
  /// In en, this message translates to:
  /// **'No results found'**
  String get exploreSearchNone;

  /// Explore's search: the line under exploreSearchNone, what to do when nothing was found.
  ///
  /// In en, this message translates to:
  /// **'Try another title, or check the spelling.'**
  String get exploreSearchNoneHint;

  /// Home, while the chosen provider's titles load: the heading in place of the page while the provider's site is being checked automatically. Under it is the provider's name. As checkLineChecking, without the seconds.
  ///
  /// In en, this message translates to:
  /// **'Checking {site} automatically…'**
  String homeCheckRunning(String site);

  /// A brief notice over the video, for a source whose server sends its file only from the start: when the viewer tries to go to another place in the film, and when a half-watched film has to begin at its start.
  ///
  /// In en, this message translates to:
  /// **'This source can\'t jump. It only plays from the start.'**
  String get playerPlaysFromStartOnly;

  /// A brief notice over the video, as it goes on: its server doesn't have about a minute of it, no other source does either, and the player has left that out.
  ///
  /// In en, this message translates to:
  /// **'About a minute of this video is missing.'**
  String get playerMinuteMissing;

  /// A brief notice over the video: the subtitles the viewer picked can't be loaded, and the ones from before are on again.
  ///
  /// In en, this message translates to:
  /// **'These subtitles couldn\'t be loaded.'**
  String get playerSubtitlesNotLoaded;

  /// A brief notice over the video: the audio track the viewer picked can't be played, and the one from before is on again. Also where a source's sound can't be loaded and its picture plays on without.
  ///
  /// In en, this message translates to:
  /// **'That audio track can\'t be played.'**
  String get playerAudioNotPlayable;

  /// Why one source gave up: nothing on this device can decode its picture or its sound, for example an old Xvid film on a phone. A lowercase fragment, used like the other playerReason strings.
  ///
  /// In en, this message translates to:
  /// **'this device can\'t play this video format'**
  String get playerReasonUndecodable;

  /// Settings, Player: under the title of the list of players to pick from, the app's own and other apps such as VLC.
  ///
  /// In en, this message translates to:
  /// **'Another player has to be installed already. What you watch there isn\'t added to your history.'**
  String get settingsDefaultPlayerNote;

  /// What a screen reader says for a picture: a QR code of the web address that stands under it, for a phone's camera.
  ///
  /// In en, this message translates to:
  /// **'QR code for this address'**
  String get settingsLinkQrCode;

  /// Accounts: the caption over OpenSubtitles, SubDL and SubSource, and what Settings' list says is on the page.
  ///
  /// In en, this message translates to:
  /// **'Subtitle services'**
  String get accountSubtitleServices;

  /// Accounts, under a subtitle service: it works with what the app brings, without an account of the person's.
  ///
  /// In en, this message translates to:
  /// **'Built-in access'**
  String get accountBuiltIn;

  /// Accounts, under a service: it is used with a key of the person's own.
  ///
  /// In en, this message translates to:
  /// **'Your own API key'**
  String get accountOwnKey;

  /// Accounts, under a service that needs a key: there is one.
  ///
  /// In en, this message translates to:
  /// **'API key saved'**
  String get accountKeySaved;

  /// Accounts, under a service that gives nothing yet, because it needs a key.
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get accountNotSet;

  /// Accounts, under a service: the person is signed in there under this name.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String accountSignedInAs(String name);

  /// A message once a service has taken a key or a sign-in, and it is saved.
  ///
  /// In en, this message translates to:
  /// **'{service} is set up.'**
  String accountSetUp(String service);

  /// The label of a field for a key that the app works without.
  ///
  /// In en, this message translates to:
  /// **'API key (optional)'**
  String get accountKeyOptional;

  /// Under an empty field for a key without which the rest of the form is of no use.
  ///
  /// In en, this message translates to:
  /// **'Enter your API key.'**
  String get accountKeyNeeded;

  /// Under the empty one of a name and a password, when only the other is filled in.
  ///
  /// In en, this message translates to:
  /// **'Fill in the name and the password, or neither.'**
  String get accountBothOrNeither;

  /// The name of the eye that shows a hidden password. It stays the same while the password is shown.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get accountShowPassword;

  /// The button that leads to the page where one signs up at a service. Its name stands over it. Short: it has one line, also at twice the text size.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get accountCreate;

  /// The button that leads to the page where a service shows a person their key. Its name stands over it. Short: it has one line, also at twice the text size.
  ///
  /// In en, this message translates to:
  /// **'Get your key'**
  String get accountGetKey;

  /// The SubDL form: what stands over the fields for an e-mail address and a password, the other way to a key.
  ///
  /// In en, this message translates to:
  /// **'Or sign in to have the key fetched. Your password is not kept.'**
  String get accountSubDlFetch;

  /// Under the field for a key, when the service answers that it doesn't know it.
  ///
  /// In en, this message translates to:
  /// **'{service} doesn\'t know this key. Copy it again from your account.'**
  String accountKeyUnknown(String service);

  /// Under the password, when the service answers that the name or the password is wrong.
  ///
  /// In en, this message translates to:
  /// **'{service} doesn\'t accept this name or password.'**
  String accountSignInRefused(String service);

  /// In a form that fetches a key: the sign-in worked, and the account has no key.
  ///
  /// In en, this message translates to:
  /// **'This {service} account has no key yet. Make one on its website.'**
  String accountWithoutKey(String service);

  /// In a form: the service could not be asked whether it takes a key or a sign-in.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach {service}. Check your connection.'**
  String accountNoAnswer(String service);

  /// In a form: the service has been asked too often, and doesn't say for how long.
  ///
  /// In en, this message translates to:
  /// **'{service} asks for a pause. Try again later.'**
  String accountPause(String service);

  /// In a form: the service has been asked too often, and says for how long.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{{service} asks for a pause. Try again in a minute.} other{{service} asks for a pause. Try again in {minutes} minutes.}}'**
  String accountPauseMinutes(String service, int minutes);

  /// In a form: a web page came where the service's answer was due.
  ///
  /// In en, this message translates to:
  /// **'{service} answered with a web page instead of data. Your network or a bot check may be blocking it. Try another network.'**
  String accountBlocked(String service);

  /// As accountBlocked, while DNS over HTTPS is off, which is a way past some networks. The names of the pages are those of settings, network and dnsOverHttps.
  ///
  /// In en, this message translates to:
  /// **'{service} answered with a web page instead of data. Your network or a bot check may be blocking it. Try another network, or turn on DNS over HTTPS in Settings, Network.'**
  String accountBlockedTryDns(String service);

  /// In a form: the service answered with something that says neither yes nor no.
  ///
  /// In en, this message translates to:
  /// **'{service} gave an answer SkyStream doesn\'t understand.'**
  String accountUnreadable(String service);

  /// At the head of a page with sign-ins, on a computer whose key ring or keychain refuses to keep them.
  ///
  /// In en, this message translates to:
  /// **'This computer\'s protected storage doesn\'t take SkyStream\'s sign-ins. They are kept in the app\'s own settings file, where other programs can read them.'**
  String get accountUnprotected;

  /// A page of Settings: services that add something to the app, such as TMDB.
  ///
  /// In en, this message translates to:
  /// **'Integrations & metadata'**
  String get settingsIntegrations;

  /// Under the name of the page Integrations & metadata: what is on it.
  ///
  /// In en, this message translates to:
  /// **'TMDB key, skip buttons'**
  String get settingsIntegrationsLine;

  /// The caption over the rows about where titles, posters and descriptions come from.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get settingsMetadata;

  /// The caption over the services that know where an intro starts and ends.
  ///
  /// In en, this message translates to:
  /// **'Skip buttons'**
  String get settingsSkipping;

  /// The name of a service. Not translated.
  ///
  /// In en, this message translates to:
  /// **'AnimeSkip'**
  String get settingsAnimeSkip;

  /// What AnimeSkip does, under its name.
  ///
  /// In en, this message translates to:
  /// **'Finds the intro and credits of anime · Beta'**
  String get settingsAnimeSkipLine;

  /// The name of a service. Not translated.
  ///
  /// In en, this message translates to:
  /// **'IntroDB'**
  String get settingsIntroDb;

  /// What IntroDB does, under its name.
  ///
  /// In en, this message translates to:
  /// **'Finds the intro of series · Beta'**
  String get settingsIntroDbLine;

  /// A row of Settings: the key that the app asks TMDB with.
  ///
  /// In en, this message translates to:
  /// **'TMDB API key'**
  String get accountTmdbKey;

  /// Under "TMDB API key": the person has given one to Nuvio only, and the app uses that.
  ///
  /// In en, this message translates to:
  /// **'Using Nuvio\'s key'**
  String get accountTmdbNuvio;

  /// Under "TMDB API key": there is none, so Explore stays empty.
  ///
  /// In en, this message translates to:
  /// **'Not set. Explore and posters need one.'**
  String get accountTmdbMissing;

  /// At the head of the form for a TMDB key.
  ///
  /// In en, this message translates to:
  /// **'Movies and series in Explore, posters and descriptions come from TMDB. A key of your own is free.'**
  String get accountTmdbHelp;

  /// Under the field: the person has copied the other of the two things on TMDB's page.
  ///
  /// In en, this message translates to:
  /// **'This is TMDB\'s long access token. Copy the shorter API key instead.'**
  String get accountTmdbLongToken;

  /// A button on a page that has nothing to show without a TMDB key. It opens the form for one.
  ///
  /// In en, this message translates to:
  /// **'Enter a TMDB key'**
  String get accountTmdbEnter;

  /// A row of Settings that is there while a key for Nuvio is stored.
  ///
  /// In en, this message translates to:
  /// **'Remove Nuvio\'s TMDB key'**
  String get accountNuvioTmdbKey;

  /// Under "Remove Nuvio's TMDB key": where that key comes from.
  ///
  /// In en, this message translates to:
  /// **'Saved earlier for Nuvio\'s plugins'**
  String get accountNuvioTmdbKeyLine;

  /// The title of a question.
  ///
  /// In en, this message translates to:
  /// **'Remove Nuvio\'s TMDB key?'**
  String get accountNuvioTmdbRemove;

  /// Under the question whether to remove the key.
  ///
  /// In en, this message translates to:
  /// **'Nuvio\'s plugins then use the same key as the rest of the app.'**
  String get accountNuvioTmdbRemoveBody;

  /// A short message on any screen, once, when the app is no longer signed in at a service that keeps what was watched. {service} is its name: Trakt, Simkl, MyAnimeList or AniList. A phone shows two short lines of it beside a button that opens the settings; a TV shows one line, above accountSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in to {service} has ended.'**
  String accountSignInEnded(String service);

  /// On a TV, under accountSignInEnded: where to sign in again. Settings and Accounts are the names of the page and of its part, as settings and accounts have them.
  ///
  /// In en, this message translates to:
  /// **'Sign in again under Settings, Accounts.'**
  String get accountSignInAgain;

  /// The name of a service, as it writes itself. Not translated.
  ///
  /// In en, this message translates to:
  /// **'Trakt'**
  String get accountTrakt;

  /// The name of a service, as it writes itself. Not translated.
  ///
  /// In en, this message translates to:
  /// **'Simkl'**
  String get accountSimkl;

  /// The name of a service, as it writes itself. Not translated.
  ///
  /// In en, this message translates to:
  /// **'MyAnimeList'**
  String get accountMyAnimeList;

  /// The name of a service, as it writes itself. Not translated.
  ///
  /// In en, this message translates to:
  /// **'AniList'**
  String get accountAniList;

  /// The caption over the services that keep what somebody watched: Trakt, Simkl, MyAnimeList, AniList.
  ///
  /// In en, this message translates to:
  /// **'Tracking'**
  String get accountTracking;

  /// What the Accounts part of the settings holds, under its name in the list. It names the best known; short is better than complete.
  ///
  /// In en, this message translates to:
  /// **'Subtitles, tracking, debrid and more'**
  String get accountSectionLine;

  /// The state of a tracking service, under its name: somebody is signed in there.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get accountConnected;

  /// The state of a tracking service, under its name: nobody is signed in there.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get accountNotConnected;

  /// The state of a tracking service, under its name. A press on the row signs in again.
  ///
  /// In en, this message translates to:
  /// **'This sign-in has ended. Sign in again.'**
  String get accountEnded;

  /// The state of a tracking service, under its name: the device's protected storage doesn't hand out the sign-in. A press on the row tries again.
  ///
  /// In en, this message translates to:
  /// **'SkyStream can\'t read this sign-in. Try again, or sign in again.'**
  String get accountStuck;

  /// accountStuck on Linux, where the desktop's keyring keeps the sign-ins and may be locked.
  ///
  /// In en, this message translates to:
  /// **'SkyStream can\'t read this sign-in. Unlock your keyring, or sign in again.'**
  String get accountStuckKeyring;

  /// The title of a dialog that signs in at a tracking service.
  ///
  /// In en, this message translates to:
  /// **'Connect {service}'**
  String accountConnect(String service);

  /// In the dialog that signs in at a tracking service, over a button that opens its page in the browser.
  ///
  /// In en, this message translates to:
  /// **'Open {service}\'s page and allow SkyStream there. The code is filled in for you.'**
  String accountCodeHelpOpen(String service);

  /// On a tablet and a computer, right after accountCodeHelpOpen.
  ///
  /// In en, this message translates to:
  /// **'Or scan the QR code with your phone.'**
  String get accountCodeHelpScan;

  /// On a TV, in the dialog that signs in at a tracking service, over the QR code, the address and the code.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code with your phone, or go to the address on any device and type the code. Then allow SkyStream there.'**
  String get accountCodeHelpTv;

  /// A button that opens a service's website, as trakt.tv, in the browser.
  ///
  /// In en, this message translates to:
  /// **'Open {site}'**
  String accountCodeOpen(String site);

  /// What a press on the code does, for a screen reader, which reads the code after it.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get accountCodeCopy;

  /// In the dialog that signs in at a tracking service, until the code is there.
  ///
  /// In en, this message translates to:
  /// **'Asking for a code…'**
  String get accountCodeAsking;

  /// In that dialog, under the code: nobody has allowed SkyStream yet.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {service}…'**
  String accountCodeWaiting(String service);

  /// In that dialog, in the place of accountCodeWaiting. It goes on by itself.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach {service}. Trying again…'**
  String accountCodeTrying(String service);

  /// In that dialog, after its button couldn't open a browser. {address} is a short web address.
  ///
  /// In en, this message translates to:
  /// **'No browser opened. Go to {address} on any device and type the code.'**
  String accountCodeNoBrowser(String address);

  /// In that dialog, over a button that gets a new code.
  ///
  /// In en, this message translates to:
  /// **'The code has expired.'**
  String get accountCodeExpired;

  /// A button.
  ///
  /// In en, this message translates to:
  /// **'Get a new code'**
  String get accountCodeNew;

  /// Why nobody is signed in: the person said no on the service's page.
  ///
  /// In en, this message translates to:
  /// **'You declined at {service}.'**
  String accountDeclined(String service);

  /// Why nobody is signed in: the person allowed SkyStream to read their list, and not to write to it.
  ///
  /// In en, this message translates to:
  /// **'{service} gave the right to read only, so nothing could be sent. Allow SkyStream to write, too.'**
  String accountReadOnly(String service);

  /// Why nobody is signed in.
  ///
  /// In en, this message translates to:
  /// **'{service} doesn\'t accept this version of SkyStream. An update may help.'**
  String accountWrongApp(String service);

  /// Why nobody is signed in: the device's protected storage failed.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t store the sign-in, so you aren\'t connected.'**
  String get accountNotKept;

  /// Why a service's sign-in page can't be shown.
  ///
  /// In en, this message translates to:
  /// **'SkyStream\'s own browser can\'t start.'**
  String get accountNoOwnBrowser;

  /// accountNoOwnBrowser on Windows. WebView2 Runtime is the name of a program.
  ///
  /// In en, this message translates to:
  /// **'SkyStream\'s own browser can\'t start. On Windows 10 it needs Microsoft\'s WebView2 Runtime.'**
  String get accountNoOwnBrowserWindows;

  /// The title of a message; under it stands why.
  ///
  /// In en, this message translates to:
  /// **'{service} isn\'t connected'**
  String accountNotConnectedTitle(String service);

  /// A short message after somebody has signed in at a tracking service.
  ///
  /// In en, this message translates to:
  /// **'{service} is connected.'**
  String accountIsConnected(String service);

  /// A button that signs out at a tracking service.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get accountDisconnect;

  /// The title of a question.
  ///
  /// In en, this message translates to:
  /// **'Disconnect {service}?'**
  String accountDisconnectAsk(String service);

  /// Under that question.
  ///
  /// In en, this message translates to:
  /// **'What you watched stays on {service}.'**
  String accountDisconnectBody(String service);

  /// Behind accountDisconnectBody, when a film or an episode is still to be told to the service.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One thing you watched hasn\'t been sent yet and will be lost.} other{{count} things you watched haven\'t been sent yet and will be lost.}}'**
  String accountDisconnectWaiting(int count);

  /// Settings, Accounts: the title of the question that a press on a service's row asks once its sign-in has ended.
  ///
  /// In en, this message translates to:
  /// **'Your {service} sign-in has ended'**
  String accountEndedTitle(String service);

  /// As accountEndedTitle, when this device doesn't give the sign-in back.
  ///
  /// In en, this message translates to:
  /// **'SkyStream can\'t read your {service} sign-in'**
  String accountStuckTitle(String service);

  /// Under accountEndedTitle and accountStuckTitle. The buttons are accountDisconnect and accountRenew.
  ///
  /// In en, this message translates to:
  /// **'Sign in again to go on syncing what you watch. If you disconnect, what you watched stays on {service}.'**
  String accountRenewBody(String service);

  /// Behind accountRenewBody, when a film or an episode is still to be told to the service.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One thing you watched hasn\'t been sent yet. Disconnecting loses it.} other{{count} things you watched haven\'t been sent yet. Disconnecting loses them.}}'**
  String accountRenewWaiting(int count);

  /// The button that signs in anew where a sign-in has ended.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get accountRenew;

  /// The device drops a good part of the pictures of the video that plays, and there is no lighter source or quality to offer. Shown as a brief notice over the video.
  ///
  /// In en, this message translates to:
  /// **'This video is too heavy for this device.'**
  String get playerTooHeavy;

  /// As playerTooHeavy, with the place where something lighter is: the player's options, then the tab in them, both by the names they have on the screen.
  ///
  /// In en, this message translates to:
  /// **'This video is too heavy for this device. Lighter: {options} › {tab}'**
  String playerTooHeavyLighter(String options, String tab);

  /// Why one source gave up: the certificate of its site wasn't accepted, which a wrong clock causes most often. A lowercase fragment, used like the other playerReason strings. The same words as extFaultInsecure.
  ///
  /// In en, this message translates to:
  /// **'the connection isn\'t safe, check your device\'s date and time'**
  String get playerReasonNotSafe;

  /// Why one source gave up: its server refused the link or no longer has it, as when it has expired. A lowercase fragment, used like the other playerReason strings.
  ///
  /// In en, this message translates to:
  /// **'the link no longer works'**
  String get playerReasonLinkGone;

  /// Under the link that plays, in the player's list of sources: the processor decodes the picture, since the device's own decoder can't. It costs more power.
  ///
  /// In en, this message translates to:
  /// **'Decoded in software'**
  String get playerPanelSourceSoftware;

  /// Under the link that plays, in the player's list of sources: its site let the app in after a check that asks for a person.
  ///
  /// In en, this message translates to:
  /// **'Passed a site check'**
  String get playerPanelSourceChecked;

  /// In the player's Audio tab, over a Retry button.
  ///
  /// In en, this message translates to:
  /// **'The audio tracks couldn\'t be read'**
  String get playerPanelAudioUnread;

  /// Under the audio delay in the player: it is there again the next time this title plays from this source.
  ///
  /// In en, this message translates to:
  /// **'Remembered for this title'**
  String get playerPanelAudioDelayKept;

  /// On a track in the player's Audio and Subtitles tabs: subtitles that only translate what is said in another language, or what is written in the picture.
  ///
  /// In en, this message translates to:
  /// **'Forced'**
  String get playerPanelTrackForced;

  /// On a subtitle track: it is for people who are deaf or hard of hearing, and says the sounds too. The usual short form.
  ///
  /// In en, this message translates to:
  /// **'SDH'**
  String get playerPanelTrackSdh;

  /// On a track in the player's Audio and Subtitles tabs: people talk about the film in it.
  ///
  /// In en, this message translates to:
  /// **'Commentary'**
  String get playerPanelTrackCommentary;

  /// Under a subtitle file in the player that could not be fetched or read. A press on the row tries again.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load · Try again'**
  String get playerPanelSubtitleFailed;

  /// In the player's Subtitles tab, over a Retry button; and under a file of the online search that is in no format the app reads.
  ///
  /// In en, this message translates to:
  /// **'The subtitles couldn\'t be read'**
  String get playerPanelSubtitleUnread;

  /// In the player, under a result of the online subtitle search that was pressed: its file has subtitles for other episodes of the series, not for the one that plays.
  ///
  /// In en, this message translates to:
  /// **'This episode isn\'t in the file'**
  String get playerPanelSubtitleNoEpisode;

  /// Under "Load subtitle file" in the player, after a press on it did nothing: many TVs have no file browser.
  ///
  /// In en, this message translates to:
  /// **'This device has no app to choose files with'**
  String get playerPanelSubtitleNoPicker;

  /// In the player's Subtitles tab: another subtitle that shows at the same time as the first, for learning a language.
  ///
  /// In en, this message translates to:
  /// **'Second subtitle'**
  String get playerPanelSubtitleSecond;

  /// The last chip over the results of the player's subtitle search, and the title of the list it opens: every language that subtitles can be searched in. The chips before it are a few of them.
  ///
  /// In en, this message translates to:
  /// **'All languages'**
  String get playerSearchAllLanguages;

  /// On the player's Subtitle style page: subtitles whose maker gave them fonts, colours and places of their own, as those of animation often have (ASS). Its value is playerStyleAsMade or playerStyleMine.
  ///
  /// In en, this message translates to:
  /// **'Styled subtitles'**
  String get playerStyleStyled;

  /// Value of playerStyleStyled: they look as their maker wanted.
  ///
  /// In en, this message translates to:
  /// **'As made'**
  String get playerStyleAsMade;

  /// Value of playerStyleStyled: they look like all other subtitles, with the size, the colours and the font that the person picked on this page.
  ///
  /// In en, this message translates to:
  /// **'My style'**
  String get playerStyleMine;

  /// In the numbers that the player shows over a film for whoever looks for a fault: the label before the name of the part that plays it, such as "media3" or "mpv".
  ///
  /// In en, this message translates to:
  /// **'Engine'**
  String get playerStatsEngine;

  /// In the same numbers: the label before the picture's size and how many pictures a second are drawn, "1920 × 1080 · 24 fps".
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get playerStatsPicture;

  /// In the same numbers: the label before the video's decoder, where it is decoded and its bit rate, "hevc · hardware · 8.4 Mbit/s".
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get playerStatsVideo;

  /// In the same numbers, after a decoder's name: the device's video chip decodes the film.
  ///
  /// In en, this message translates to:
  /// **'hardware'**
  String get playerStatsHardware;

  /// In the same numbers, after a decoder's name: the processor decodes the film, which costs more power.
  ///
  /// In en, this message translates to:
  /// **'software'**
  String get playerStatsSoftware;

  /// In the same numbers: the label before how much of the film is loaded ahead, "42 s · 38 MB".
  ///
  /// In en, this message translates to:
  /// **'Buffer'**
  String get playerStatsBuffer;

  /// In the same numbers: the label before how many pictures came too late to be shown.
  ///
  /// In en, this message translates to:
  /// **'Dropped frames'**
  String get playerStatsDropped;

  /// Settings, App: a switch. The player shows technical numbers over the film.
  ///
  /// In en, this message translates to:
  /// **'Playback stats'**
  String get playerStatsRow;

  /// The line under the switch playerStatsRow.
  ///
  /// In en, this message translates to:
  /// **'Shows decoder, bit rate, buffer and dropped frames over the film'**
  String get playerStatsRowLine;

  /// Settings, Player: a switch. While a finger drags the seek bar the film shows in small over it, at the place the finger is at.
  ///
  /// In en, this message translates to:
  /// **'Pictures on the seek bar'**
  String get playerSeekPicturesRow;

  /// The line of the choice "Auto" in Settings, Subtitles, Subtitle language: which language a video's subtitle starts in.
  ///
  /// In en, this message translates to:
  /// **'The app\'s language, or English if there is none in it'**
  String get playerSubtitleLanguageAuto;

  /// The player before its first picture: the link that is being opened. {source} is its name, 'Nimbus · 2160p' say.
  ///
  /// In en, this message translates to:
  /// **'Trying {source}'**
  String playerStartupTrying(String source);

  /// The same line while the links are checked and none is being opened yet.
  ///
  /// In en, this message translates to:
  /// **'Checking the sources…'**
  String get playerStartupChecking;

  /// The same line on a TV once the viewer moves in the list: the player waits for their choice. Also the main button of a film's or a series' page, when the extensions have titles that a person has to choose from.
  ///
  /// In en, this message translates to:
  /// **'Choose a source'**
  String get playerStartupHeld;

  /// The same line when a torrent holds several videos and the viewer has to say which one to play.
  ///
  /// In en, this message translates to:
  /// **'Choose a file'**
  String get playerStartupChooseFile;

  /// Over the list of a torrent's videos: how many there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} file} other{{count} files}}'**
  String playerStartupFiles(int count);

  /// Button where nothing would play: asks for the links again and starts over.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get playerStartupTryAgain;

  /// Button beside Try again where the player here can't play this kind of link and others may, and the title of the choice of them it opens.
  ///
  /// In en, this message translates to:
  /// **'Open in another player'**
  String get playerStartupElsewhere;

  /// The same button when only one player is meant. {player} is an app's name, 'MX Player' say.
  ///
  /// In en, this message translates to:
  /// **'Open in {player}'**
  String playerStartupElsewhereIn(String player);

  /// Under that button, or under a player's name in the choice, before it is opened. {headers} are names of HTTP headers, 'Referer, Origin' say.
  ///
  /// In en, this message translates to:
  /// **'{player} can\'t send {headers}, which this source may need.'**
  String playerStartupElsewhereLost(String player, String headers);

  /// In the same place: that player can't go on where the film was left.
  ///
  /// In en, this message translates to:
  /// **'{player} starts it from the beginning.'**
  String playerStartupElsewhereOver(String player);

  /// In the same place, once it was to be opened and isn't installed.
  ///
  /// In en, this message translates to:
  /// **'{player} isn\'t on this device.'**
  String playerStartupElsewhereMissing(String player);

  /// In the same place, once it was to be opened and didn't take the link.
  ///
  /// In en, this message translates to:
  /// **'{player} didn\'t open the link.'**
  String playerStartupElsewhereFailed(String player);

  /// Action inside the Nuvio card on a MOVIE, which opens the sources sheet and starts the scrapers.
  ///
  /// In en, this message translates to:
  /// **'Search for sources'**
  String get nuvioSearchForStreams;

  /// Action inside the Stremio card on a MOVIE, which opens the sources sheet and asks every installed stream add-on.
  ///
  /// In en, this message translates to:
  /// **'Search Stremio add-ons'**
  String get stremioSearchAddons;

  /// In the sources panel, which lists every source of a film or an episode. On its status line, after a press on a torrent, while the person's debrid service (Real-Debrid, AllDebrid or TorBox) turns it into a direct link. The first step: the torrent's magnet link goes to the service, which the placeholder names.
  ///
  /// In en, this message translates to:
  /// **'Sending magnet to {service}…'**
  String sourcesDebridSending(String service);

  /// In the sources panel, which lists every source of a film or an episode. On its status line, after a press on a torrent, while the person's debrid service (Real-Debrid, AllDebrid or TorBox) turns it into a direct link. The second step: the service finds out which files are in the torrent.
  ///
  /// In en, this message translates to:
  /// **'Reading torrent contents…'**
  String get sourcesDebridReading;

  /// In the sources panel, which lists every source of a film or an episode. On its status line, after a press on a torrent, while the person's debrid service (Real-Debrid, AllDebrid or TorBox) turns it into a direct link. The service, which the placeholder names, doesn't have the file yet and fetches it, and hasn't said how much of it is there.
  ///
  /// In en, this message translates to:
  /// **'{service}: preparing…'**
  String sourcesDebridPreparing(String service);

  /// In the sources panel, which lists every source of a film or an episode. On its status line, after a press on a torrent, while the person's debrid service (Real-Debrid, AllDebrid or TorBox) turns it into a direct link. The service, which the first placeholder names, fetches the file; the second is how much of it is there, 0 to 100.
  ///
  /// In en, this message translates to:
  /// **'{service}: downloading {percent}%'**
  String sourcesDebridFetching(String service, int percent);

  /// In the sources panel, which lists every source of a film or an episode. On its status line, after a press on a torrent, while the person's debrid service (Real-Debrid, AllDebrid or TorBox) turns it into a direct link. The last step: the service has the file and makes the direct link to it.
  ///
  /// In en, this message translates to:
  /// **'Unlocking direct link…'**
  String get sourcesDebridUnlocking;

  /// The title page on a TV: a toast after Remove from history could not take the title out of the watch history.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove this title from history'**
  String get titleForgetFailed;

  /// Title page, one line over the grey places of the episodes: the title has been loading for eight seconds, and still does. No button beside it.
  ///
  /// In en, this message translates to:
  /// **'Still loading. This one takes longer than usual.'**
  String get titleStillLoading;

  /// Title page: what Play says from a press that came before it is known what it plays, until that plays.
  ///
  /// In en, this message translates to:
  /// **'Opening…'**
  String get titleOpening;

  /// Title page, on a wide window: the button that adds the title to the bookmarks, once it is in them. It says 'Bookmark' before.
  ///
  /// In en, this message translates to:
  /// **'Bookmarked'**
  String get titleBookmarked;

  /// Title page: a toast under the title's name, after a long press on it.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get titleNameCopied;

  /// Title page: how long a film or an episode is, in short, when that is under an hour, behind a stopwatch: "48m".
  ///
  /// In en, this message translates to:
  /// **'{count}m'**
  String titleRuntimeShort(int count);

  /// Title page: how long a film is, in short, when that is whole hours, behind a stopwatch: "2h".
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String titleRuntimeHours(int hours);

  /// Title page: how long a film is, in short, behind a stopwatch: "2h 14m".
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String titleRuntimeLong(int hours, int minutes);

  /// Title page: the next episode to air, by its number and its season.
  ///
  /// In en, this message translates to:
  /// **'Episode {number} of Season {season}'**
  String titleEpisodeOfSeason(int number, int season);

  /// Title page: the next episode to air, when nobody sent its number.
  ///
  /// In en, this message translates to:
  /// **'Next episode'**
  String get titleNextEpisode;

  /// Title page: over the time that is left, such as '2 days 14 h', which stands on a line of its own. The episode is 'Episode 9', 'Episode 1 of Season 2' or 'Next episode'.
  ///
  /// In en, this message translates to:
  /// **'{episode} airs in'**
  String titleAirsIn(String episode);

  /// Title page: in place of the time that is left, once the episode's time has come while the page is open.
  ///
  /// In en, this message translates to:
  /// **'Airing now'**
  String get titleAiringNow;

  /// Title page: the days left until an episode airs; the hours may stand behind it.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{{days} day} other{{days} days}}'**
  String titleDays(int days);

  /// Title page: the hours left until an episode airs, in short; days may stand before it, minutes behind it.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String titleHours(int hours);

  /// Title page: the name and tooltip of the round button beside the word Episodes, while the first episode is on top. A press puts the last one on top.
  ///
  /// In en, this message translates to:
  /// **'Sort episodes, ascending'**
  String get titleSortAscending;

  /// Title page: the name and tooltip of the round button beside the word Episodes, while the last episode is on top. A press puts the first one on top.
  ///
  /// In en, this message translates to:
  /// **'Sort episodes, descending'**
  String get titleSortDescending;

  /// Title page: what a screen reader says of the episodes shown of a long season, twenty at a time, which the page writes as 21–40.
  ///
  /// In en, this message translates to:
  /// **'Episodes {from} to {to}'**
  String titleSpokenRange(int from, int to);

  /// Title page: what a screen reader calls the button that shows which twenty episodes of a long season are open, as 21–40, and opens the list to pick others from. {episodes} is as Episodes 21 to 40.
  ///
  /// In en, this message translates to:
  /// **'{episodes}, change range'**
  String titleChangeRange(String episodes);

  /// Title page: the Play button where it plays one of a series' special episodes, in place of 'Play S1 E4'. {label} is the word for Play or for Resume.
  ///
  /// In en, this message translates to:
  /// **'{label} Special {episode}'**
  String titlePlaySpecial(String label, int episode);

  /// One of a series' special episodes by its number, in place of 'S1 E4', over its sources in the sources panel.
  ///
  /// In en, this message translates to:
  /// **'Special {episode}'**
  String titleSpecialNumber(int episode);

  /// Title page, an episode's menu: marks the episode as watched.
  ///
  /// In en, this message translates to:
  /// **'Mark as watched'**
  String get titleMarkWatched;

  /// Title page, an episode's menu: takes the mark off an episode that is marked as watched, and forgets where it was left.
  ///
  /// In en, this message translates to:
  /// **'Mark as unwatched'**
  String get titleMarkUnwatched;

  /// Title page, an episode's menu: marks this episode and all before it, from the first season on, as watched.
  ///
  /// In en, this message translates to:
  /// **'Mark as watched up to here'**
  String get titleMarkUpTo;

  /// Title page: a short message once episodes were marked as watched by hand.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} episode marked as watched} other{{count} episodes marked as watched}}'**
  String titleMarkedWatched(int count);

  /// Title page: a short message once the marks were taken off episodes by hand.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} episode marked as unwatched} other{{count} episodes marked as unwatched}}'**
  String titleMarkedUnwatched(int count);

  /// Title page: the name and tooltip of the round button beside the word Episodes that takes the last marks back. {what} is as 24 episodes marked as watched.
  ///
  /// In en, this message translates to:
  /// **'Undo: {what}'**
  String titleUndoMarks(String what);

  /// Title page on a TV, whose short messages have no button: what was marked, and where the button is that takes it back. {what} is as 24 episodes marked as watched.
  ///
  /// In en, this message translates to:
  /// **'{what}. Undo is above the episodes.'**
  String titleUndoIsAbove(String what);

  /// Title page: a short message once the last marks were taken back.
  ///
  /// In en, this message translates to:
  /// **'Undone'**
  String get titleMarksUndone;

  /// Title page: a short message when the last marks could not be taken back.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t undo. Try again.'**
  String get titleUndoFailed;

  /// Title page: a short message when all episodes up to one were to be marked as watched and one of the seasons before it did not load. {season} is as Season 3.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load {season}. Nothing was marked.'**
  String titleMarkNoSeason(String season);

  /// Title page: a short message when marks could not be saved.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. Nothing was marked.'**
  String get titleMarksNotSaved;

  /// Title page, on an episode's card: all episodes up to this one are to be marked as watched, and a season before it is loading first. {season} is as Season 3.
  ///
  /// In en, this message translates to:
  /// **'Loading {season}…'**
  String titleLoadingSeason(String season);

  /// Title page: the button beside the order of a season's episodes, whose glyph is a ticked box. Then a press on an episode ticks it, to do something with several at once.
  ///
  /// In en, this message translates to:
  /// **'Select episodes'**
  String get titleSelectEpisodes;

  /// Title page: an entry in an episode's menu. It ticks this one, and a press on others then ticks those too.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get titleSelectThis;

  /// Title page: how many episodes are ticked, in the bar that says what can be done with them.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String titleSelectedCount(int count);

  /// Title page: a button in the bar over ticked episodes. It ticks every episode of the season that is open.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get titleSelectAll;

  /// Title page: what the button 'Select all' says once a whole season is ticked: it then ticks every episode of every season, {count} in all. It is as short as it can be.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String titleSelectWhole(int count);

  /// Title page: as 'All 2,400', where nobody knows how many episodes there are in all.
  ///
  /// In en, this message translates to:
  /// **'All seasons'**
  String get titleSelectSeasons;

  /// Title page: the name of the × in the bar over ticked episodes, for a screen reader and as its tooltip. In an episode's menu it is an entry.
  ///
  /// In en, this message translates to:
  /// **'Stop selecting'**
  String get titleStopSelecting;

  /// Title page: a button in the bar over ticked episodes, beside 'Watched': it marks them all as unwatched. It is as short as it can be.
  ///
  /// In en, this message translates to:
  /// **'Unwatched'**
  String get titleUnwatched;

  /// Title page: a message after 'All 2,400' when a season that had to be loaded for it didn't come. {season} is 'Season 3' or the season's own name.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load {season}. Nothing more was selected.'**
  String titleSelectNoSeason(String season);

  /// On the card of an anime's episode, a small tag in front of its facts, and read out with it: the episode isn't part of the story it is made after (what fans call a filler episode). One word; many languages keep the English one.
  ///
  /// In en, this message translates to:
  /// **'Filler'**
  String get titleFiller;

  /// On the card of an anime's episode, a small tag in front of its facts, and read out with it: the episode only tells again what happened before.
  ///
  /// In en, this message translates to:
  /// **'Recap'**
  String get titleRecap;

  /// A switch in the menu over an anime's episodes, and in Settings, Player: with it the next episode is always one of the story. Filler as in titleFiller.
  ///
  /// In en, this message translates to:
  /// **'Skip filler episodes'**
  String get titleSkipFiller;

  /// The line under Skip filler episodes in the menu over an anime's episodes: what it leaves out.
  ///
  /// In en, this message translates to:
  /// **'Filler and recaps'**
  String get titleSkipFillerLine;

  /// Title page: the heading over a row of the people who play in it, each with a picture.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get titleCast;

  /// Title page, for a screen reader: who speaks an anime's character, after the character's name and part.
  ///
  /// In en, this message translates to:
  /// **'Voice: {name}'**
  String titleCastVoice(String name);

  /// Title page: the heading over a row of videos about the title, which open outside the app.
  ///
  /// In en, this message translates to:
  /// **'Trailers & extras'**
  String get titleTrailers;

  /// Title page: a small badge, drawn in capitals, on the picture of a video that has no name of its own; a screen reader hears it as the video's name.
  ///
  /// In en, this message translates to:
  /// **'Trailer'**
  String get titleTrailer;

  /// Title page, for a screen reader: one of several videos that have no name of their own, by its place in their row.
  ///
  /// In en, this message translates to:
  /// **'Trailer {number}'**
  String titleTrailerNumber(int number);

  /// Title page: at the end of the heading 'Available sources', as in '3 of 6 providers': how many of the person's providers have this film or series, of all that were asked. It grows as they answer.
  ///
  /// In en, this message translates to:
  /// **'{having} of {asked, plural, =1{{asked} provider} other{{asked} providers}}'**
  String titleSourcesHaving(int having, int asked);

  /// Title page: under 'No results found.' where the providers that have a film or series would be: how many were asked, all of which have answered or failed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Searched {count} provider} other{Searched {count} providers}}'**
  String titleSourcesSearched(int count);

  /// Title page: how many of the person's providers failed or gave no answer when asked whether they have this film or series. A Retry button stands beside it, unless none of them can be asked again.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider didn\'t answer} other{{count} providers didn\'t answer}}'**
  String titleSourcesUnanswered(int count);

  /// Title page: what a screen reader says for the grey places under 'Available sources' while the person's providers are asked whether they have this film or series.
  ///
  /// In en, this message translates to:
  /// **'Searching your providers'**
  String get titleSourcesSearching;

  /// Title page: the heading over a row of posters of similar films and series.
  ///
  /// In en, this message translates to:
  /// **'More like this'**
  String get titleMoreLikeThis;

  /// Action inside the Nuvio card on a SERIES. A series needs a season and an episode before there is anything to scrape, so this opens the episode picker rather than the sources sheet.
  ///
  /// In en, this message translates to:
  /// **'Choose an episode'**
  String get nuvioChooseEpisode;

  /// Pill in the Nuvio card header saying how many scrapers are switched on and supported on this platform. The card is hidden entirely when the count would be zero, so the zero case never renders.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} scraper} other{{count} scrapers}}'**
  String nuvioScraperCount(int count);

  /// Action inside the Stremio card on a SERIES. The card is a shortcut to one episode - the first of the selected season - and names it, because the episode list further down the page is how any other episode is reached. Replaced 'Play S1 E1', which claimed the tap would start playback when it opens a list of sources.
  ///
  /// In en, this message translates to:
  /// **'Search add-ons: S{season} E{episode}'**
  String stremioSearchAddonsForEpisode(int season, int episode);

  /// Pill in the Stremio card header saying how many installed add-ons can answer a stream request. Catalog-only add-ons are not counted, and the card is hidden entirely when the count would be zero, so the zero case never renders.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} add-on} other{{count} add-ons}}'**
  String stremioAddonCount(int count);

  /// In the panel that opens for Download on a film or an episode, which lists only the sources that can be saved. How many it lists, and how many others were found that can't be saved, such as torrents.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} source} other{{count} sources}}, {others} can\'t be saved'**
  String sourcesCountNotSaved(int count, int others);

  /// A toast after Play on a torrent, for a person who chose another player: that player can't get a torrent from the app on this device, so the app's own player plays it.
  ///
  /// In en, this message translates to:
  /// **'Torrents play in the built-in player on this device.'**
  String get titleTorrentsStay;

  /// A short message on a title page, once the built-in player has closed. Another app was to play a torrent, which it reads from SkyStream, but Android didn't allow SkyStream to go on running in the background. {player} is that app's name, as VLC.
  ///
  /// In en, this message translates to:
  /// **'The system didn\'t let SkyStream run behind {player}, so this opened in the built-in player.'**
  String titleTorrentRefused(String player);

  /// A short message on a title page, once the built-in player has closed. Another app was to play a torrent whose files don't say which episode they are; the built-in player has asked the person. {player} is that app's name, as VLC.
  ///
  /// In en, this message translates to:
  /// **'This torrent has several videos, and {player} can\'t ask which one, so it opened in the built-in player.'**
  String titleTorrentUnclear(String player);

  /// The tooltip of a button in the header of a title's sources, and the title of the form it opens: the person says which title Nuvio's scrapers are asked for.
  ///
  /// In en, this message translates to:
  /// **'Search manually'**
  String get sourcesByHand;

  /// At the top of the form for a search by hand.
  ///
  /// In en, this message translates to:
  /// **'Type a title or a TMDB ID. Only the Nuvio scrapers are asked again.'**
  String get sourcesByHandHelp;

  /// The label of the form's field.
  ///
  /// In en, this message translates to:
  /// **'Title or TMDB ID'**
  String get sourcesByHandField;

  /// Under the field: names can't be looked up.
  ///
  /// In en, this message translates to:
  /// **'Without a TMDB key only an ID works, such as tmdb:603.'**
  String get sourcesByHandNeedsKey;

  /// Under the field, for an id such as tt0133093.
  ///
  /// In en, this message translates to:
  /// **'An IMDb ID needs a TMDB key. A TMDB ID works without one.'**
  String get sourcesByHandImdbNeedsKey;

  /// Under the field, for an address of themoviedb.org.
  ///
  /// In en, this message translates to:
  /// **'That address is a movie\'s, and this is a series.'**
  String get sourcesByHandIsFilm;

  /// Under the field, for an address of themoviedb.org.
  ///
  /// In en, this message translates to:
  /// **'That address is a series\', and this is a movie.'**
  String get sourcesByHandIsSeries;

  /// Under the field: the lookup of a name failed, offline or not.
  ///
  /// In en, this message translates to:
  /// **'TMDB couldn\'t be asked. An ID works all the same.'**
  String get sourcesByHandFailed;

  /// A title that is known by its id alone, in the form's list and in the panel's header.
  ///
  /// In en, this message translates to:
  /// **'TMDB ID {id}'**
  String sourcesByHandId(String id);

  /// A button of the form: the scrapers are asked for the title of the page again.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get sourcesByHandReset;

  /// In the header of a title's sources, in place of the title's name, after a search by hand. The title can have a year after it, as in Low Orbit, 2019.
  ///
  /// In en, this message translates to:
  /// **'Searching: {title}'**
  String sourcesSearchingFor(String title);

  /// Title page, the first button of a film or series from TMDB or AniList, whose sources come from the person's extensions: it goes to the part of the page that lists which of them have it ('Available sources'). While they are being asked it says searchOneSearching; once one has the film, play; and playerStartupHeld where the person has to choose from titles like it.
  ///
  /// In en, this message translates to:
  /// **'Find sources'**
  String get titleFindStreams;

  /// Title page, the heading of a small card under 'Available sources', when both Stremio's add-ons and Nuvio's scrapers can look for sources of this film or series. When only one of them can, the heading is 'Nuvio plugins' or 'Stremio add-ons'.
  ///
  /// In en, this message translates to:
  /// **'More sources'**
  String get titleDirectLinks;

  /// Title page, under the heading 'Nuvio plugins' of a small card: its scrapers find sources by the number that TMDB (The Movie Database) has for the film or series, and the best one comes first in the list.
  ///
  /// In en, this message translates to:
  /// **'Sources found by TMDB ID, best first.'**
  String get titleDirectFromScrapers;

  /// Title page, under the heading 'Stremio add-ons' of a small card whose button looks for sources of the film or series.
  ///
  /// In en, this message translates to:
  /// **'From your add-ons, best first.'**
  String get titleDirectFromAddons;

  /// Title page, under the heading 'More sources' of a small card, when both Stremio's add-ons and Nuvio's scrapers can look for sources of the film or series.
  ///
  /// In en, this message translates to:
  /// **'From your add-ons and scrapers, best first.'**
  String get titleDirectFromBoth;

  /// Title page of a film or series from Stremio, in small type under the button 'Search Stremio add-ons': who is asked. The number of add-ons may stand before it, as in "3 add-ons · Sources from your enabled add-ons".
  ///
  /// In en, this message translates to:
  /// **'Sources from your enabled add-ons'**
  String get titleStreamsFromAddons;

  /// Title page of a film or series from Stremio, where Play would be: no add-on that is switched on says that it has sources for such a title. The button gridManageAddons stands over it.
  ///
  /// In en, this message translates to:
  /// **'None of your add-ons have sources for this title.'**
  String get titleNoAddonHasIt;

  /// Title page of an anime from AniList, in the place of the card 'More sources'. The person's extensions can still have it, so only what add-ons and scrapers would add is missing.
  ///
  /// In en, this message translates to:
  /// **'This anime isn\'t linked to TMDB, so no more sources can be found.'**
  String get titleNoDirectNotLinked;

  /// Title page, in the place of the card 'More sources', when the app has no TMDB key to ask TMDB (The Movie Database) with. Worded as "This anime isn't linked to TMDB, so no more sources can be found." is.
  ///
  /// In en, this message translates to:
  /// **'The app has no TMDB key, so no more sources can be found.'**
  String get titleNoDirectNeedsKey;

  /// Title page, in the place of the card 'More sources', when TMDB (The Movie Database) refused the app's key. Worded as "This anime isn't linked to TMDB, so no more sources can be found." is.
  ///
  /// In en, this message translates to:
  /// **'TMDB refused the key, so no more sources can be found.'**
  String get titleNoDirectKeyRefused;

  /// Title page, in the place of the card 'More sources', when TMDB (The Movie Database) couldn't be reached. Worded as "This anime isn't linked to TMDB, so no more sources can be found." is.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach TMDB, so no more sources can be found.'**
  String get titleNoDirectUnreachable;

  /// Title page, the label of one of a title's details: when it was shown, as an add-on writes it, such as 2024–2025. It is a column's label like 'Release date', not a state.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get titleDetailRelease;

  /// Title page, the label of one of a title's details: what it won, as an add-on writes it, such as '2 wins & 5 nominations'.
  ///
  /// In en, this message translates to:
  /// **'Awards'**
  String get titleDetailAwards;

  /// Title page, the label of one of a title's details: the Stremio add-on that describes the title, such as Cinemeta.
  ///
  /// In en, this message translates to:
  /// **'Add-on'**
  String get titleDetailAddon;

  /// Title page, the label of one of a title's details: its number at IMDb, such as tt9876543.
  ///
  /// In en, this message translates to:
  /// **'IMDb ID'**
  String get titleDetailImdbId;

  /// Title page, where a film stands ('Status'): people only say that it is to be made.
  ///
  /// In en, this message translates to:
  /// **'Rumored'**
  String get titleStatusRumored;

  /// Title page, where a film or a series stands ('Status'): it is planned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get titleStatusPlanned;

  /// Title page, where a film or a series stands ('Status'): it is being made.
  ///
  /// In en, this message translates to:
  /// **'In production'**
  String get titleStatusInProduction;

  /// Title page, where a film stands ('Status'): it has been shot and is being finished.
  ///
  /// In en, this message translates to:
  /// **'Post-production'**
  String get titleStatusPostProduction;

  /// Title page, where a film stands ('Status'): it is out.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get titleStatusReleased;

  /// Title page, where a series stands ('Status'): it goes on, and more episodes are to come.
  ///
  /// In en, this message translates to:
  /// **'Returning series'**
  String get titleStatusReturning;

  /// Title page, where a series stands ('Status'): it has ended, and no more episodes are to come.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get titleStatusEnded;

  /// Title page, where a series stands ('Status'): only a first episode was made, to try it out.
  ///
  /// In en, this message translates to:
  /// **'Pilot'**
  String get titleStatusPilot;

  /// Title page, where an anime stands ('Status'): it isn't out yet.
  ///
  /// In en, this message translates to:
  /// **'Not out yet'**
  String get titleStatusNotReleased;

  /// Title page, where an anime stands ('Status'): it has stopped for a while and is to go on later.
  ///
  /// In en, this message translates to:
  /// **'On hiatus'**
  String get titleStatusOnHiatus;

  /// Title page, under the story: who directed it, one name or several.
  ///
  /// In en, this message translates to:
  /// **'Director: {names}'**
  String titleCreditDirector(String names);

  /// Title page, under the story: who created the series, one name or several.
  ///
  /// In en, this message translates to:
  /// **'Creator: {names}'**
  String titleCreditCreator(String names);

  /// Title page, under the story: who wrote it, one name or several.
  ///
  /// In en, this message translates to:
  /// **'Writer: {names}'**
  String titleCreditWriter(String names);

  /// Title page, after 'Director:', 'Creator:' or 'Writer:' when there are more names than have room: the first two, and how many more there are, never fewer than two.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{names} and {count} others}}'**
  String titleNamesAndOthers(String names, int count);

  /// Title page: the download of an episode, in the menu of the episode, and what a screen reader says of its button. It waits for its turn behind other downloads.
  ///
  /// In en, this message translates to:
  /// **'Download queued'**
  String get downloadIsQueued;

  /// The same, just after it was begun: nothing has arrived yet.
  ///
  /// In en, this message translates to:
  /// **'Download starting'**
  String get downloadIsStarting;

  /// In the menu of an episode, while its file is being downloaded, with how much has arrived, "37%".
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}'**
  String downloadIsRunning(String percent);

  /// The same, while the person has paused it.
  ///
  /// In en, this message translates to:
  /// **'Download paused'**
  String get downloadIsPaused;

  /// The same, while it waits for the network or for a busy site. It goes on by itself.
  ///
  /// In en, this message translates to:
  /// **'Download waiting'**
  String get downloadIsWaiting;

  /// What a screen reader says after "Downloading" or "Download paused": how much has arrived. The episode follows: "Downloading, 37 percent, S1 E4".
  ///
  /// In en, this message translates to:
  /// **'{percent} percent'**
  String downloadPercentSpoken(int percent);

  /// Title page, the label of one of a title's details: who wrote it.
  ///
  /// In en, this message translates to:
  /// **'Writer'**
  String get titleDetailWriter;

  /// Title page, the heading over the logos of the companies that produced the film or series.
  ///
  /// In en, this message translates to:
  /// **'Production'**
  String get titleProduction;

  /// Title page, the film's or series' one line, in the quotation marks of the language: “Nine orbits. One way down.”
  ///
  /// In en, this message translates to:
  /// **'“{tagline}”'**
  String titleTagline(String tagline);

  /// Title page: the heading of the list of a film's or an episode's sources, from which a person picks the one to download.
  ///
  /// In en, this message translates to:
  /// **'Select source'**
  String get titleSelectSource;

  /// Title page, dialog before a download: in the place of the file's size while its site is asked for it, and on the button 'Download now' once that was pressed meanwhile.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get titleDownloadChecking;

  /// Title page, dialog before a download: in the place of the file's size, when its site doesn't say it.
  ///
  /// In en, this message translates to:
  /// **'Size unknown'**
  String get titleDownloadSizeUnknown;

  /// Title page, dialog before a download: where the file will go. The Downloads folder is the system's own.
  ///
  /// In en, this message translates to:
  /// **'Will be saved in your Downloads folder'**
  String get titleDownloadToUsual;

  /// Title page, dialog before a download: where the file will go. {folder} is the name of the folder that the person chose in the settings.
  ///
  /// In en, this message translates to:
  /// **'Will be saved in {folder}'**
  String titleDownloadToFolder(String folder);

  /// Title page, dialog before a download on an iPhone or iPad: where the file will go, which is the app's own folder in the Files app.
  ///
  /// In en, this message translates to:
  /// **'Will be saved in SkyStream\'s own files'**
  String get titleDownloadToApp;

  /// Title page, after Download was pressed: the extension sent sources of the film or episode, but only of kinds that can't be downloaded, such as torrents.
  ///
  /// In en, this message translates to:
  /// **'None of these sources can be saved.'**
  String get titleDownloadNone;

  /// Title page, the heading of a short message after a source was picked for saving, or was saved without a question. Below it stand its source, its size and where it goes: 'Cinema · 1080p · 1.2 GB · Will be saved in your Downloads folder'.
  ///
  /// In en, this message translates to:
  /// **'Download started'**
  String get titleDownloadBegun;

  /// In the dialog before a download, when a person saves several episodes at once: it names the first and its source, and this line says how many follow. Each finds its own source later, from the same provider and never in a higher quality.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Then {count} more episode, from a source like this one} other{Then {count} more episodes, each from a source like this one}}'**
  String titleDownloadMore(int count);

  /// Ahead of an episode's name, over the sources that can be saved, when a person saves several episodes at once: a source is picked for the first of them. As in First of 12 · S1 E4.
  ///
  /// In en, this message translates to:
  /// **'First of {count}'**
  String titleDownloadFirstOf(int count);

  /// A short message on a title page, once a person has begun to save several episodes at once.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Downloading {count} episode} other{Downloading {count} episodes}}'**
  String titleDownloadsBegun(int count);

  /// A short message on a title page, once a person has begun to save several episodes at once and some of them couldn't be added.
  ///
  /// In en, this message translates to:
  /// **'Only {count} of {total} episodes could be added to your downloads.'**
  String titleDownloadsBegunSome(int count, int total);

  /// Title page, dialog before a download, when the app may not save files: the button that opens the app's page in the system's settings, where that can be allowed.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get titleDownloadOpenSettings;

  /// Title page of an anime from AniList, in the place of its episodes. The episodes come from TMDB (The Movie Database).
  ///
  /// In en, this message translates to:
  /// **'This anime isn\'t linked to TMDB, so its episodes can\'t be listed.'**
  String get titleNoEpisodesNotLinked;

  /// As titleNoEpisodesNotLinked, when the app has no TMDB key to ask TMDB (The Movie Database) with.
  ///
  /// In en, this message translates to:
  /// **'The app has no TMDB key, so the episodes can\'t be listed.'**
  String get titleNoEpisodesNeedsKey;

  /// As titleNoEpisodesNotLinked, when TMDB (The Movie Database) refused the app's key.
  ///
  /// In en, this message translates to:
  /// **'TMDB refused the key, so the episodes can\'t be listed.'**
  String get titleNoEpisodesKeyRefused;

  /// As titleNoEpisodesNotLinked, when TMDB (The Movie Database) didn't answer, as without a network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach TMDB, so the episodes can\'t be listed.'**
  String get titleNoEpisodesUnreachable;

  /// Title page, a short message after Play: the film or episode was downloaded, but the file is on a memory card or a drive that isn't there now, so the title plays from the internet instead, or not at all without a connection.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the downloaded copy. Is the card or drive connected?'**
  String get titleCopyOutOfReach;

  /// Title page: the name of the list that opens from the button 'Choose an episode', before sources of an episode are looked for. The series' name stands under it. A press on an episode there looks for its sources.
  ///
  /// In en, this message translates to:
  /// **'Select episode'**
  String get titleSelectEpisode;

  /// Why one source gave up: its server refuses the link, as one that has run out, and the app asked the add-on or the site for a new one without getting it. A lowercase fragment, used like the other playerReason strings.
  ///
  /// In en, this message translates to:
  /// **'the link has expired and couldn\'t be renewed'**
  String get playerReasonLinkNotRenewed;

  /// Line of an installed extension whose files are gone from the device. It does not run until they are downloaded again.
  ///
  /// In en, this message translates to:
  /// **'Its files are missing'**
  String get extFilesMissing;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The person pressed Add with nothing typed, where an address or a short code can be typed.
  ///
  /// In en, this message translates to:
  /// **'Enter an address or a code'**
  String get extFaultEmpty;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The person pressed Add with nothing typed, where only an address can be typed.
  ///
  /// In en, this message translates to:
  /// **'Enter an address'**
  String get extFaultEmptyAddress;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. What was typed is neither a web address nor a repository's short code.
  ///
  /// In en, this message translates to:
  /// **'That\'s neither a web address nor a code'**
  String get extFaultBadAddress;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. What was typed is no web address, where only an address can be typed.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a web address'**
  String get extFaultNoAddress;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. A repository can be added by a short code; nobody has registered the one that was typed.
  ///
  /// In en, this message translates to:
  /// **'No repository has that code. Check how it\'s written.'**
  String get extFaultUnknownCode;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The web service that turns a short code into a repository's address didn't take the question. The address itself works without it.
  ///
  /// In en, this message translates to:
  /// **'The service that knows the codes is busy. Try again in a minute, or enter the repository\'s own address.'**
  String get extFaultCodeServiceBusy;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The address opens a web page for people, not the file the app needs. "what" is addon on Stremio's page. ".json" and "manifest.json" stay as they are.
  ///
  /// In en, this message translates to:
  /// **'{what, select, addon{That address shows a web page. An add-on\'s own address leads to a file, often manifest.json.} other{That address shows a web page. A repository\'s own address leads to a file, often ending in .json.}}'**
  String extFaultWebPage(String what);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The address opens a file of some other kind. "what" is addon on Stremio's page.
  ///
  /// In en, this message translates to:
  /// **'{what, select, addon{There is a file at that address, but it isn\'t an add-on} other{There is a file at that address, but it isn\'t a repository}}'**
  String extFaultNotARepository(String what);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The repository's file is there and can't be read. Whoever runs the repository has to mend it.
  ///
  /// In en, this message translates to:
  /// **'Its file is damaged and can\'t be read. Only its owner can repair it.'**
  String get extFaultBroken;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The address held a repository when it was added and holds a list of repositories now.
  ///
  /// In en, this message translates to:
  /// **'This address holds something else than before. Remove it, then add it again.'**
  String get extFaultChangedKind;

  /// An extension system's page in Settings, a collection of repositories that is followed: why its list couldn't be read. The address held a list of repositories when it was added and holds a single repository now. The button under it is extStopFollowing.
  ///
  /// In en, this message translates to:
  /// **'This address holds one repository now, not a list of them. Stop following it, then add it again.'**
  String get extFollowAgain;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The repository's lists are there and empty.
  ///
  /// In en, this message translates to:
  /// **'It lists nothing to install'**
  String get extFaultEmptyList;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The repository names more lists, or a collection more repositories, than the app reads. {count} is the most it reads.
  ///
  /// In en, this message translates to:
  /// **'It lists more than this app can follow ({count} at most)'**
  String extFaultTooMany(String count);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. No site of that name was found. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{Couldn\'t find {host}. Check your connection and the address.} other{Couldn\'t find that address. Check it, and your connection.}}'**
  String extFaultNoHost(String known, String host);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The site took no connection. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{Couldn\'t connect to {host}. Check your connection, or try later.} other{Couldn\'t connect. Check your connection, or try later.}}'**
  String extFaultNoConnection(String known, String host);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. No answer came in time, from a site or, without one, from an extension that was started. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{{host} takes too long to answer. Try again later.} other{It takes too long to answer. Try again later.}}'**
  String extFaultTimeout(String known, String host);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The site's certificate wasn't accepted, which a wrong clock causes most often. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{The connection to {host} isn\'t safe. Check your device\'s date and time.} other{The connection isn\'t safe. Check your device\'s date and time.}}'**
  String extFaultInsecure(String known, String host);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. Follows {reason}, whole sentences that say GitHub's file server couldn't be reached. "GitHub proxy" is a switch in Settings, Network: use the name it has there (githubProxy).
  ///
  /// In en, this message translates to:
  /// **'{reason} If GitHub is blocked where you are, turn on GitHub proxy.'**
  String extFaultGithubProxy(String reason);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The site answered that it has nothing at the address.
  ///
  /// In en, this message translates to:
  /// **'There is nothing at that address'**
  String get extFaultNotFound;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The site turned the app away. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{{host} refuses to answer this app} other{It refuses to answer this app}}'**
  String extFaultRefused(String known, String host);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The site was asked too often and wants to be left alone for a while. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{{host} asks for a pause. Try again in a few minutes.} other{It asks for a pause. Try again in a few minutes.}}'**
  String extFaultRateLimited(String known, String host);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The site has a fault of its own. {number} is its error number, 503 say. "known" says whether the site is known: other is said without it. {host} is a site's name.
  ///
  /// In en, this message translates to:
  /// **'{known, select, yes{{host} has a problem right now (error {number}). Try later.} other{Its server has a problem right now (error {number}). Try later.}}'**
  String extFaultServerError(String known, String host, String number);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The repository's file, or a download, is larger than the app takes. {size} is the most, 8 MB say.
  ///
  /// In en, this message translates to:
  /// **'It\'s too large to load ({size} at most)'**
  String extFaultTooLarge(String size);

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. All added repositories together are more than the app keeps.
  ///
  /// In en, this message translates to:
  /// **'Your repositories are too large together. Remove one first.'**
  String get extFaultNoRoom;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension's downloaded file can't be used.
  ///
  /// In en, this message translates to:
  /// **'The download is damaged'**
  String get extFaultBadDownload;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The downloaded file is a whole extension, but not the one its repository's list named.
  ///
  /// In en, this message translates to:
  /// **'The download is another extension than the one listed, so it wasn\'t installed'**
  String get extFaultWrongPlugin;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension can't be installed, because one that is installed keeps its files in a folder of the same name.
  ///
  /// In en, this message translates to:
  /// **'An installed extension uses the same folder name'**
  String get extFaultNameClash;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension is called like one of the app's own players or sources.
  ///
  /// In en, this message translates to:
  /// **'Its name belongs to this app, so it can\'t be installed'**
  String get extFaultReservedName;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The device's storage is full.
  ///
  /// In en, this message translates to:
  /// **'This device has no space left'**
  String get extFaultNoSpace;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension ran out of the memory (RAM) the app can give it here.
  ///
  /// In en, this message translates to:
  /// **'It needs more memory than this device can give it'**
  String get extFaultMemory;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension hung twice, so it is off until the app starts the next time.
  ///
  /// In en, this message translates to:
  /// **'It stopped answering twice. It gets another try when the app starts again.'**
  String get extFaultHung;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension couldn't be started, and said nothing of why.
  ///
  /// In en, this message translates to:
  /// **'It can\'t be loaded'**
  String get extFaultLoadFailed;

  /// An extension system's page, and the row of a repository or an extension on it: why something failed. The extension couldn't be started. {words} are its own, mostly English and technical, for whoever wrote it.
  ///
  /// In en, this message translates to:
  /// **'It can\'t be loaded: {words}'**
  String extFaultLoadFailedWhy(String words);

  /// Settings, Player controls: under the switch showPip while it is on, on a phone or a tablet.
  ///
  /// In en, this message translates to:
  /// **'A video also goes on in a small window when you leave the app'**
  String get playerPipRowOn;

  /// The button in the player that puts the film into the small window of the system. Its tooltip, its line in the menu, and what a screen reader says.
  ///
  /// In en, this message translates to:
  /// **'Picture-in-picture'**
  String get playerPictureInPicture;

  /// Stands on the player's page where the picture was, while the film plays in the small window of an iPhone, an iPad or a Mac.
  ///
  /// In en, this message translates to:
  /// **'Playing in picture-in-picture'**
  String get playerInPictureInPicture;

  /// The button under playerInPictureInPicture: closes the small window, and the film plays on the page again.
  ///
  /// In en, this message translates to:
  /// **'Bring the picture back'**
  String get playerBringPictureBack;

  /// The player's clock while it counts down, read out by a screen reader: "21 minutes 6 seconds left of 52 minutes 10 seconds". Both placeholders are translated already.
  ///
  /// In en, this message translates to:
  /// **'{time} left of {length}'**
  String playerSpokenLeft(String time, String length);

  /// What a press on the player's clock does while it shows how much of the video has played: from then on it counts down. Read out by a screen reader after playerSpokenPlace, with a comma between them. Nothing shows it.
  ///
  /// In en, this message translates to:
  /// **'Show time left'**
  String get playerShowTimeLeft;

  /// The other way round: what a press on the player's clock does while it counts down. Read out after playerSpokenLeft.
  ///
  /// In en, this message translates to:
  /// **'Show time played'**
  String get playerShowTimePlayed;

  /// Settings, Player: a switch. Whether the next episode starts by itself when one ends.
  ///
  /// In en, this message translates to:
  /// **'Play next episode'**
  String get playerAutoplayNextTitle;

  /// Under the switch Play next episode, while it is on.
  ///
  /// In en, this message translates to:
  /// **'The next episode starts by itself when one ends'**
  String get playerAutoplayNextOn;

  /// Under the switch Play next episode, while it is off.
  ///
  /// In en, this message translates to:
  /// **'The next episode is offered, and doesn\'t start by itself'**
  String get playerAutoplayNextOff;

  /// Settings, Player: the line under Skip filler episodes: what the next episode does with it.
  ///
  /// In en, this message translates to:
  /// **'Goes past filler and recaps in anime'**
  String get settingsSkipFillerLine;

  /// Settings, Player: how many minutes of a video are loaded ahead at most.
  ///
  /// In en, this message translates to:
  /// **'Buffer length'**
  String get playerBufferLength;

  /// One of the lengths to choose from for the buffer.
  ///
  /// In en, this message translates to:
  /// **'Up to {minutes} min'**
  String playerBufferLengthUpTo(int minutes);

  /// Under the lengths to choose from for the buffer.
  ///
  /// In en, this message translates to:
  /// **'A longer buffer rides out a connection that comes and goes. Memory comes first: the better the picture, the fewer minutes fit.'**
  String get playerBufferLengthNote;

  /// Under Buffer length on an Apple device, where the system plays HLS streams and loads no more of them than two minutes.
  ///
  /// In en, this message translates to:
  /// **'Up to {minutes} min, HLS videos up to 2 min'**
  String playerBufferLengthUpToHls(int minutes);

  /// Settings, Player on Android: which decoder turns a video into picture and sound, the device's own or the one in the app.
  ///
  /// In en, this message translates to:
  /// **'Decoder'**
  String get playerDecoder;

  /// Under Auto, in the list of decoders.
  ///
  /// In en, this message translates to:
  /// **'What suits this device'**
  String get playerDecoderAutoLine;

  /// A choice of the decoder: the device's own goes first.
  ///
  /// In en, this message translates to:
  /// **'Device first'**
  String get playerDecoderDeviceFirst;

  /// Under Device first, in the list of decoders.
  ///
  /// In en, this message translates to:
  /// **'The app decodes what the device can\'t'**
  String get playerDecoderDeviceFirstLine;

  /// A choice of the decoder: the one in the app goes first.
  ///
  /// In en, this message translates to:
  /// **'App first'**
  String get playerDecoderAppFirst;

  /// Under App first, in the list of decoders.
  ///
  /// In en, this message translates to:
  /// **'Try it when the picture is broken. It needs more power'**
  String get playerDecoderAppFirstLine;

  /// A choice of the decoder: nothing but the device's own.
  ///
  /// In en, this message translates to:
  /// **'Device only'**
  String get playerDecoderDeviceOnly;

  /// Under Device only, in the list of decoders.
  ///
  /// In en, this message translates to:
  /// **'What the device can\'t decode doesn\'t play'**
  String get playerDecoderDeviceOnlyLine;

  /// A choice of the decoder: the device's own for the picture, the one in the app first for the sound.
  ///
  /// In en, this message translates to:
  /// **'Picture by the device, sound by the app'**
  String get playerDecoderAppSound;

  /// Under Picture by the device, sound by the app.
  ///
  /// In en, this message translates to:
  /// **'Try it when the sound is missing or breaks up'**
  String get playerDecoderAppSoundLine;

  /// A choice of the decoder: the device's own for both, the one in the app only for sound that the device can't decode.
  ///
  /// In en, this message translates to:
  /// **'Picture by the device, sound by the device first'**
  String get playerDecoderDeviceSound;

  /// Under Picture by the device, sound by the device first.
  ///
  /// In en, this message translates to:
  /// **'The app decodes only sound that the device can\'t'**
  String get playerDecoderDeviceSoundLine;

  /// Under the switch Hardware decoding on a computer, while it is on.
  ///
  /// In en, this message translates to:
  /// **'The graphics card decodes videos, which saves power'**
  String get playerDecoderSwitchOn;

  /// Under the switch Hardware decoding on a computer, while it is off.
  ///
  /// In en, this message translates to:
  /// **'The processor decodes videos. This can help when the picture is broken'**
  String get playerDecoderSwitchOff;

  /// Settings, Player: a switch that makes loud scenes quieter and quiet speech louder.
  ///
  /// In en, this message translates to:
  /// **'Night mode'**
  String get playerNightMode;

  /// Under the switch Night mode.
  ///
  /// In en, this message translates to:
  /// **'Makes quiet voices louder and loud scenes quieter'**
  String get playerNightModeLine;

  /// Under the switch Night mode on an Apple device, where the system plays HLS streams and lets nobody change their sound.
  ///
  /// In en, this message translates to:
  /// **'Makes quiet voices louder and loud scenes quieter, but not in HLS videos'**
  String get playerNightModeNotHls;

  /// Settings, Player on a TV: whether the TV or the receiver gets the sound as it was recorded, such as Dolby Digital.
  ///
  /// In en, this message translates to:
  /// **'Audio passthrough'**
  String get playerPassthrough;

  /// Under Auto, for Audio passthrough.
  ///
  /// In en, this message translates to:
  /// **'The TV or receiver gets the original sound, such as Dolby, where it can play it'**
  String get playerPassthroughAutoLine;

  /// Under Off, for Audio passthrough.
  ///
  /// In en, this message translates to:
  /// **'This device decodes the sound. Try it when you hear nothing'**
  String get playerPassthroughOffLine;

  /// Under Audio passthrough in Settings, in place of what is chosen, while Night mode is on.
  ///
  /// In en, this message translates to:
  /// **'Not used while night mode is on'**
  String get playerPassthroughNightMode;

  /// Under Audio passthrough in Settings, in place of what is chosen, while the row Decoder says that the app decodes the sound.
  ///
  /// In en, this message translates to:
  /// **'Not used while the app decodes the sound'**
  String get playerPassthroughAppSound;

  /// Settings, Player: the heading over the rows that few people need.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get playerAdvanced;

  /// Settings, Player on a computer: how an HDR video is shown on a screen without HDR.
  ///
  /// In en, this message translates to:
  /// **'Tone mapping'**
  String get playerToneMapping;

  /// Under the kinds of tone mapping to choose from.
  ///
  /// In en, this message translates to:
  /// **'How an HDR video looks on a screen without HDR. Try another one when films are too dark or too pale.'**
  String get playerToneMappingNote;

  /// Settings, Player on a computer: whether the fine lines of an interlaced picture, as in TV recordings, are smoothed.
  ///
  /// In en, this message translates to:
  /// **'Deinterlacing'**
  String get playerDeinterlace;

  /// Under Auto, On and Off for Deinterlacing.
  ///
  /// In en, this message translates to:
  /// **'Takes away the fine lines that TV recordings show when something moves.'**
  String get playerDeinterlaceNote;

  /// Settings, Player on a phone: a switch. Whether a video plays on while another app is on the screen or the screen is off.
  ///
  /// In en, this message translates to:
  /// **'Keep playing in the background'**
  String get playerBackgroundAudio;

  /// Under the switch Keep playing in the background.
  ///
  /// In en, this message translates to:
  /// **'You hear a video when you open another app or turn the screen off'**
  String get playerBackgroundAudioLine;

  /// A message at the start of the app: the last time it was used, it closed by itself. One line of about 36 characters on a TV, never more. The app name stays as it is.
  ///
  /// In en, this message translates to:
  /// **'SkyStream closed unexpectedly.'**
  String get settingsCrashNotice;

  /// Under settingsCrashNotice on a TV, two lines of about 38 characters: the way to the row that saves a report. The three are the names of pages: Settings, App data & developer, Developer options.
  ///
  /// In en, this message translates to:
  /// **'You can save a report under {settings}, {section}, {page}.'**
  String settingsCrashNoticeWay(String settings, String section, String page);

  /// The button beside settingsCrashNotice on a phone and a tablet: it opens the system's sheet to share a file. Two short words.
  ///
  /// In en, this message translates to:
  /// **'Share report'**
  String get settingsCrashNoticeShare;

  /// The button beside settingsCrashNotice on a computer: it asks where to save the report. Two short words.
  ///
  /// In en, this message translates to:
  /// **'Save report…'**
  String get settingsCrashNoticeSave;

  /// The second paragraph of the question before Reset Data, under resetDataDialogContent: what else stays and goes.
  ///
  /// In en, this message translates to:
  /// **'Downloads and your tracker and debrid sign-ins stay. Subtitle accounts and your own API keys go.'**
  String get settingsResetAlso;

  /// The button that starts Reset Data, beside Cancel. One short word.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get settingsResetConfirm;

  /// Alone on the screen while the app's data is cleared.
  ///
  /// In en, this message translates to:
  /// **'Clearing…'**
  String get settingsResetClearing;

  /// A message after Reset Data, when the app is back.
  ///
  /// In en, this message translates to:
  /// **'Settings, bookmarks and history are cleared.'**
  String get settingsResetDone;

  /// A message after Reset Data when nothing could be cleared.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reset. Nothing was changed.'**
  String get settingsResetRefused;

  /// Follows settingsResetRefused, as a second line or a second sentence.
  ///
  /// In en, this message translates to:
  /// **'It may need some free space.'**
  String get settingsResetNeedsRoom;

  /// A message after Reset Data when bookmarks and history are gone, but something else could not be cleared. settingsResetAgain is its second line.
  ///
  /// In en, this message translates to:
  /// **'Not everything could be cleared.'**
  String get settingsResetPartly;

  /// No description provided for @settingsResetAgain.
  ///
  /// In en, this message translates to:
  /// **'Restart SkyStream and try again. It may need some free space.'**
  String get settingsResetAgain;

  /// In the question before a Full reset, its second paragraph.
  ///
  /// In en, this message translates to:
  /// **'Finished downloads stay on this device, but SkyStream no longer lists them. SkyStream closes when it\'s done. Open it again to start fresh.'**
  String get settingsFactoryStays;

  /// The tick in the question before a Full reset. Its button is off until it is set.
  ///
  /// In en, this message translates to:
  /// **'I understand this can\'t be undone'**
  String get settingsFactorySure;

  /// A Full reset couldn't write its note, after the unfinished downloads were deleted. Buttons: Cancel, Try again.
  ///
  /// In en, this message translates to:
  /// **'The reset stopped. Unfinished downloads may be gone, and everything else is as it was. Free some space and try again.'**
  String get settingsFactoryStopped;

  /// What is in the way of a Full reset. Buttons: Cancel, Delete the rest, Try again.
  ///
  /// In en, this message translates to:
  /// **'Unfinished downloads couldn\'t be deleted.'**
  String get settingsFactoryDownloads;

  /// The last sentence of what is in the way of a Full reset that has begun, for whoever cancels it: it has stopped all downloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads work again once you restart SkyStream.'**
  String get settingsFactoryDownloadsOff;

  /// What is in the way of a Full reset: the system's key ring or key chain. Buttons: Cancel, Delete the rest, Try again.
  ///
  /// In en, this message translates to:
  /// **'Your sign-ins couldn\'t be deleted: the system\'s password store is locked or isn\'t answering.'**
  String get settingsFactorySignIns;

  /// A button: goes on with a Full reset without what couldn't be deleted.
  ///
  /// In en, this message translates to:
  /// **'Delete the rest'**
  String get settingsFactoryRest;

  /// After a Full reset that Android didn't carry out. "Storage" and "Clear data" are on Android's own page for the app.
  ///
  /// In en, this message translates to:
  /// **'Android didn\'t let SkyStream delete its data. Its own settings page can: Storage, then Clear data.'**
  String get settingsFactoryRefused;

  /// A button: opens Android's own page for the app.
  ///
  /// In en, this message translates to:
  /// **'Open app settings'**
  String get settingsFactoryOpenSettings;

  /// Shown for two seconds on an iPhone or iPad after a Full reset, before the app closes.
  ///
  /// In en, this message translates to:
  /// **'Done. Open SkyStream again to start fresh.'**
  String get settingsFactoryDone;

  /// Shown at the start after a Full reset when a file could not be deleted. A Retry button follows.
  ///
  /// In en, this message translates to:
  /// **'SkyStream couldn\'t delete everything yet. Another app may still have a file open.'**
  String get settingsFactoryUnfinished;

  /// Button on the page of a failed start, and the title of its question: deletes the settings that can't be opened, and nothing else.
  ///
  /// In en, this message translates to:
  /// **'Reset settings'**
  String get settingsResetOnly;

  /// The question before the settings are reset on the page of a failed start.
  ///
  /// In en, this message translates to:
  /// **'Your settings go back to their defaults, and sign-ins saved with them are removed. Everything else stays.'**
  String get settingsResetOnlyLine;

  /// In the field over the list of Settings, and the title of the search over all settings.
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get settingsSearch;

  /// The title of the page that shows what the app logged.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get settingsLogs;

  /// The first lines of the page that shows the app's log. The report is what a person copies, shares or saves from there.
  ///
  /// In en, this message translates to:
  /// **'What the app did lately, the newest first. A report has this too, with recent crashes and what device it is. Titles, sites and folder names may be in it; passwords and keys are taken out.'**
  String get settingsLogsNote;

  /// Stands in place of the log while it is empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been logged yet.'**
  String get settingsLogsEmpty;

  /// A button that asks where to save the report as a file.
  ///
  /// In en, this message translates to:
  /// **'Save…'**
  String get settingsReportSaveAs;

  /// A row of the developer options on a TV: it writes the log and what device it is into a file.
  ///
  /// In en, this message translates to:
  /// **'Save report'**
  String get settingsReportSave;

  /// Under the row that saves a report. Download/Skystream is a folder and stays as it is.
  ///
  /// In en, this message translates to:
  /// **'As a text file in Download/Skystream'**
  String get settingsReportSaveLine;

  /// Says that the report is saved. {file} is the file's name, with its folder on a TV.
  ///
  /// In en, this message translates to:
  /// **'Saved as {file}'**
  String settingsReportSaved(String file);

  /// Says that a report couldn't be copied, shared or saved.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t write the report.'**
  String get settingsReportFailed;

  /// Says that a report isn't saved because the app has no access to storage.
  ///
  /// In en, this message translates to:
  /// **'SkyStream may not write files here. Allow it in the device\'s settings.'**
  String get settingsReportNotAllowed;

  /// On the page of open-source licences, under the name of a package: how many licences it comes with.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} licence} other{{count} licences}}'**
  String settingsLicenceCount(int count);

  /// On the page of open-source licences: what the app is built with. Flutter is a name.
  ///
  /// In en, this message translates to:
  /// **'Powered by Flutter'**
  String get settingsPoweredByFlutter;

  /// Stands in place of the licences when reading them failed. A button to try again is under it.
  ///
  /// In en, this message translates to:
  /// **'The licences couldn\'t be read.'**
  String get settingsLicencesUnread;

  /// The caption over the rows that empty the cache, reset the app's data and delete everything.
  ///
  /// In en, this message translates to:
  /// **'Storage & reset'**
  String get settingsStorage;

  /// Says that emptying the cache left something behind.
  ///
  /// In en, this message translates to:
  /// **'Some of the cache couldn\'t be cleared.'**
  String get settingsCacheNotCleared;

  /// Under the title of the update dialog: the version that runs now, such as 3.0.0.
  ///
  /// In en, this message translates to:
  /// **'You have {version}'**
  String updateYouHave(String version);

  /// The caption over the notes of a new version in the update dialog.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get updateWhatsNew;

  /// The button that closes the update dialog while the update goes on downloading. One short word.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get updateHide;

  /// On a TV, under the progress of the update's download. Back is the remote's button.
  ///
  /// In en, this message translates to:
  /// **'Back hides this. The download goes on.'**
  String get updateHideLine;

  /// The update has been downloaded. In the update dialog and in a toast.
  ///
  /// In en, this message translates to:
  /// **'SkyStream {version} is ready to install.'**
  String updateReady(String version);

  /// Under updateReady in a toast on a TV, which has no button: the way to the row. The two are the names of pages: Settings, About.
  ///
  /// In en, this message translates to:
  /// **'Install it under {settings}, {about}.'**
  String updateReadyWay(String settings, String about);

  /// The person said no when Android asked whether the app may install others.
  ///
  /// In en, this message translates to:
  /// **'SkyStream isn\'t allowed to install apps yet. Allow it, then try again.'**
  String get updateNotAllowed;

  /// The system's installer couldn't be opened for the downloaded update.
  ///
  /// In en, this message translates to:
  /// **'The installer didn\'t open. Try again.'**
  String get updateNotOpened;

  /// Install was pressed, and the system has cleared the downloaded update away meanwhile. The button under it is updateNow.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file is gone. Download it again.'**
  String get updateGone;

  /// The update's download broke off.
  ///
  /// In en, this message translates to:
  /// **'The download stopped. Try again.'**
  String get updateStopped;

  /// The update's download found no network.
  ///
  /// In en, this message translates to:
  /// **'The update couldn\'t be downloaded: no network.'**
  String get updateNoNetwork;

  /// The downloaded update isn't what was published, so it was deleted.
  ///
  /// In en, this message translates to:
  /// **'The file came damaged. Try again.'**
  String get updateDamaged;

  /// The device is full. The size is one like 85 MB.
  ///
  /// In en, this message translates to:
  /// **'There isn\'t enough room: the update needs {size}.'**
  String updateNoRoom(String size);

  /// A new version was published without a file that runs on this device.
  ///
  /// In en, this message translates to:
  /// **'This release has no file for your device.'**
  String get updateNoFile;

  /// The button under updateNoFile: opens the release's page in the browser.
  ///
  /// In en, this message translates to:
  /// **'Open release page'**
  String get updateOpenPage;

  /// The line of the row Check for updates. {when} is a time of today, such as 9:14 AM, or a day, such as Dec 21.
  ///
  /// In en, this message translates to:
  /// **'Up to date · checked {when}'**
  String updateUpToDate(String when);

  /// The line of the row Check for updates when there is a newer version.
  ///
  /// In en, this message translates to:
  /// **'SkyStream {version} is available'**
  String updateIsAvailable(String version);

  /// The line of the row Check for updates while the update downloads. {percent} is one like 42%.
  ///
  /// In en, this message translates to:
  /// **'Downloading · {percent}'**
  String updateComing(String percent);

  /// The line of the row Check for updates when the update has been downloaded.
  ///
  /// In en, this message translates to:
  /// **'Ready to install'**
  String get updateReadyLine;

  /// The line of the row Check for updates while GitHub is asked.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get updateChecking;

  /// The line of the row Check for updates before the first check.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet'**
  String get updateNeverChecked;

  /// The line of the row Check for updates after a check that failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check: no network'**
  String get updateCheckNoNetwork;

  /// The line of the row Check for updates after a check that failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check: GitHub didn\'t answer'**
  String get updateCheckNoAnswer;

  /// The line of the row Check for updates when GitHub's limit for this network is used up.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check: too many requests. Try again later.'**
  String get updateCheckTooMany;

  /// The line of the row Check for updates after an answer without a version in it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check: GitHub\'s answer couldn\'t be read'**
  String get updateCheckUnread;

  /// Home and Search: the heading when every provider of the installed extensions was switched off by the person, so there is nothing to show or to search. Under it is providersAllOffBody and the button goToExtensions. On a title's page both stand where the sources would be.
  ///
  /// In en, this message translates to:
  /// **'Your providers are switched off'**
  String get providersAllOff;

  /// The line under providersAllOff: what to do about it. Extensions is the section of Settings that the button under it opens.
  ///
  /// In en, this message translates to:
  /// **'Switch one on under Extensions.'**
  String get providersAllOffBody;

  /// The name Android's settings give to one kind of the app's notifications: the one that playerKeepRunningTitle is the title of. A person can switch that kind off there.
  ///
  /// In en, this message translates to:
  /// **'Torrents in another player'**
  String get playerKeepRunningChannel;

  /// Android only: the title of the notification that stands while another app, VLC say, plays a torrent. The torrent's video comes from this app, so this app goes on in the background.
  ///
  /// In en, this message translates to:
  /// **'SkyStream keeps running'**
  String get playerKeepRunningTitle;

  /// Under playerKeepRunningTitle, one line if possible. 'Stop' is the notification's button, playerKeepRunningStop: the video then stops in the other player as well.
  ///
  /// In en, this message translates to:
  /// **'The other player gets its video from here. Stop ends it there too.'**
  String get playerKeepRunningText;

  /// The button of that notification, named in playerKeepRunningText. This app stops sending the video.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get playerKeepRunningStop;

  /// The page of an extension system, where an address was added: it holds something of another system's. "what" is addon for Stremio's. {system} is that other system's name, as in Nuvio; {page} is the name of its page in Settings, as in Nuvio plugins, already translated.
  ///
  /// In en, this message translates to:
  /// **'{what, select, addon{This is a {system} add-on. Add it under {page}.} other{This is a {system} repository. Add it under {page}.}}'**
  String extFaultOtherSystem(String what, String system, String page);

  /// An extension system's page in Settings: the line under its title while a check for updates runs, before it is known how many repositories there are.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get extHubChecking;

  /// An extension system's page in Settings: the line under its title while a check for updates runs. {done} is the repository it is at, {total} how many there are.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{Checking {total} repository…} other{Checking {done} of {total} repositories…}}'**
  String extHubCheckingOf(int done, int total);

  /// An extension system's page in Settings: the line under its title while new versions are installed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updating {count} provider…} other{Updating {count} providers…}}'**
  String extHubUpdating(int count);

  /// An extension system's page in Settings: the line under its title after a check that reached nothing at all.
  ///
  /// In en, this message translates to:
  /// **'Offline · installed providers still work'**
  String get extHubOffline;

  /// An extension system's page in Settings: the line under its title: how many extensions or sites wait for the person to do something.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} needs attention} other{{count} need attention}}'**
  String extHubAttention(int count);

  /// An extension system's page in Settings: the line under its title when one repository couldn't be read in the last check. {name} is what the repository is called, or its site.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check {name}'**
  String extHubNotCheckedOne(String name);

  /// An extension system's page in Settings: the line under its title when several repositories couldn't be read in the last check.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t check {count} repository} other{Couldn\'t check {count} repositories}}'**
  String extHubNotCheckedMany(int count);

  /// An extension system's page in Settings: how many extensions a check has just brought to a new version. Part of a line: "2 updated · 1 new · just now".
  ///
  /// In en, this message translates to:
  /// **'{count} updated'**
  String extHubUpdated(int count);

  /// An extension system's page in Settings: the line under its title after a check that found nothing new. Followed by when it was checked.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get extHubUpToDate;

  /// An extension system's page in Settings: the line under its title while there is nothing to tell. Followed by when it was checked last.
  ///
  /// In en, this message translates to:
  /// **'Providers update automatically'**
  String get extHubAutomatic;

  /// An extension system's page in Settings: the line under its title, and the line of a repository that was added and never read.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet'**
  String get extNotChecked;

  /// An extension system's page in Settings: when the repositories, or one of them, were checked last. The last part of a line. {when} is one of extAgoNow, extAgoMinutes, extAgoHours and extAgoDays.
  ///
  /// In en, this message translates to:
  /// **'checked {when}'**
  String extChecked(String when);

  /// An extension system's page in Settings: less than a minute ago. Stands alone, or in extChecked.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get extAgoNow;

  /// An extension system's page in Settings: how long ago, in minutes. Stands alone, or in extChecked.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String extAgoMinutes(int count);

  /// An extension system's page in Settings: how long ago, in hours. Stands alone, or in extChecked.
  ///
  /// In en, this message translates to:
  /// **'{count} h ago'**
  String extAgoHours(int count);

  /// An extension system's page in Settings: how long ago, in days. Stands alone, or in extChecked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} day ago} other{{count} days ago}}'**
  String extAgoDays(int count);

  /// An extension system's page in Settings: the third line of an extension's row: it is being installed.
  ///
  /// In en, this message translates to:
  /// **'Installing…'**
  String get extRowInstalling;

  /// An extension system's page in Settings: the third line of an extension's row: a new version is being installed. {version} is "v12".
  ///
  /// In en, this message translates to:
  /// **'Updating to {version}…'**
  String extRowUpdatingTo(String version);

  /// An extension system's page in Settings: the third line of an extension's row: a new version is being installed, which one isn't known.
  ///
  /// In en, this message translates to:
  /// **'Updating…'**
  String get extRowUpdating;

  /// An extension system's page in Settings: the third line of an extension's row: it is being removed.
  ///
  /// In en, this message translates to:
  /// **'Removing…'**
  String get extRowRemoving;

  /// An extension system's page in Settings: the third line of an extension's row while the app tries once more to start it. Also said by a screen reader for lists that are being read.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get extRowLoading;

  /// An extension system's page in Settings: the third line of an extension's row. Beside it is a button, Retry.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t install'**
  String get extRowInstallFailed;

  /// An extension system's page in Settings: the third line of an extension's row. {version} is "v12". Beside it is a button, Retry.
  ///
  /// In en, this message translates to:
  /// **'Update to {version} failed'**
  String extRowUpdateFailedTo(String version);

  /// An extension system's page in Settings: the third line of an extension's row when the version isn't known. Beside it is a button, Retry.
  ///
  /// In en, this message translates to:
  /// **'Update failed'**
  String get extRowUpdateFailed;

  /// An extension system's page in Settings: the third line of an extension's row. Beside it is a button, Retry.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove'**
  String get extRowRemoveFailed;

  /// An extension system's page in Settings: the third line of an extension's row after an update, until the page is left. {version} is "v12".
  ///
  /// In en, this message translates to:
  /// **'Updated to {version}'**
  String extRowUpdatedTo(String version);

  /// An extension system's page in Settings: the third line of an extension's row after an update, when the version isn't known.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get extRowUpdated;

  /// An extension system's page in Settings: the line of an extension's or a repository's row after it was removed, until the page is left.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get extRowRemoved;

  /// An extension system's page in Settings: the third line of an installed extension's row: a newer version waits for its turn.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available'**
  String extRowNewer(String version);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. The app tries to pass a site's bot check by itself.
  ///
  /// In en, this message translates to:
  /// **'Checking {host}…'**
  String extCheckRunning(String host);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. A site's bot check couldn't be opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {host}'**
  String extCheckUnreachable(String host);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. The site shows a page that no check clears.
  ///
  /// In en, this message translates to:
  /// **'{host} blocks this app'**
  String extCheckBlocked(String host);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. After its bot check the site sent the browser to another one.
  ///
  /// In en, this message translates to:
  /// **'{host} leads to another site'**
  String extCheckElsewhere(String host);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. The person closed the site's bot check, and it isn't passed.
  ///
  /// In en, this message translates to:
  /// **'{host} still wants its check'**
  String extCheckNotCleared(String host);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. The device's own browser part is too old to pass a site's bot check. The name is Google's and isn't translated.
  ///
  /// In en, this message translates to:
  /// **'Needs a newer Android System WebView'**
  String get extCheckOutdated;

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. The site's bot check was passed, and the site refuses all the same.
  ///
  /// In en, this message translates to:
  /// **'{host} still refuses this app'**
  String extCheckRefused(String host);

  /// An extension system's page in Settings: the third line of a row, at most two lines on a phone. The site's bot check comes back after it was passed.
  ///
  /// In en, this message translates to:
  /// **'{host} keeps asking for a check'**
  String extCheckKeepsAsking(String host);

  /// An extension system's page in Settings: a button on an extension's row: it is installed from another repository, and this takes its place.
  ///
  /// In en, this message translates to:
  /// **'Install this copy'**
  String get extInstallCopy;

  /// An extension system's page in Settings: what a screen reader calls the button Install on the row of the extension {name}.
  ///
  /// In en, this message translates to:
  /// **'Install {name}'**
  String extInstallNamed(String name);

  /// An extension system's page in Settings: what a screen reader calls the button extInstallCopy on the row of the extension {name}.
  ///
  /// In en, this message translates to:
  /// **'Install this copy of {name}'**
  String extInstallCopyNamed(String name);

  /// An extension system's page in Settings: in place of the repository's name in an installed extension's row: no repository lists it, so it gets no updates.
  ///
  /// In en, this message translates to:
  /// **'Not in any repository'**
  String get extNotInAnyRepository;

  /// An extension system's page in Settings: a small badge beside an extension's name, one short word: its repository says that it doesn't work at present.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get extBadgeDown;

  /// An extension system's page in Settings: a small badge beside an extension's name, one short word: its repository says that it is slow.
  ///
  /// In en, this message translates to:
  /// **'Slow'**
  String get extBadgeSlow;

  /// An extension system's page in Settings: a small badge beside an extension's name, one short word: its repository says that it is unfinished.
  ///
  /// In en, this message translates to:
  /// **'Beta'**
  String get extBadgeBeta;

  /// An extension system's page in Settings: a small badge beside an extension's name, one short word: a check found it, and the person hasn't seen it yet.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get extBadgeNew;

  /// An extension system's page in Settings: how many extensions a repository lists. Part of a line: "12 providers · 8 installed · checked 2 h ago".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider} other{{count} providers}}'**
  String extCountProviders(int count);

  /// An extension system's page in Settings: how many of a repository's extensions are installed. Part of a line, see extCountProviders.
  ///
  /// In en, this message translates to:
  /// **'{count} installed'**
  String extCountInstalled(int count);

  /// An extension system's page in Settings: how many extensions of a repository the person hasn't seen yet, at the end of its row; and in the line under the page's title, how many a check found.
  ///
  /// In en, this message translates to:
  /// **'{count} new'**
  String extCountNew(int count);

  /// An extension system's page in Settings: the line of a repository that was read and has no extension in it.
  ///
  /// In en, this message translates to:
  /// **'Lists nothing'**
  String get extRepoEmpty;

  /// An extension system's page in Settings: the line of a repository whose last check failed. Beside it is a button, Retry.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load'**
  String get extRepoFailed;

  /// The page of one repository in Settings: a line under its name: the collection {name} brought it.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String extRepoFrom(String name);

  /// An extension system's page in Settings: the line of a collection, an address that names repositories: what it lists is added, and what it lists later too.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Follows {count} repository} other{Follows {count} repositories}}'**
  String extCollectionFollows(int count);

  /// An extension system's page in Settings: the caption over what a search found in the repositories, installed or not. Followed by how many.
  ///
  /// In en, this message translates to:
  /// **'In repositories'**
  String get extSectionListed;

  /// An extension system's page in Settings: in the empty search field: how many extensions it looks through. 0 while that isn't known.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Search providers} =1{Search {count} provider} other{Search {count} providers}}'**
  String extSearchHint(int count);

  /// An extension system's page in Settings: a search found nothing. {query} is what was typed. Beside it is a button that clears the search.
  ///
  /// In en, this message translates to:
  /// **'No provider matches “{query}”'**
  String extNoMatch(String query);

  /// SkyStream's page in Settings: over the repositories, in the place of the row All installed, while nothing is.
  ///
  /// In en, this message translates to:
  /// **'Nothing installed yet. Open a repository below to install providers.'**
  String get extNothingInstalled;

  /// An extension system's page in Settings: in the middle of the page, large, while there is no repository.
  ///
  /// In en, this message translates to:
  /// **'Add a repository to get providers'**
  String get extFirstRunTitle;

  /// An extension system's page in Settings: under extFirstRunTitle. Below it is a button that opens a form with one field.
  ///
  /// In en, this message translates to:
  /// **'Repositories list the providers you can install. Paste an address or type a code.'**
  String get extFirstRunBody;

  /// An extension system's page in Settings: a button, and the last row under Repositories. It opens a form with one field, for an address or a code.
  ///
  /// In en, this message translates to:
  /// **'Add repository'**
  String get extAddRepository;

  /// An extension system's page in Settings: an entry of a repository's menu: checks this one repository for anything new.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refreshRepository;

  /// An extension system's page in Settings: a short message after "Check for updates": nothing was checked. {system} is CloudStream or Nuvio, whose switch is on the same page.
  ///
  /// In en, this message translates to:
  /// **'{system} is switched off'**
  String extensionSystemOff(String system);

  /// Under the extension's name, over the form with its own settings. {version} is a number such as 12.
  ///
  /// In en, this message translates to:
  /// **'Settings · version {version}'**
  String extFormSubtitle(String version);

  /// In an extension's settings, over the switches of the providers inside it: each is a site or a service that titles come from.
  ///
  /// In en, this message translates to:
  /// **'Providers'**
  String get extFormProviders;

  /// In an extension's settings, under the switches of its providers, while all of them are off. It is allowed: this only says it.
  ///
  /// In en, this message translates to:
  /// **'None of its providers is on'**
  String get extFormNoneOn;

  /// In an extension's settings: the address of the website it takes titles from. The person can choose another one, for a site that moved.
  ///
  /// In en, this message translates to:
  /// **'Website address'**
  String get extFormAddress;

  /// The first choice for the website address: the address the extension comes with.
  ///
  /// In en, this message translates to:
  /// **'The extension\'s own'**
  String get extFormAddressOwn;

  /// The last choice for the website address: a field to type one opens under it.
  ///
  /// In en, this message translates to:
  /// **'Another address…'**
  String get extFormAddressOther;

  /// In place of an extension's settings, when it turned out to have none.
  ///
  /// In en, this message translates to:
  /// **'There is nothing to set here.'**
  String get extFormNothing;

  /// Over the settings of an extension that is switched off: some of them only the running extension can tell.
  ///
  /// In en, this message translates to:
  /// **'Switch it on to see all its settings.'**
  String get extFormSwitchOn;

  /// The {reason} of extFormMissing, under an extension's own settings, without a full stop: it is switched on and still doesn't run (its files are gone, or the app is starting), so only what its manifest names is there.
  ///
  /// In en, this message translates to:
  /// **'It isn\'t running right now'**
  String get extFormNotRunning;

  /// Under an extension's settings, while the extension is still being asked for the rest of them.
  ///
  /// In en, this message translates to:
  /// **'Reading its settings…'**
  String get extFormReading;

  /// Under an extension's settings, when the extension couldn't say the rest of them. {reason} is a short sentence without a full stop, such as "It took too long to answer". A button that says "Try again" stands under it.
  ///
  /// In en, this message translates to:
  /// **'Some of its settings may be missing: {reason}'**
  String extFormMissing(String reason);

  /// Asked when somebody leaves an extension's settings without saving what they changed.
  ///
  /// In en, this message translates to:
  /// **'Discard your changes?'**
  String get extFormDiscardTitle;

  /// The answer to "Discard your changes?" that leaves without saving.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get extFormDiscard;

  /// The answer to "Discard your changes?" that goes back to the settings, where every change still is.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get extFormKeepEditing;

  /// Over the buttons of an extension's settings, when they couldn't be saved. Nothing was saved, and every field still holds what was typed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. What you changed is still here. Try again.'**
  String get extFormNotSaved;

  /// Over the buttons of an extension's settings, when they couldn't be saved because the storage is full.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save: this device is out of space. What you changed is still here. Free some space, then save again.'**
  String get extFormNoRoom;

  /// On an extension's row, after its settings were saved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved'**
  String get extFormSaved;

  /// With an extension: how many of the providers inside it the person switched off, in its settings.
  ///
  /// In en, this message translates to:
  /// **'{off, plural, =1{{off} of {all} providers is off} other{{off} of {all} providers are off}}'**
  String extFormProvidersOff(int off, int all);

  /// The question before an extension is taken from another repository, when nobody knows where the copy that is there came from. Else installFromThisRepositoryMessage.
  ///
  /// In en, this message translates to:
  /// **'This installs version {version} from {repoName} in place of the copy you have, and from then on its updates come from {repoName} only.'**
  String extSwapUnknown(String version, String repoName);

  /// The end of the question before an extension is taken from another repository, a paragraph of its own: what the person set in it stays with the repository it was from, and the new copy's code gets none of it.
  ///
  /// In en, this message translates to:
  /// **'What you set in it, passwords too, stays with the copy you have now, and comes back if you go back. The new copy starts from scratch. Install it only if you trust {repoName}.'**
  String extSwapKeeps(String repoName);

  /// Button over the video for a few seconds, just after a film has started: another device left it at this time, and a press goes there. As short as Start over, in whose place it comes.
  ///
  /// In en, this message translates to:
  /// **'Go on from {time}'**
  String playerGoOnFrom(String time);

  /// What a screen reader calls that button.
  ///
  /// In en, this message translates to:
  /// **'Go on from {time}, where you stopped on another device'**
  String playerGoOnFromOtherDevice(String time);

  /// An extension's sheet in Settings, on an extension system's page: a button: takes the extension from another repository, {name}. Where it is installed already, a question comes first.
  ///
  /// In en, this message translates to:
  /// **'Install from {name}'**
  String extInstallFrom(String name);

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside a repository's name: its updates come from there.
  ///
  /// In en, this message translates to:
  /// **'Updates from'**
  String get extDetailUpdatesFrom;

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside the names of the other repositories that list it.
  ///
  /// In en, this message translates to:
  /// **'Also in'**
  String get extDetailAlsoIn;

  /// An extension's sheet in Settings, on an extension system's page: the fact "Version": the one installed, and the newer one its repository lists.
  ///
  /// In en, this message translates to:
  /// **'{version} ({newer} available)'**
  String extDetailVersionNewer(String version, String newer);

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside the names of the people who made it.
  ///
  /// In en, this message translates to:
  /// **'Authors'**
  String get extDetailAuthors;

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside the languages of what it finds.
  ///
  /// In en, this message translates to:
  /// **'Languages'**
  String get extDetailLanguages;

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside the kinds of titles it finds: movies, series, anime.
  ///
  /// In en, this message translates to:
  /// **'Types'**
  String get extDetailTypes;

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside the size of its download.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get extDetailSize;

  /// An extension's sheet in Settings, on an extension system's page: the label of a fact, beside the technical name of the extension, com.example.name.
  ///
  /// In en, this message translates to:
  /// **'Package id'**
  String get extDetailPackage;

  /// An extension's sheet in Settings, on an extension system's page: under extNotInAnyRepository. One sentence, no full stop.
  ///
  /// In en, this message translates to:
  /// **'It keeps working, but gets no more updates'**
  String get extDetailUnlisted;

  /// An extension's sheet in Settings, on an extension system's page: under "Removed", just after it was removed. {name} is the repository it came from. One sentence, no full stop.
  ///
  /// In en, this message translates to:
  /// **'Install it again from {name} to undo that'**
  String extDetailUndo(String name);

  /// The question "Remove {name}?" before an extension is uninstalled: the titles bookmarked through it are kept.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks from {name} stay. What you set in it, passwords too, stays on this device until you delete it.'**
  String extRemoveBody(String name);

  /// An extension's sheet in Settings, on an extension system's page: a red button, after the extension was removed: deletes what the person had set in it.
  ///
  /// In en, this message translates to:
  /// **'Delete its settings'**
  String get extForget;

  /// The question after extForget. {name} is the extension.
  ///
  /// In en, this message translates to:
  /// **'Delete the settings of {name}?'**
  String extForgetTitle(String name);

  /// Under extForgetTitle: what goes.
  ///
  /// In en, this message translates to:
  /// **'Everything it kept on this device goes, passwords too. If you install it again, it starts from scratch.'**
  String get extForgetBody;

  /// A short message after extForgetTitle was answered with Delete.
  ///
  /// In en, this message translates to:
  /// **'Deleted the settings of {name}'**
  String extForgotten(String name);

  /// A short message on another screen: the extension {name} that the person asked for is installed.
  ///
  /// In en, this message translates to:
  /// **'Installed {name}'**
  String extToastInstalled(String name);

  /// A short message on another screen: the extension {name} is updated, as the person asked.
  ///
  /// In en, this message translates to:
  /// **'Updated {name}'**
  String extToastUpdated(String name);

  /// The title of a short message on another screen; under it stands why.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t install {name}'**
  String extToastInstallFailed(String name);

  /// The title of a short message on another screen; under it stands why.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update {name}'**
  String extToastUpdateFailed(String name);

  /// The title of a short message; under it stands why.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove {name}'**
  String extToastRemoveFailed(String name);

  /// The question before a repository is removed, its first sentence, when {count} extensions are uninstalled with it. Others may follow it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Removes the repository and the {count} provider installed from it.} other{Removes the repository and the {count} providers installed from it.}}'**
  String extRemoveRepoGoes(int count);

  /// The question before a repository is removed, its first sentence, when nothing is uninstalled with it.
  ///
  /// In en, this message translates to:
  /// **'Removes the repository.'**
  String get extRemoveRepoOnly;

  /// The question before a repository is removed, after extRemoveRepoOnly.
  ///
  /// In en, this message translates to:
  /// **'Nothing is installed from it.'**
  String get extRemoveRepoNothing;

  /// The question before a repository is removed: {count} of its extensions are offered by the repository {name} too, and go on with that one.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider stays and gets its updates from {name}.} other{{count} providers stay and get their updates from {name}.}}'**
  String extRemoveRepoMoves(int count, String name);

  /// The question before a repository is removed: {count} extensions that may have come from it stay installed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider stays, but gets no more updates.} other{{count} providers stay, but get no more updates.}}'**
  String extRemoveRepoStays(int count);

  /// A sentence of its own in two questions. Before a repository is removed, after extRemoveRepoGoes: the settings of the extensions that are uninstalled with it are kept. Before a CloudStream extension is removed, after extRemoveBodyBookmarks: its settings are kept.
  ///
  /// In en, this message translates to:
  /// **'The settings, passwords too, stay on this device.'**
  String get extRemoveRepoSettings;

  /// The question before a repository is removed, its last sentence: {name} is a collection, an address that names repositories, and this was the last of them.
  ///
  /// In en, this message translates to:
  /// **'Stops following {name}.'**
  String extRemoveRepoUnfollows(String name);

  /// The question before a repository is removed, asked once more: the numbers after this sentence are other ones than those the person agreed to.
  ///
  /// In en, this message translates to:
  /// **'Something has changed meanwhile.'**
  String get extRemoveRepoChanged;

  /// As extSwapUnknown, for an extension that was removed a moment ago: no copy is there whose place it takes.
  ///
  /// In en, this message translates to:
  /// **'This installs version {version} from {repoName}, and from then on its updates come from {repoName} only.'**
  String extSwapRemoved(String version, String repoName);

  /// As extSwapKeeps, a paragraph of its own after extSwapRemoved. The removed copy may have left nothing.
  ///
  /// In en, this message translates to:
  /// **'What the removed copy left on this device, passwords too, stays its own, and the new copy can\'t read it. Install it only if you trust {repoName}.'**
  String extSwapLeft(String repoName);

  /// The page Accounts in Settings: the caption over the row of the person's debrid service, such as Real-Debrid, and the title of the form that the row opens. It is the name of a kind of service, which people know as it is.
  ///
  /// In en, this message translates to:
  /// **'Debrid'**
  String get debrid;

  /// What debrid does, at the head of its form. The torrents are those of any extension.
  ///
  /// In en, this message translates to:
  /// **'Plays torrents through your debrid service, as direct links.'**
  String get debridAbout;

  /// Under the name of the row Debrid: the account is not paid, so the service hands out no links.
  ///
  /// In en, this message translates to:
  /// **'Not a premium account'**
  String get debridNotPremium;

  /// Under the name of the row Debrid: the code worked once, and the service now calls it wrong.
  ///
  /// In en, this message translates to:
  /// **'{service} doesn\'t accept the code any more'**
  String debridCodeRefused(String service);

  /// Under the name of the row Debrid: the device's protected storage doesn't hand out the code.
  ///
  /// In en, this message translates to:
  /// **'The saved code can\'t be read right now'**
  String get debridCodeUnread;

  /// Under the name of the row Debrid: the device's protected storage doesn't answer, so nobody knows whether a code is saved.
  ///
  /// In en, this message translates to:
  /// **'The protected storage can\'t be read right now'**
  String get debridStoreUnread;

  /// Over the choice between None, Real-Debrid, AllDebrid and TorBox.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get debridService;

  /// The label of the field for the key of a debrid service.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get debridCode;

  /// The name of the eye that shows the hidden code while it is typed. It stays the same while the code is shown.
  ///
  /// In en, this message translates to:
  /// **'Show code'**
  String get debridShowCode;

  /// Under the field for the code. {page} is the address of the page where the service shows it.
  ///
  /// In en, this message translates to:
  /// **'Copy it from {page}.'**
  String debridCodeFrom(String page);

  /// Under the empty field for the code, after a press on Save.
  ///
  /// In en, this message translates to:
  /// **'Enter your code from {service}.'**
  String debridCodeNeeded(String service);

  /// In the same place, when the device's protected storage doesn't answer either, so that nobody knows whether a code is saved.
  ///
  /// In en, this message translates to:
  /// **'Enter your code from {service}. A saved one can\'t be read right now.'**
  String debridCodeNeededUnread(String service);

  /// In place of the field for the code, which is never shown again.
  ///
  /// In en, this message translates to:
  /// **'A code is saved.'**
  String get debridCodeSaved;

  /// The button beside debridCodeSaved: brings the field, to enter another code. Short: it has one line, also at twice the text size.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get debridReplace;

  /// Under the field for the code.
  ///
  /// In en, this message translates to:
  /// **'{service} says this code is wrong. Copy it again from your account page.'**
  String debridCodeWrong(String service);

  /// Over the buttons of the form, after a press on Save. "Save anyway" stands beside them.
  ///
  /// In en, this message translates to:
  /// **'{service} didn\'t answer in time.'**
  String debridNoAnswer(String service);

  /// In the same place: the device has no connection.
  ///
  /// In en, this message translates to:
  /// **'You seem to be offline.'**
  String get debridOffline;

  /// In the same place: the service has a fault of its own.
  ///
  /// In en, this message translates to:
  /// **'{service} has trouble right now.'**
  String debridTrouble(String service);

  /// In the same place.
  ///
  /// In en, this message translates to:
  /// **'{service} got too many requests. Wait a minute.'**
  String debridTooMany(String service);

  /// In the same place. The provider is the person's internet provider.
  ///
  /// In en, this message translates to:
  /// **'{service} refuses this network. A VPN or your provider can be the reason.'**
  String debridBlocked(String service);

  /// In the same place.
  ///
  /// In en, this message translates to:
  /// **'{service} has locked this account.'**
  String debridLocked(String service);

  /// In the same place: a reason the app doesn't know, in the service's own words, which are mostly English.
  ///
  /// In en, this message translates to:
  /// **'{service} says: {message}'**
  String debridSays(String service, String message);

  /// In the same place: a web page came, or something else that says neither yes nor no.
  ///
  /// In en, this message translates to:
  /// **'{service} gave an answer SkyStream can\'t read. Try again later.'**
  String debridAnswerUnread(String service);

  /// In the same place: the device could not keep it.
  ///
  /// In en, this message translates to:
  /// **'The code couldn\'t be saved. Is the disk full?'**
  String get debridNotSaved;

  /// In the same place, after a press on Disconnect.
  ///
  /// In en, this message translates to:
  /// **'The code couldn\'t be deleted. Is the disk full?'**
  String get debridNotDeleted;

  /// At the head of the form, over a button that tries again. See debridCodeUnread.
  ///
  /// In en, this message translates to:
  /// **'The saved code can\'t be read right now. Debrid is off until it can.'**
  String get debridCodeUnreadNote;

  /// In the same place, when nobody knows whether a code is saved. See debridStoreUnread.
  ///
  /// In en, this message translates to:
  /// **'The protected storage can\'t be read right now. A code that is saved in it doesn\'t work until it can.'**
  String get debridStoreUnreadNote;

  /// Under that question.
  ///
  /// In en, this message translates to:
  /// **'The saved code is deleted. To connect again, you need to enter it again.'**
  String get debridDisconnectBody;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: its link comes from the person's debrid service, and nobody is signed in there any more. "Debrid" is the kind of service, such as Real-Debrid, that turns a torrent into a direct link for people who pay for it.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your debrid service'**
  String get libraryReasonDebridSignIn;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: the person's account at their debrid service is full, has run out or has reached a limit. "Debrid" is the kind of service, such as Real-Debrid, that turns a torrent into a direct link for people who pay for it.
  ///
  /// In en, this message translates to:
  /// **'Your debrid account takes no more right now'**
  String get libraryReasonDebridAccount;

  /// Library, Downloads: why a download failed, after "Failed" and a dot: the person's debrid service had a day to fetch the file, and doesn't have it. "Debrid" is the kind of service, such as Real-Debrid, that turns a torrent into a direct link for people who pay for it.
  ///
  /// In en, this message translates to:
  /// **'Your debrid service couldn\'t fetch this'**
  String get libraryReasonDebridFetch;

  /// Library, Downloads: how a download stands that waits: the person's debrid service doesn't have the file yet and fetches it. The app looks again by itself. Also in its dialog. "Debrid" is the kind of service, such as Real-Debrid, that turns a torrent into a direct link for people who pay for it.
  ///
  /// In en, this message translates to:
  /// **'Your debrid service is fetching this'**
  String get libraryDebridFetches;

  /// Android, a notification: under the number of downloads that have stopped, when only the app itself can let them go on, by finding a new link for example. Its title is "3 downloads stopped", or "3 downloads" for some that have no link yet.
  ///
  /// In en, this message translates to:
  /// **'Open SkyStream to go on.'**
  String get libraryNoticeOpen;

  /// Android, the title of the notification that shows while several movies or episodes are being downloaded, or wait, or are paused. Their names stand under it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} download} other{{count} downloads}}'**
  String libraryNoticeCount(int count);

  /// Android, the title of a notification: so many movies or episodes have been downloaded since the app was last open. Their names stand under it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} download finished} other{{count} downloads finished}}'**
  String libraryNoticeFinishedMany(int count);

  /// Android, the title of a notification: so many downloads have stopped since the app was last open, and don't go on by themselves.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} download stopped} other{{count} downloads stopped}}'**
  String libraryNoticeStoppedMany(int count);

  /// Android, a notification on a device with little memory: other apps use too much of it now, so the download waits and goes on by itself later. Its title is the movie's name. No full stop.
  ///
  /// In en, this message translates to:
  /// **'Waiting until this device has more memory free'**
  String get libraryNoticeNoMemory;

  /// An extension system's page in Settings, the page of one repository: the button that installs every extension of the repository that isn't installed yet, {count} of them.
  ///
  /// In en, this message translates to:
  /// **'Install all ({count})'**
  String extInstallAll(int count);

  /// An extension system's page in Settings, the page of one repository: stands in place of extInstallAll once nothing is left to install.
  ///
  /// In en, this message translates to:
  /// **'All installed'**
  String get extAllInstalled;

  /// An extension system's page in Settings, the page of one repository: the button in place of extInstallAll while it works: what has begun ends, the rest isn't installed.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get extStop;

  /// An extension system's page in Settings, the page of one repository: how far extInstallAll is, in place of the line that says how many it has.
  ///
  /// In en, this message translates to:
  /// **'Installing {at} of {total}…'**
  String extInstallingOf(int at, int total);

  /// An extension system's page in Settings, the page of one repository: how many extInstallAll couldn't install. Part of a line and of a short message, after extCountInstalled: "58 installed, 2 failed".
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String extCountFailed(int count);

  /// A repository's page and a toast: the person ended "Install all" before all were installed. "58 installed" follows after a comma.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get extInstallStopped;

  /// An extension system's page in Settings, the page of one repository: how many of its extensions are installed from another repository. extInstallAll leaves them as they are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} comes from another repository} other{{count} come from another repository}}'**
  String extCountElsewhere(int count);

  /// An extension system's page in Settings, the page of one repository: an extension of this repository whose installed copy came from the repository {name}. Part of the row's second line.
  ///
  /// In en, this message translates to:
  /// **'Installed from {name}'**
  String extInstalledFrom(String name);

  /// An extension system's page in Settings: the button that lets a collection of repositories go. The repositories that it brought stay.
  ///
  /// In en, this message translates to:
  /// **'Stop following'**
  String get extStopFollowing;

  /// The title of the question after extStopFollowing. {name} is a collection of repositories.
  ///
  /// In en, this message translates to:
  /// **'Stop following {name}?'**
  String extStopFollowingAsk(String name);

  /// The question after extStopFollowing, below extStopFollowingAsk.
  ///
  /// In en, this message translates to:
  /// **'The repositories it brought stay, with their extensions. New ones it lists are no longer added.'**
  String get extStopFollowingBody;

  /// An extension system's page in Settings, a collection's details: the heading over the names of the repositories that it brought.
  ///
  /// In en, this message translates to:
  /// **'Brought these repositories'**
  String get extCollectionBrought;

  /// Under extCollectionBrought's names: how many repositories the collection lists besides, which couldn't be added, or were removed since.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} more that it lists isn\'t here.} other{{count} more that it lists aren\'t here.}}'**
  String extCollectionMissing(int count);

  /// An extension system's page in Settings, a collection's details: none of the repositories that it lists has been added.
  ///
  /// In en, this message translates to:
  /// **'None of its repositories is here.'**
  String get extCollectionBroughtNone;

  /// An extension system's page in Settings, the form that adds a repository: what to fill in, under its title.
  ///
  /// In en, this message translates to:
  /// **'Paste an address, or type a code.'**
  String get extAddHelp;

  /// An extension system's page in Settings, the form that adds a repository: what its one field is called.
  ///
  /// In en, this message translates to:
  /// **'Repository address or code'**
  String get extAddField;

  /// An extension system's page in Settings, the form that adds a repository: a button in the field, which puts the text of the clipboard there.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get extAddPaste;

  /// An extension system's page in Settings, the form that adds a repository: said under the field when Paste was pressed and the clipboard holds no text.
  ///
  /// In en, this message translates to:
  /// **'There is no text to paste'**
  String get extAddNothingToPaste;

  /// An extension system's page in Settings, the form that adds a repository: the button that adds what the field holds.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get extAddAdd;

  /// An extension system's page in Settings, the form that adds a repository: what the button Add says while the repository is read.
  ///
  /// In en, this message translates to:
  /// **'Adding…'**
  String get extAddAdding;

  /// An extension system's page in Settings, the form that adds a repository: what the button Add says while the repositories of a collection are read, one after another.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} repositories…'**
  String extAddReading(int done, int total);

  /// An extension system's page in Settings, the form that adds a repository: a button under the sentence that the address belongs to another system. It opens the page {page} of Settings, "CloudStream extensions" say, with the address filled in.
  ///
  /// In en, this message translates to:
  /// **'Open {page}'**
  String extAddOpenPage(String page);

  /// An extension system's page in Settings, the form that adds a repository: a toast after it. {name} is the repository, {what} is extCountProviders, "3 providers", or extRepoEmpty.
  ///
  /// In en, this message translates to:
  /// **'Added {name} · {what}'**
  String extAddAdded(String name, String what);

  /// An extension system's page in Settings, the form that adds a repository: a toast after it, for a collection whose repositories were all there already.
  ///
  /// In en, this message translates to:
  /// **'Added {name}'**
  String extAddAddedNamed(String name);

  /// An extension system's page in Settings, the form that adds a repository: a toast after a collection, an address that names repositories. {name} is the collection.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added {count} repository from {name}} other{Added {count} repositories from {name}}}'**
  String extAddFollowed(int count, String name);

  /// An extension system's page in Settings, the form that adds a repository: the title over the repositories of the collection {name} that couldn't be added, each with its reason.
  ///
  /// In en, this message translates to:
  /// **'Added {count} of {total} repositories from {name}'**
  String extAddFollowedSome(int count, int total, String name);

  /// An extension system's page in Settings, the form that adds a repository: a toast when the repository {name} was there already.
  ///
  /// In en, this message translates to:
  /// **'Already added · {name}'**
  String extAddAlready(String name);

  /// What a screen reader calls the item Settings in the app's menu while its dot shows: an extension or an account waits for the person.
  ///
  /// In en, this message translates to:
  /// **'Settings, needs attention'**
  String get extSettingsNeedsAttention;

  /// A message on any screen after the app has updated extensions by itself: one was, {name}. It may stand alone, or as the title over a second line, extNewsFresh… Keep it short: it has one line.
  ///
  /// In en, this message translates to:
  /// **'Updated {name}'**
  String extNewsUpdatedOne(String name);

  /// As extNewsUpdatedOne, for two extensions.
  ///
  /// In en, this message translates to:
  /// **'Updated {first} and {second}'**
  String extNewsUpdatedTwo(String first, String second);

  /// As extNewsUpdatedOne, for more than two extensions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider updated} other{{count} providers updated}}'**
  String extNewsUpdated(int count);

  /// A message on any screen after the app has looked for updates by itself: a repository the person added offers one extension it didn't have before. Nothing was installed.
  ///
  /// In en, this message translates to:
  /// **'New provider: {name}'**
  String extNewsFreshOne(String name);

  /// As extNewsFreshOne, for two extensions.
  ///
  /// In en, this message translates to:
  /// **'New providers: {first} and {second}'**
  String extNewsFreshTwo(String first, String second);

  /// As extNewsFreshOne, for more than two extensions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} new provider} other{{count} new providers}}'**
  String extNewsFresh(int count);

  /// As extNewsUpdated, where CloudStream's are among them, which are called extensions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} extension updated} other{{count} extensions updated}}'**
  String extNewsUpdatedExtensions(int count);

  /// As extNewsFreshOne, for one of CloudStream's.
  ///
  /// In en, this message translates to:
  /// **'New extension: {name}'**
  String extNewsFreshOneExtension(String name);

  /// As extNewsFreshTwo, where one of CloudStream's is among them.
  ///
  /// In en, this message translates to:
  /// **'New extensions: {first} and {second}'**
  String extNewsFreshTwoExtensions(String first, String second);

  /// As extNewsFresh, where CloudStream's are among them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} new extension} other{{count} new extensions}}'**
  String extNewsFreshExtensions(int count);

  /// In place of extSwapKeeps and extSwapLeft, for an extension whose own repository isn't known or doesn't list it.
  ///
  /// In en, this message translates to:
  /// **'It isn\'t known which repository its settings are for, so the new copy may read them, passwords too. Install it only if you trust {repoName}.'**
  String extSwapMayKeep(String repoName);

  /// In place of extSwapKeeps, where the settings of the copy that is there are the ones of {repoName}'s: its updates were to come from another repository, and none had come yet. {repoName} is a repository's name and place, as in all of them.
  ///
  /// In en, this message translates to:
  /// **'What you set in it, passwords too, was for the copy from {repoName}, so the new copy gets it. Install it only if you trust {repoName}.'**
  String extSwapGets(String repoName);

  /// In place of extSwapKeeps, where the settings of the copy that is there are for {source}, another repository than the one its updates come from by now. Both are a repository's name and place.
  ///
  /// In en, this message translates to:
  /// **'What you set in it, passwords too, is kept for the copy from {source}. The new copy can\'t read it. Install it only if you trust {repoName}.'**
  String extSwapKeepsFor(String source, String repoName);

  /// In place of extSwapKeeps, where the person had the extension from {repoName} before, and what they set in it then is kept.
  ///
  /// In en, this message translates to:
  /// **'What you set in it, passwords too, stays with the copy you have now. The new copy gets back what you set when it was from {repoName}. Install it only if you trust {repoName}.'**
  String extSwapGoesBack(String repoName);

  /// An extension's sheet in Settings: the person had it from {source}, a repository's name and place, and now has it from another one. A button to use them here follows.
  ///
  /// In en, this message translates to:
  /// **'Its settings from {source} are kept. This copy can\'t read them.'**
  String extKeptFrom(String source);

  /// As extKeptFrom, where the repository isn't known.
  ///
  /// In en, this message translates to:
  /// **'Earlier settings of it are kept, but it isn\'t known which repository they are for. This copy can\'t read them.'**
  String get extKeptOld;

  /// The button after extKeptFrom, where its whole label is too long, and the button of extKeptTitle's question.
  ///
  /// In en, this message translates to:
  /// **'Use them here'**
  String get extKeptUse;

  /// The button after extKeptFrom, and a line of the extension's menu.
  ///
  /// In en, this message translates to:
  /// **'Use its settings from {source}'**
  String extKeptUseFrom(String source);

  /// The button after extKeptOld, and a line of the extension's menu.
  ///
  /// In en, this message translates to:
  /// **'Use its earlier settings'**
  String get extKeptUseOld;

  /// The question after extKeptUseFrom. {name} is the extension.
  ///
  /// In en, this message translates to:
  /// **'Use these settings of {name} here?'**
  String extKeptTitle(String name);

  /// Under extKeptTitle. {source} is the repository the settings are kept for, {repoName} the one the copy that is there comes from.
  ///
  /// In en, this message translates to:
  /// **'This copy of {name} can then read what you set for {source}, passwords too, and what you set in this copy goes. Do it only if you trust {repoName}.'**
  String extKeptBody(String name, String source, String repoName);

  /// As extKeptBody, where the repository the settings are kept for isn't known.
  ///
  /// In en, this message translates to:
  /// **'It isn\'t known which repository these settings are for. This copy of {name} can read them then, passwords too, and what you set in this copy goes. Do it only if you trust {repoName}.'**
  String extKeptBodyOld(String name, String repoName);

  /// A short message after extKeptTitle was answered with extKeptUse.
  ///
  /// In en, this message translates to:
  /// **'{name} uses them now'**
  String extKeptUsed(String name);

  /// Title page of a live channel, the heading over its details (language, country and so on). It stands where a film's page has 'Movie details' and a series' has 'Show details'.
  ///
  /// In en, this message translates to:
  /// **'Channel details'**
  String get titleChannelDetails;

  /// Automatic quality went down by itself, because the device dropped a good part of the pictures of the video that plays. Shown as a brief notice over the video. quality is the one that plays now, better the one that was too much.
  ///
  /// In en, this message translates to:
  /// **'Now in {quality}. {better} is too heavy for this device.'**
  String playerQualityLowered(String quality, String better);

  /// In the dialog over a torrent that is to be saved, before the press on Download now: the person's debrid service (Real-Debrid, say) gets it then. A line without a full stop.
  ///
  /// In en, this message translates to:
  /// **'Your debrid service fetches this'**
  String get titleDownloadByDebrid;

  /// Under titleDownloadMore, when several episodes are saved from a torrent: the person's debrid service gets all of them. A line without a full stop.
  ///
  /// In en, this message translates to:
  /// **'Your debrid service fetches these episodes'**
  String get titleDownloadAllByDebrid;

  /// On a TV, the one line over titleDebridRefusedWay in a toast, about 30 characters: the debrid service calls the saved code wrong.
  ///
  /// In en, this message translates to:
  /// **'{service} refuses the code'**
  String titleDebridRefused(String service);

  /// Under titleDebridRefused in a toast on a TV, which has no button: the way to where the code is entered. The three are names: the page Settings, the page Accounts in it, and the caption Debrid there.
  ///
  /// In en, this message translates to:
  /// **'Enter it again under {settings}, {accounts}, {debrid}.'**
  String titleDebridRefusedWay(String settings, String accounts, String debrid);

  /// An extension system's page in Settings: the third line of an installed extension's row, once, after a check found by itself that the extension's updates come from another repository than before. At most one line on a phone.
  ///
  /// In en, this message translates to:
  /// **'Updates now come from {name}'**
  String extRowMoved(String name);

  /// An extension's detail on a TV: the last button of the panel, which opens what the extension is (its version, authors, languages and description) in the same panel; and the heading over that.
  ///
  /// In en, this message translates to:
  /// **'About this provider'**
  String get extAboutProvider;

  /// An extension system's page in Settings: the line over its list while its switch, the first row of the same page, is off. {system} is CloudStream or Nuvio.
  ///
  /// In en, this message translates to:
  /// **'Updates pause while {system} is off'**
  String extHubPaused(String system);

  /// Nuvio's page in Settings: the first row, a switch for all of them at once. A scraper finds sources to play a title from.
  ///
  /// In en, this message translates to:
  /// **'Nuvio scrapers'**
  String get extNuvioSwitch;

  /// Under "Nuvio scrapers" while the switch is on: what they do.
  ///
  /// In en, this message translates to:
  /// **'Find sources for films and series beside your other extensions.'**
  String get extNuvioOn;

  /// Under "Nuvio scrapers" while the switch is off.
  ///
  /// In en, this message translates to:
  /// **'Off: no scraper is asked for sources. Nothing is removed.'**
  String get extNuvioOff;

  /// extLeftForget, where one extension left settings. As short as that: a toast has little room for it.
  ///
  /// In en, this message translates to:
  /// **'Delete its settings'**
  String get extLeftForgetOne;

  /// On a short message after a repository was removed, and in the menu of its row, which still stands there: deletes what the person had set in the extensions that went with it. For one extension it is extLeftForgetOne. It stands beside extLeftBehind on a phone, so as short as possible.
  ///
  /// In en, this message translates to:
  /// **'Delete their settings'**
  String get extLeftForget;

  /// A short message after a repository was removed, over extLeftForget: {count} of the extensions that went with it have settings that are kept. It has two short lines at most on a phone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} provider left settings behind} other{{count} providers left settings behind}}'**
  String extLeftBehind(int count);

  /// The row of a repository that was removed a moment ago, after extRowRemoved and a dot: {count} of the extensions that went with it have settings that are kept. As short as possible.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} left settings behind} other{{count} left settings behind}}'**
  String extLeftRow(int count);

  /// The question after extLeftForget: {count} extensions that were removed with a repository.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete the settings of {count} provider?} other{Delete the settings of {count} providers?}}'**
  String extLeftTitle(int count);

  /// Under extLeftTitle: the passwords people typed into those extensions are deleted as well.
  ///
  /// In en, this message translates to:
  /// **'Passwords go too. This can\'t be undone.'**
  String get extLeftBody;

  /// A short message after extLeftTitle was answered with Delete.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Deleted the settings of {count} provider} other{Deleted the settings of {count} providers}}'**
  String extLeftForgotten(int count);

  /// The title of a short message after extLeftTitle was answered with Delete: the settings of {count} extensions couldn't be deleted. Under it stands why.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t delete the settings of {count} provider} other{Couldn\'t delete the settings of {count} providers}}'**
  String extLeftFailed(int count);

  /// A short message after extLeftForget: what it would delete is gone already, or its extensions are installed again and keep it.
  ///
  /// In en, this message translates to:
  /// **'There are no settings left to delete'**
  String get extLeftNone;

  /// CloudStream's page in Settings: its status line while a check brings extensions to a new version.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updating {count} extension…} other{Updating {count} extensions…}}'**
  String extHubUpdatingExtensions(int count);

  /// CloudStream's page in Settings: its status line when a check for updates reached nothing.
  ///
  /// In en, this message translates to:
  /// **'Offline · installed extensions still work'**
  String get extHubOfflineExtensions;

  /// CloudStream's page in Settings: its status line when nothing needs doing.
  ///
  /// In en, this message translates to:
  /// **'Extensions update automatically'**
  String get extHubAutomaticExtensions;

  /// CloudStream's page in Settings: how many extensions a repository lists. Part of a line: "12 extensions · 8 installed · checked 2 h ago".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} extension} other{{count} extensions}}'**
  String extCountExtensions(int count);

  /// CloudStream's page in Settings: the hint in its search field, with how many extensions it searches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Search extensions} =1{Search {count} extension} other{Search {count} extensions}}'**
  String extSearchHintExtensions(int count);

  /// CloudStream's page in Settings after a search that found nothing. {query} is what the person typed.
  ///
  /// In en, this message translates to:
  /// **'No extension matches “{query}”'**
  String extNoMatchExtensions(String query);

  /// CloudStream's page in Settings: over the repositories, in the place of the row All installed, while nothing is.
  ///
  /// In en, this message translates to:
  /// **'Nothing installed yet. Open a repository below to install extensions.'**
  String get extNothingInstalledExtensions;

  /// CloudStream's page in Settings without any repository: its title.
  ///
  /// In en, this message translates to:
  /// **'Add a repository to get extensions'**
  String get extFirstRunExtensionsTitle;

  /// CloudStream's page in Settings without any repository: the line under extFirstRunExtensionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Repositories list the extensions you can install. Paste an address or type a code.'**
  String get extFirstRunExtensionsBody;

  /// The question before a CloudStream repository is removed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Removes the repository and the {count} extension installed from it.} other{Removes the repository and the {count} extensions installed from it.}}'**
  String extRemoveRepoGoesExtensions(int count);

  /// The question before a CloudStream repository is removed: those installed from it that aren't removed with it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} extension stays, but gets no more updates.} other{{count} extensions stay, but get no more updates.}}'**
  String extRemoveRepoStaysExtensions(int count);

  /// CloudStream's page in Settings on a TV: the last line of an extension's panel. It opens what is known about it.
  ///
  /// In en, this message translates to:
  /// **'About this extension'**
  String get extAboutExtension;

  /// Nuvio's page in Settings on a TV: the last line of a scraper's panel. It opens what is known about it.
  ///
  /// In en, this message translates to:
  /// **'About this scraper'**
  String get extAboutScraper;

  /// The question before a CloudStream extension is removed: what stays. {name} is the extension. extRemoveRepoSettings follows it.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks from {name} stay.'**
  String extRemoveBodyBookmarks(String name);

  /// The form that adds a CloudStream repository: what goes into its field. cloudstreamrepo:// is how such a link begins, and stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Paste an address or a cloudstreamrepo:// link, or type a code.'**
  String get extAddHelpLink;

  /// CloudStream's page in Settings: the second line of an extension that brings no provider of its own. It adds other repositories, or only has settings.
  ///
  /// In en, this message translates to:
  /// **'Adds repositories'**
  String get extAddsRepositories;

  /// The end of a list of names that is too long to be shown whole: "Alpha, Beta and 3 more". It also stands in the {names} of cloudStreamProviders.
  ///
  /// In en, this message translates to:
  /// **'{names} and {count} more'**
  String extNamesAndMore(String names, int count);

  /// CloudStream's page in Settings: the third line of an installed extension's row while the whole system is switched off and a newer version waits. {system} is a name, CloudStream.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is ready. It installs when {system} is on.'**
  String extRowNewerPaused(String version, String system);

  /// CloudStream's page in Settings: at a repository that no person added, but an extension. {name} is that extension.
  ///
  /// In en, this message translates to:
  /// **'Added by {name}'**
  String extAddedBy(String name);

  /// A button in an extension's details: opens the last link the extension offered. {host} is the site, example.com.
  ///
  /// In en, this message translates to:
  /// **'Open {host}'**
  String extOpenSite(String host);

  /// A button in an extension's details: opens the messages it keeps, {count} of them.
  ///
  /// In en, this message translates to:
  /// **'Support ({count})'**
  String extSupportCount(int count);

  /// CloudStream's page in Settings: an extension's own settings window is on its way, which can take a while.
  ///
  /// In en, this message translates to:
  /// **'Opening settings…'**
  String get extWindowOpening;

  /// CloudStream's page in Settings: the messages an extension keeps are on their way.
  ///
  /// In en, this message translates to:
  /// **'Opening messages…'**
  String get extWindowOpeningMessages;

  /// CloudStream's page in Settings: what came of a press on an extension's settings, when its new version has none.
  ///
  /// In en, this message translates to:
  /// **'It has no settings window any more'**
  String get extWindowNone;

  /// CloudStream's page in Settings: what came of a press on extSupportCount, when the messages have gone meanwhile.
  ///
  /// In en, this message translates to:
  /// **'No messages any more'**
  String get extWindowNoMessages;

  /// CloudStream's page in Settings: what came of a press on an extension's settings, or on extSupportCount.
  ///
  /// In en, this message translates to:
  /// **'Its window couldn\'t be opened'**
  String get extWindowNotOpened;

  /// CloudStream's page in Settings: the person set something in an extension's own window, and the extension loads again with it.
  ///
  /// In en, this message translates to:
  /// **'Applying settings…'**
  String get extWindowApplying;

  /// CloudStream's page in Settings: after extWindowApplying, when that worked.
  ///
  /// In en, this message translates to:
  /// **'Settings applied'**
  String get extWindowApplied;

  /// CloudStream's page in Settings: after extWindowApplying, when the extension doesn't load with what was set.
  ///
  /// In en, this message translates to:
  /// **'Saved, but it doesn\'t load now'**
  String get extWindowNotApplied;

  /// CloudStream's page in Settings: an extension's own window crashed, with its settings or its messages.
  ///
  /// In en, this message translates to:
  /// **'Its window stopped'**
  String get extWindowStopped;

  /// Puts what went wrong in front of why: "Its window couldn't be opened: It took too long". Both are sentences without a full stop at the end of the first.
  ///
  /// In en, this message translates to:
  /// **'{what}: {why}'**
  String extWhy(String what, String why);

  /// Under the two rows above, on a device with very little memory: whatever number stands there, one download runs at a time, over one connection.
  ///
  /// In en, this message translates to:
  /// **'This device has little memory and uses only one'**
  String get libraryOnlyOneHere;

  /// In place of a password's field, in the settings of an extension: one is saved, and what it is isn't shown. Pressing it offers extFormPasswordReplace and extFormPasswordRemove.
  ///
  /// In en, this message translates to:
  /// **'A password is saved'**
  String get extFormPassword;

  /// As extFormPassword, when the device's protected storage doesn't answer. It is still there. Also beside a scraper in a title's list of sources, and on its row after a test.
  ///
  /// In en, this message translates to:
  /// **'A password is saved, but it can\'t be read right now'**
  String get extFormPasswordShut;

  /// As extFormPassword, when nothing can read it any more, as on a new phone that was set up from a backup.
  ///
  /// In en, this message translates to:
  /// **'The saved password can\'t be read any more'**
  String get extFormPasswordLost;

  /// One of the two things to do about a saved password: its field comes, empty, to type another one.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get extFormPasswordReplace;

  /// One of the two things to do about a saved password: the next save deletes it.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get extFormPasswordRemove;

  /// In place of extFormPassword, once the person chose to remove the password and before they save.
  ///
  /// In en, this message translates to:
  /// **'It goes when you save'**
  String get extFormPasswordGoes;

  /// Under the empty field in which another password is typed.
  ///
  /// In en, this message translates to:
  /// **'Leave it empty to keep the saved one.'**
  String get extFormPasswordEmpty;

  /// Under a setting that takes a number, when something else was typed. Nothing is saved until it is one, or empty.
  ///
  /// In en, this message translates to:
  /// **'This isn\'t a number'**
  String get extFormNoNumber;

  /// What a choice in an extension's settings holds, when nothing was chosen yet and it has no default.
  ///
  /// In en, this message translates to:
  /// **'Not chosen'**
  String get extFormNotChosen;

  /// The last button in an extension's settings: it fills every field with what the extension comes with. Nothing is saved before Save.
  ///
  /// In en, this message translates to:
  /// **'Use the defaults'**
  String get extFormDefaults;

  /// Over the settings of a Nuvio scraper, when the system's store that keeps the key of its passwords doesn't answer.
  ///
  /// In en, this message translates to:
  /// **'The saved password can\'t be read right now, because this device\'s protected storage isn\'t answering. Until it can, this scraper doesn\'t run.'**
  String get extFormShut;

  /// Over the settings of a Nuvio scraper, when nothing can read some of them any more, as on a new phone that was set up from a backup. The fields that are meant say so themselves.
  ///
  /// In en, this message translates to:
  /// **'Some of its saved settings can\'t be read on this device any more. This scraper doesn\'t run until you enter them again and save.'**
  String get extFormLost;

  /// Over the buttons of a Nuvio scraper's settings, when a password couldn't be saved because the system's store that keeps the key of the passwords doesn't answer. Nothing was saved. The buttons are retry and settingsSaveAnyway, which makes a new key.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save: this device\'s protected storage isn\'t answering. What you changed is still here. Try again, or save anyway: then you have to enter all the other passwords you saved for scrapers again.'**
  String get extFormKeyShut;

  /// In place of a Nuvio scraper's settings, when nothing that is saved for it can be read now. There is no form then: a save would write over what nobody has seen.
  ///
  /// In en, this message translates to:
  /// **'Its saved settings can\'t be read right now. They are kept.'**
  String get extFormUnread;

  /// In place of an extension's settings, when only its script knows them and that failed. {reason} is a short sentence without a full stop, such as extensionFailedTimeout or catalogErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'{reason}. Its saved settings are kept.'**
  String extFormNoFields(String reason);

  /// How many scrapers a Nuvio repository lists. A scraper is a small script that looks for sources of a film.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} scraper} other{{count} scrapers}}'**
  String extCountScrapers(int count);

  /// How many of a repository's scrapers are switched on, after extCountScrapers: "6 scrapers · 4 on".
  ///
  /// In en, this message translates to:
  /// **'{count} on'**
  String extCountOn(int count);

  /// How many scrapers a repository doesn't list any more since the last check, in a line with extHubUpdated and extCountNew.
  ///
  /// In en, this message translates to:
  /// **'{count} removed'**
  String extCountGone(int count);

  /// After a repository's name in a scraper's row, when its last check for updates failed: "Orbit · not checked".
  ///
  /// In en, this message translates to:
  /// **'not checked'**
  String get extNotCheckedNow;

  /// The hint in the search field of Nuvio's page: how many scrapers it searches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Search scrapers} =1{Search {count} scraper} other{Search {count} scrapers}}'**
  String extSearchHintScrapers(int count);

  /// Nuvio's page after a search that found nothing. {query} is what the person typed.
  ///
  /// In en, this message translates to:
  /// **'No scraper matches “{query}”'**
  String extNoMatchScrapers(String query);

  /// Nuvio's page in Settings: over the repositories, in the place of the row of all scrapers that are on, while every one is off.
  ///
  /// In en, this message translates to:
  /// **'No scraper is on. Open a repository below to switch some on.'**
  String get extNothingOn;

  /// The title of Nuvio's empty page, before any repository was added.
  ///
  /// In en, this message translates to:
  /// **'Add a repository to get scrapers'**
  String get extFirstRunScrapersTitle;

  /// Under extFirstRunScrapersTitle.
  ///
  /// In en, this message translates to:
  /// **'Repositories list the scrapers you can switch on. Paste the address of one.'**
  String get extFirstRunScrapersBody;

  /// The status line of Nuvio's page while a check brings scrapers to a new version.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updating {count} scraper…} other{Updating {count} scrapers…}}'**
  String extHubUpdatingScrapers(int count);

  /// The status line of Nuvio's page when a check for updates reached nothing.
  ///
  /// In en, this message translates to:
  /// **'Offline · your scrapers stay as they are'**
  String get extHubOfflineScrapers;

  /// The status line of Nuvio's page when nothing needs doing.
  ///
  /// In en, this message translates to:
  /// **'Scrapers update automatically'**
  String get extHubAutomaticScrapers;

  /// A button in a scraper's detail: runs it once for a known film and says what it found.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get extTest;

  /// A scraper's row while the test of extTest runs.
  ///
  /// In en, this message translates to:
  /// **'Testing…'**
  String get extTesting;

  /// What a scraper's test found: how many sources for the known film.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} source} other{{count} sources}}'**
  String extTestSources(int count);

  /// After extTestSources, the best picture among them: "8 sources · up to 1080p". {height} is a number such as 1080.
  ///
  /// In en, this message translates to:
  /// **'up to {height}p'**
  String extTestHeight(String height);

  /// A scraper's test answered and had nothing.
  ///
  /// In en, this message translates to:
  /// **'No sources for the test title'**
  String get extTestNone;

  /// Under extTestNone, in the scraper's detail: that this needn't mean it is broken.
  ///
  /// In en, this message translates to:
  /// **'A scraper for a small or regional site may simply not have it'**
  String get extTestNoneWhy;

  /// In a scraper's detail, over the reason.
  ///
  /// In en, this message translates to:
  /// **'The test failed'**
  String get extTestFailed;

  /// A scraper's row after a test that failed. {reason} is a sentence without its full stop, or the scraper's own words, which stay as they are.
  ///
  /// In en, this message translates to:
  /// **'The test failed: {reason}'**
  String extTestFailedWhy(String reason);

  /// A scraper's row, and its line in a title's list of sources, when the password that was saved for it can't be read on this device any more, for example on a new phone.
  ///
  /// In en, this message translates to:
  /// **'Its password is missing'**
  String get extPasswordMissing;

  /// Under extPasswordMissing, in the scraper's detail.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t read the one that was saved. Enter it again in its settings.'**
  String get extPasswordMissingWhy;

  /// A scraper's row when it is on, but another scraper, {name}, runs in its place.
  ///
  /// In en, this message translates to:
  /// **'Can\'t run beside {name}'**
  String extLeftOut(String name);

  /// Under extLeftOut, in the scraper's detail.
  ///
  /// In en, this message translates to:
  /// **'Only one of the two can be on. To use this one, the other has to be off'**
  String get extLeftOutWhy;

  /// A badge beside a scraper's name: its maker leaves it off until the person switches it on.
  ///
  /// In en, this message translates to:
  /// **'Off by default'**
  String get extBadgeOffByDefault;

  /// A badge beside a scraper's name: its maker says that it finds little.
  ///
  /// In en, this message translates to:
  /// **'Limited'**
  String get extBadgeLimited;

  /// A badge beside a scraper's name: it can't run on this kind of device.
  ///
  /// In en, this message translates to:
  /// **'Not for this device'**
  String get extBadgeNotHere;

  /// In a scraper's detail, what extBadgeOffByDefault means.
  ///
  /// In en, this message translates to:
  /// **'Its maker leaves it off until you switch it on'**
  String get extMarkOffByDefault;

  /// In a scraper's detail, what extBadgeLimited means.
  ///
  /// In en, this message translates to:
  /// **'Its maker says that it finds few sources'**
  String get extMarkLimited;

  /// In a scraper's detail, what extBadgeNotHere means.
  ///
  /// In en, this message translates to:
  /// **'Its maker made it for other kinds of devices, so it can\'t be switched on here'**
  String get extMarkNotHere;

  /// A fact in a scraper's detail: the kinds of video files it finds, "mp4, mkv".
  ///
  /// In en, this message translates to:
  /// **'Formats'**
  String get extDetailFormats;

  /// A button on a Nuvio repository's page: switches on all its scrapers that this device can run.
  ///
  /// In en, this message translates to:
  /// **'Turn all on'**
  String get extTurnAllOn;

  /// A button on a Nuvio repository's page: switches all its scrapers off.
  ///
  /// In en, this message translates to:
  /// **'Turn all off'**
  String get extTurnAllOff;

  /// A message after extTurnAllOn: how many that switched.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{All were on already} =1{{count} scraper switched on} other{{count} scrapers switched on}}'**
  String extTurnedOn(int count);

  /// A message after extTurnAllOff: how many that switched.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{All were off already} =1{{count} scraper switched off} other{{count} scrapers switched off}}'**
  String extTurnedOff(int count);

  /// The question before a Nuvio repository is removed. It has to be true also where another repository lists the same scraper: then what is set in it stays.
  ///
  /// In en, this message translates to:
  /// **'Its scrapers leave this device, with their settings and passwords. Settings that a scraper of another repository uses too stay.'**
  String get extRemoveScrapers;

  /// The question before a Nuvio repository is removed, after extRemoveScrapers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None of its scrapers is on.} =1{{count} of its scrapers is on.} other{{count} of its scrapers are on.}}'**
  String extRemoveScrapersOn(int count);

  /// Over the field of Nuvio's form to add a repository. A manifest is the file that lists its scrapers.
  ///
  /// In en, this message translates to:
  /// **'Paste the address of a Nuvio repository\'s manifest.'**
  String get extAddHelpAddress;

  /// What the field of Nuvio's form to add a repository is called.
  ///
  /// In en, this message translates to:
  /// **'Repository address'**
  String get extAddFieldAddress;

  /// Title page, dialog before a download on an iPhone or iPad, after the update from version 2: titleDownloadToApp, and that the folder the person once chose can't be used any more. It is said until the first download has begun.
  ///
  /// In en, this message translates to:
  /// **'Will be saved in SkyStream\'s own files. The app can\'t use your earlier download folder any more.'**
  String get libraryFolderLost;

  /// Migration screen, after one part of the update failed: the heading, which names the part. The parts are what the old version kept: secrets is the sign-ins, library the bookmarks, extensionData what extensions had saved for themselves. A whole sentence for each part. No part reaches other. migrationPartHint follows it.
  ///
  /// In en, this message translates to:
  /// **'{part, select, settings{Couldn\'t bring over your settings.} secrets{Couldn\'t bring over your sign-ins.} history{Couldn\'t bring over your watch history.} library{Couldn\'t bring over your bookmarks.} downloads{Couldn\'t bring over your downloads.} extensionData{Couldn\'t bring over what your extensions had saved.} extensions{Couldn\'t bring over your extensions.} other{Couldn\'t bring over part of your library.}}'**
  String migrationPartFailed(String part);

  /// Migration screen: the line under migrationPartFailed, and under migrationStalled while the part isn't known. It offers the two buttons, migrationTryAgain and migrationContinue, and says that the part isn't deleted: it stays on the device as the old version kept it.
  ///
  /// In en, this message translates to:
  /// **'Try again, or skip this part. It stays on this device.'**
  String get migrationPartHint;

  /// Migration screen, after two launches that didn't finish: the line under migrationStalled. It names the part that the update stopped at, with the parts of migrationPartFailed, and goes on with the words of migrationPartHint. No part reaches other.
  ///
  /// In en, this message translates to:
  /// **'{part, select, settings{It stopped at your settings.} secrets{It stopped at your sign-ins.} history{It stopped at your watch history.} library{It stopped at your bookmarks.} downloads{It stopped at your downloads.} extensionData{It stopped at what your extensions had saved.} extensions{It stopped at your extensions.} other{It stopped at part of your library.}} Try again, or skip this part. It stays on this device.'**
  String migrationStoppedAt(String part);

  /// Migration screen: the line under migrationStalled when the person had gone on without a part before and the update stopped twice again. The buttons are migrationTryAgain and migrationContinueRest, which leaves out all that hasn't come over yet.
  ///
  /// In en, this message translates to:
  /// **'Try again, or skip the rest. It stays on this device.'**
  String get migrationStoppedAgain;

  /// Migration screen: the heading when the update stopped because the device's storage is full. migrationNoRoomHint or migrationNoRoomOnly follows it.
  ///
  /// In en, this message translates to:
  /// **'There\'s no room left on this device.'**
  String get migrationNoRoom;

  /// Migration screen: the line under migrationNoRoom, over the buttons migrationTryAgain and migrationNotNow. Not now opens the app, gives nothing up, and the update is tried again at the next start.
  ///
  /// In en, this message translates to:
  /// **'Free some space, then try again. Or open SkyStream now: it tries again the next time it starts.'**
  String get migrationNoRoomHint;

  /// Migration screen: the line under migrationNoRoom when the device is so full that the app can't be opened either. migrationTryAgain is the only button.
  ///
  /// In en, this message translates to:
  /// **'Free some space, then try again.'**
  String get migrationNoRoomOnly;

  /// Migration screen: the heading when the update failed and no part of the library is to blame, for example because the old version's folder couldn't be read. migrationNotReadHint follows it.
  ///
  /// In en, this message translates to:
  /// **'Updating your library didn\'t finish.'**
  String get migrationNotRead;

  /// Migration screen: the line under migrationNotRead, over the buttons migrationTryAgain and migrationNotNow.
  ///
  /// In en, this message translates to:
  /// **'Try again. Or open SkyStream now: it tries again the next time it starts.'**
  String get migrationNotReadHint;

  /// Migration screen: the first button, which runs the update again from the part it stopped at.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get migrationTryAgain;

  /// Migration screen: the second button. It leaves out the one part that the screen names and goes on with the others. What the old version kept of it stays on the device. Keep it short: at twice the text size it has one line of an upright phone, about 16 letters.
  ///
  /// In en, this message translates to:
  /// **'Skip this part'**
  String get migrationContinue;

  /// Migration screen: the second button under migrationStoppedAgain. It leaves out all that hasn't come over yet and opens the app. As short as migrationContinue.
  ///
  /// In en, this message translates to:
  /// **'Skip the rest'**
  String get migrationContinueRest;

  /// Migration screen: the second button under migrationNoRoomHint and migrationNotReadHint. It opens the app without what hasn't come over; the update is tried again at the next start, and nothing is given up.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get migrationNotNow;

  /// The title of an alert, shown once after the update from version 2 when something of the old version couldn't be taken over. Under it stand importNewsPart, one line for each part, with importNewsStays; importNewsExtensions; importNewsSignIns; each only where it applies.
  ///
  /// In en, this message translates to:
  /// **'Not everything came over from the old version'**
  String get importNewsTitle;

  /// One line of a list under importNewsTitle: a part of the old version that is missing. The parts of migrationPartFailed, named alone. No part reaches other.
  ///
  /// In en, this message translates to:
  /// **'{part, select, settings{Settings} secrets{Sign-ins} history{Watch history} library{Bookmarks} downloads{Downloads} extensionData{What extensions had saved} extensions{Extensions} other{Part of your library}}'**
  String importNewsPart(String part);

  /// Under the list of importNewsPart. The button beside it tries to take those parts over; it can't be promised that it will. Settings, and "App data & developer" (settingsApp), are the names of the page and of its part, where the same can be done later.
  ///
  /// In en, this message translates to:
  /// **'The old version\'s data is still on this device. Try again now, or later under {settings}, {app}.'**
  String importNewsStays(String settings, String app);

  /// Under importNewsTitle: how many extensions of the old version can't be taken over, and where to install them. Settings is the name of the page.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} extension has to be installed again} other{{count} extensions have to be installed again}}, under {settings}.'**
  String importNewsExtensions(int count, String settings);

  /// Under importNewsTitle: the sign-ins at Trakt, Simkl, MyAnimeList and AniList were lost, or are among the parts that are missing. Nobody knows whether there were any. Settings and Accounts are the names of the page and of its part.
  ///
  /// In en, this message translates to:
  /// **'If you were signed in to trackers, sign in again under {settings}, {accounts}.'**
  String importNewsSignIns(String settings, String accounts);

  /// Home, when extensions are installed but none of them has a page that Home could show, as with Stremio add-ons alone: the line under the heading "Nothing on Home". "Home", "Explore" and "Search" are the names of the app's tabs. Nothing is wrong with the extensions.
  ///
  /// In en, this message translates to:
  /// **'Your extensions have no page for Home. Find titles in Explore or with Search.'**
  String get homeNoPageBody;

  /// Settings, Stremio's page: over the add-ons the person has. How many there are follows it after a dot.
  ///
  /// In en, this message translates to:
  /// **'Your add-ons'**
  String get extAddonsTitle;

  /// Settings, Stremio's page, under extAddonsTitle: the add-ons are asked in the order of the list, and what a title is about comes from the first that knows it. The sources of all of them are listed. A person can change the order.
  ///
  /// In en, this message translates to:
  /// **'Asked in this order. A title\'s details come from the first one that has them.'**
  String get extAddonsOrder;

  /// Settings, Stremio's page, in place of the add-ons while there are none. Below it stands Stremio's own list of add-ons (extDiscoverTitle).
  ///
  /// In en, this message translates to:
  /// **'No add-ons yet. Add one by its address, or pick one below.'**
  String get extAddonsNone;

  /// The field for the address of a Stremio add-on that is to be added.
  ///
  /// In en, this message translates to:
  /// **'Add-on link'**
  String get extAddonLink;

  /// Over the field extAddonLink. "stremio://" is how such a link begins and stays as it is; "Install" is what the button on most of those websites says.
  ///
  /// In en, this message translates to:
  /// **'Paste an add-on\'s address or its stremio:// link. After setting one up on its website, copy the link behind its Install button.'**
  String get extAddonHelp;

  /// What a Stremio add-on gives, first in a line such as "Catalogs, Details, Sources": lists of titles for Home and Explore.
  ///
  /// In en, this message translates to:
  /// **'Catalogs'**
  String get extAddonCatalogs;

  /// The third line of a Stremio add-on: the last check of it went well. {when} is a time that has passed, "2 h ago".
  ///
  /// In en, this message translates to:
  /// **'Answered {when}'**
  String extAddonAnswered(String when);

  /// The third line of a Stremio add-on whose last check failed. {when} is a time that has passed, "2 h ago"; {reason} is a sentence without its full stop.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t answer {when}: {reason}'**
  String extAddonNoAnswer(String when, String reason);

  /// The third line of a Stremio add-on that answers nothing before the person has set it up on its website.
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get extAddonNeedsSetup;

  /// The third line of the add-on Cinemeta while it is switched off: its lists are gone from Home and Explore, and it goes on helping the other add-ons.
  ///
  /// In en, this message translates to:
  /// **'Off. Still gives details and search to other add-ons.'**
  String get extAddonOffHelps;

  /// A button: opens the website where a Stremio add-on is set up.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get extAddonSetUp;

  /// What a screen reader calls the button extAddonSetUp in the row of the add-on {name}.
  ///
  /// In en, this message translates to:
  /// **'Set up {name}'**
  String extAddonSetUpNamed(String name);

  /// On a TV, which has no browser: where a Stremio add-on is set up. {host} is the name of its website, as addons.example.
  ///
  /// In en, this message translates to:
  /// **'Set it up on a phone or computer at {host}, then add the link it gives you.'**
  String extAddonSetUpElsewhere(String host);

  /// A button in the detail of a Stremio add-on that works already: opens the website where it can be set up in another way.
  ///
  /// In en, this message translates to:
  /// **'Configure in browser'**
  String get extAddonConfigure;

  /// A button in the row and the detail of a Stremio add-on that was just removed.
  ///
  /// In en, this message translates to:
  /// **'Add again'**
  String get extAddonAgain;

  /// What a screen reader calls the button extAddonAgain of the add-on {name}.
  ///
  /// In en, this message translates to:
  /// **'Add {name} again'**
  String extAddonAgainNamed(String name);

  /// In the detail of a Stremio add-on: its place in the order the add-ons are asked in. 1 is asked first.
  ///
  /// In en, this message translates to:
  /// **'Priority {place} of {count}'**
  String extAddonPriority(int place, int count);

  /// A button: the Stremio add-on is asked one place earlier.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get extAddonMoveUp;

  /// A button: the Stremio add-on is asked one place later.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get extAddonMoveDown;

  /// A button in the detail of a Stremio add-on: asks this one whether it answers.
  ///
  /// In en, this message translates to:
  /// **'Check this add-on'**
  String get extAddonCheck;

  /// A switch in the detail of the add-on Cinemeta; under it stands extAddonHelpsLine.
  ///
  /// In en, this message translates to:
  /// **'Help other add-ons'**
  String get extAddonHelps;

  /// Under extAddonHelps: what the switch does.
  ///
  /// In en, this message translates to:
  /// **'Gives details and search where other add-ons have none. Without it, some titles won\'t open.'**
  String get extAddonHelpsLine;

  /// Under the question whether a Stremio add-on is to be removed (removeRepoConfirm).
  ///
  /// In en, this message translates to:
  /// **'Its catalogs and sources go. Titles you saved from it stay, and open if another add-on has them.'**
  String get extAddonRemoveBody;

  /// After extAddonRemoveBody, for the add-on Cinemeta alone.
  ///
  /// In en, this message translates to:
  /// **'It still gives details and search to other add-ons.'**
  String get extAddonRemoveHelps;

  /// A short message: the person added a Stremio add-on that was there already with another setup.
  ///
  /// In en, this message translates to:
  /// **'Updated {name}. The new setup replaced the old one.'**
  String extAddonReplaced(String name);

  /// In the facts about a Stremio add-on: before the name of the server it is on, as addons.example.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get extAddonServer;

  /// In the facts about a Stremio add-on: before a list such as "Catalogs, Details, Sources".
  ///
  /// In en, this message translates to:
  /// **'What it gives'**
  String get extAddonGives;

  /// The detail of a Stremio add-on on a TV: the last button of the panel, which opens what the add-on is in the same panel; and the heading over that.
  ///
  /// In en, this message translates to:
  /// **'About this add-on'**
  String get extAddonAbout;

  /// The search on Stremio's page: it looks through the person's add-ons and Stremio's own list. 0 while nobody knows how many there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Search for an add-on} =1{Search {count} add-on} other{Search {count} add-ons}}'**
  String extAddonSearchHint(int count);

  /// Stremio's page, when a search finds nothing.
  ///
  /// In en, this message translates to:
  /// **'No add-on matches “{query}”'**
  String extAddonNoMatch(String query);

  /// Stremio's page in Settings: what the add-on Cinemeta is, on its row and in its detail. Cinemeta is a name.
  ///
  /// In en, this message translates to:
  /// **'Stremio\'s own lists of movies and series, with their details'**
  String get extAboutCinemeta;

  /// Stremio's page in Settings: what the add-on OpenSubtitles v3 is, on its row and in its detail.
  ///
  /// In en, this message translates to:
  /// **'Subtitles in many languages'**
  String get extAboutOpenSubtitles;

  /// Settings, Stremio's page: over Stremio's own list of add-ons that anybody can add. How many there are follows it after a dot.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get extDiscoverTitle;

  /// Settings, Stremio's page, in place of extDiscoverTitle's list. {reason} is a sentence. A button to try again stands under it.
  ///
  /// In en, this message translates to:
  /// **'Discover didn\'t load: {reason}'**
  String extDiscoverFailed(String reason);

  /// Settings, Stremio's page, in place of extDiscoverTitle's list: Stremio's list was read and is empty.
  ///
  /// In en, this message translates to:
  /// **'Stremio\'s list is empty right now.'**
  String get extDiscoverEmpty;

  /// Settings, Stremio's page, in place of extDiscoverTitle's list, while the device has no connection. A button to try again stands under it.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Try again when you\'re connected.'**
  String get extDiscoverOffline;

  /// Settings, Stremio's page, in place of extDiscoverTitle's list: Stremio's server answered with something else than its list. A button to try again stands under it. "Stremio" is a name, kept in Latin letters.
  ///
  /// In en, this message translates to:
  /// **'Stremio\'s list couldn\'t be read. Try again later.'**
  String get extDiscoverUnread;

  /// The status line of Stremio's page in Settings while its add-ons are being checked, like extHubCheckingOf. done is the one being checked now, from 1, so it is never more than total.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{Checking {total} add-on…} other{Checking {done} of {total} add-ons…}}'**
  String extHubCheckingAddons(int done, int total);

  /// The status line of Stremio's page in Settings when the last check reached none of the add-ons. Each of them is on a server, so none works without a connection.
  ///
  /// In en, this message translates to:
  /// **'Offline · add-ons need a connection'**
  String get extHubOfflineAddons;

  /// The status line of Stremio's page in Settings: how many add-ons the last check got no answer from, like extHubNotCheckedMany.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t check {count} add-on} other{Couldn\'t check {count} add-ons}}'**
  String extHubNotCheckedAddons(int count);

  /// The status line of Stremio's page in Settings when there is nothing to tell. When the last check was stands beside it.
  ///
  /// In en, this message translates to:
  /// **'Add-ons update automatically'**
  String get extHubAutomaticAddons;

  /// The button beside extCheckOutdated, in a row and in an extension's detail: it opens the store's page of Android System WebView. As short as possible. WebView is Google's name and isn't translated.
  ///
  /// In en, this message translates to:
  /// **'Update WebView'**
  String get extUpdateWebView;

  /// Library, Downloads: the name of the list, in the bar over it, beside its buttons, when everything in it is finished.
  ///
  /// In en, this message translates to:
  /// **'All downloads'**
  String get libraryAllDownloads;

  /// An extension system's page in Settings: a short message after the first extension was installed. Home was empty, and shows that provider's titles now. The button beside it says "Home".
  ///
  /// In en, this message translates to:
  /// **'Home now shows {name}'**
  String extHomeShows(String name);

  /// Stremio's page in Settings: a short message under extAddAddedNamed, once an add-on was added that brings catalogs and no sources. "Explore" is the name of the app's tab, and the button beside it says it too.
  ///
  /// In en, this message translates to:
  /// **'Its catalogs are in Explore'**
  String get extAddonOnExplore;

  /// Small line over the message of a dialog that a web page inside an extension's own window raises (its alert, confirm or prompt), in the place of the site's host when the page has none. It says that a page asks, and not the app.
  ///
  /// In en, this message translates to:
  /// **'A web page'**
  String get extensionPageAsks;

  /// An extension system's page in Settings: the first line, over the repositories. It opens the list of every installed extension, whichever repository it came from. A name for that list, not a state: extAllInstalled is the state, "nothing is left to install".
  ///
  /// In en, this message translates to:
  /// **'All installed'**
  String get extListInstalled;

  /// An extension system's page in Settings: heading over the repositories that something is installed from (or switched on, with Nuvio). The others stand under extReposMore.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get extReposInUse;

  /// An extension system's page in Settings: heading over the repositories that nothing is installed from yet, under extReposInUse.
  ///
  /// In en, this message translates to:
  /// **'More repositories'**
  String get extReposMore;

  /// An extension system's page in Settings: in the empty search field over a long list of repositories: how many it looks through.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Search {count} repository} other{Search {count} repositories}}'**
  String extSearchRepositories(int count);

  /// An extension system's page in Settings, a repository's line: {count} of the {total} extensions that the repository lists are installed.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total} installed'**
  String extInstalledOfTotal(int count, int total);

  /// Nuvio's page in Settings, a repository's line: {count} of the {total} scrapers that the repository lists are switched on.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total} on'**
  String extOnOfTotal(int count, int total);

  /// In the player, over the subtitles that were found online or in their place, and under one that could not be fetched: the service does not know the key that was entered in the settings. Settings and Accounts are the names of the page and of its part.
  ///
  /// In en, this message translates to:
  /// **'{service} doesn\'t accept your key. Enter it again under {settings}, {accounts}.'**
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  );

  /// As playerSubtitleKeyRefused, for a service with a name and a password.
  ///
  /// In en, this message translates to:
  /// **'{service} doesn\'t accept your name or password. Enter them again under {settings}, {accounts}.'**
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  );

  /// An extension system's page in Settings: heading over the collections, below the repositories. A collection is an address that lists repositories: the app follows it and adds what it lists. How many there are follows it after a dot, as in "Followed lists · 1".
  ///
  /// In en, this message translates to:
  /// **'Followed lists'**
  String get extReposFollowed;

  /// The source came too slowly, so the player went on in one with a smaller picture by itself. Shown as a brief notice over the video, like playerQualityLowered. quality is the one that plays now, better the one before.
  ///
  /// In en, this message translates to:
  /// **'Now in {quality}. The connection is too slow for {better}.'**
  String playerQualityLoweredSlow(String quality, String better);

  /// The source came too slowly, so the player went on in another one with the same quality by itself. Shown as a brief notice over the video. source and before are the names of the two sources.
  ///
  /// In en, this message translates to:
  /// **'Now from {source}. {before} came too slowly.'**
  String playerSourceChangedSlow(String source, String before);

  /// The video keeps stopping to load, and the viewer picked its source, so the player changes nothing by itself. Shown as a brief notice over the video, like playerTooHeavyLighter: options is the name of the player's options, tab the one of the tab in them with the other sources or qualities, both by the names they have on the screen.
  ///
  /// In en, this message translates to:
  /// **'This source comes too slowly. Others: {options} › {tab}'**
  String playerTooSlowOffer(String options, String tab);

  /// A row in a title page's menu on a phone: plays this title on a TV or a computer that the phone steers. {name} is that device, as its owner calls it: "Living room TV".
  ///
  /// In en, this message translates to:
  /// **'Play on {name}'**
  String playOnDevice(String name);

  /// A short message after "Play on …": the TV or computer has the title, and looks for it there.
  ///
  /// In en, this message translates to:
  /// **'Sent to {name}'**
  String playOnSent(String name);

  /// A short message after "Play on …": the TV or computer is off, or on another network.
  ///
  /// In en, this message translates to:
  /// **'{name} doesn\'t answer. Open SkyStream there; both have to be on the same Wi-Fi.'**
  String playOnNotReached(String name);

  /// A short message after "Play on …": the TV or computer answers, but can't open the title.
  ///
  /// In en, this message translates to:
  /// **'{name} couldn\'t open this title.'**
  String playOnRefused(String name);

  /// A section of Settings and the title of its page: the phone steers SkyStream on a TV or a computer.
  ///
  /// In en, this message translates to:
  /// **'Phone remote'**
  String get phoneRemote;

  /// The line under "Phone remote" in Settings on a TV and a computer.
  ///
  /// In en, this message translates to:
  /// **'Use a phone to control SkyStream here'**
  String get phoneRemoteLineHere;

  /// The line under "Phone remote" in Settings on a phone and a tablet.
  ///
  /// In en, this message translates to:
  /// **'Control SkyStream on your TV or computer'**
  String get phoneRemoteLinePhone;

  /// A switch on a TV or a computer: phones that are connected to it can steer SkyStream.
  ///
  /// In en, this message translates to:
  /// **'Let phones control SkyStream'**
  String get remoteAllow;

  /// The line under the switch "Let phones control SkyStream".
  ///
  /// In en, this message translates to:
  /// **'Over your home network, without the internet'**
  String get remoteAllowLine;

  /// First of three steps on a TV or a computer that connect a phone as the remote.
  ///
  /// In en, this message translates to:
  /// **'Connect the phone to the same home network.'**
  String get remoteStepNetwork;

  /// Second of three steps. {settings} is "Settings" and {page} "Phone remote", as the phone shows them.
  ///
  /// In en, this message translates to:
  /// **'On the phone, open SkyStream, then {settings}, {page}.'**
  String remoteStepOpen(String settings, String page);

  /// Third of three steps; six digits stand under it. {name} is this TV or computer, as its owner calls it.
  ///
  /// In en, this message translates to:
  /// **'Choose {name} there and type this code:'**
  String remoteStepChoose(String name);

  /// Under a QR code on a TV or a computer, beside the steps with the six digits. Not every camera app opens it.
  ///
  /// In en, this message translates to:
  /// **'Or scan this with the phone\'s camera.'**
  String get remoteScan;

  /// What a screen reader says for the QR code on "Phone remote".
  ///
  /// In en, this message translates to:
  /// **'QR code that connects a phone'**
  String get remoteQrCode;

  /// Under the code on a TV or a computer, for a phone whose list stays empty. {address} is like 192.168.1.20:40123.
  ///
  /// In en, this message translates to:
  /// **'The phone doesn\'t find it? Type this address there: {address}'**
  String remoteAddressHere(String address);

  /// In place of the six digits on a TV or a computer; the button "Get a new code" stands under it.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong codes came in.'**
  String get remoteCodeSpent;

  /// Heading over the phones that are connected to this TV or computer as remotes.
  ///
  /// In en, this message translates to:
  /// **'Phones'**
  String get remotePhones;

  /// A phone in the list of remotes that has not said its name.
  ///
  /// In en, this message translates to:
  /// **'A phone'**
  String get remotePhoneUnnamed;

  /// Asks before a phone is removed from the remotes of a TV or a computer.
  ///
  /// In en, this message translates to:
  /// **'It can\'t control SkyStream here until you connect it again.'**
  String get remoteForgetPhone;

  /// Asks before a TV or a computer is removed from the ones this phone steers.
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t control it until you connect them again.'**
  String get remoteForgetDevice;

  /// A note on a TV or a computer that could not announce itself on the network. The address stands under it.
  ///
  /// In en, this message translates to:
  /// **'Phones can\'t find this device by themselves. Type its address on the phone.'**
  String get remoteNotSeen;

  /// On an iPhone, an iPad or a Mac whose owner refused the permission. "Local Network" is what the system calls it.
  ///
  /// In en, this message translates to:
  /// **'SkyStream isn\'t allowed to find devices on your network. Allow it in this device\'s settings, under Local Network.'**
  String get remoteNotAllowed;

  /// A note on a TV or a computer, with "Retry": the system gave no port.
  ///
  /// In en, this message translates to:
  /// **'The remote couldn\'t be switched on.'**
  String get remoteNotOpened;

  /// A note on a TV or a computer where the remote is on and no phone could reach it.
  ///
  /// In en, this message translates to:
  /// **'This device isn\'t on a home network.'**
  String get remoteNoNetwork;

  /// On Windows, while the remote is on and no phone has come yet; a button opens the system's settings.
  ///
  /// In en, this message translates to:
  /// **'No phone gets through? Set this network to private in Windows. If that isn\'t enough, an administrator has to allow SkyStream in the firewall.'**
  String get remoteWindows;

  /// Heading on a phone over the TVs and computers that it is connected to as a remote.
  ///
  /// In en, this message translates to:
  /// **'Your devices'**
  String get remoteYourDevices;

  /// Heading on a phone over the TVs and computers it has found and is not connected to yet.
  ///
  /// In en, this message translates to:
  /// **'On this network'**
  String get remoteNearby;

  /// On a phone, while nothing has been found yet.
  ///
  /// In en, this message translates to:
  /// **'Looking for TVs and computers…'**
  String get remoteLooking;

  /// On a phone, how a TV or a computer gets into the list. {settings} is "Settings" and {page} "Phone remote", as the other device shows them.
  ///
  /// In en, this message translates to:
  /// **'On the TV or computer, open SkyStream, then {settings}, {page}, and switch it on. Both have to be on the same Wi-Fi. Networks that keep devices apart, as in hotels, don\'t work.'**
  String remoteHowTo(String settings, String page);

  /// A row on a phone that opens a form for a TV or a computer that is not in the list, and the title of that form.
  ///
  /// In en, this message translates to:
  /// **'Type an address'**
  String get remoteTypeAddress;

  /// The line under "Type an address", and the help in its form.
  ///
  /// In en, this message translates to:
  /// **'It stands on the TV or computer, under the code'**
  String get remoteTypeAddressLine;

  /// The label of the field for the address of a TV or a computer, like 192.168.1.20:40123.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get remoteAddress;

  /// Under the address field: what was typed can't be the address of a TV or a computer at home.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t an address on a home network'**
  String get remoteAddressWrong;

  /// Under the address field.
  ///
  /// In en, this message translates to:
  /// **'SkyStream doesn\'t answer at this address'**
  String get remoteNobodyThere;

  /// In the form that connects this phone to a TV or a computer.
  ///
  /// In en, this message translates to:
  /// **'Type the six digits that {name} shows.'**
  String remoteCodeHelp(String name);

  /// The button that connects this phone to a TV or a computer as its remote.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get remoteConnect;

  /// Asked on a phone that scanned the QR code of a TV or a computer.
  ///
  /// In en, this message translates to:
  /// **'Connect this phone to {name}?'**
  String remoteInvite(String name);

  /// Under "Connect this phone to …?".
  ///
  /// In en, this message translates to:
  /// **'It can then control SkyStream there.'**
  String get remoteInviteBody;

  /// Under "Connect this phone to …?", in place of "It can then control SkyStream there.": a link names a TV or a computer that this phone is connected to already. Anybody can make such a link.
  ///
  /// In en, this message translates to:
  /// **'{name} is already connected. Connect it again only if you just scanned the code on its screen.'**
  String remoteInviteKnown(String name);

  /// On a phone: the six digits were not the ones that the TV or computer shows.
  ///
  /// In en, this message translates to:
  /// **'That code is wrong. Look at the screen and type it again.'**
  String get remoteWrongCode;

  /// On a phone: the page with the code is not open on the TV or computer.
  ///
  /// In en, this message translates to:
  /// **'{name} shows no code now. Open {settings}, {page} there.'**
  String remoteShowsNone(String name, String settings, String page);

  /// On a phone: another one is being connected to the TV or computer right now.
  ///
  /// In en, this message translates to:
  /// **'{name} is busy with another phone. Try again in a moment.'**
  String remoteBusy(String name);

  /// On a phone: it was removed from the remotes of the TV or computer.
  ///
  /// In en, this message translates to:
  /// **'{name} doesn\'t know this phone any more. Connect it again.'**
  String remoteForgotten(String name);

  /// On a phone: the two apps are too far apart to understand each other.
  ///
  /// In en, this message translates to:
  /// **'Update SkyStream on this phone and on {name}.'**
  String remoteVersions(String name);

  /// On the phone's remote, until the TV or computer answers.
  ///
  /// In en, this message translates to:
  /// **'Connecting to {name}…'**
  String remoteConnecting(String name);

  /// On the phone's remote, under the name of the film that plays on the TV or computer.
  ///
  /// In en, this message translates to:
  /// **'Playing on {name}'**
  String remotePlayingOn(String name);

  /// A short message on a TV or a computer: a phone has sent this title with "Play on …", and it is looked for in the extensions here.
  ///
  /// In en, this message translates to:
  /// **'Looking for {title}…'**
  String remoteTitleLooking(String title);

  /// A short message on a TV or a computer, in place of "Looking for …".
  ///
  /// In en, this message translates to:
  /// **'None of your extensions has {title}.'**
  String remoteTitleMissing(String title);

  /// On the phone's remote while something plays: goes from the film's controls to the arrows and OK.
  ///
  /// In en, this message translates to:
  /// **'Buttons'**
  String get remoteButtons;

  /// On the phone's remote: types into the text field that is open on the TV or computer.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get remoteKeyboard;

  /// The label of the phone's text field; what is typed goes to the TV or computer at once.
  ///
  /// In en, this message translates to:
  /// **'Type on {name}'**
  String remoteTypeOn(String name);

  /// Under the phone's text field, for a field on the TV that holds a password, a key or an address.
  ///
  /// In en, this message translates to:
  /// **'What stands there already isn\'t shown here.'**
  String get remoteTypeHidden;

  /// What a screen reader says for an arrow on the phone's remote.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get remoteUp;

  /// What a screen reader says for an arrow on the phone's remote.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get remoteDown;

  /// Settings: the name of a section and of its page: who uses the app on this device, each with a history and bookmarks of their own.
  ///
  /// In en, this message translates to:
  /// **'Profiles'**
  String get profiles;

  /// Settings, the list of its sections: the line under Profiles.
  ///
  /// In en, this message translates to:
  /// **'Everyone with their own history and bookmarks'**
  String get profilesLine;

  /// Settings, Profiles: the text under the pictures of the profiles.
  ///
  /// In en, this message translates to:
  /// **'Every profile has its own history, bookmarks and tracker accounts.'**
  String get profilesNote;

  /// Settings, Profiles: stands behind the text under the pictures, once there are two profiles. Home is the first page of the app; its picture shows whose profile is open.
  ///
  /// In en, this message translates to:
  /// **'To switch, press the picture at the top of Home.'**
  String get profilesSwitch;

  /// Home: what the picture of the open profile does when it is pressed. A tooltip, and read out after the profile's name.
  ///
  /// In en, this message translates to:
  /// **'Switch profile'**
  String get profileSwitch;

  /// The question at the start of the app on a TV, over the pictures of the profiles.
  ///
  /// In en, this message translates to:
  /// **'Who\'s watching?'**
  String get profileWho;

  /// The last of the pictures of the profiles, with a plus on it, and the title of the page it opens.
  ///
  /// In en, this message translates to:
  /// **'Add profile'**
  String get profileAdd;

  /// A button under the pictures of the profiles, and the title while a press on one changes it.
  ///
  /// In en, this message translates to:
  /// **'Edit profiles'**
  String get profilesEdit;

  /// The title of the page that changes a profile: its picture, its name and its PIN.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get profileEdit;

  /// What the first profile is called until somebody gives it a name.
  ///
  /// In en, this message translates to:
  /// **'Profile 1'**
  String get profileFirst;

  /// What a screen reader says of a profile that is opened with a PIN.
  ///
  /// In en, this message translates to:
  /// **'{name}, asks for a PIN'**
  String profileLocked(String name);

  /// The label of the field for the name of a profile.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get profileName;

  /// Under the field for the name of a profile, when Save was pressed and it is empty.
  ///
  /// In en, this message translates to:
  /// **'Type a name'**
  String get profileNameNeeded;

  /// Under the field for the name of a profile, when it is too long. The count is 30.
  ///
  /// In en, this message translates to:
  /// **'At most {count} characters'**
  String profileNameLong(int count);

  /// Under the field for the name of a new profile, when there are as many as a device can have. The count is 8.
  ///
  /// In en, this message translates to:
  /// **'There is room for {count} profiles on this device'**
  String profilesFull(int count);

  /// The title of the switch that locks a profile with four digits.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get profilePin;

  /// The line under PIN.
  ///
  /// In en, this message translates to:
  /// **'Asked when this profile opens'**
  String get profilePinAsked;

  /// A row under PIN, once a profile has one.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get profilePinChange;

  /// The title of the page that asks for the PIN of a profile.
  ///
  /// In en, this message translates to:
  /// **'PIN for {name}'**
  String profilePinOf(String name);

  /// The title of the page where somebody types a new PIN, the first time.
  ///
  /// In en, this message translates to:
  /// **'Choose a PIN'**
  String get profilePinChoose;

  /// The title of the page where somebody types a new PIN, the second time.
  ///
  /// In en, this message translates to:
  /// **'Type it once more'**
  String get profilePinAgain;

  /// Under the dots, when the new PIN was typed differently the second time.
  ///
  /// In en, this message translates to:
  /// **'The two PINs are not the same. Choose again.'**
  String get profilePinDiffers;

  /// Under the dots, while somebody chooses a new PIN.
  ///
  /// In en, this message translates to:
  /// **'Four digits'**
  String get profilePinNote;

  /// Under the dots, after a wrong PIN: how many more may be wrong before there is a wait.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Wrong PIN. {count} try left} other{Wrong PIN. {count} tries left}}'**
  String profilePinWrong(int count);

  /// Under the dots, while nobody may try. The time is in minutes and seconds, as 0:28, and counts down.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong PINs. Try again in {time}'**
  String profilePinWait(String time);

  /// What a screen reader says of the dots of a PIN: how many digits are typed.
  ///
  /// In en, this message translates to:
  /// **'{count} of {all} digits'**
  String profilePinDigits(int count, int all);

  /// What a screen reader says of the key that takes back the last digit of a PIN.
  ///
  /// In en, this message translates to:
  /// **'Delete the last digit'**
  String get profilePinDelete;

  /// A button under the dots where a PIN is asked for.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN?'**
  String get profilePinForgot;

  /// A question, after Forgot PIN.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from this device?'**
  String profileForgetTitle(String name);

  /// A question, after Forgot PIN, for the first profile, which can be cleared but not removed.
  ///
  /// In en, this message translates to:
  /// **'Clear {name} on this device?'**
  String profileEmptyTitle(String name);

  /// The text under the question after Forgot PIN.
  ///
  /// In en, this message translates to:
  /// **'A forgotten PIN can\'t be shown or skipped. This deletes the profile\'s history, bookmarks, watched marks and tracker sign-ins on this device.'**
  String get profileForgetBody;

  /// The button that removes a profile whose PIN is forgotten from this device.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get profileForget;

  /// The button that clears the first profile, whose PIN is forgotten.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get profileEmpty;

  /// A button on the page that changes a profile.
  ///
  /// In en, this message translates to:
  /// **'Delete profile'**
  String get profileDelete;

  /// A question, after Delete profile.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String profileDeleteTitle(String name);

  /// A further paragraph of the question before Reset Data, where there is more than one profile. The one that is open is emptied and stays.
  ///
  /// In en, this message translates to:
  /// **'The other profiles on this device are deleted, with everything in them.'**
  String get profilesResetOthers;

  /// The text under the question after Delete profile.
  ///
  /// In en, this message translates to:
  /// **'This deletes the profile\'s history, bookmarks, watched marks and tracker sign-ins, also on your other devices if they are synced.'**
  String get profileDeleteBody;

  /// The heading over what every profile has of its own.
  ///
  /// In en, this message translates to:
  /// **'Kept apart'**
  String get profileKeptApart;

  /// Under Kept apart.
  ///
  /// In en, this message translates to:
  /// **'History, bookmarks, watched marks'**
  String get profileOwnHistory;

  /// The line under History, bookmarks, watched marks.
  ///
  /// In en, this message translates to:
  /// **'Every profile has its own'**
  String get profileOwnHistoryNote;

  /// Under Kept apart, over the names of the trackers.
  ///
  /// In en, this message translates to:
  /// **'Tracker accounts'**
  String get profileOwnTrackers;

  /// Under what every profile has of its own.
  ///
  /// In en, this message translates to:
  /// **'Extensions, downloads and app settings are shared by everyone on this device.'**
  String get profileShared;

  /// Under what every profile has of its own: what a PIN is good for, and what not.
  ///
  /// In en, this message translates to:
  /// **'A PIN keeps others out of a profile. It doesn\'t encrypt anything.'**
  String get profilePinIsALock;

  /// What a screen reader calls a picture that a profile can have: a smiling face.
  ///
  /// In en, this message translates to:
  /// **'Smiling'**
  String get profileFaceSmile;

  /// What a screen reader calls a picture that a profile can have: a laughing face.
  ///
  /// In en, this message translates to:
  /// **'Laughing'**
  String get profileFaceLaugh;

  /// What a screen reader calls a picture that a profile can have: a face with sunglasses.
  ///
  /// In en, this message translates to:
  /// **'Sunglasses'**
  String get profileFaceShades;

  /// What a screen reader calls a picture that a profile can have: a surprised face.
  ///
  /// In en, this message translates to:
  /// **'Surprised'**
  String get profileFaceSurprise;

  /// What a screen reader calls a picture that a profile can have: a smiling face with its eyes squeezed shut.
  ///
  /// In en, this message translates to:
  /// **'Eyes squeezed shut'**
  String get profileFaceSquint;

  /// What a screen reader calls a picture that a profile can have: a winking face.
  ///
  /// In en, this message translates to:
  /// **'Winking'**
  String get profileFaceWink;

  /// What a screen reader calls a picture that a profile can have: a sleeping face.
  ///
  /// In en, this message translates to:
  /// **'Sleeping'**
  String get profileFaceSleep;

  /// What a screen reader calls a picture that a profile can have: a face with its tongue out.
  ///
  /// In en, this message translates to:
  /// **'Tongue out'**
  String get profileFaceTongue;

  /// Settings: the name of a section and of its page: a backup in a file, and the sync between devices.
  ///
  /// In en, this message translates to:
  /// **'Backup & sync'**
  String get backupAndSync;

  /// Settings, the list of its sections: the line under Backup & sync.
  ///
  /// In en, this message translates to:
  /// **'Save your data to a file, or bring it back'**
  String get backupAndSyncLine;

  /// Settings, the list of its sections: in the place of backupAndSyncLine where the app can also keep a person's devices the same. As short as that one.
  ///
  /// In en, this message translates to:
  /// **'Your data on all your devices, or in a file'**
  String get backupAndSyncLineBoth;

  /// Settings, Backup & sync: the name of the group with the backup file.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backup;

  /// Settings, Backup & sync: writes a file with everything the app knows of a person, and the title of the form for it.
  ///
  /// In en, this message translates to:
  /// **'Save a backup'**
  String get backupSave;

  /// The line under Save a backup.
  ///
  /// In en, this message translates to:
  /// **'History, bookmarks, extensions and settings in one file'**
  String get backupSaveLine;

  /// Settings, Backup & sync: reads a backup, and the title of the window where the file is chosen.
  ///
  /// In en, this message translates to:
  /// **'Restore from a file'**
  String get backupRestoreFrom;

  /// The line under Restore from a file.
  ///
  /// In en, this message translates to:
  /// **'You see what is in it first'**
  String get backupRestoreFromLine;

  /// Settings, Backup & sync: puts back what was there before the last backup was restored. Only there after a restore.
  ///
  /// In en, this message translates to:
  /// **'Undo the last restore'**
  String get backupUndo;

  /// The line under Undo the last restore.
  ///
  /// In en, this message translates to:
  /// **'Possible until SkyStream is closed'**
  String get backupUndoLine;

  /// The form that saves a backup: a switch.
  ///
  /// In en, this message translates to:
  /// **'Protect with a password'**
  String get backupProtect;

  /// The form that saves a backup, while the switch Protect with a password is off.
  ///
  /// In en, this message translates to:
  /// **'Anyone who has the file can read it. So your sign-ins, API keys, add-on addresses and what extensions have stored stay out of it.'**
  String get backupOpenNote;

  /// The form that saves a backup, while the switch Protect with a password is on. We are the people who make SkyStream.
  ///
  /// In en, this message translates to:
  /// **'Everything goes into the file, your sign-ins too. Without the password nobody can open it. There is no way to reset it.'**
  String get backupSealedNote;

  /// The form that saves a backup: the label of the second field, where the same password is typed again.
  ///
  /// In en, this message translates to:
  /// **'Password, once more'**
  String get backupPasswordAgain;

  /// Under the field for a new password. The count is 8.
  ///
  /// In en, this message translates to:
  /// **'At least {count} characters'**
  String backupPasswordShort(int count);

  /// Under the second field for a new password.
  ///
  /// In en, this message translates to:
  /// **'The two passwords are not the same'**
  String get backupPasswordDiffers;

  /// Under the profiles that can go into a backup or come out of one, when none is ticked.
  ///
  /// In en, this message translates to:
  /// **'Tick a profile'**
  String get backupNobody;

  /// After a backup with a password was saved, and on the page that restores such a one.
  ///
  /// In en, this message translates to:
  /// **'A sign-in or a key couldn\'t be read and is missing in the file.'**
  String get backupSaveShort;

  /// A message, on a phone or a tablet, whose own window has asked where to and under which name.
  ///
  /// In en, this message translates to:
  /// **'Backup saved'**
  String get backupSaved;

  /// A message.
  ///
  /// In en, this message translates to:
  /// **'The backup couldn\'t be saved'**
  String get backupSaveFailed;

  /// Restore from a file, on a TV: there is no backup in the app's folder. The folder is a path, as Download/Skystream.
  ///
  /// In en, this message translates to:
  /// **'No backup in {folder} that SkyStream can see'**
  String backupNoneFound(String folder);

  /// Restore from a file, on a TV, under the backups that were found: opens the system's own window.
  ///
  /// In en, this message translates to:
  /// **'Choose another file'**
  String get backupOtherFile;

  /// A message, after a press on Choose another file on a TV.
  ///
  /// In en, this message translates to:
  /// **'This device has no window to choose a file in.'**
  String get backupNoWindow;

  /// What is wrong with the file that was chosen.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a SkyStream backup.'**
  String get backupNotOne;

  /// What is wrong with the file that was chosen.
  ///
  /// In en, this message translates to:
  /// **'This backup is from a newer SkyStream. Update the app first.'**
  String get backupNewer;

  /// What is wrong with the file that was chosen.
  ///
  /// In en, this message translates to:
  /// **'This backup is damaged or not complete.'**
  String get backupDamaged;

  /// What is wrong with the file that was chosen, or with the one that was to be saved.
  ///
  /// In en, this message translates to:
  /// **'This is too large for a backup.'**
  String get backupTooLarge;

  /// The form that asks for a backup's password.
  ///
  /// In en, this message translates to:
  /// **'This backup is protected. Type the password it was saved with.'**
  String get backupOpenHelp;

  /// The title of the form that asks for a backup's password.
  ///
  /// In en, this message translates to:
  /// **'Open backup'**
  String get backupOpen;

  /// Under the field for a backup's password.
  ///
  /// In en, this message translates to:
  /// **'That\'s not its password'**
  String get backupWrongPassword;

  /// The title of the page where somebody ticks what comes back from a backup, and its button.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get backupRestore;

  /// Over what a backup holds. The system is a name, as macOS or Android TV.
  ///
  /// In en, this message translates to:
  /// **'SkyStream backup from {system}, {date}'**
  String backupFrom(String system, String date);

  /// Over what a backup holds, when nothing is known of the device it is from.
  ///
  /// In en, this message translates to:
  /// **'SkyStream backup, {date}'**
  String backupFromDate(String date);

  /// Under what a backup holds: it can bring extensions and settings.
  ///
  /// In en, this message translates to:
  /// **'Restore only a backup that you made or that you trust.'**
  String get backupTrust;

  /// A part of a backup that can be ticked.
  ///
  /// In en, this message translates to:
  /// **'History and watched marks'**
  String get backupHistory;

  /// How many films and series a part of a backup holds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} title} other{{count} titles}}'**
  String backupTitles(int count);

  /// How many episodes with a place or a mark a part of a backup holds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} episode} other{{count} episodes}}'**
  String backupEpisodes(int count);

  /// How many repositories a backup holds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} repository} other{{count} repositories}}'**
  String backupRepositories(int count);

  /// The line under Settings, a part of a backup.
  ///
  /// In en, this message translates to:
  /// **'Player, subtitles, network and more'**
  String get backupSettingsHold;

  /// The line under Accounts, a part of a backup.
  ///
  /// In en, this message translates to:
  /// **'Sign-ins, passwords and API keys'**
  String get backupAccountsHold;

  /// The line under Accounts, when the backup has no password.
  ///
  /// In en, this message translates to:
  /// **'Only in a backup with a password'**
  String get backupAccountsNone;

  /// The line under a part that a backup doesn't have.
  ///
  /// In en, this message translates to:
  /// **'None in this backup'**
  String get backupNone;

  /// The page that restores a backup: over the choice between Keep and add and Replace.
  ///
  /// In en, this message translates to:
  /// **'What is on this device now'**
  String get backupHere;

  /// The page that restores a backup: what is here stays.
  ///
  /// In en, this message translates to:
  /// **'Keep and add'**
  String get backupKeep;

  /// Under Keep and add, while it is chosen.
  ///
  /// In en, this message translates to:
  /// **'Everything here stays. Where something is in both, the newer one counts.'**
  String get backupKeepNote;

  /// The page that restores a backup: what is here goes. Also the button that says yes to it.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get backupReplace;

  /// On the page that restores a backup, in the place of the choice between adding and replacing
  ///
  /// In en, this message translates to:
  /// **'Part of this file is missing or can\'t be read. So it can only be added to what is here, and nothing is replaced.'**
  String get backupNotWhole;

  /// Under Replace, while it is chosen, and in the question after it.
  ///
  /// In en, this message translates to:
  /// **'What you tick becomes as it is in the backup. What the backup doesn\'t have is deleted here.'**
  String get backupReplaceNote;

  /// A question before a backup replaces what is on the device.
  ///
  /// In en, this message translates to:
  /// **'Replace what is here?'**
  String get backupReplaceTitle;

  /// In the question before a backup replaces what is on the device, and after a restore.
  ///
  /// In en, this message translates to:
  /// **'You can undo this until SkyStream is closed.'**
  String get backupCanUndo;

  /// The title of what is said after a restore.
  ///
  /// In en, this message translates to:
  /// **'Backup restored'**
  String get backupRestored;

  /// After a restore. An entry is a title in the history, a bookmark, a setting and so on.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} entry added} other{{count} entries added}}'**
  String backupAdded(int count);

  /// After a restore: how many entries are different now.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} changed} other{{count} changed}}'**
  String backupChanged(int count);

  /// After a restore: how many entries are gone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} deleted} other{{count} deleted}}'**
  String backupRemoved(int count);

  /// After a restore that changed nothing.
  ///
  /// In en, this message translates to:
  /// **'Everything was here already.'**
  String get backupNothingNew;

  /// After a restore: entries of a newer app, or damaged ones.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} entry couldn\'t be read.} other{{count} entries couldn\'t be read.}}'**
  String backupUnread(int count);

  /// After a restore. The names are a list with commas.
  ///
  /// In en, this message translates to:
  /// **'Add these repositories and add-ons again yourself, their addresses are not in the file: {names}'**
  String backupAddonsByHand(String names);

  /// After a restore that brought sign-ins. The app starts anew once this is closed.
  ///
  /// In en, this message translates to:
  /// **'SkyStream now starts anew, so that the sign-ins count.'**
  String get backupStartsAnew;

  /// On the page that restores a backup, when it broke off.
  ///
  /// In en, this message translates to:
  /// **'Not everything came back. Try again, or undo it under Backup & sync.'**
  String get backupRestoreFailed;

  /// A question.
  ///
  /// In en, this message translates to:
  /// **'Undo the last restore?'**
  String get backupUndoTitle;

  /// The text of the question Undo the last restore?
  ///
  /// In en, this message translates to:
  /// **'What the backup brought or changed goes back to how it was before. What you have changed since then stays. Extensions that were installed stay too.'**
  String get backupUndoBody;

  /// More text of the question Undo the last restore?, when it can't bring the sign-ins back.
  ///
  /// In en, this message translates to:
  /// **'Your sign-ins stay as they are now, because not all of them could be read before the restore.'**
  String get backupUndoKeepsAccounts;

  /// A message after Undo the last restore.
  ///
  /// In en, this message translates to:
  /// **'Restore undone'**
  String get backupUndone;

  /// The head of the row of cards in Library, Bookmarks: the lists of titles that the person made themselves.
  ///
  /// In en, this message translates to:
  /// **'Collections'**
  String get collections;

  /// The head over the grid of every bookmark, under the row of collections.
  ///
  /// In en, this message translates to:
  /// **'All bookmarks'**
  String get collectionsAllBookmarks;

  /// A button, a card and the title of a small form: makes a list of titles of the person's own.
  ///
  /// In en, this message translates to:
  /// **'New collection'**
  String get collectionNew;

  /// In the menu of a title: opens a sheet with the person's collections, to tick those the title is to be in. Also the title of that sheet.
  ///
  /// In en, this message translates to:
  /// **'Add to a collection'**
  String get collectionAdd;

  /// Under a collection's name: how many films and series are in it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No titles yet} =1{{count} title} other{{count} titles}}'**
  String collectionTitles(int count);

  /// The label of the field for a collection's name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get collectionName;

  /// Under the field for a collection's name, when it is empty or too long.
  ///
  /// In en, this message translates to:
  /// **'Give it a name of up to {count} characters.'**
  String collectionNameFault(int count);

  /// In the menu of a collection, and the title of the small form it opens.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get collectionRename;

  /// In the menu of a collection: the titles in it can be moved then. Also the head of the page meanwhile.
  ///
  /// In en, this message translates to:
  /// **'Change order'**
  String get collectionChangeOrder;

  /// On a TV, over the titles of a collection while their order is being changed. OK is the button on the remote.
  ///
  /// In en, this message translates to:
  /// **'Press OK to pick a title up, move it with the arrows, then press OK again.'**
  String get collectionOrderByRemote;

  /// On a TV, in a text field that is empty, while the remote is on it: OK is the button on the remote, and only then does the keyboard open. It goes as soon as there is text. One line, so at most about 36 letters.
  ///
  /// In en, this message translates to:
  /// **'Press OK to type'**
  String get fieldPressOk;

  /// On a phone, a tablet or a computer, over the titles of a collection while their order is being changed.
  ///
  /// In en, this message translates to:
  /// **'Drag the titles into the order you like.'**
  String get collectionOrderByHand;

  /// Under a title while the order of a collection is being changed: its place among all of them, as in "3 of 12".
  ///
  /// In en, this message translates to:
  /// **'{number} of {count}'**
  String collectionPlace(int number, int count);

  /// Asks before a collection is deleted. The name is the person's own.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String collectionDeleteAsk(String name);

  /// Under the question whether a collection is to be deleted.
  ///
  /// In en, this message translates to:
  /// **'The titles in it stay in your bookmarks.'**
  String get collectionDeleteKeeps;

  /// In the menu of a title on a collection's page: takes it out of this collection. It stays bookmarked.
  ///
  /// In en, this message translates to:
  /// **'Remove from this collection'**
  String get collectionTakeOut;

  /// A message: the title is in this collection now. The name is the person's own.
  ///
  /// In en, this message translates to:
  /// **'Added to {name}'**
  String collectionAdded(String name);

  /// A message: the title is not in this collection any more. The name is the person's own.
  ///
  /// In en, this message translates to:
  /// **'Removed from {name}'**
  String collectionTakenOut(String name);

  /// On the page of a collection with nothing in it. The words in quotes are those of collectionAdd.
  ///
  /// In en, this message translates to:
  /// **'To add a title, choose “Add to a collection” in its menu.'**
  String get collectionEmpty;

  /// The switch that keeps a person's devices the same, on the page Backup & sync in Settings. Also named in syncAlreadyLine. A noun, as short as the word people know from other apps.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get sync;

  /// Settings, Backup & sync: the line under the switch Sync: what is kept the same on all devices, and that nobody but the person can read it.
  ///
  /// In en, this message translates to:
  /// **'History, bookmarks, watched marks, extensions and settings. Encrypted before it leaves this device.'**
  String get syncLine;

  /// Settings, Backup & sync: in the place of syncLine while the last try didn't work. The person has to do nothing.
  ///
  /// In en, this message translates to:
  /// **'The server can\'t be reached right now. The app tries again by itself.'**
  String get syncLater;

  /// Settings, Backup & sync: in the place of syncLine after this device was connected, until the first data of the others has come.
  ///
  /// In en, this message translates to:
  /// **'Connected. Open SkyStream on your other device too, so that what it has can come here.'**
  String get syncWaiting;

  /// Settings, Backup & sync: in the place of syncLine once the shared data is gone from the server.
  ///
  /// In en, this message translates to:
  /// **'Sync has ended: on another device, or because this one wasn\'t used for a long time. What is here stays. To go on, turn it on again or enter a code.'**
  String get syncGone;

  /// Settings, Backup & sync: in the place of syncLine. This device's app is too old to understand what the others send.
  ///
  /// In en, this message translates to:
  /// **'Another device has a newer SkyStream. Update it on this one to go on syncing.'**
  String get syncTooOld;

  /// Settings, Backup & sync: the line under the switch while the device itself keeps the sync from going on.
  ///
  /// In en, this message translates to:
  /// **'Sync can\'t go on: this device\'s password store is locked, or its storage is full. The app tries again by itself.'**
  String get syncStuck;

  /// A message where somebody wants to add a device or enter a code in a launch that leaves the extensions out, after two failed starts.
  ///
  /// In en, this message translates to:
  /// **'Sync rests, because SkyStream didn\'t start properly before. Close the app and open it again, then try once more.'**
  String get syncHeld;

  /// A short message, and in the form where a code is typed. The key opens the shared data and is kept in the device's own safe store.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t keep the key for Sync. Its password store may be locked: unlock it, or restart the device, then try again.'**
  String get syncNotKept;

  /// At the head of Settings, Backup & sync: always on a Mac, and on an iPhone or iPad whose keychain has refused the key. Sync is the name of the switch below it (the text sync). It says of the sync's key what accountUnprotected says of the sign-ins: use the same words for the protected storage and the settings file.
  ///
  /// In en, this message translates to:
  /// **'This device\'s protected storage doesn\'t take SkyStream\'s key for Sync, so it is kept in the app\'s own settings file. Whoever reads that file, as other programs on a Mac can, can see and change what your devices share.'**
  String get syncKeyUnprotected;

  /// Settings, Backup & sync: heading over the devices that are kept the same. syncSynced stands at its end.
  ///
  /// In en, this message translates to:
  /// **'Your devices'**
  String get syncYourDevices;

  /// Settings, Backup & sync: at the end of the heading syncYourDevices. {when} is one of extAgoNow, extAgoMinutes, extAgoHours and extAgoDays: "Synced just now".
  ///
  /// In en, this message translates to:
  /// **'Synced {when}'**
  String syncSynced(String when);

  /// Settings, Backup & sync: at the end of the row of the device that the person is holding.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get syncThisDevice;

  /// Settings, Backup & sync: the name of another device that has told none.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get syncPhone;

  /// As syncPhone.
  ///
  /// In en, this message translates to:
  /// **'Tablet'**
  String get syncTablet;

  /// As syncPhone.
  ///
  /// In en, this message translates to:
  /// **'TV'**
  String get syncTv;

  /// As syncPhone.
  ///
  /// In en, this message translates to:
  /// **'Computer'**
  String get syncComputer;

  /// Settings, Backup & sync: a row, and the title of what it opens: a picture and a code for the other device.
  ///
  /// In en, this message translates to:
  /// **'Add a device'**
  String get syncAdd;

  /// Settings, Backup & sync: the line under syncAdd.
  ///
  /// In en, this message translates to:
  /// **'Show a code to scan or type'**
  String get syncAddLine;

  /// For a screen reader: the QR code in syncAdd. The same code stands beside it in letters.
  ///
  /// In en, this message translates to:
  /// **'QR code with the code beside it'**
  String get syncPicture;

  /// Add a device: beside the QR code.
  ///
  /// In en, this message translates to:
  /// **'Scan this with the other device'**
  String get syncScan;

  /// Add a device: under syncScan, over the code in letters. The three are names in the app: the page Settings, the page Backup & sync, and its row syncEnter.
  ///
  /// In en, this message translates to:
  /// **'Or open {settings}, {page}, {enter} there and type this code:'**
  String syncOrType(String settings, String page, String enter);

  /// Add a device: under the code.
  ///
  /// In en, this message translates to:
  /// **'Works once, for the next 10 minutes'**
  String get syncOnce;

  /// Add a device: in the place of the code after its 10 minutes. The button beside it says accountCodeNew.
  ///
  /// In en, this message translates to:
  /// **'This code has run out.'**
  String get syncRanOut;

  /// A short message after another device came in. {name} is what that device is called.
  ///
  /// In en, this message translates to:
  /// **'{name} is connected'**
  String syncCame(String name);

  /// Settings, Backup & sync: a row, and the title of the form it opens.
  ///
  /// In en, this message translates to:
  /// **'Enter a code'**
  String get syncEnter;

  /// Settings, Backup & sync: the line under syncEnter.
  ///
  /// In en, this message translates to:
  /// **'From a device that has your data'**
  String get syncEnterLine;

  /// The form syncEnter: its help. The three are names in the app: the page Settings, the page Backup & sync, and its row syncAdd.
  ///
  /// In en, this message translates to:
  /// **'On the device that has your data, open {settings}, {page}, {add}. Type the code that it shows.'**
  String syncEnterHelp(String settings, String page, String add);

  /// The form syncEnter: under the field while the code is tried, which takes a slow device some seconds.
  ///
  /// In en, this message translates to:
  /// **'Connecting… This can take a few seconds.'**
  String get syncConnecting;

  /// The form syncEnter: under the field, for a text that can't be a code.
  ///
  /// In en, this message translates to:
  /// **'A code has 12 letters and digits'**
  String get syncCodeShort;

  /// The form syncEnter: under the field.
  ///
  /// In en, this message translates to:
  /// **'This code doesn\'t work, or not any more. Each works once, for 10 minutes: show a new one on the other device.'**
  String get syncCodeWrong;

  /// The form syncEnter, and Add a device.
  ///
  /// In en, this message translates to:
  /// **'Too many tries from your network. Wait an hour, then try again.'**
  String get syncTooMany;

  /// Add a device, Enter a code: the server takes no more from this network today.
  ///
  /// In en, this message translates to:
  /// **'Too many tries from your network for today. Try again tomorrow.'**
  String get syncTooManyToday;

  /// The form syncEnter, and Add a device.
  ///
  /// In en, this message translates to:
  /// **'The server has no room for new devices right now. Try again another day.'**
  String get syncFull;

  /// The form syncEnter, Add a device, and a short message when the sync was to end on all devices.
  ///
  /// In en, this message translates to:
  /// **'The server can\'t be reached. Check your connection, or try again later. Nothing was changed.'**
  String get syncUnreachable;

  /// The question before a device is connected, typed or scanned.
  ///
  /// In en, this message translates to:
  /// **'Share with the devices behind this code?'**
  String get syncAskTitle;

  /// Under syncAskTitle, the first part.
  ///
  /// In en, this message translates to:
  /// **'From now on, this device and the ones behind the code share history, bookmarks, watched marks, profiles, extensions and settings.'**
  String get syncAskShared;

  /// Under syncAskTitle, the second part.
  ///
  /// In en, this message translates to:
  /// **'The history here and the one there go together, and can\'t be parted again.'**
  String get syncAskHistories;

  /// Under syncAskTitle, in the place of syncAskHistories, when the first profile of this device has a name.
  ///
  /// In en, this message translates to:
  /// **'The profile {name} becomes one with the first profile there. Their histories go together, and can\'t be parted again.'**
  String syncAskProfile(String name);

  /// Under syncAskTitle, the third part: what isn't shared.
  ///
  /// In en, this message translates to:
  /// **'Sign-ins, keys, passwords and downloads stay on this device.'**
  String get syncAskStays;

  /// Under syncAskTitle, the last part: a warning. A code from a stranger would give the person's data away.
  ///
  /// In en, this message translates to:
  /// **'Only go on if you have this code on a device of your own in front of you. If somebody sent it to you, they would see what you watch and could change it, and their extensions would come onto this device.'**
  String get syncAskOwn;

  /// The button of syncAskTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get syncConnect;

  /// A short message once the device is connected.
  ///
  /// In en, this message translates to:
  /// **'Connected. What your other devices have comes in the background.'**
  String get syncJoined;

  /// The title of a short message after a QR code was scanned on a device that is connected with others.
  ///
  /// In en, this message translates to:
  /// **'This device syncs already'**
  String get syncAlready;

  /// Under syncAlready. {sync} is the name of the switch.
  ///
  /// In en, this message translates to:
  /// **'To connect it with other devices, turn off {sync} here first.'**
  String syncAlreadyLine(String sync);

  /// The question when the switch Sync is turned off while other devices are connected.
  ///
  /// In en, this message translates to:
  /// **'Turn off sync?'**
  String get syncOffTitle;

  /// Under syncOffTitle. The two buttons are syncOffHere and syncOffAll.
  ///
  /// In en, this message translates to:
  /// **'What is on this device stays here, and the others go on without it. Or end it on all devices: what the server keeps is deleted then.'**
  String get syncOffLine;

  /// A button of syncOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Only here'**
  String get syncOffHere;

  /// A button of syncOffTitle.
  ///
  /// In en, this message translates to:
  /// **'On all devices'**
  String get syncOffAll;

  /// Settings, Backup & sync: a row while another device has Stremio add-ons or repositories that aren't synced. Its line names them.
  ///
  /// In en, this message translates to:
  /// **'To add by hand'**
  String get syncAddons;

  /// What the row syncAddons opens. {page} is the name of the page in Settings that has the add-ons and repositories: extensions.
  ///
  /// In en, this message translates to:
  /// **'Their addresses can hold a personal key, so they aren\'t synced. Add them under {page}: {names}'**
  String syncAddonsBody(String page, String names);

  /// In the question before a restore that replaces, and before it is undone, while other devices sync with this one
  ///
  /// In en, this message translates to:
  /// **'Your other devices that sync with this one change too.'**
  String get backupOthersToo;

  /// On a TV, in the form that saves a backup. sync is the name of the switch, as in the text sync
  ///
  /// In en, this message translates to:
  /// **'To take your data to another device, {sync} is easier: it needs no file.'**
  String backupSyncIsEasier(String sync);

  /// The last part of two questions, while other devices sync with this one: before Reset Data, and before a profile whose PIN was forgotten is taken off this device
  ///
  /// In en, this message translates to:
  /// **'Sync ends on this device. Your other devices keep what they have.'**
  String get settingsResetEndsSync;

  /// The button of the question Undo the last restore?, beside Cancel. It must not read like Cancel.
  ///
  /// In en, this message translates to:
  /// **'Undo restore'**
  String get backupUndoConfirm;

  /// Settings, Accounts, on a computer: a switch. "Status" is what Discord shows friends beside a person's name.
  ///
  /// In en, this message translates to:
  /// **'Discord status'**
  String get discordStatus;

  /// The line under discordStatus, whether it is on or off: what the switch does.
  ///
  /// In en, this message translates to:
  /// **'Shows friends on Discord what you\'re watching'**
  String get discordStatusLine;

  /// Home: the title of a row of films and series that suit what this person watches; the title of the page with all of them; and in Settings, General, the switch that shows the row. Also the {name} of the text collectionTakenOut
  ///
  /// In en, this message translates to:
  /// **'For you'**
  String get forYou;

  /// Settings, General: the line under the switch forYou
  ///
  /// In en, this message translates to:
  /// **'A row on Home, picked from what you watch and bookmark'**
  String get forYouLine;

  /// The menu of a title in the row forYou: it goes, and isn't suggested again
  ///
  /// In en, this message translates to:
  /// **'Not interested'**
  String get notInterested;

  /// As accountCodeHelpOpen, for a service whose page asks for no code. The button accountCodeOpen opens it.
  ///
  /// In en, this message translates to:
  /// **'Open {service}\'s page and allow SkyStream there.'**
  String accountPageHelpOpen(String service);

  /// As accountCodeHelpTv, for a service whose page asks for no code. The QR code and the address stand under it.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code with your phone, or go to the address on any device. Then allow SkyStream there.'**
  String get accountPageHelpTv;

  /// As accountCodeNoBrowser, for a service whose page asks for no code.
  ///
  /// In en, this message translates to:
  /// **'No browser opened. Go to {address} on any device.'**
  String accountPageNoBrowser(String address);

  /// Under accountDisconnectAsk and accountEndedTitle for TMDB: what a sign-out there leaves alone. In place of accountDisconnectBody, since TMDB isn't told what is watched.
  ///
  /// In en, this message translates to:
  /// **'Your watchlist and ratings stay on TMDB.'**
  String get accountTmdbKeeps;

  /// Library, Bookmarks: the card beside the collections that opens the person's watchlist at TMDB, and that page's title. Also {name} in collectionAdded and collectionTakenOut.
  ///
  /// In en, this message translates to:
  /// **'TMDB watchlist'**
  String get tmdbWatchlist;

  /// In a title's menu, for somebody who is signed in at TMDB.
  ///
  /// In en, this message translates to:
  /// **'Add to TMDB watchlist'**
  String get tmdbWatchlistAdd;

  /// As tmdbWatchlistAdd, for a title that is on it.
  ///
  /// In en, this message translates to:
  /// **'Remove from TMDB watchlist'**
  String get tmdbWatchlistRemove;

  /// On the page of the TMDB watchlist with nothing in it. The words in quotes are those of tmdbWatchlistAdd.
  ///
  /// In en, this message translates to:
  /// **'To add a title, choose “Add to TMDB watchlist” in its menu.'**
  String get tmdbWatchlistEmpty;

  /// In a title's menu, for somebody who is signed in at TMDB, and the title of the sheet with ten stars that it opens.
  ///
  /// In en, this message translates to:
  /// **'Rate on TMDB'**
  String get tmdbRate;

  /// In the sheet tmdbRate, beside Save, when the person has rated the title before.
  ///
  /// In en, this message translates to:
  /// **'Remove rating'**
  String get tmdbRatingRemove;

  /// A short message after tmdbRatingRemove.
  ///
  /// In en, this message translates to:
  /// **'Rating removed'**
  String get tmdbRatingRemoved;

  /// What a screen reader says of the stars in the sheet tmdbRate, and of each one.
  ///
  /// In en, this message translates to:
  /// **'{count} of 10 stars'**
  String tmdbStars(int count);

  /// Settings, Accounts: the row of the debrid services, by their names. They are names, and only the comma between them is the language's own.
  ///
  /// In en, this message translates to:
  /// **'Real-Debrid, AllDebrid, TorBox'**
  String get debridServiceNames;

  /// The title after "Try again" (migrationTryAgain), when all that was missing from the old version has come over. importNewsStartsAnew stands under it.
  ///
  /// In en, this message translates to:
  /// **'Everything is here now'**
  String get importNewsDone;

  /// The title after "Try again" (migrationTryAgain), when nothing more came over from the old version. The list of what is missing and importNewsStays stand under it.
  ///
  /// In en, this message translates to:
  /// **'It didn\'t work this time either'**
  String get importNewsNotThisTime;

  /// The last line after "Try again" (migrationTryAgain), when something of the old version came over: with OK the app closes its pages and starts again by itself, for only then are the things there. "What came over" is history, bookmarks, downloads, settings and the like.
  ///
  /// In en, this message translates to:
  /// **'SkyStream now starts anew to show what came over.'**
  String get importNewsStartsAnew;

  /// Title page, a short status line under Play when the device is offline: the page shows only the episodes, or the film, that were downloaded. The middle dot separates two parts. A Retry button sits beside it. Like homeOfflineSaved on Home.
  ///
  /// In en, this message translates to:
  /// **'Offline · showing your downloads'**
  String get titleOfflineSaved;

  /// Settings, Backup & sync: the row for the server that sync and watch parties go over, and the title of its form. Usually SkyStream's own; a person can put one of their own online.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get server;

  /// Under server, and a short message after a change back to it.
  ///
  /// In en, this message translates to:
  /// **'Sync and watch parties go over SkyStream\'s server'**
  String get serverLineOurs;

  /// Under server, and a short message after a change. {server} is the name of somebody's own server, like name.workers.dev.
  ///
  /// In en, this message translates to:
  /// **'Sync and watch parties go over {server}'**
  String serverLineOwn(String server);

  /// Under server, in an app that has no server of SkyStream's.
  ///
  /// In en, this message translates to:
  /// **'For sync and watch parties: a server of your own'**
  String get serverLineNone;

  /// Over the field in the form of server.
  ///
  /// In en, this message translates to:
  /// **'SkyStream encrypts everything before it leaves this device. If you don\'t want to use SkyStream\'s server, you can put one of your own online for free.'**
  String get serverHelp;

  /// The form of server: a button that opens a guide on the web for a server of one's own.
  ///
  /// In en, this message translates to:
  /// **'How to set one up'**
  String get serverGuide;

  /// The form of server: the button that takes the address that was typed.
  ///
  /// In en, this message translates to:
  /// **'Use this server'**
  String get serverUse;

  /// The form of server: the button that goes back from a server of one's own to SkyStream's.
  ///
  /// In en, this message translates to:
  /// **'Use SkyStream\'s server'**
  String get serverUseOurs;

  /// The form of server: under the field, after an address that begins with http://.
  ///
  /// In en, this message translates to:
  /// **'Outside your home network the address has to begin with https://.'**
  String get serverWantsHttps;

  /// The form of server: under the field.
  ///
  /// In en, this message translates to:
  /// **'The server doesn\'t answer. Check the address and your connection.'**
  String get serverNotReached;

  /// The form of server: under the field. A website or another program answers there.
  ///
  /// In en, this message translates to:
  /// **'There is something at this address, but no server for SkyStream.'**
  String get serverOther;

  /// The form of server: under the field. The setup is the command from the guide (serverGuide) that puts a server online.
  ///
  /// In en, this message translates to:
  /// **'This server isn\'t set up completely, or it is too old. Run its setup on your computer again.'**
  String get serverUnready;

  /// The question before a device that syncs with others takes another server. Its buttons are Cancel, and serverUse or serverUseOurs.
  ///
  /// In en, this message translates to:
  /// **'Leave the sync this device is in?'**
  String get serverMoveTitle;

  /// Under serverMoveTitle.
  ///
  /// In en, this message translates to:
  /// **'This device begins a new sync over the other server. What is on this device stays. Your other devices go on together without it. Add them to the new sync afterwards.'**
  String get serverMoveBody;

  /// Under syncAskTitle, a part of its own, where the other devices use somebody's own server. {server} is its name, like name.workers.dev.
  ///
  /// In en, this message translates to:
  /// **'Their sync goes over the server {server}, not over SkyStream\'s. This device then uses that server too, for watch parties as well.'**
  String syncAskServer(String server);

  /// Under syncAskTitle, in the place of syncAskServer: this device uses a server of its own until now, and the others SkyStream's.
  ///
  /// In en, this message translates to:
  /// **'Their sync goes over SkyStream\'s server. This device then uses that one again, for watch parties as well.'**
  String get syncAskServerOurs;

  /// Under the field for a sync code, after a code that doesn't work (syncCodeWrong). {server} is the name of the row server.
  ///
  /// In en, this message translates to:
  /// **'If your other device uses another server, first choose the same one here under {server}.'**
  String syncOtherServer(String server);

  /// Beside the code that lets another device into the sync, where this device uses a server of its own. "There" is the other device. {row} is the name of the row server, {server} the server's own name, like name.workers.dev.
  ///
  /// In en, this message translates to:
  /// **'If you type the code, first enter this server there under {row}: {server}'**
  String syncAddServer(String row, String server);

  /// The question before the app connects to a server of somebody else's for a watch party. {server} is its name, like name.workers.dev.
  ///
  /// In en, this message translates to:
  /// **'Connect to {server}?'**
  String partyAskTitle(String server);

  /// Under partyAskTitle. The internet address is the IP address.
  ///
  /// In en, this message translates to:
  /// **'This watch party isn\'t on SkyStream\'s server, but on one that somebody runs themselves. Whoever runs it sees your internet address and when you are there, but no titles, names or messages. Go on only if you know who invited you.'**
  String get partyAskBody;

  /// Where a watch party isn't on SkyStream's server: over its code, and in the form to join it. {server} is the server's name, like name.workers.dev.
  ///
  /// In en, this message translates to:
  /// **'This watch party is on the server {server}.'**
  String partyOn(String server);

  /// Under partyOn, for whoever is in the party. The picture is a QR code; the invitation is a link.
  ///
  /// In en, this message translates to:
  /// **'Send the others the invitation, or let them scan the picture. The code alone isn\'t enough.'**
  String get partyInviteLine;

  /// A watch party that isn't on SkyStream's server: what a press on the code does, and a button. It copies a link that has the code and the server in it.
  ///
  /// In en, this message translates to:
  /// **'Copy invitation'**
  String get partyInviteCopy;

  /// What is sent to somebody through another app, for a watch party that isn't on SkyStream's server. Settings and "Join with a code" (partyJoin) are the app's own names. {link} is a long address.
  ///
  /// In en, this message translates to:
  /// **'Watch {title} with me in SkyStream. Open this link, or open Settings in SkyStream, choose Join with a code, and paste it there: {link}'**
  String partyInvitationLink(String title, String link);

  /// The form to join a watch party, under partyNotThere: a code alone doesn't say which server the party is on.
  ///
  /// In en, this message translates to:
  /// **'If it is on a server of its own, paste the whole invitation here.'**
  String get partyPasteInvitation;

  /// The form to join a watch party, after a code that this person's own server doesn't know: a button that tries the same code on SkyStream's.
  ///
  /// In en, this message translates to:
  /// **'Look on SkyStream\'s server'**
  String get partyTryOurs;

  /// Title page, dialog before a download: a sentence below the file's size and place, on a phone without Wi-Fi. The download may cost the person something.
  ///
  /// In en, this message translates to:
  /// **'You\'re on mobile data.'**
  String get titleDownloadOnMobileData;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'ar',
    'as',
    'az',
    'be',
    'bg',
    'bn',
    'cs',
    'de',
    'el',
    'en',
    'es',
    'fr',
    'gu',
    'he',
    'hi',
    'hr',
    'hu',
    'id',
    'it',
    'ja',
    'kn',
    'ko',
    'lv',
    'mk',
    'ml',
    'mr',
    'nl',
    'pa',
    'pl',
    'pt',
    'ro',
    'ru',
    'sv',
    'ta',
    'te',
    'tr',
    'uk',
    'ur',
    'vi',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'ar':
      {
        switch (locale.countryCode) {
          case 'apc':
            return AppLocalizationsArApc();
        }
        break;
      }
    case 'pt':
      {
        switch (locale.countryCode) {
          case 'BR':
            return AppLocalizationsPtBr();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'as':
      return AppLocalizationsAs();
    case 'az':
      return AppLocalizationsAz();
    case 'be':
      return AppLocalizationsBe();
    case 'bg':
      return AppLocalizationsBg();
    case 'bn':
      return AppLocalizationsBn();
    case 'cs':
      return AppLocalizationsCs();
    case 'de':
      return AppLocalizationsDe();
    case 'el':
      return AppLocalizationsEl();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
    case 'gu':
      return AppLocalizationsGu();
    case 'he':
      return AppLocalizationsHe();
    case 'hi':
      return AppLocalizationsHi();
    case 'hr':
      return AppLocalizationsHr();
    case 'hu':
      return AppLocalizationsHu();
    case 'id':
      return AppLocalizationsId();
    case 'it':
      return AppLocalizationsIt();
    case 'ja':
      return AppLocalizationsJa();
    case 'kn':
      return AppLocalizationsKn();
    case 'ko':
      return AppLocalizationsKo();
    case 'lv':
      return AppLocalizationsLv();
    case 'mk':
      return AppLocalizationsMk();
    case 'ml':
      return AppLocalizationsMl();
    case 'mr':
      return AppLocalizationsMr();
    case 'nl':
      return AppLocalizationsNl();
    case 'pa':
      return AppLocalizationsPa();
    case 'pl':
      return AppLocalizationsPl();
    case 'pt':
      return AppLocalizationsPt();
    case 'ro':
      return AppLocalizationsRo();
    case 'ru':
      return AppLocalizationsRu();
    case 'sv':
      return AppLocalizationsSv();
    case 'ta':
      return AppLocalizationsTa();
    case 'te':
      return AppLocalizationsTe();
    case 'tr':
      return AppLocalizationsTr();
    case 'uk':
      return AppLocalizationsUk();
    case 'ur':
      return AppLocalizationsUr();
    case 'vi':
      return AppLocalizationsVi();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
