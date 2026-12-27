# Contributing to SkyStream

First off, thank you for considering contributing to SkyStream! It's people like you who make SkyStream a better tool for everyone.

This guide will help you get started with setting up the project on your local machine and understanding the development workflow.

---

## 🛠️ Getting Started

### Prerequisites

To build SkyStream from source, you need the following installed on your machine:

1.  **Flutter SDK**: Version `3.50.4`, the one that our checks and releases use.
    - [Download Flutter](https://docs.flutter.dev/install/archive)
2.  **Dart SDK**: Included with Flutter.
3.  **Git**: For version control.
4.  **IDE**: We recommend [VS Code](https://code.visualstudio.com/) or [Android Studio](https://developer.android.com/studio) with the Flutter and Dart plugins.
5.  **A JDK 17 or newer** for desktop builds (Windows and Linux need one anyway, for `package:jni`). CloudStream extensions run on Java there; see step 4 below.

### Installation & Setup

1.  **Clone the repository**:
    ```bash
    git clone https://github.com/akashdh11/skystream.git
    cd skystream
    ```

2.  **Install dependencies**:
    ```bash
    flutter pub get
    ```

3.  **Generate Code**:
    SkyStream uses the `intl` package for internationalization, and Riverpod and other code generators. Since generated files are not tracked in Git, you must run this command after cloning or pulling changes. It runs `flutter gen-l10n`, which makes the localization classes from our `.arb` files, `tool/texts.dart`, which writes the same texts as the app loads them, one language at a time, then build_runner for the app and every package in the workspace:
    ```bash
    dart run tool/codegen.dart
    ```
    *Tip: Use `dart run build_runner watch --workspace` to automatically regenerate code when you save changes.*

    The exceptions are the Pigeon bindings of the challenge browser (`packages/challenge_browser`) and of the player's Android and Apple engines (`packages/sky_player_platform_interface`): each Dart file and its native counterparts are committed together, so they always match. After changing `pigeons/messages.dart` in one of the two, regenerate all its files from that package's folder:
    ```bash
    dart run pigeon --input pigeons/messages.dart
    ```
    The player's Dart file is then formatted, or its test fails: `dart format lib/src/pigeon/messages.g.dart`.

4.  **Desktop only: bundle CloudStream's Java runtime**:
    CloudStream extensions run on Java on macOS, Windows and Linux. This links a trimmed runtime from your JDK into the build, as the release workflows do, so the app needs no Java on the machine it runs on. Without it, the app uses the Java installed on the machine (17 or newer, Android Studio's included). See `packages/cs3_engine/BUILD_INSTRUCTIONS.md`.
    ```bash
    dart run packages/cs3_engine/tool/build_runtime.dart
    ```

5.  **Windows and Linux only: get libmpv**:
    There the player is mpv, in a library of our own that isn't in Git. This fetches the one our workflow built (it needs `gh auth login`); `packages/sky_player_mpv/README.md` says how to build it. Without it, a build warns, and films play only on a Linux with mpv 0.42 or newer.
    ```bash
    packages/sky_player_mpv/tool/fetch_libmpv.sh
    ```

6.  **Run the app**:
    Ensure you have an emulator running or a physical device connected. Run the preview channel, which installs beside a released SkyStream and keeps its own data:
    ```bash
    flutter run --flavor preview
    ```
    This works on every platform, desktops included. A build that names no channel fails: Android, iOS and macOS need a flavor, and on Windows and Linux CMake stops a build that has neither `--flavor` nor `--dart-define=SKYSTREAM_CHANNEL`. CI and the release workflows also pass `--dart-define=SKYSTREAM_CHANNEL=preview` or `=production`, with the matching flavor where the platform has one. Only releases use `--flavor production` or `SKYSTREAM_CHANNEL=production`.

    *After pulling the flavor change into an existing checkout, delete `ios/Pods` and `macos/Pods` once: stale unflavored Pods xcconfigs would override the flavored ones.*

---

## 📂 Project Structure

The app is split by feature, over packages that know nothing of the app:

-   `lib/app/`: Start-up, the window, the shell with its tabs, routes, and what a reset clears.
-   `lib/features/`: One folder for each part of the app (Home, Search, Library, the player, ...), split into `presentation`, `application`, `domain` and `data` where it needs them. A feature uses another one only through its barrel file (`lib/features/home/home.dart`).
-   `lib/common/`: What several features share: the data's providers, extensions, artwork, downloads, tracking.
-   `lib/core/`: Older shared code: network, the local proxy, site checks. It gets smaller, and new code goes elsewhere.
-   `lib/l10n/`: All localization files (`.arb`).
-   `packages/`: `nightfall` (the design system), `sky_core`, `sky_net`, `sky_data` (the database, and the import of version 2's data), `sky_extensions`, `sky_downloads`, the player's engines (`sky_player_*`), and plugins the app keeps a copy of.
-   `assets/`: Static assets like images and bundled icons.

`test/architecture/` holds the app to these layers: a wrong import fails there with the reason.

---

## 💻 Development Workflow

### Coding Standards

We use `flutter_lints` and some additional rules to ensure code quality. Before submitting a Pull Request, please ensure:

-   **The check**: `tool/check.sh` is the check before review. It runs codegen, the format check over new code, `flutter analyze`, and the tests of the app and of the workspace packages (the `workspace:` list in `pubspec.yaml`) and of `device_levels`; the other kept packages under `packages/` keep their own tests.
-   **Linting**: Run `flutter analyze` to check for issues.
-   **Formatting**: Run `dart format` on the files you add or change, which is what `tool/check.sh` checks. Not `dart format .`: that would also reformat the legacy and player files.
-   **Best Practices**:
    -   Use `const` constructors where possible.
    -   Avoid using `print()` for debugging; use a logging framework or `debugPrint`.
    -   Keep UI components modular and reusable.
    -   Follow [Riverpod](https://riverpod.dev) best practices for state management.

### Branching & Pull Requests

1.  **Create a branch**: Use a descriptive name like `feat/new-ui-element` or `fix/search-bug`.
2.  **Commit often**: Keep your commits small and descriptive.
3.  **Pull Request**: Provide a clear description of what your changes do and reference any related issues.

---

## 🐞 Issues & Community

If you find a bug or have a feature request, please use our community channels:

-   **GitHub Issues**: [Open an issue here](https://github.com/akashdh11/skystream/issues). This is our primary tracker for bugs and technical tasks.
-   **Discord server**: Join the discussion on [Discord](https://discord.gg/73XGA8Mxn9).
-   **Telegram Channel**: Stay updated via [Telegram](https://t.me/+Ez5Vsv2pUUFjZmNl).

Please check for existing issues before creating a new one to avoid duplicates.

---

## 📖 Other Guides

-   **[CONTRIBUTING_TRANSLATIONS.md](CONTRIBUTING_TRANSLATIONS.md)**: specifically for helping with app translations (over 40 languages supported!).
-   **[Extension guide](https://github.com/akashdh11/skystream-tools/blob/main/DEVELOPER.md)**: for making and publishing your own SkyStream extensions.
-   **[reading-a-crash.md](reading-a-crash.md)**: how to read the crash of a released app.

---

Thank you for contributing! 🚀
