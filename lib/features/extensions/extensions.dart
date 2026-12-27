/// What the rest of the app may import from the extensions feature: the plain
/// host that draws a CloudStream plugin's screens (plan 2F-10, D7), the
/// function that shows one, the state it keeps for each, and the device seam its
/// full screen asks, which the app supplies (Ruling 2F-72); the page a plugin's
/// screen shows, and SkyStream's dialog for a page's own (plan 2F-11); and what
/// is on a system's page in Settings: the hub of SkyStream, CloudStream and
/// Nuvio with the page of one repository (plan 6C), and Stremio's (plan 6G); and
/// debrid's row on the page Accounts.
library;

export 'application/cloudstream_full_screen_device.dart'
    show
        CloudStreamFullScreenDevice,
        CloudStreamFullScreenDevices,
        cloudStreamFullScreenDevicesProvider,
        cloudStreamOrientationsFor;
export 'application/cloudstream_screen_controller.dart'
    show
        CloudStreamScreenController,
        cloudStreamPatience,
        cloudStreamScreenControllerProvider;
export 'application/cloudstream_screen_state.dart';
export 'domain/hub_system.dart' show HubSystem;
export 'presentation/cloudstream_page_dialog.dart'
    show showCloudStreamPageDialog;
export 'presentation/cloudstream_page_view.dart' show CloudStreamPageView;
export 'presentation/cloudstream_screen.dart';
export 'presentation/cloudstream_window_view.dart' show CloudStreamWindowView;
export 'presentation/debrid_row.dart' show debridRow, debridRowId;
export 'presentation/hub_head.dart' show hubHead;
export 'presentation/hub_page.dart' show ExtensionHubPage;
export 'presentation/hub_pages.dart' show ExtensionPages;
export 'presentation/repository_page.dart' show RepositoryPage, repositoryTitle;
export 'presentation/show_cloudstream_screen.dart';
export 'presentation/stremio_page.dart' show StremioPage;
