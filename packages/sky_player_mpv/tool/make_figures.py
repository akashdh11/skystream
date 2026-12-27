#!/usr/bin/env python3
"""make_figures.py FOLDER: makes InstrumentSansFigures-*.ttf from the InstrumentSans-*.ttf in FOLDER.

Instrument Sans has a second set of figures and of the signs that go with them, all of one width, behind the OpenType feature
`tnum`. The app draws a running time with them. libass can't ask a font for a feature, so each of these fonts holds that set and
nothing else, at the places of the plain one, as a family of its own: "Instrument Sans Figures 400" to "... 700". Outlines and
heights are the originals', and so is the licence (OFL.txt beside them, which reserves no name). Nothing to install; the same
input gives the same output.
"""
import os, struct, sys

WEIGHTS = {'Regular': 400, 'Medium': 500, 'SemiBold': 600, 'Bold': 700}


def u16(data, at):
    return struct.unpack_from('>H', data, at)[0]


def i16(data, at):
    return struct.unpack_from('>h', data, at)[0]


def u32(data, at):
    return struct.unpack_from('>I', data, at)[0]


def tables(data):
    return {data[12 + 16 * i:16 + 16 * i].decode(): data[u32(data, 20 + 16 * i):u32(data, 20 + 16 * i) + u32(data, 24 + 16 * i)]
            for i in range(u16(data, 4))}


def characters(cmap):
    """What glyph each character has, from the table's part for the Basic Multilingual Plane."""
    for i in range(u16(cmap, 2)):
        part = cmap[u32(cmap, 8 + 8 * i):]
        if u16(part, 0) != 4:
            continue
        found, count = {}, u16(part, 6) // 2
        for seg in range(count):
            end, start = u16(part, 14 + 2 * seg), u16(part, 16 + 2 * count + 2 * seg)
            delta, at = u16(part, 16 + 4 * count + 2 * seg), 16 + 6 * count + 2 * seg
            for char in range(start, min(end, 0xFFFE) + 1):
                if u16(part, at) == 0:
                    glyph = (char + delta) & 0xFFFF
                else:
                    glyph = u16(part, at + u16(part, at) + 2 * (char - start))
                    glyph = glyph and (glyph + delta) & 0xFFFF
                if glyph:
                    found[char] = glyph
        return found
    raise SystemExit('no characters')


def equal_figures(gsub):
    """What `tnum` puts in the place of which glyph."""
    features, lookups, found = u16(gsub, 6), u16(gsub, 8), {}
    for i in range(u16(gsub, features)):
        if gsub[features + 2 + 6 * i:features + 6 + 6 * i] != b'tnum':
            continue
        feature = features + u16(gsub, features + 6 + 6 * i)
        for k in range(u16(gsub, feature + 2)):
            lookup = lookups + u16(gsub, lookups + 2 + 2 * u16(gsub, feature + 4 + 2 * k))
            for m in range(u16(gsub, lookup + 4)):
                sub, kind = lookup + u16(gsub, lookup + 6 + 2 * m), u16(gsub, lookup)
                if kind == 7:
                    kind, sub = u16(gsub, sub + 2), sub + u32(gsub, sub + 4)
                assert kind == 1, 'one glyph for one'
                cover = sub + u16(gsub, sub + 2)
                if u16(gsub, cover) == 1:
                    glyphs = [u16(gsub, cover + 4 + 2 * n) for n in range(u16(gsub, cover + 2))]
                else:
                    glyphs = [g for n in range(u16(gsub, cover + 2))
                              for g in range(u16(gsub, cover + 4 + 6 * n), u16(gsub, cover + 6 + 6 * n) + 1)]
                for n, glyph in enumerate(glyphs):
                    found[glyph] = ((glyph + u16(gsub, sub + 4)) & 0xFFFF if u16(gsub, sub) == 1
                                    else u16(gsub, sub + 6 + 2 * n))
    return found


def with_parts(font, glyphs):
    """[glyphs], and those they are put together from."""
    long, todo, seen = i16(font['head'], 50), list(glyphs), set()
    while todo:
        glyph = todo.pop()
        if glyph in seen:
            continue
        seen.add(glyph)
        shape = shape_of(font, long, glyph)
        if len(shape) == 0 or i16(shape, 0) >= 0:
            continue
        at, more = 10, True
        while more:
            flags = u16(shape, at)
            todo.append(u16(shape, at + 2))
            at += 4 + (4 if flags & 1 else 2) + (2 if flags & 8 else 4 if flags & 0x40 else 8 if flags & 0x80 else 0)
            more = flags & 0x20
    return seen


def shape_of(font, long, glyph):
    loca = font['loca']
    start, end = ((u32(loca, 4 * glyph), u32(loca, 4 * glyph + 4)) if long
                  else (2 * u16(loca, 2 * glyph), 2 * u16(loca, 2 * glyph + 2)))
    return font['glyf'][start:end]


def cmap_of(chars):
    """A stretch for each row of characters whose glyphs follow each other too."""
    rows = []
    for char in sorted(chars):
        if rows and char == rows[-1][1] + 1 and chars[char] == chars[rows[-1][0]] + char - rows[-1][0]:
            rows[-1][1] = char
        else:
            rows.append([char, char])
    rows.append([0xFFFF, 0xFFFF])
    n, deltas = len(rows), [(chars.get(first, 0) - first) & 0xFFFF for first, _ in rows]
    power = n.bit_length() - 1
    body = struct.pack(f'>{n}H', *(last for _, last in rows)) + b'\0\0' + struct.pack(f'>{n}H', *(first for first, _ in rows))
    body += struct.pack(f'>{n}H', *deltas) + b'\0\0' * n
    part = struct.pack('>7H', 4, 14 + len(body), 0, 2 * n, 2 << power, power, 2 * n - (2 << power)) + body
    return struct.pack('>HHHHI', 0, 1, 3, 1, 12) + part


def names_of(original, weight):
    family = f'Instrument Sans Figures {weight}'
    keep = {}
    for i in range(u16(original, 2)):
        platform, _, language, name, size, at = struct.unpack_from('>6H', original, 6 + 12 * i)
        if platform == 3 and language == 0x409 and name in (0, 5, 13, 14):
            keep[name] = original[u16(original, 4) + at:][:size]
    for name, text in {1: family, 2: 'Regular', 3: family, 4: family, 6: family.replace(' ', '')}.items():
        keep[name] = text.encode('utf-16-be')
    head, body = struct.pack('>HHH', 0, len(keep), 6 + 12 * len(keep)), b''
    for name in sorted(keep):
        head += struct.pack('>6H', 3, 1, 0x409, name, len(keep[name]), len(body))
        body += keep[name]
    return head + body


def checksum(data):
    data += b'\0' * (-len(data) % 4)
    return sum(struct.unpack(f'>{len(data) // 4}I', data)) & 0xFFFFFFFF


def made_from(data, weight):
    font = tables(data)
    chars, equal = characters(font['cmap']), equal_figures(font['GSUB'])
    figures = {char: equal[glyph] for char, glyph in chars.items() if glyph in equal}
    used, long = with_parts(font, [0, *figures.values()]), i16(font['head'], 50)
    glyf, loca = b'', []
    for glyph in range(u16(font['maxp'], 4)):
        loca.append(len(glyf))
        if glyph in used:
            shape = shape_of(font, long, glyph)
            glyf += shape + b'\0' * (-len(shape) % 4)
    loca.append(len(glyf))
    head = bytearray(font['head'])
    head[8:12] = b'\0' * 4  # the sum of the whole file comes here
    head[44:46] = struct.pack('>H', 0)  # neither bold nor italic: the family says it
    head[50:52] = struct.pack('>h', 1)
    os2 = bytearray(font['OS/2'])
    os2[62:64] = struct.pack('>H', 0x40)
    made = {
        'OS/2': bytes(os2), 'cmap': cmap_of(figures), 'glyf': glyf, 'head': bytes(head), 'hhea': font['hhea'], 'hmtx': font['hmtx'],
        'loca': struct.pack(f'>{len(loca)}I', *loca), 'maxp': font['maxp'], 'name': names_of(font['name'], weight),
        'post': struct.pack('>I', 0x00030000) + font['post'][4:32],
    }
    # What the outlines were hinted with.
    made |= {name: font[name] for name in ('cvt ', 'fpgm', 'prep', 'gasp') if name in font}
    out, body, at = b'', b'', 12 + 16 * len(made)
    for name in sorted(made):
        table = made[name]
        out += name.encode() + struct.pack('>III', checksum(table), at + len(body), len(table))
        body += table + b'\0' * (-len(table) % 4)
    power = len(made).bit_length() - 1
    whole = bytearray(struct.pack('>IHHHH', 0x00010000, len(made), 16 << power, power, 16 * len(made) - (16 << power)) + out + body)
    place = whole.index(bytes(head))
    whole[place + 8:place + 12] = struct.pack('>I', (0xB1B0AFBA - checksum(bytes(whole))) & 0xFFFFFFFF)
    return bytes(whole)


def main(folder):
    for name, weight in WEIGHTS.items():
        with open(os.path.join(folder, f'InstrumentSans-{name}.ttf'), 'rb') as file:
            made = made_from(file.read(), weight)
        with open(os.path.join(folder, f'InstrumentSansFigures-{name}.ttf'), 'wb') as file:
            file.write(made)


if __name__ == '__main__':
    main(sys.argv[1])
