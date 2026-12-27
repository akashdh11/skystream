// The form of an extension's own settings in a test's hands (plan 6D-3): what
// is known of them comes when the test says it, and a save is written down.
//
// The extension, its sites and all that is stored are made up. The values that
// stand for passwords are here and nowhere else: a test compares them with
// `isTrue`, so that one that fails says no value.
import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press;
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';

import '../domain/support/hub_shelf.dart';
import 'hub_fakes.dart';
import 'hub_pump.dart';

const String storedHidden = 'zq7731-stored';
const String typedHidden = 'zq7731-typed';
const String typedPlain = 'zq7731-plain';

/// The extension whose form it is.
final ExtensionId formId = idOf('site');

/// What a provider's switch is stored under, before the provider's id.
const String providerSwitch = '_provider_enabled_';

/// The form's group, and what its stops start with.
const String formGroup = '$hubGroup.form';

/// The stop of the row at [place], of its switch [k] where it has several.
String fieldStop(int place, [int? k]) =>
    '$formGroup.field-$place${k == null ? '' : '.$k'}';

const String saveStop = '$formGroup.save';
const String closeStop = '$formGroup.close';
const String againStop = '$formGroup.again';

/// What opens the form in these tests.
const String openerStop = 'test.open';

const textField = SkyStreamField(
  key: 'user',
  title: 'Account name',
  type: SkyStreamSettingType.text,
  description: 'The name you sign in with.',
);
const hiddenField = SkyStreamField(
  key: 'pass',
  title: 'Account code',
  type: SkyStreamSettingType.text,
  isPassword: true,
);
const toggleField = SkyStreamField(
  key: 'hd',
  title: 'Only in HD',
  type: SkyStreamSettingType.toggle,
  description: 'Leaves out what is worse.',
  defaultValue: 'false',
);
const selectField = SkyStreamField(
  key: 'quality',
  title: 'Quality',
  type: SkyStreamSettingType.select,
  defaultValue: 'auto',
  options: [
    SkyStreamSettingOption(label: 'Automatic', value: 'auto'),
    SkyStreamSettingOption(label: 'Full HD', value: '1080'),
    SkyStreamSettingOption(label: 'Small', value: '480'),
  ],
);
const urlField = SkyStreamField(
  key: 'mirror',
  title: 'Mirror',
  type: SkyStreamSettingType.url,
);
const groupField = SkyStreamField(
  key: 'audio',
  title: 'Audio',
  type: SkyStreamSettingType.toggleGroup,
  description: 'What it looks for.',
  options: [
    SkyStreamSettingOption(label: 'Hindi', value: 'hi', defaultValue: 'true'),
    SkyStreamSettingOption(label: 'English', value: 'en'),
  ],
);

/// One of each kind, in this order: they are the rows 0 to 5.
const everyField = [
  textField,
  hiddenField,
  toggleField,
  selectField,
  urlField,
  groupField,
];

const twoProviders = [
  SkyStreamSubProvider(id: 'films', name: 'Films'),
  SkyStreamSubProvider(id: 'shows', name: 'Shows'),
];

const twoAddresses = [
  SkyStreamDomain(name: 'Second', url: 'https://second.test'),
  SkyStreamDomain(name: 'Third', url: 'https://third.test'),
];

/// A form as it is known when nothing is to come any more.
SkyStreamForm wholeForm({
  List<SkyStreamField> fields = const [],
  List<SkyStreamSubProvider> providers = const [],
  List<SkyStreamDomain> domains = const [],
}) => SkyStreamForm(
  version: 3,
  fields: fields,
  providers: providers,
  domains: domains,
  ownAddress: 'https://own.test',
  hasOneProvider: providers.isEmpty,
  complete: true,
);

/// The part of it that the manifest has, before the script has said its own.
SkyStreamForm firstPart({
  List<SkyStreamField> fields = const [],
  List<SkyStreamSubProvider> providers = const [],
  List<SkyStreamDomain> domains = const [],
}) => SkyStreamForm(
  version: 3,
  fields: fields,
  providers: providers,
  domains: domains,
  ownAddress: 'https://own.test',
  hasOneProvider: providers.isEmpty,
);

/// What is known of the settings, and what was saved of them.
final class FormStage {
  FormStage(
    this.first, {
    this.stored = const {},
    this.address,
    this.asksScript = true,
    this.isOff = false,
    this.isLeftAlone = false,
  });

  /// What is known each time it is asked, at once; null for nothing.
  final SkyStreamForm? first;

  /// What is stored as it opens.
  final Map<String, String> stored;
  final String? address;

  /// Whether it runs, from the next time it is asked.
  bool asksScript;
  final bool isOff;
  final bool isLeftAlone;

  /// Whether a save that went through has an open form read anew, as the app's
  /// does.
  bool readsAnew = false;

  /// How often it was asked: once as it opens, and for each "Try again".
  int asked = 0;

  /// What each save was to write, one that failed among them.
  final List<SkyStreamFormSave> saves = [];

  /// What a save throws, and what it waits for.
  Object? fails;
  Completer<void>? holds;

  final List<MultiStreamController<ExtensionForm>> _readers = [];

  SkyStreamFormValues get _values =>
      SkyStreamFormValues(preferences: stored, address: address);

  void says(SkyStreamForm form) {
    for (final reader in [..._readers]) {
      reader.add(_of(form));
    }
  }

  void breaks() {
    for (final reader in [..._readers]) {
      reader.addError(StateError('the database is shut'));
    }
  }

  ExtensionForm _of(SkyStreamForm form) => ExtensionForm(
    id: formId,
    form: form,
    values: _values,
    asksScript: asksScript,
    isOff: isOff,
    isLeftAlone: isLeftAlone,
  );

  List<Override> get overrides => [
    extensionFormProvider.overrideWith((ref, id) {
      asked++;
      return Stream.multi((reader) {
        _readers.add(reader);
        reader.onCancel = () => _readers.remove(reader);
        if (first case final first?) reader.add(_of(first));
      });
    }),
    saveExtensionFormProvider.overrideWith(
      (ref) => (opened, edits) async {
        final save = opened.values.changesOf(opened.form, edits);
        saves.add(save);
        await holds?.future;
        if (fails case final error?) throw error;
        if (readsAnew) ref.invalidate(extensionFormProvider(opened.id));
        return !save.isEmpty;
      },
    ),
  ];
}

/// Puts a button on the page and opens the form of [stage] with it, with a
/// finger, or on a [preset] with a remote or keys, by OK.
Future<HubStage> openForm(
  WidgetTester tester,
  FormStage stage, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double textScale = 1,
  Locale? locale,
  SafeStartDecision decision = SafeStartDecision.normal,
  bool byKeys = false,
}) async {
  final hub = HubStage(shelf: shelfOf());
  await pumpHub(
    tester,
    hub,
    preset: preset,
    textScale: textScale,
    locale: locale,
    decision: decision,
    more: stage.overrides,
    page: const _Opener(),
  );
  if (byKeys || preset.isTv) {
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
            hub: HubSystem.skystream,
            id: formId,
            name: 'Made-up site',
            version: '3',
          ),
        ),
      ),
    ),
  );
}

/// Lets what moves come to rest, but for a still row and a spinner, which never
/// do.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

bool get formIsOpen => find.byType(ExtensionFormView).evaluate().isNotEmpty;

/// What is typed in the field at [place].
TextEditingController typedIn(WidgetTester tester, int place, {String? stop}) =>
    tester
        .widget<EditableText>(
          find.descendant(
            of: hubStop(stop ?? fieldStop(place)),
            matching: find.byType(EditableText),
          ),
        )
        .controller;

/// Types [text] into the field at [place], with a finger.
Future<void> typeIn(
  WidgetTester tester,
  int place,
  String text, {
  String? stop,
}) async {
  final field = find.descendant(
    of: hubStop(stop ?? fieldStop(place)),
    matching: find.byType(EditableText),
  );
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> tapStop(WidgetTester tester, String stop) async {
  await tester.tap(hubStop(stop));
  await settle(tester);
}

/// Every word a screen reader can say of the whole screen.
String spoken(WidgetTester tester) {
  final words = StringBuffer();
  bool visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    words.writeAll([
      data.label,
      data.value,
      data.increasedValue,
      data.decreasedValue,
      data.hint,
      data.tooltip,
      data.identifier,
    ], '\n');
    node.visitChildren(visit);
    return true;
  }

  visit(
    tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return words.toString();
}
