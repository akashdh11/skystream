#!/usr/bin/env python3
"""The licences that single files of libmpv's sources carry, beside the one of their project.

  python3 -I tool/file_notices.py SOURCES            prints them as sections for ../LICENSE
  python3 -I tool/file_notices.py SOURCES LICENSE    prints those that LICENSE lacks, and fails if there is one

SOURCES is the folder src/ in the WORK_DIR of tool/build_libmpv_linux.sh or tool/build_libmpv_windows.sh. Each of them
runs the second form: a new version of a source can't bring a licence that nobody took over. Files only other systems
and processors use are left out. One that is not compiled either way may be among the rest: a notice too many does no
harm.
"""
import os
import re
import sys

# The folder of a source, and its name in LICENSE.
PARTS = {'ffmpeg': 'FFmpeg', 'mpv': 'mpv', 'libass': 'libass', 'libplacebo': 'libplacebo', 'libxml2': 'libxml2',
         'curl': 'curl', 'dav1d': 'dav1d', 'uchardet': 'uchardet', 'wayland': 'Wayland', 'openssl': 'OpenSSL',
         'nghttp2/lib': 'nghttp2', 'nv-codec-headers': 'nv-codec-headers', 'zlib': 'zlib', 'freetype': 'FreeType',
         'fribidi': 'FriBidi', 'harfbuzz/src': 'HarfBuzz', 'shaderc/libshaderc': 'shaderc',
         'shaderc/libshaderc_util': 'shaderc', 'shaderc/third_party/glslang': 'glslang',
         'shaderc/third_party/spirv-headers': 'SPIRV-Headers', 'shaderc/third_party/spirv-tools': 'SPIRV-Tools',
         'spirv-cross': 'SPIRV-Cross', 'cppwinrt/strings': 'C++/WinRT'}
NOT_INSIDE = re.compile(
    r'(^|/)(\.\w+|tests?|gtests|contrib|docs?|DOCS|TOOLS|tools|fftools|ffbuild|examples?|demos|fuzz|fuzzers|checkasm|compare|profile|'
    r'legacy_arabic_cmap|projects|python|script|vms|mips|riscv|arm|arm/32|ppc|loongarch|wasm|android|cursor|egl|'
    r'3rdparty/(jinja|markupsafe|Vulkan-Headers))/|opencl|cuda|openal|sndio|coretext|darwin|libfdk|liblc3|'
    r'win32-console')
CODE = re.compile(r'\.(c|h|S|asm|cpp|hpp|glsl)$')
FREE = re.compile(r'Redistribution and use in source|Permission is hereby granted|Permission to use, copy, modify|'
                  r'Permission is granted to anyone|This software is provided .as.is., without any express')
COMMENT = re.compile(r'/\*[\s\S]*?\*/|(?:^[ \t]*(?://|;)[^\n]*\n)+', re.M)
MARKS = re.compile(r'^[ \t]*(?:/\*[*!]*|\*+/|\*|//+[!/]*|;+\**)?[ \t]?')
OWNER = re.compile(r'\s*(this software is )?(copyright\b.*(\(c\)|©|\d{4})|\(c\)|©)', re.I)


def text_of(comment):
    lines = [MARKS.sub('', line).replace('*/', '').rstrip(' \t*') for line in comment.splitlines()]
    return re.sub(r'\n{3,}', '\n\n', '\n'.join(lines)).strip('\n')


def owners_in(text):
    """Its copyright lines. One goes on in the next line where that is indented further."""
    owners, indent = [], None
    for line in text.splitlines():
        depth = len(line) - len(line.lstrip())
        if OWNER.match(line):
            owners.append(line.strip())
            indent = depth
        elif indent is not None and line.strip() and depth > indent:
            owners[-1] += ' ' + line.strip()
        else:
            indent = None
    return owners


def plain(text):
    return re.sub(r'[\s*;/#]+', ' ', text).strip().lower()


def notices(root):
    """(part, conditions) -> their text, whose they are, and the files that carry them."""
    found = {}
    for part, name in PARTS.items():
        for base, folders, files in os.walk(os.path.join(root, part)):
            folders.sort()
            for file in sorted(files):
                path = os.path.relpath(os.path.join(base, file), os.path.join(root, part)).replace(os.sep, '/')
                if not CODE.search(file) or NOT_INSIDE.search(path):
                    continue
                with open(os.path.join(base, file), encoding='utf-8', errors='replace') as source:
                    head = source.read(16000).replace('\r\n', '\n')
                for text in map(text_of, COMMENT.findall(head)):
                    blocks = text.split('\n\n')
                    first = next((i for i, block in enumerate(blocks) if FREE.search(' '.join(block.split()))), None)
                    if first is None:
                        continue
                    conditions = '\n\n'.join(blocks[first:])
                    of = found.setdefault((name, plain(conditions)), (conditions, [], []))
                    of[1].extend(owner for owner in owners_in(text) if owner not in of[1])
                    of[2].append(path)
    return found


def main():
    root = sys.argv[1]
    has = ''
    if len(sys.argv) > 2:
        with open(sys.argv[2], encoding='utf-8') as licence:
            has = plain(licence.read())
    lacking = [(name, *notice) for (name, _), notice in notices(root).items()
               if not has or any(plain(text) not in has for text in (notice[0], *notice[1]))]
    for name, conditions, owners, files in lacking:
        whose = '\n'.join(owners) + '\n\n' if owners else ''
        print('-' * 80 + f'\n{name}\n\nIn {", ".join(files)}:\n\n{whose}{conditions}')
    return 1 if has and lacking else 0


if __name__ == '__main__':
    sys.exit(main())
