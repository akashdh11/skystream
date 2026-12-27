import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/common/settings/settings.dart' show SettingsTree;
import 'package:skystream/features/settings/settings.dart' show SettingsNote;

part 'settings_tree_provider.g.dart';

/// All of Settings, for the route table, which hands it to the screens, and for
/// the router's redirect, which asks it where an address leads.
///
/// The tree and its rows are made when this is first read, so nothing reads it
/// before Settings opens ([appSettings]). A test puts a tree of its own here.
@Riverpod(keepAlive: true)
SettingsTree settingsTree(Ref ref) => appSettings;

/// What the app leaves for Settings when it opens one of its pages from
/// elsewhere: the app's navigator writes it, and the route table hands it to the
/// screen.
@Riverpod(keepAlive: true)
Raw<SettingsNote> settingsNote(Ref ref) {
  final note = SettingsNote();
  ref.onDispose(note.dispose);
  return note;
}
