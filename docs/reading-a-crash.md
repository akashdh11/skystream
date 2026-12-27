# Reading a crash

Our builds are made with `--split-debug-info`: it saves memory on small devices. A stack trace in the app's log or in a report then has addresses where the names of functions and files would be:

```
os: android arch: arm64 comp: yes sim: no
build_id: '00112233445566778899aabbccddeeff'
    #00 abs 0000007a10a4c1d8 virt 0000000000a4c1d8 _kDartSnapshotText+0x3ec1d8
```

The names lie in the build's symbol files. To read such a trace:

1. **Get the symbols of the same version.** The report's first lines name the version. Take `skystream-symbols-v<version>.tar.xz` from that release and unpack it. A preview build's symbols are among its workflow run's artifacts, for seven days.
2. **Pick the file for the device.** The trace's `os` and `arch` say which:

   | `os` | `arch` | File |
   |:-----|:-------|:-----|
   | android | arm64 | `app.android-arm64.symbols` |
   | android | arm | `app.android-arm.symbols` |
   | android | x64 | `app.android-x64.symbols` |
   | ios | arm64 | `app.ios-arm64.symbols` |
   | macos | arm64 | `app.darwin-arm64.symbols` |
   | macos | x64 | `app.darwin-x86_64.symbols` |
   | windows | x64 | `app.windows-x64.symbols` |
   | linux | x64 | `app.linux-x64.symbols` |
   | linux | arm64 | `app.linux-arm64.symbols` |

3. **Copy the trace into a file,** from the line `*** *** ***` to its last `#` line, and run:

   ```bash
   dart pub global activate native_stack_traces 0.7.3
   dart pub global run native_stack_traces:decode translate -d app.android-arm64.symbols -i trace.txt
   ```

   The first line is needed once. It is the Dart team's own reader, the one inside `flutter symbolize`. Flutter 3.50.4 has an older version of it, which can't read our builds and says "Cannot locate isolate instructions section in snapshot". After an update of Flutter, try `flutter symbolize -d app.android-arm64.symbols -i trace.txt` first.

The files belong to one build only: those of another version, or of a build you made yourself, give wrong names or none. The trace's `build_id` settles a doubt for Android and Linux: `file app.android-arm64.symbols` prints the same one.

A line that starts with `at`, such as `at a.b.C.d(C.kt:12)`, comes from Java or Kotlin code. It needs no symbols.
