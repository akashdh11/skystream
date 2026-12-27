# sky_player_darwin_example

Plays one address with [`sky_player_darwin`](../):

    flutter run -d macos --dart-define=URL=http://127.0.0.1:8080/film.mp4

AetherEngine plays files on a server. mpv isn't hung in yet, so what only that
one can play fails.

`integration_test/` holds the tests that need a Mac, a simulator or an iPhone.
Each says at its top how to run it. `support/harness.dart` is what they share.
