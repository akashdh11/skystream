/// What the rest of the app may import from the phone remote: its page in
/// Settings, and what `lib/app` puts together with it.
library;

export 'application/film_there.dart' show filmThereProvider;
export 'application/remote_app.dart' show RemoteApp, remoteAppProvider;
export 'application/remote_host_control.dart' show remoteHostControlProvider;
export 'application/remote_providers.dart'
    show isSteeredProvider, openInvitationProvider;
export 'application/remote_session.dart' show remotePlayOnProvider;
export 'domain/remote_invitation.dart' show RemoteInvitation;
export 'presentation/remote_bar.dart' show RemoteBar;
export 'presentation/remote_page.dart' show RemotePage;
export 'presentation/remote_screen.dart' show showRemote;
