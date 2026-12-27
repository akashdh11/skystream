# What released versions left on disk

`v2.0.0`, `v2.7.6` and `v2.9.0` each hold what that version wrote: `support/` is
its data folder (the Hive boxes and one installed extension), `prefs.json` what
it kept in the system's preferences. `../released_test.dart` imports them.

They were written on 2026-12-24 by each tag's own code: its `StorageService`, its
models and its `PluginStorageService`, taken from the tag with `git show` and
changed in their imports alone, with the Hive that all three used (2.2.3), run as
a Flutter test against a folder. So a mistake of ours about v2's shapes shows
here, where boxes that we write ourselves would share it.

What they don't hold, though v2.9.0 stored it too: CloudStream, Nuvio and Stremio
extensions, collections, and what the trackers still had to send. The shapes of
the extension systems are pinned in `test/data/v2_extension_fixture_pin_test.dart`
of the app, recorded from v2's own classes.

Every title, address, name, password and token in them is made up; the
addresses end in `.test`. Don't write these files again by hand: a new release's
folder is made the same way, from its tag.
