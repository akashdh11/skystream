import 'dart:async' show Timer, unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, NfAlertRole, showNfAlert;
import 'package:sky_data/sky_data.dart'
    show ImportMissing, ImportRetry, ImportStep, V2ImportTrouble;
import 'package:skystream/core/utils/app_utils.dart' show AppUtils;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Says [lines], with a way to try again where a part is missing, until somebody
/// has read it (plan 7A, R7 and part B).
///
/// [tryAgain] is one try (`V2Importer.tryAgain`). Where that brought something,
/// the app starts anew once its outcome was read: what is open doesn't know of
/// it. Nothing may come after this that needs the pages. [onRead] is awaited
/// before that.
Future<void> showImportNews(
  BuildContext context,
  ImportNewsLines lines, {
  required Future<ImportRetry> Function() tryAgain,
  bool isAskedFor = false,
  Future<void> Function()? onRead,
}) async {
  var hasChanged = false;
  await showNfAlert<void>(
    context,
    // It may be told once, so a tap beside it doesn't end it.
    dismissible: false,
    builder: (_) => ImportNewsAlert(
      lines,
      isAskedFor: isAskedFor,
      tryAgain: () async {
        final retry = await tryAgain();
        hasChanged = hasChanged || retry.hasChanged;
        return retry;
      },
    ),
  );
  try {
    await onRead?.call();
  } finally {
    if (hasChanged) await AppUtils.restartApp(null);
  }
}

/// The alert of [showImportNews]. Unless it [isAskedFor] it comes by itself, so
/// for its first half second it takes no press: that was meant for the page
/// below.
class ImportNewsAlert extends StatefulWidget {
  const ImportNewsAlert(
    this.lines, {
    super.key,
    required this.tryAgain,
    this.isAskedFor = false,
  });

  final ImportNewsLines lines;
  final Future<ImportRetry> Function() tryAgain;
  final bool isAskedFor;

  @override
  State<ImportNewsAlert> createState() => _ImportNewsAlertState();
}

class _ImportNewsAlertState extends State<ImportNewsAlert> {
  Timer? _settling;
  bool _isTrying = false;

  /// What the last try did, or null before the first.
  ImportRetry? _retry;

  /// While it settles or tries nothing closes it: the app may have to start anew
  /// after a try.
  bool get _isHeld => _isTrying || (_settling?.isActive ?? false);

  @override
  void initState() {
    super.initState();
    if (widget.isAskedFor) return;
    _settling = Timer(const Duration(milliseconds: 500), () => setState(() {}));
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  void _close() {
    if (!_isHeld) NfAlert.close(context);
  }

  Future<void> _tryAgain() async {
    if (_isHeld) return;
    setState(() => _isTrying = true);
    ImportRetry? retry;
    try {
      retry = await widget.tryAgain();
    } finally {
      if (mounted) {
        setState(() {
          _isTrying = false;
          _retry = retry ?? _retry;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (:title, :body) = switch (_retry) {
      final retry? => widget.lines.after(retry, l10n),
      null => (title: l10n.importNewsTitle, body: widget.lines.text(l10n)),
    };
    final canTry = switch (_retry) {
      final retry? => !retry.hasChanged && retry.missing.steps.isNotEmpty,
      null => widget.lines.areTriable,
    };
    return PopScope<Object?>(
      canPop: !_isHeld,
      child: NfAlert(
        title: title,
        body: body,
        actions: [
          NfAlertAction(
            id: 'ok',
            label: canTry ? l10n.migrationNotNow : l10n.ok,
            role: canTry ? NfAlertRole.plain : NfAlertRole.main,
            onPressed: _isTrying ? null : _close,
          ),
          if (canTry)
            NfAlertAction(
              id: 'again',
              label: l10n.migrationTryAgain,
              role: NfAlertRole.main,
              busy: _isTrying,
              onPressed: () => unawaited(_tryAgain()),
            ),
        ],
      ),
    );
  }
}

/// What [ImportNewsAlert] says of an [ImportMissing].
@immutable
final class ImportNewsLines {
  const ImportNewsLines._(this._parts, this._extensions, this._signIns);

  /// The lines for [missing], or null when there is nothing to tell.
  ///
  /// Where to sign in again is told only while nobody [isSignedIn]: a loss may be
  /// from long ago, before version 2.9, which never said so.
  static ImportNewsLines? of(
    ImportMissing missing, {
    required bool isSignedIn,
  }) {
    final signIns = asksForSignIns(missing) && !isSignedIn;
    if (missing.steps.isEmpty && missing.extensionsToInstall == 0 && !signIns) {
      return null;
    }
    return ImportNewsLines._(
      _inOrder(missing.steps),
      missing.extensionsToInstall,
      signIns,
    );
  }

  /// The lines for the parts [steps] alone.
  ImportNewsLines.ofParts(Set<ImportStep> steps)
    : this._(_inOrder(steps), 0, false);

  /// Whether it matters for [missing] that somebody is signed in: sign-ins of
  /// version 2 were lost, or didn't come over.
  static bool asksForSignIns(ImportMissing missing) =>
      missing.signInsLost || missing.steps.contains(ImportStep.secrets);

  static List<ImportStep> _inOrder(Set<ImportStep> steps) => [
    for (final step in ImportStep.values)
      if (steps.contains(step)) step,
  ];

  /// The parts of which nothing came, or not all, in the order of the steps.
  final List<ImportStep> _parts;
  final int _extensions;
  final bool _signIns;

  /// Whether there is something that a try can bring.
  bool get areTriable => _parts.isNotEmpty;

  /// The names of the parts.
  Iterable<String> parts(AppLocalizations l10n) =>
      _parts.map((part) => l10n.importNewsPart(part.name));

  /// The parts, each on a line of its own, and that version 2's data is still
  /// there; then what the person can do.
  String text(AppLocalizations l10n) => [
    if (areTriable) ...[parts(l10n).join('\n'), _stays(l10n)],
    if (_extensions > 0) l10n.importNewsExtensions(_extensions, l10n.settings),
    if (_signIns) l10n.importNewsSignIns(l10n.settings, l10n.accounts),
  ].join('\n\n');

  static String _stays(AppLocalizations l10n) =>
      l10n.importNewsStays(l10n.settings, l10n.settingsApp);

  /// What there is to say after [retry]: what is missing still and why, and that
  /// the app starts anew when anything came. A part that didn't come whole is named
  /// too, though no try can bring the rest, and so are the extensions to install
  /// again, where this has told of them or the try has.
  ({String title, String body}) after(
    ImportRetry retry,
    AppLocalizations l10n,
  ) {
    final still = ImportNewsLines.ofParts(retry.missing.steps);
    final notWhole = ImportNewsLines.ofParts({
      ...retry.missing.steps,
      ...retry.notWhole,
    });
    final extensions =
        _extensions > 0 || retry.brought.contains(ImportStep.extensions)
        ? retry.missing.extensionsToInstall
        : 0;
    final hasNoRoom = retry.trouble == V2ImportTrouble.noRoom;
    return (
      title: switch (retry) {
        _ when hasNoRoom => l10n.migrationNoRoom,
        _ when !notWhole.areTriable && extensions == 0 => l10n.importNewsDone,
        _ when retry.hasChanged => l10n.importNewsTitle,
        _ => l10n.importNewsNotThisTime,
      },
      body: [
        if (notWhole.areTriable) notWhole.parts(l10n).join('\n'),
        if (hasNoRoom)
          l10n.migrationNoRoomOnly
        else if (still.areTriable && !retry.hasChanged)
          _stays(l10n),
        if (extensions > 0)
          l10n.importNewsExtensions(extensions, l10n.settings),
        if (retry.hasChanged) l10n.importNewsStartsAnew,
      ].join('\n\n'),
    );
  }
}
