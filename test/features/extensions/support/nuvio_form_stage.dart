// The settings form of a Nuvio scraper in a test's hands (plan 6G, 6G-2): the
// app's own way from a script's layout and from what is saved to the page, and
// from the page to what a save writes. The script and the store are the test's.
//
// The scraper and all that is saved are made up. The values that stand for
// passwords are here and nowhere else: a test compares them with `isTrue`, so
// that one that fails says no value.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press;
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/common/extensions/form_more.dart';
import 'package:skystream/common/extensions/nuvio_form.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';

import '../domain/support/hub_shelf.dart';
import 'form_stage.dart' show openerStop, settle;
import 'hub_fakes.dart';
import 'hub_pump.dart';

const String keptHidden = 'zq8842-stored';
const String newHidden = 'zq8842-typed';

final ExtensionId scraperId = ExtensionIds.nuvio(
  'https://repo.test/manifest.json',
  'site',
);

/// The page the form is opened from. The form asks it for its stops' names and
/// for the row that says "saved", and nothing else, so until the hub has a page
/// of Nuvio's this is SkyStream's.
const HubSystem formHub = HubSystem.skystream;

final String nuvioGroup = 'settings-${formHub.system.name}.form';
String placeStop(int place) => '$nuvioGroup.field-$place';
final String nuvioSave = '$nuvioGroup.save';
final String nuvioClose = '$nuvioGroup.close';
final String nuvioAnyway = '$nuvioGroup.anyway';
final String nuvioAgain = '$nuvioGroup.again';
final String nuvioDefaults = '$nuvioGroup.defaults';

/// One of each kind, with words between them: they are the rows 0 to 4.
const everyKind = [
  NuvioSettingsField(type: 'header', label: 'Your site'),
  NuvioSettingsField(
    type: 'info',
    label: 'It needs one of your own.',
    description: 'With its port.',
  ),
  NuvioSettingsField(
    type: 'text',
    key: 'host',
    label: 'Address of it',
    placeholder: 'files.example.test',
    description: 'What a browser takes.',
  ),
  NuvioSettingsField(
    type: 'text',
    key: 'pass',
    label: 'Pass word',
    isPassword: true,
  ),
  NuvioSettingsField(
    type: 'select',
    key: 'quality',
    label: 'Quality',
    defaultValue: 'auto',
    options: [
      (label: 'Automatic', value: 'auto'),
      (label: 'Full HD', value: '1080'),
    ],
  ),
  NuvioSettingsField(type: 'header', label: 'More of it'),
  NuvioSettingsField(
    type: 'toggle',
    key: 'hd',
    label: 'Only HD',
    defaultValue: true,
  ),
  NuvioSettingsField(
    type: 'number',
    key: 'limit',
    label: 'How many',
    defaultValue: 20,
  ),
  NuvioSettingsField(type: 'info', label: 'Made by nobody.'),
];

/// What somebody saved of [everyKind].
const everySaved = NuvioSavedSettings(
  values: {
    'host': 'one.test',
    'pass': keptHidden,
    'quality': '1080',
    'hd': false,
    'limit': 7,
  },
  passwords: {'pass'},
);

typedef NuvioFormSave = ({
  Map<String, Object?> values,
  Set<String> remove,
  Set<String> form,
});

final class NuvioFormStage {
  NuvioFormStage({
    this.layout = everyKind,
    this.saved = const NuvioSavedSettings(),
    this.fault,
    this.isUnread = false,
    this.isInTheOpen = false,
    this.waits = false,
  });

  /// What the script answers, and what is saved.
  List<NuvioSettingsField> layout;
  NuvioSavedSettings saved;

  /// Why there is no form; null for one.
  ExtensionFailure? fault;
  bool isUnread;
  final bool isInTheOpen;

  /// Whether only the still rows are there.
  bool waits;

  /// How often it was asked: once as it opens, and for each "Retry".
  int asked = 0;

  /// What each save was to write, one that failed among them, and those that
  /// were made anyway.
  final List<NuvioFormSave> saves = [];
  final List<NuvioFormSave> savedAnyway = [];

  /// What a save throws, and what it waits for.
  Object? fails;
  Completer<void>? holds;

  NuvioFormPart get _part {
    const none = SkyStreamFormValues(preferences: {});
    if (waits) {
      return (
        form: const SkyStreamForm(version: 0),
        values: none,
        more: const FormMore(),
      );
    }
    if (fault case final fault?) {
      return (
        form: SkyStreamForm(version: 0, fault: fault),
        values: none,
        more: FormMore(isUnread: isUnread),
      );
    }
    return nuvioFormPartOf(layout, saved, isInTheOpen: isInTheOpen);
  }

  ExtensionForm _formOf(bool runs) {
    final (:form, :values, :more) = _part;
    return ExtensionForm(
      id: scraperId,
      form: runs ? form : const SkyStreamForm(version: 0),
      values: values,
      asksScript: runs,
      more: more,
    );
  }

  List<Override> overrides({required bool runs}) => [
    extensionFormProvider.overrideWith((ref, id) {
      asked++;
      return Stream.multi((reader) => reader.add(_formOf(runs)));
    }),
    saveExtensionFormProvider.overrideWith(
      (ref) => (opened, edits) async {
        saves.add(nuvioSaveOf(opened.form, opened.more!, edits));
        await holds?.future;
        if (fails case final error?) throw error;
        return true;
      },
    ),
  ];

  /// The save that the page is given when the protected storage doesn't answer.
  FormKeyShut get keyShut => FormKeyShut(
    anyway: (opened, edits) async {
      savedAnyway.add(nuvioSaveOf(opened.form, opened.more!, edits));
      return true;
    },
  );
}

/// Puts a button on the page and opens the form of [stage] with it, with a
/// finger, or on a [preset] with a remote by OK.
Future<HubStage> openNuvioForm(
  WidgetTester tester,
  NuvioFormStage stage, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double textScale = 1,
  Locale? locale,
  SafeStartDecision decision = SafeStartDecision.normal,
}) async {
  final hub = HubStage(shelf: shelfOf());
  await pumpHub(
    tester,
    hub,
    preset: preset,
    textScale: textScale,
    locale: locale,
    decision: decision,
    more: stage.overrides(runs: !decision.skipExtensions),
    page: const _Opener(),
  );
  if (preset.isTv) {
    final page = tester.element(find.byType(_Opener));
    InputModalityScope.revealFocus(page);
    FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), openerStop);
    await tester.pump();
    await press(tester, 'O');
  } else {
    await tester.tap(hubStop(openerStop));
  }
  await settle(tester);
  return hub;
}

class _Opener extends StatelessWidget {
  const _Opener();

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: 'test',
    kind: FocusGroupKind.list,
    child: Center(
      child: NfButton(
        label: 'Open',
        stopId: openerStop,
        order: 0,
        onPressed: () => unawaited(
          openExtensionForm(
            context,
            hub: formHub,
            id: scraperId,
            name: 'Made up site',
            version: '1.2.0',
          ),
        ),
      ),
    ),
  );
}
