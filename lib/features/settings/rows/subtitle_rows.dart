import 'package:flutter/widgets.dart' show BuildContext, Color, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Provider, ProviderListenableSelect;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show SubtitleStyleField;
import 'package:skystream/common/player/player_row_facts.dart'
    show playerRowFactsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show
        PlayerSettings,
        SubtitleDefault,
        SubtitleFont,
        SubtitleOutline,
        kSubtitleEncodings,
        kSubtitleRaises,
        kSubtitleTextOpacities,
        playerSettingsProvider;
import 'package:skystream/features/settings/presentation/setting_saver.dart'
    show settingSaver;
import 'package:skystream/features/settings/rows/player_setting_value.dart';
import 'package:skystream/features/settings/rows/subtitle_choices.dart';

/// Whether a row shows by what of a subtitle's looks the player can change.
SettingsCondition _with(SubtitleStyleField field) =>
    (scope) =>
        scope.watch(playerRowFactsProvider).subtitleStyle.contains(field);

/// What draws the preview over the slider of a row that has one.
typedef SubtitlePreviewBuilder = Widget Function(BuildContext context);

/// Subtitles: whether a video starts with one.
final subtitleDefaultRow = ChoiceRow<SubtitleDefault>(
  id: 'subtitles.default',
  icon: NfIcons.captions,
  title: (l10n) => l10n.subtitleDefault,
  value: PlayerSettingValue(
    'player_subtitle_default',
    of: (settings) => settings.subtitleDefault,
    save: (settings, value) => settings.setSubtitleDefault(value),
  ),
  options: [
    SettingsOption(
      SubtitleDefault.auto,
      (l10n) => l10n.subtitleDefaultAuto,
      line: (l10n, _) => l10n.subtitleDefaultAutoDetail,
    ),
    SettingsOption(
      SubtitleDefault.off,
      (l10n) => l10n.off,
      line: (l10n, _) => l10n.subtitleDefaultOffDetail,
    ),
  ],
);

// Appearance.

/// Subtitles: how large they are.
RangeRow subtitleSizeRow({required SubtitlePreviewBuilder preview}) => RangeRow(
  id: 'subtitles.size',
  icon: NfIcons.textSize,
  title: (l10n) => l10n.textSize,
  shownWhen: _with(SubtitleStyleField.fontScale),
  value: _size,
  min: 10,
  max: 80,
  step: 1,
  heldStep: 4,
  describe: (_, size) => '$size',
  preview: preview,
);

final _size = PlayerSettingValue<int>(
  'player_sub_size',
  of: (settings) => settings.subtitleSize.round(),
  save: (settings, size) => settings.setSubtitleSize(size.toDouble()),
);

/// Subtitles: the colour of their letters.
final subtitleColourRow = ChoiceRow<int>(
  id: 'subtitles.colour',
  icon: NfIcons.contrast,
  title: (l10n) => l10n.subtitleTextColour,
  shownWhen: _with(SubtitleStyleField.textColor),
  value: _colour,
  options: [
    for (final colour in kSubtitleTextColors)
      SettingsOption(
        colour,
        (l10n) => subtitleColorLabel(l10n, colour),
        swatch: Color(colour),
      ),
  ],
  other: subtitleColorLabel,
  otherSwatch: Color.new,
  onTv: OnTv.loop,
);

final _colour = PlayerSettingValue<int>(
  'player_sub_color',
  of: (settings) => _opaque(settings.subtitleColor),
  save: (settings, colour) => settings.setSubtitleColor(colour),
);

/// [colour] without the opacity it is stored with, which no player draws: that
/// is a setting of its own.
int _opaque(int colour) => 0xFF000000 | colour;

/// Subtitles: the colour of the box behind them, or none (Ruling 6B-R6).
final subtitleBackgroundRow = ChoiceRow<int?>(
  id: 'subtitles.background',
  icon: NfIcons.layers,
  title: (l10n) => l10n.background,
  shownWhen: _with(SubtitleStyleField.background),
  value: _background,
  options: [
    SettingsOption(null, (l10n) => l10n.off),
    for (final colour in kSubtitleBackgroundColors)
      SettingsOption(
        colour,
        (l10n) => subtitleColorLabel(l10n, colour),
        swatch: Color(colour),
      ),
  ],
  other: (l10n, colour) => subtitleColorLabel(l10n, colour!),
  otherSwatch: (colour) => colour == null ? null : Color(colour),
  onTv: OnTv.loop,
);

const _background = _SubtitleBackground();

/// The box behind the subtitles: its colour, or null for none.
///
/// It is stored as a colour and an opacity, and no opacity means no box. So
/// "Off" keeps the colour, and a colour picked while it is off comes at the
/// opacity of a fresh install.
final class _SubtitleBackground extends SettingValue<int?> {
  const _SubtitleBackground();

  static int? _of(PlayerSettings settings) =>
      PlayerSettings.isBox(settings.subtitleBackgroundOpacity)
      ? _opaque(settings.subtitleBackgroundColor)
      : null;

  @override
  ProviderListenable<int?> get current => playerSettingsProvider.select(
    (settings) => _of(settings.value ?? const PlayerSettings()),
  );

  @override
  int? get initial => _of(const PlayerSettings());

  @override
  Set<String> get names => const {'player_sub_bg', _backgroundOpacityName};

  @override
  Set<String> get shared => const {_backgroundOpacityName};

  @override
  Future<void> save(SettingsReader read, int? value) {
    final settings =
        read(playerSettingsProvider).value ?? const PlayerSettings();
    return read(playerSettingsProvider.notifier).setSubtitleBackground(
      value ?? settings.subtitleBackgroundColor,
      value == null ? 0 : _boxPercentOf(settings) / 100,
    );
  }
}

/// Subtitles: how opaque that box is, while there is one.
RangeRow subtitleBackgroundOpacityRow({
  required SubtitlePreviewBuilder preview,
}) => RangeRow(
  id: 'subtitles.background-opacity',
  icon: NfIcons.gradient,
  title: (l10n) => l10n.subtitleBackgroundOpacity,
  shownWhen: (scope) =>
      _with(SubtitleStyleField.background)(scope) &&
      scope.watch(_background.shown.select((colour) => colour != null)),
  value: _backgroundOpacity,
  min: 10,
  max: 100,
  // So that a fresh install's 75 can be set again.
  step: 5,
  heldStep: 10,
  describe: (l10n, percent) => l10n.subtitlePercent(percent),
  preview: preview,
);

const _backgroundOpacityName = 'player_sub_bg_opacity';

final _backgroundOpacity = PlayerSettingValue<int>(
  _backgroundOpacityName,
  isShared: true,
  of: _boxPercentOf,
  save: (settings, percent) =>
      settings.setSubtitleBackgroundOpacity(percent / 100),
);

/// The opacity of the box in percent, or the one that it gets once there is one.
int _boxPercentOf(PlayerSettings settings) {
  final percent = _percentOf(settings.subtitleBackgroundOpacity);
  return percent > 0
      ? percent
      : _percentOf(const PlayerSettings().subtitleBackgroundOpacity);
}

int _percentOf(double opacity) => (opacity.clamp(0.0, 1.0) * 100).round();

/// Subtitles: how heavily their letters are outlined.
final subtitleOutlineRow = ChoiceRow<SubtitleOutline>(
  id: 'subtitles.outline',
  icon: NfIcons.outline,
  title: (l10n) => l10n.subtitleOutline,
  shownWhen: _with(SubtitleStyleField.edge),
  value: _outline,
  options: [
    for (final outline in SubtitleOutline.values)
      SettingsOption(outline, (l10n) => subtitleOutlineLabel(l10n, outline)),
  ],
  onTv: OnTv.steps,
  picked: _chosenOutline,
);

final _outline = PlayerSettingValue<SubtitleOutline>(
  'player_sub_outline',
  of: (settings) => settings.subtitleOutline,
  save: (settings, outline) => settings.setSubtitleOutline(outline),
);

/// The outline as it is stored: null while nobody has chosen one.
const _chosenOutline = PrefValue(PrefKeys.playerSubOutline);

/// Subtitles: how far over the bottom of the picture they stand.
final subtitlePositionRow = ChoiceRow<double>(
  id: 'subtitles.position',
  icon: NfIcons.raise,
  title: (l10n) => l10n.subtitlePosition,
  shownWhen: _with(SubtitleStyleField.bottomOffset),
  value: _raise,
  options: [
    for (final raise in kSubtitleRaises)
      SettingsOption(raise, (l10n) => subtitlePositionLabel(l10n, raise)),
  ],
  other: subtitlePositionLabel,
  onTv: OnTv.steps,
);

final _raise = PlayerSettingValue<double>(
  'player_sub_raise',
  of: (settings) => settings.subtitleRaise,
  save: (settings, raise) => settings.setSubtitleRaise(raise),
);

/// Subtitles: whether they are bold.
final subtitleBoldRow = SwitchRow(
  id: 'subtitles.bold',
  icon: NfIcons.bold,
  title: (l10n) => l10n.subtitleBold,
  shownWhen: _with(SubtitleStyleField.bold),
  value: _bold,
);

final _bold = PlayerSettingValue<bool>(
  'player_sub_bold',
  of: (settings) => settings.subtitleBold,
  save: (settings, bold) => settings.setSubtitleBold(bold),
);

/// Subtitles: the typeface they are drawn in.
final subtitleFontRow = ChoiceRow<SubtitleFont>(
  id: 'subtitles.font',
  icon: NfIcons.font,
  title: (l10n) => l10n.subtitleFont,
  shownWhen: _with(SubtitleStyleField.fontFamily),
  value: _font,
  options: [
    for (final font in SubtitleFont.values)
      SettingsOption(font, (l10n) => subtitleFontLabel(l10n, font)),
  ],
  onTv: OnTv.loop,
);

final _font = PlayerSettingValue<SubtitleFont>(
  'player_sub_font',
  of: (settings) => settings.subtitleFont,
  save: (settings, font) => settings.setSubtitleFont(font),
);

/// Subtitles: how opaque their letters are.
final subtitleTextOpacityRow = ChoiceRow<double>(
  id: 'subtitles.text-opacity',
  icon: NfIcons.drop,
  title: (l10n) => l10n.subtitleTextOpacity,
  shownWhen: _with(SubtitleStyleField.textColor),
  value: _textOpacity,
  options: [
    for (final opacity in kSubtitleTextOpacities.reversed)
      SettingsOption(opacity, (l10n) => subtitleOpacityLabel(l10n, opacity)),
  ],
  other: subtitleOpacityLabel,
  onTv: OnTv.steps,
);

final _textOpacity = PlayerSettingValue<double>(
  'player_sub_text_opacity',
  of: (settings) => settings.subtitleTextOpacity,
  save: (settings, opacity) => settings.setSubtitleTextOpacity(opacity),
);

/// Subtitles: how a file that isn't Unicode is read. An empty one is Auto.
final subtitleEncodingRow = ChoiceRow<String>(
  id: 'subtitles.encoding',
  icon: NfIcons.translate,
  title: (l10n) => l10n.subtitleEncoding,
  value: PlayerSettingValue(
    'player_sub_encoding',
    of: (settings) => settings.subtitleEncoding,
    save: (settings, encoding) => settings.setSubtitleEncoding(encoding),
  ),
  options: [
    for (final encoding in kSubtitleEncodings)
      SettingsOption(encoding, (l10n) => subtitleEncodingLabel(l10n, encoding)),
  ],
  other: subtitleEncodingLabel,
  onTv: OnTv.loop,
);

/// Subtitles: puts all of the above but the first back to a fresh install's.
final subtitleResetRow = ActionRow(
  id: 'subtitles.reset',
  icon: NfIcons.reset,
  title: (l10n) => l10n.resetSubtitleAppearance,
  line: (l10n, _) => l10n.resetSubtitleAppearanceSubtitle,
  onPressed: (context, _) async => settingSaver(
    context,
    const _FreshAppearance(),
    rowId: 'subtitles.reset',
  )(true),
);

/// Whether the subtitles look as on a fresh install. It can only be set to
/// true.
///
/// It is a setting so that it takes its turn: a value that somebody set just
/// before is saved first, and can't come back after the reset.
final class _FreshAppearance extends SettingValue<bool> {
  const _FreshAppearance();

  /// Whether subtitles with a look of their own are shown in the person's. Its
  /// row is the player's.
  static const _styled = PrefValue(PrefKeys.playerStyledSubtitlesMine);

  static final _isFresh = Provider.autoDispose<bool>((ref) {
    final settings =
        ref.watch(playerSettingsProvider).value ?? const PlayerSettings();
    const fresh = PlayerSettings();
    return ref.watch(_styled.current) == _styled.initial &&
        settings.subtitleSize == fresh.subtitleSize &&
        settings.subtitleColor == fresh.subtitleColor &&
        settings.subtitleBackgroundColor == fresh.subtitleBackgroundColor &&
        settings.subtitleBackgroundOpacity == fresh.subtitleBackgroundOpacity &&
        settings.subtitleOutline == fresh.subtitleOutline &&
        settings.subtitleRaise == fresh.subtitleRaise &&
        settings.subtitleBold == fresh.subtitleBold &&
        settings.subtitleFont == fresh.subtitleFont &&
        settings.subtitleTextOpacity == fresh.subtitleTextOpacity &&
        settings.subtitleEncoding == fresh.subtitleEncoding;
  });

  @override
  ProviderListenable<bool> get current => _isFresh;

  @override
  bool get initial => true;

  @override
  Set<String> get names => {
    'player_sub_size',
    'player_sub_color',
    'player_sub_bg',
    _backgroundOpacityName,
    'player_sub_outline',
    'player_sub_raise',
    'player_sub_bold',
    'player_sub_font',
    'player_sub_text_opacity',
    'player_sub_encoding',
    ..._styled.names,
  };

  @override
  Future<void> save(SettingsReader read, bool value) async {
    await read(playerSettingsProvider.notifier).resetSubtitleSettings();
    await _styled.save(read, _styled.initial);
  }
}

/// The player's settings with the subtitles as Settings shows them now: what is
/// being set, before it is stored, and a fresh install's for everything else.
/// [watch] follows each.
///
/// It is what a preview draws from.
PlayerSettings subtitleSettingsShown(SettingsReader watch) {
  final background = watch(_background.shown);
  final boxOpacity = background == null
      ? 0.0
      : watch(_backgroundOpacity.shown) / 100;
  final outline = watch(_outline.shown);
  // While nobody has chosen a line round the letters, it goes by the box that is
  // shown, and not by the one that is still stored.
  final isUsual =
      watch(_chosenOutline.shown) == null && outline == watch(_outline.current);
  return const PlayerSettings().copyWith(
    subtitleSize: watch(_size.shown).toDouble(),
    subtitleColor: watch(_colour.shown),
    subtitleBackgroundColor: background,
    subtitleBackgroundOpacity: boxOpacity,
    subtitleOutline: isUsual
        ? PlayerSettings.usualOutline(boxOpacity: boxOpacity)
        : outline,
    subtitleRaise: watch(_raise.shown),
    subtitleBold: watch(_bold.shown),
    subtitleFont: watch(_font.shown),
    subtitleTextOpacity: watch(_textOpacity.shown),
  );
}
