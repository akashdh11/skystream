"""Compares the libraries that Gradle puts into an app with this package's notices.

It reads what `gradlew -q :sky_player_android:dependencies --configuration
releaseRuntimeClasspath` prints. With `--write` it puts the table into
THIRD_PARTY_NOTICES.md instead of comparing it.
"""

import re
import sys
from pathlib import Path

PACKAGE = Path(__file__).resolve().parent.parent
APACHE = "Apache-2.0"

# By the start of the Maven group: the part's name, where its source is, its
# licence. The licence's text is in LICENSE under the name.
PARTS = {
    "androidx.media3": ("AndroidX Media3", "https://github.com/androidx/media", APACHE),
    "androidx": ("AndroidX", "https://github.com/androidx/androidx", APACHE),
    "com.getkeepsafe.relinker": ("ReLinker", "https://github.com/KeepSafe/ReLinker", APACHE),
    "com.github.albfernandez": (
        "juniversalchardet",
        "https://github.com/albfernandez/juniversalchardet",
        "GPL-3.0 (or MPL-1.1, LGPL-3.0)",
    ),
    "com.google.code.findbugs": ("JSR 305", "https://github.com/findbugsproject/findbugs", APACHE),
    "com.google.errorprone": ("Error Prone", "https://github.com/google/error-prone", APACHE),
    "com.google.guava": ("Guava", "https://github.com/google/guava", APACHE),
    "com.google.protobuf": (
        "Protocol Buffers",
        "https://github.com/protocolbuffers/protobuf",
        "BSD-3-Clause",
    ),
    "com.squareup.okhttp3": (
        "OkHttp",
        "https://github.com/square/okhttp",
        "Apache-2.0; MPL-2.0 for its list of public suffixes",
    ),
    "com.squareup.okio": ("Okio", "https://github.com/square/okio", APACHE),
    "io.github.anilbeesetti": ("NextLib", "https://github.com/anilbeesetti/nextlib", "GPL-3.0"),
    "org.chromium.net": ("Cronet", "https://chromium.googlesource.com/chromium/src", "BSD-3-Clause"),
    "org.jetbrains": (
        "JetBrains annotations",
        "https://github.com/JetBrains/java-annotations",
        APACHE,
    ),
    "org.jetbrains.kotlin": ("Kotlin", "https://github.com/JetBrains/kotlin", APACHE),
    "org.jetbrains.kotlinx": (
        "kotlinx.coroutines",
        "https://github.com/Kotlin/kotlinx.coroutines",
        APACHE,
    ),
    "org.jspecify": ("JSpecify", "https://github.com/jspecify/jspecify", APACHE),
}

# Flutter's own engine is on the licence page by itself.
FLUTTER = "io.flutter"

LINE = re.compile(
    r"[ |]*[+\\]--- (?P<group>[^:\s]+):[^:\s]+(?::(?:\{[^}]*\}|(?P<asked>[^\s{]+)))?"
    r"(?: -> (?P<taken>\S+))?(?: \((?P<note>[*cn])\))?$"
)
HEAD = "| Part | Group | Version | Source | Licence |\n| --- | --- | --- | --- | --- |\n"


def libraries(lines):
    """The versions by the Maven group."""
    found = {}
    for line in lines:
        match = LINE.match(line.rstrip())
        # A constraint names a version and brings nothing.
        if match and match["note"] != "c" and match["group"] != FLUTTER:
            found.setdefault(match["group"], set()).add(match["taken"] or match["asked"])
    return found


def part_of(group):
    names = [p for p in PARTS if group == p or group.startswith(p + ".")]
    # `org.jetbrains` is one library, and no name for all that JetBrains makes.
    names = [p for p in names if p != "org.jetbrains" or p == group]
    return PARTS[max(names, key=len)] if names else None


def main():
    found = libraries(sys.stdin)
    if not found:
        sys.exit("check_notices.py: Gradle named no library at all")
    unknown = sorted(g for g in found if part_of(g) is None)
    if unknown:
        sys.exit(
            f"check_notices.py: no notice for {', '.join(unknown)}. Put its licence into LICENSE,"
            " and its name, source and licence into PARTS here."
        )
    rows = []
    for group in found:
        name, source, licence = part_of(group)
        versions = ", ".join(sorted(v for v in found[group] if v))
        rows.append((name.lower(), f"| {name} | `{group}` | {versions} | {source} | {licence} |\n"))
    table = HEAD + "".join(row for _, row in sorted(rows))

    sections = (PACKAGE / "LICENSE").read_text().split("\n" + "-" * 80 + "\n")
    named = {n for s in sections for n in s.partition("\n\n")[0].split("\n")}
    without = sorted({part_of(g)[0] for g in found} - named)
    if without:
        sys.exit(f"check_notices.py: LICENSE has no text for {', '.join(without)}")

    notices = PACKAGE / "THIRD_PARTY_NOTICES.md"
    text = notices.read_text()
    start = text.index(HEAD)
    end = text.find("\n\n", start) + 1 or len(text)
    if sys.argv[1:] == ["--write"]:
        notices.write_text(text[:start] + table + text[end:])
    elif text[start:end] != table:
        sys.exit(
            "check_notices.py: THIRD_PARTY_NOTICES.md is not what Gradle takes now. See whether the"
            " licences are still the same, then run this again with --write."
        )


if __name__ == "__main__":
    main()
