#!/usr/bin/env python3
"""Puts the pictures that player_window_test.dart prints into files.

shots.py LOG FOLDER: each `SHOT name n/of base64` of LOG becomes FOLDER/name.png. A picture with a part missing is named
and left out."""
import base64
import pathlib
import re
import sys

PART = re.compile(r'SHOT ([\w-]+) (\d+)/(\d+) ([A-Za-z0-9+/=]+)')


def pictures(lines):
    """{name: its bytes, or None where a part is missing}, the last one of a name that comes twice."""
    parts = {}
    for line in lines:
        if found := PART.search(line):
            name, n, of, text = found[1], int(found[2]), int(found[3]), found[4]
            if n == 1:
                parts[name] = (of, {})
            if name in parts:
                parts[name][1][n] = text
    return {name: base64.b64decode(''.join(got[n] for n in range(1, of + 1))) if len(got) == of else None
            for name, (of, got) in parts.items()}


def main(argv):
    log, folder = argv[1], pathlib.Path(argv[2])
    folder.mkdir(parents=True, exist_ok=True)
    with open(log, encoding='utf-8', errors='replace') as lines:
        for name, png in pictures(lines).items():
            if png is None:
                print(f'{name}: a part is missing')
            else:
                (folder / f'{name}.png').write_bytes(png)
                print(f'{name}: {len(png) // 1024} KB')


if __name__ == '__main__':
    main(sys.argv)
