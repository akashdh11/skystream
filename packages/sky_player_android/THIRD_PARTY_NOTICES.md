# Third-party notices

What an app gets with `sky_player_android` beside this package's own code: which
version, under which licence, and where the source code is. The licence texts are
in `LICENSE`, under the names of the column "Part". Flutter puts them on the
app's licence page by itself.

As a whole it is under the **GPL-3.0**, as SkyStream is.

## Copied code

| Part | Version | Source | Licence |
| --- | --- | --- | --- |
| CloudStream | commit `a28e6468` | https://github.com/recloudstream/cloudstream | GPL-3.0 |
| AndroidX Media3 | 1.11.1, its Matroska extractor | https://github.com/androidx/media | Apache-2.0 |

`android/src/main/kotlin/dev/akash/skyplayer/cs3/FORK.md` has each file, and each
difference with its reason.

## Native libraries

All come in NextLib's archive, `io.github.anilbeesetti:nextlib-media3ext`, as its
author builds them, and are used as they are.

| Part | In | Version | Source | Licence |
| --- | --- | --- | --- | --- |
| FFmpeg | `libavcodec`, `libavformat`, `libavutil`, `libswresample`, `libswscale` | 9.0.1 | https://ffmpeg.org | LGPL-3.0-or-later |
| dav1d | `libavcodec` | 1.5.4 | https://code.videolan.org/videolan/dav1d | BSD-2-Clause |
| Mbed TLS | `libavformat` | 3.6.7 | https://github.com/Mbed-TLS/mbedtls | Apache-2.0 (or GPL-2.0-or-later) |
| libass | `libass` | 0.17.5 | https://github.com/libass/libass | ISC |
| FreeType | `libass` | 2.14.1 | https://freetype.org | FTL (or GPL-2.0) |
| HarfBuzz | `libass` | 14.4.0 | https://github.com/harfbuzz/harfbuzz | MIT (old style) |
| FriBidi | `libass` | 1.0.16 | https://github.com/fribidi/fribidi | LGPL-2.1-or-later |
| Fontconfig | `libass` | 2.16.0 | https://www.freedesktop.org/wiki/Software/fontconfig | MIT-like |
| Expat | `libass` | 2.8.4 | https://libexpat.github.io | MIT |
| libunibreak | `libass` | 7.0 | https://github.com/adah1972/libunibreak | Zlib |
| libc++, libc++abi, compiler-rt | `libmedia3ext` | of the NDK 25.2.9519653 | https://llvm.org | Apache-2.0 with LLVM exceptions |

One more, `libskyold`, is built by us, and its files are in this repository
(`android/src/main/jniLibs`). It has FFmpeg's decoders for old formats
of pictures and sound, the lines that calculate in its deinterlacer `bwdif`, and
nothing else of FFmpeg.
`tool/old_formats/build.sh` has the version, the archive's checksum and all
settings; the source is FFmpeg's own release, unchanged.

| Part | In | Version | Source | Licence |
| --- | --- | --- | --- | --- |
| FFmpeg | `libskyold` | 9.1 | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz | LGPL-2.1-or-later |

## Java and Kotlin

What Gradle takes for this package, by the Maven group. An app with other
plugins may get a newer version of one. `tool/check_notices.py` writes this table,
and `tool/check.sh` fails where it isn't true any more or where a library has no
licence here.

| Part | Group | Version | Source | Licence |
| --- | --- | --- | --- | --- |
| AndroidX | `androidx.activity` | 1.8.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.annotation` | 1.11.0, 1.4.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.arch.core` | 2.2.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.collection` | 1.2.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.concurrent` | 1.2.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.core` | 1.13.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.customview` | 1.0.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.exifinterface` | 1.4.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.fragment` | 1.7.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.interpolator` | 1.0.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.lifecycle` | 2.8.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.loader` | 1.0.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.media` | 1.7.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.profileinstaller` | 1.3.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.recyclerview` | 1.3.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.savedstate` | 1.2.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.startup` | 1.2.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.tracing` | 1.2.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.versionedparcelable` | 1.1.1 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.viewpager` | 1.0.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.window.extensions.core` | 1.0.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX | `androidx.window` | 1.2.0 | https://github.com/androidx/androidx | Apache-2.0 |
| AndroidX Media3 | `androidx.media3` | 1.11.1 | https://github.com/androidx/media | Apache-2.0 |
| Cronet | `org.chromium.net` | 143.7445.0 | https://chromium.googlesource.com/chromium/src | BSD-3-Clause |
| Error Prone | `com.google.errorprone` | 2.51.0 | https://github.com/google/error-prone | Apache-2.0 |
| Guava | `com.google.guava` | 1.0.2, 33.3.1-android, 9999.0-empty-to-avoid-conflict-with-guava | https://github.com/google/guava | Apache-2.0 |
| JetBrains annotations | `org.jetbrains` | 23.0.0 | https://github.com/JetBrains/java-annotations | Apache-2.0 |
| JSpecify | `org.jspecify` | 1.0.0 | https://github.com/jspecify/jspecify | Apache-2.0 |
| JSR 305 | `com.google.code.findbugs` | 3.0.2 | https://github.com/findbugsproject/findbugs | Apache-2.0 |
| juniversalchardet | `com.github.albfernandez` | 2.5.2 | https://github.com/albfernandez/juniversalchardet | GPL-3.0 (or MPL-1.1, LGPL-3.0) |
| Kotlin | `org.jetbrains.kotlin` | 2.4.20 | https://github.com/JetBrains/kotlin | Apache-2.0 |
| kotlinx.coroutines | `org.jetbrains.kotlinx` | 1.9.0 | https://github.com/Kotlin/kotlinx.coroutines | Apache-2.0 |
| NextLib | `io.github.anilbeesetti` | 1.11.1-0.19.0 | https://github.com/anilbeesetti/nextlib | GPL-3.0 |
| OkHttp | `com.squareup.okhttp3` | 5.5.1 | https://github.com/square/okhttp | Apache-2.0; MPL-2.0 for its list of public suffixes |
| Okio | `com.squareup.okio` | 3.18.2 | https://github.com/square/okio | Apache-2.0 |
| Protocol Buffers | `com.google.protobuf` | 3.22.3 | https://github.com/protocolbuffers/protobuf | BSD-3-Clause |
| ReLinker | `com.getkeepsafe.relinker` | 1.4.5 | https://github.com/KeepSafe/ReLinker | Apache-2.0 |
