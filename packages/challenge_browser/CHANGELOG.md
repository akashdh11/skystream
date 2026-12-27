## 0.1.1

- `showChallengeSheet` no longer throws when the page doesn't say where it is as the sheet opens (`evaluate`'s timeout, seen on the Android TV emulator, or an answer that can't be read): the address waits for the page's next event.
- `tap(x, y)` taps or clicks a hidden page as a person would (Android, macOS, Windows, Linux). `evaluateIsolated` reads a page from an isolated script world (macOS, iOS, Windows, Linux). `capabilities()` and `engineVersion()` say what a platform offers.
- Hidden pages lay out at 1024×768 CSS pixels everywhere (Windows at any display scale), with Android's text at 100% whatever the system font size; a shown page follows the person's.
- English: Windows and Linux set the whole browser to English, and the sheet is in English whatever the app's language. Android's and Apple's pages keep the device's language: their engines take a language only per request, and a language on the first request alone made Cloudflare check again after every clearance.
- Narrow sheets keep room for the page. A phone's puts all buttons but Close and Done under a menu, and is at least 460 dp tall. The dialog of tablets and desktops has every button in sight: Retry and Full screen as icons beside the address, the rest under the page. On Windows and Linux the page lies over the app's window, and a menu opened behind it. The dialog is up to 640 dp tall.
- The focused button shows: a ring round it, and on a TV its colors the other way round.
- A sheet that closes while another app is in front gives the keys back to the app on a desktop: no key reached it any more.
- A person who comes back from another app goes on in the page where they were, on a desktop: it started at its first control again, so a password copied elsewhere went into the wrong field.
- Linux under Wayland shows the page: the engine draws the app's picture over everything else in the window, the page too, so the picture has a hole there. On Windows and Linux the page also follows a dialog that is still growing.
- Linux: Tab enters a page at its first control also when that is in a closed shadow root or in a frame, as the box of Cloudflare's check is. The keyboard started at the page's second control.
- Linux and macOS: Tab to a control in a frame of another site, further down the page, brings it into sight. The page stayed where it was.
- Android: a page whose script never ends no longer keeps all others white. Android runs every page of an app in one process, on one thread; a load that brings nothing for some seconds asks that process, and ends it if it gives no answer. The page is then made anew and loads again. `PageProcess` lets an app that has pages of its own take part. Android 7, and weak devices of Android 8 to 10, have no such process, and nothing changes there.
- Android: a screen reader gets a shown page. It went past the page, from what stands before it to what stands after it.

## 0.1.0

- First version: one page per `ChallengeBrowser` on Android (System WebView), iOS and macOS (WKWebView), Windows (WebView2) and Linux (WebKitGTK 4.1).
- Cookies with their flags, script evaluation, document-start scripts, script messages, in-page requests, request capture.
- `ChallengeBrowserView`: platform views on Android, iOS and macOS; an overlay on Windows and Linux. Keyboard and D-pad focus move into and out of the page.
- `showChallengeSheet`: bottom sheet, dialog or TV full screen, closing by itself once the check clears.
- `evaluate` gives up after a timeout (10 s by default), and `fetchInPage`'s timeout covers sending its script: an engine can fail to answer at all. Windows turns SmartScreen off on pages.
