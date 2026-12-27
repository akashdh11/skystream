#!/usr/bin/env python3
"""make_subtitle_bold.py FOLDER: makes InstrumentSansSemiBold-Bold.ttf from the InstrumentSans-Bold.ttf in FOLDER.

Subtitles are written in the family "Instrument Sans SemiBold", as heavy as the app's own. Its one file is no lighter than what
libass thickens by itself, so a <b> in a subtitle would show nothing. This is Instrument Sans Bold as that family's bold: another
name, the same letters, and the same licence (OFL.txt beside them, which reserves no name). Nothing to install; the same input
gives the same output.
"""
import os, struct, sys

FAMILY = 'Instrument Sans SemiBold'


def names_of(original):
    """The English names for Windows, which libass reads too, of [original] in the other family."""
    count, texts = struct.unpack_from('>HH', original, 2)
    kept = {}
    for i in range(count):
        platform, _, language, name, size, at = struct.unpack_from('>6H', original, 6 + 12 * i)
        if platform == 3 and language == 0x409 and name in (0, 5, 13, 14):
            kept[name] = original[texts + at:][:size]
    for name, text in {1: FAMILY, 2: 'Bold', 3: f'{FAMILY} Bold', 4: f'{FAMILY} Bold', 6: 'InstrumentSansSemiBold-Bold'}.items():
        kept[name] = text.encode('utf-16-be')
    head, body = struct.pack('>HHH', 0, len(kept), 6 + 12 * len(kept)), b''
    for name in sorted(kept):
        head += struct.pack('>6H', 3, 1, 0x409, name, len(kept[name]), len(body))
        body += kept[name]
    return head + body


def checksum(data):
    data += b'\0' * (-len(data) % 4)
    return sum(struct.unpack(f'>{len(data) // 4}I', data)) & 0xFFFFFFFF


def renamed(data):
    tables = {}
    for i in range(struct.unpack_from('>H', data, 4)[0]):
        tag, _, at, size = struct.unpack_from('>4sIII', data, 12 + 16 * i)
        tables[tag] = data[at:at + size]
    del tables[b'STAT']  # it names the weight in the family it comes from
    tables[b'name'] = names_of(tables[b'name'])
    head = tables[b'head'] = tables[b'head'][:8] + b'\0' * 4 + tables[b'head'][12:]  # the sum of the whole file comes here
    power = len(tables).bit_length() - 1
    out = struct.pack('>IHHHH', 0x00010000, len(tables), 16 << power, power, 16 * len(tables) - (16 << power))
    body, start = b'', 12 + 16 * len(tables)
    for tag in sorted(tables):
        table = tables[tag]
        out += struct.pack('>4sIII', tag, checksum(table), start + len(body), len(table))
        body += table + b'\0' * (-len(table) % 4)
    whole = bytearray(out + body)
    place = whole.index(head)
    whole[place + 8:place + 12] = struct.pack('>I', (0xB1B0AFBA - checksum(bytes(whole))) & 0xFFFFFFFF)
    return bytes(whole)


if __name__ == '__main__':
    with open(os.path.join(sys.argv[1], 'InstrumentSans-Bold.ttf'), 'rb') as file:
        made = renamed(file.read())
    with open(os.path.join(sys.argv[1], 'InstrumentSansSemiBold-Bold.ttf'), 'wb') as file:
        file.write(made)
