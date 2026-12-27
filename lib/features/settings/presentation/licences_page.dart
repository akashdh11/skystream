import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show LicenseParagraph, Unicode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NfAction,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfPageHeader,
        NfRow,
        NfRowEnd,
        NfSpinner,
        NfTextPage,
        NfTextPart,
        OverlayIntent,
        showNfAdaptive;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/features/settings/application/licences.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The app's name, as people know it.
const String _app = 'SkyStream';

/// What the app is made of, and under which licences (plan 6F, R5). Settings
/// gives it its frame.
///
/// First the app's own notice, then a row for each package, the app itself
/// before all others. A row opens the package's licences over the page, so Back
/// returns to the same row, at the same place in the list.
class LicencesPage extends ConsumerStatefulWidget {
  /// The licences' page. Its stops are named after [group], the page's own.
  const LicencesPage({super.key, required this.group});

  /// The name of the page's focus group.
  final String group;

  @override
  ConsumerState<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends ConsumerState<LicencesPage> {
  /// Whether a package's licences are open: a second press opens no others.
  bool _open = false;

  Future<void> _show(LicencedPackage package) async {
    if (_open) return;
    _open = true;
    try {
      await _showLicences(context, package);
    } finally {
      _open = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final top = context.nf.device == DeviceClass.tv ? 0.0 : spacing.s16;
    final packages = ref.watch(licencedPackagesProvider);
    if (packages.value case final packages?) {
      return SettingsList(
        id: '$group.list',
        top: top,
        head: const _Notice(),
        groups: [
          SettingsListGroup(
            rows: [
              for (final (index, package) in packages.indexed)
                SettingsListRow(
                  id: package.name,
                  build: (place, order) => NfRow(
                    title: _nameOf(context, package),
                    line: l10n.settingsLicenceCount(package.entries.length),
                    end: NfRowEnd.chevron,
                    place: place,
                    // By its number: a name may have a dot in it, and a stop's
                    // group is what stands before its last one.
                    stopId: '$group.list.$index',
                    order: order,
                    onTap: () => unawaited(_show(package)),
                  ),
                ),
            ],
          ),
        ],
      );
    }
    final sides = ShellInsets.sidesOf(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: sides.start,
        top: top,
        end: sides.end,
      ),
      // A phone on its side, with large text, has no room for both.
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: _Notice()),
          FillRemainingSliver(
            // After a failure its button stays until there is an answer: it has a
            // remote's focus.
            child: !packages.hasError
                ? Center(child: NfSpinner(semanticLabel: l10n.loading))
                : NfEmptyState(
                    // The first focus is the page's frame's to give.
                    claimFocus: false,
                    icon: NfIcons.alert,
                    title: l10n.settingsLicencesUnread,
                    error: true,
                    primary: NfAction(
                      label: l10n.retry,
                      stopId: '$group.retry',
                      onPressed: _retry,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _retry() {
    if (ref.read(licencedPackagesProvider).isLoading) return;
    ref.invalidate(licencedPackagesProvider);
    // The list takes the button's place, and the focus that showed on it.
    if (FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      FocusEngine.of(context).requestEntry('${widget.group}.list');
    }
  }
}

/// What [package] is called on the page of [context]. A name is read from left to
/// right on each: on a page that goes the other way `_shared` would stand as
/// `shared_`.
String _nameOf(BuildContext context, LicencedPackage package) {
  final name = package.name == kOwnPackage ? _app : package.name;
  return Directionality.of(context) == TextDirection.rtl
      ? '${Unicode.LRI}$name${Unicode.PDI}'
      : name;
}

/// What the app is, whose, and what it is built with: the notice that the GPL
/// asks a program to show.
class _Notice extends ConsumerWidget {
  const _Notice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final type = tokens.typography;
    final quiet = type.caption.copyWith(color: tokens.colors.text2);
    final version = ref.watch(keptAppVersionProvider).value;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        tokens.spacing.gutter,
        0,
        tokens.spacing.gutter,
        tokens.spacing.s16,
      ),
      child: MergeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              version == null ? _app : '$_app $version',
              style: type.titleM.copyWith(color: tokens.colors.text1),
            ),
            Text(l10n.appLegalese, style: quiet),
            Text(l10n.settingsPoweredByFlutter, style: quiet),
          ],
        ),
      ),
    );
  }
}

/// Opens the licences of [package], one under the other: a sheet on a phone, a
/// dialog on a tablet and a desktop, the whole screen on a TV.
Future<void> _showLicences(BuildContext context, LicencedPackage package) {
  final count = AppLocalizations.of(context)!
      .settingsLicenceCount(package.entries.length);
  return showNfAdaptive<void>(
    context,
    intent: OverlayIntent.browseSurface,
    title: _nameOf(context, package),
    subtitle: count,
    scrollable: false,
    builder: (context) {
      final text = _LicenceText(package);
      if (!FormFactor.of(context).isTv) return text;
      // A TV's full screen is all the content's, its name too.
      final spacing = context.nf.spacing;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NfPageHeader(title: _nameOf(context, package), subtitle: count),
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                spacing.gutter,
                spacing.s16,
                spacing.gutter,
                spacing.s24,
              ),
              child: text,
            ),
          ),
        ],
      );
    },
  );
}

/// The licences of [package], to read.
class _LicenceText extends StatefulWidget {
  const _LicenceText(this.package);

  final LicencedPackage package;

  @override
  State<_LicenceText> createState() => _LicenceTextState();
}

class _LicenceTextState extends State<_LicenceText> {
  late final Future<List<NfTextPart>> _parts = licenceParagraphs(
    widget.package.entries,
  ).then(_partsOf);

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: 'licence',
    kind: FocusGroupKind.list,
    child: FutureBuilder(
      future: _parts,
      builder: (context, text) {
        final l10n = AppLocalizations.of(context)!;
        if (text.data case final parts?) {
          return NfTextPage(
            parts: parts,
            label: _nameOf(context, widget.package),
            autofocus: true,
            stopId: 'licence.text',
          );
        }
        return Center(
          child: text.hasError
              ? Text(
                  l10n.settingsLicencesUnread,
                  textAlign: TextAlign.center,
                  style: context.nf.typography.body.copyWith(
                    color: context.nf.colors.text2,
                  ),
                )
              : NfSpinner(semanticLabel: l10n.loading),
        );
      },
    ),
  );
}

/// The [licences] as one text, a line between two of them.
///
/// A paragraph that its writer centred stands at the start, as the title of a
/// text does on every other page.
List<NfTextPart> _partsOf(List<List<LicenseParagraph>> licences) => [
  for (final (index, licence) in licences.indexed)
    for (final (at, paragraph) in licence.indexed)
      NfTextPart(
        paragraph.text,
        indent: paragraph.indent < 0 ? 0 : paragraph.indent,
        divided: index > 0 && at == 0,
      ),
];
