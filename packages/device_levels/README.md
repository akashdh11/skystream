# device_levels

The device's media volume and the app's screen brightness, 0..1, for the
player's own volume and brightness swipes. Android and iOS only: elsewhere the
calls fail with a `MissingPluginException`, and a desktop's mixer and monitor
stay its own.

- `DeviceVolume.read()`, `write(double level)` and `changes`: the device's
  media volume. Android sets the media stream one step at a time, with no
  system pop-up. A raise that the hearing-safety limit holds back is asked
  again with the system's UI, which shows its confirmation. iOS sets it through
  the system's own volume control; the audio session is activated for that,
  never deactivated, and its category never changed.
- `DeviceVolume.setPlayerShown(bool shown)`: while the player is on screen,
  iOS shows no volume pop-up for the hardware buttons, and on Android the
  buttons move the media volume even while paused.
- `DeviceVolume.isFixed()`: Android's `isVolumeFixed`. Use the player's own
  gain instead where it is true.
- `ScreenBrightness.read()`, `set(double level)` and `reset()`: the app's
  screen brightness, applied at once. On Android it is the app window's (never
  below 0.01); on iOS the system's level is kept and given back on `reset()`
  and while the app is in the background.

A swipe calls these many times a second. Keep one call in flight and send
only the newest value after it, and expect `changes` to report the app's own
writes back a moment later.
