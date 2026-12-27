import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastAction, NfToasts;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamNotice, CloudStreamNoticeKind, ExtensionLog;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/links/open_link.dart' show openLink;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Shows what CloudStream's plugins ask the system for that the app shows
/// itself (plan 2F-8, Rulings 2F-54 and 2F-55): the links they open, and the
/// JVM engines' toasts and copies, as the runtime's `notices` give them. v2's
/// `showExtensionNotice` showed them so:
/// - **a toast** shows its words under the plugin's name, with the
///   extensions' glyph. While a plugin's full-screen page is up, it shows
///   inside that page instead, through [inPage] (plan 2F-11, Ruling 2F-76;
///   v2's `inPage`): nothing of the app's shows over a page that is a window
///   of its own (Windows, Linux). A page that fails to take it leaves a line
///   of the error's type, and the app's toast shows;
/// - **a copy** goes on the clipboard, and a toast says `extensionCopied`
///   under the plugin's name;
/// - **a link** opens at once, in the browser, only when the plugin's own
///   screen is open (`inScreen`): the person is in it. Otherwise a toast
///   offers it, with the plugin's name, the address and `extensionOpenLink`:
///   a plugin in the background never opens the browser by itself. On a TV,
///   and where nothing opens it, [openLink] shows the address, to be opened
///   elsewhere; a TV's toasts have no action, so there an offer is the address
///   alone. What was offered stays as a button in the extension's details, for a
///   remote and for whoever was too slow. A link whose address has no scheme is
///   dropped.
///
/// The toasts are the app's (`NfToasts`), found from the root navigator's
/// [_context], which lies under the app's toast host. The clipboard needs no
/// screen, so it takes its text even when there is none.
///
/// **While the player is on top** the app shows nothing of a notice, as its
/// toast host holds the toasts back then. A link from a plugin's own window
/// over the player still opens (a plugin may show one as a film starts, to ask
/// for the server): the person is in it, and sees the browser or the address
/// come up. Every other notice is dropped, a copy too, since nothing could say
/// that the clipboard has changed: nothing is copied, opened or shown, and a
/// line of the notice's kind and plugin is logged.
///
/// A notice's text is the plugin's (its words, a copied text, a link's
/// address): no line logged carries it, nor an error's text.
final class CloudStreamNotices {
  /// Notices shown on the toasts of [context], the root navigator's, while
  /// [playerOnTop] is false. [copy] puts a text on the clipboard and [open]
  /// opens a link from a screen: the platform's and [openLink], unless given.
  /// [inPage] shows a toast inside a full-screen page when one is up, and
  /// answers whether it did (the app's `CloudStreamPages.toast`); with none,
  /// every toast is the app's. [offered] is told each link that a toast offers,
  /// with the extension it is from. [log] takes the lines.
  CloudStreamNotices({
    required BuildContext? Function() context,
    required ValueListenable<bool> playerOnTop,
    Future<void> Function(String text) copy = _copyToClipboard,
    Future<void> Function(BuildContext context, Uri url) open = openLink,
    Future<bool> Function(String text)? inPage,
    void Function(ExtensionId id, Uri url)? offered,
    ExtensionLog? log,
  }) : _context = context,
       _playerOnTop = playerOnTop,
       _copy = copy,
       _open = open,
       _inPage = inPage,
       _offered = offered,
       _log = log;

  final BuildContext? Function() _context;
  final ValueListenable<bool> _playerOnTop;
  final Future<void> Function(String text) _copy;
  final Future<void> Function(BuildContext context, Uri url) _open;
  final Future<bool> Function(String text)? _inPage;
  final void Function(ExtensionId id, Uri url)? _offered;
  final ExtensionLog? _log;

  /// Shows [notice] (see the class). Never throws.
  Future<void> show(CloudStreamNotice notice) async {
    final what = 'a ${notice.kind.name} of ${notice.plugin}';
    final opens = notice.inScreen && notice.kind == CloudStreamNoticeKind.link;
    if (_playerOnTop.value && !opens) {
      _note('$what was dropped: the player is on top');
      return;
    }
    switch (notice.kind) {
      case CloudStreamNoticeKind.toast:
        if (await _shownInPage(notice.text, what)) return;
        _toast(
          what,
          (context, _) => _titled(
            context,
            notice,
            linesInOwnDirection(context, notice.text),
          ),
        );
      case CloudStreamNoticeKind.copy:
        try {
          await _copy(notice.text);
        } on Object catch (error) {
          _note('$what failed (${error.runtimeType})', warning: true);
          return;
        }
        _toast(
          what,
          (context, strings) =>
              _titled(context, notice, strings.extensionCopied),
        );
      case CloudStreamNoticeKind.link:
        final url = Uri.tryParse(notice.text);
        if (url == null || !url.hasScheme) {
          _note('$what was dropped: it has no scheme');
          return;
        }
        if (notice.inScreen) {
          await _openLink(url, what);
          return;
        }
        if (notice.id case final id?) _offered?.call(id, url);
        _toast(
          what,
          (context, strings) => _titled(
            context,
            notice,
            linesInOwnDirection(context, notice.text),
            action: NfToastAction(
              label: strings.extensionOpenLink,
              onPressed: () => unawaited(_openLink(url, what)),
            ),
          ),
        );
    }
  }

  /// Shows [text] inside a full-screen page through [_inPage], when one is up:
  /// whether one did. A page that fails to take it is logged, as [what] and
  /// the error's type.
  Future<bool> _shownInPage(String text, String what) async {
    final inPage = _inPage;
    if (inPage == null) return false;
    try {
      return await inPage(text);
    } on Object catch (error) {
      _note(
        '$what was not shown in its page (${error.runtimeType})',
        warning: true,
      );
      return false;
    }
  }

  /// [notice]'s toast: [message] under its plugin's name, with the
  /// extensions' glyph, and [action] when it has one.
  static NfToast _titled(
    BuildContext context,
    CloudStreamNotice notice,
    String message, {
    NfToastAction? action,
  }) => NfToast(
    message,
    title: inOwnDirection(context, notice.plugin),
    icon: NfIcons.puzzle,
    action: action,
  );

  /// Shows the toast [build] makes, on the root navigator's toasts, in the
  /// app's language. With no screen to show it on, or under the player, where
  /// it would wait and come up long after, [what] is logged instead.
  void _toast(
    String what,
    NfToast Function(BuildContext context, AppLocalizations strings) build,
  ) {
    if (_playerOnTop.value) {
      _note('$what was not shown: the player is on top');
      return;
    }
    final context = _context();
    final strings = context != null && context.mounted
        ? AppLocalizations.of(context)
        : null;
    if (context == null || strings == null) {
      _note('$what was not shown: no screen to show it on');
      return;
    }
    try {
      NfToasts.of(context).show(build(context, strings));
    } on Object catch (error) {
      _note('$what was not shown (${error.runtimeType})', warning: true);
    }
  }

  /// Opens [url], or shows it ([openLink]), from the root navigator's screen. A
  /// failure is logged by its type.
  Future<void> _openLink(Uri url, String what) async {
    final context = _context();
    if (context == null || !context.mounted) {
      _note('$what was not opened: no screen to open it from');
      return;
    }
    try {
      await _open(context, url);
    } on Object catch (error) {
      _note('$what was not opened (${error.runtimeType})', warning: true);
    }
  }

  void _note(String line, {bool warning = false}) {
    try {
      _log?.call('CloudStream: $line', warning: warning);
    } on Object {
      // A log that throws must not stop a notice.
    }
  }

  static Future<void> _copyToClipboard(String text) =>
      Clipboard.setData(ClipboardData(text: text));
}
