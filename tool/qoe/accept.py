"""accept.py COMMAND ...: mkaccept.sh's other half, what a shell can't do well.

  accept.py pgs OUT.sup                                 picture subtitles of our own, with known words and times
  accept.py srt OUT.srt                                 Russian cues in Windows-1251
  accept.py join VIDEO.mpd AUDIO.mpd OUT.mpd KID KID    one manifest of two, naming the key of the picture and the sound
  accept.py seekhead IN.mkv OUT.mkv                     the same film, its Cues named only by a second SeekHead
  accept.py heavy OUT.ass                               ten minutes of many moving signs
  accept.py cuts FILM.m3u8 ADVERT.m3u8 OUT.m3u8         the film's list with the advertisement's parts in it
  accept.py captions IN.h264 OUT.h264                   the same picture with television's captions in it
  accept.py pack IN.avi OUT.avi                         the same MPEG-4 film, its B-frames packed as DivX and Xvid do
  accept.py recut IN.avi OUT.avi BYTES [miscounted]     the same film, its sound of BYTES a second cut anywhere
  accept.py untold IN.avi OUT.avi     the same film, whose header doesn't say how long it is
  accept.py broken IN.avi OUT.avi     the same film, as a recorder leaves it that dies in the middle of its last piece
  accept.py parts IN.avi OUT.avi N ...                  the same film as one of gigabytes: a new part begins at the Nth picture
  accept.py spoil IN OUT                                the same film with damage in its picture
  accept.py check ACCEPT_DIR PROG.mp4 [NAME ...]        proves a set, or the files named, a line for each; exits 1 when
                                                        one is wrong
  accept.py check-old OLD_DIR                           the same for the set of old formats

The checks read what the files hold, not what the encoders were asked for. A copy is compared packet by packet with the
film it came from, undecoded, so equal means the same bit for bit. Keys are read from the set's keys.json, as the
engines' tests read them, and never printed.
"""
import array, collections, functools, itertools, json, mmap, os, random, re, struct, subprocess, sys, uuid
import xml.etree.ElementTree as ET

import mksubs


class Wrong(Exception):
    """What is wrong with a file, in words."""


# The picture subtitles (PGS, Blu-ray's): white block letters on a black box, low in a 1080p film, and nothing before,
# between and after them, so that a test sees a player show a picture subtitle and clear it again.
FONT = {  # 5x7 blocks, a row per number, the left one the highest bit
    'P': (30, 17, 17, 30, 16, 16, 16), 'G': (14, 17, 16, 23, 17, 17, 15), 'S': (15, 16, 16, 14, 1, 1, 30),
    '1': (4, 12, 4, 4, 4, 4, 14), '2': (14, 17, 1, 2, 4, 8, 31), ' ': (0,) * 7,
}
WIDTH, HEIGHT, BLOCK, PAD = 1920, 1080, 12, 24
PGS_CUES = ((2, 5, 'PGS 1'), (7, 10, 'PGS 2'))
BLACK, WHITE = 1, 2


def letters(text):
    """The rows of colour numbers that draw a text."""
    rows = []
    for y in range(7):
        blocks = []
        for letter in text:
            blocks += [WHITE if FONT[letter][y] >> (4 - x) & 1 else BLACK for x in range(5)] + [BLACK]
        rows += [[BLACK] * PAD + [b for b in blocks[:-1] for _ in range(BLOCK)] + [BLACK] * PAD] * BLOCK
    edge = [[BLACK] * len(rows[0])] * PAD
    return edge + rows + edge


def run_lengths(rows):
    """PGS's packing of a picture. It has a shorter form for one or two pixels, which block letters never need."""
    out = b''
    for row in rows:
        for colour, run in itertools.groupby(row):
            n = len(list(run))
            out += bytes([0, 0x80 | n, colour] if n < 64 else [0, 0xC0 | n >> 8, n & 255, colour])
        out += b'\0\0'
    return out


def pgs_track():
    """The whole .sup file."""
    track, number = b'', 0

    def add(at, kind, body=b''):
        nonlocal track
        track += b'PG' + struct.pack('>IIBH', at * 90000, 0, kind, len(body)) + body

    for start, end, text in PGS_CUES:
        rows = letters(text)
        w, h = len(rows[0]), len(rows)
        x, y, data = (WIDTH - w) // 2, HEIGHT - h - 90, run_lengths(rows)
        window = struct.pack('>BBHHHH', 1, 0, x, y, w, h)
        add(start, 0x16, struct.pack('>HHBHBBBBHBBHH', WIDTH, HEIGHT, 0x10, number, 0x80, 0, 0, 1, 0, 0, 0, x, y))
        add(start, 0x17, window)
        add(start, 0x14, bytes([0, 0, BLACK, 16, 128, 128, 255, WHITE, 235, 128, 128, 255]))
        size = (len(data) + 4).to_bytes(3, 'big') + struct.pack('>HH', w, h)
        add(start, 0x15, struct.pack('>HBB', 0, 0, 0xC0) + size + data)
        add(start, 0x80)
        # The same window with nothing in it.
        add(end, 0x16, struct.pack('>HHBHBBBB', WIDTH, HEIGHT, 0x10, number + 1, 0, 0, 0, 0))
        add(end, 0x17, window)
        add(end, 0x80)
        number += 2
    return track


def pgs_segments(track):
    """A .sup file's segments: (seconds, type, body) each."""
    at, found = 0, []
    while at < len(track):
        time, _, kind, size = struct.unpack_from('>IIBH', track, at + 2)
        found.append((time / 90000, kind, track[at + 13:at + 13 + size]))
        at += 13 + size
    return found


# The many signs: 24 at once for ten minutes, each moving, turning, growing and fading under a blur, so that every
# picture has all of them to draw anew. A new 24 every four seconds.
SIGNS, SIGN_SECONDS, HEAVY_SECONDS = 24, 4, 600


def heavy_script():
    """The script of ass_heavy.mkv. Everything in it is counted, nothing drawn by lot, so each run writes the same."""
    def clock(at):
        return f'{at // 3600}:{at // 60 % 60:02d}:{at % 60:02d}.00'
    lines = []
    for start in range(0, HEAVY_SECONDS, SIGN_SECONDS):
        for n in range(SIGNS):
            x, y = 160 + n % 6 * 320, 160 + n // 6 * 240
            way = 1 if (n + start // SIGN_SECONDS) % 2 else -1
            colour = f'{n * 37 % 256:02X}{n * 91 % 256:02X}{n * 151 % 256:02X}'
            lines.append(
                f'Dialogue: 0,{clock(start)},{clock(start + SIGN_SECONDS)},Sign,,0,0,0,,'
                f'{{\\an5\\move({x},{y},{x + way * 200},{y + way * 90})\\blur2\\fad(300,300)\\c&H{colour}&'
                f'\\t(\\frz{way * 180}\\fscx140\\fscy140)}}Sign {n + 1}')
    return '''[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, \
StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Sign,Arial,64,&H00FFFFFF,&H000000FF,&H00000000,&H64000000,1,0,0,0,100,100,0,0,1,4,3,5,40,40,40,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
''' + '\n'.join(lines) + '\n'


def srt(cues):
    """An SRT file's text; of each cue its number, start and end in seconds, and words."""
    return ''.join(f'{n}\n{mksubs.ts(a, ",")} --> {mksubs.ts(b, ",")}\n{words}\n\n' for n, a, b, words in cues)


def russian_srt():
    """subs_eng.srt's times with Russian words, in the encoding old Russian files come in. The words are chosen: an
    engine has to find the encoding out from them, and with few capitals and no "я" juniversalchardet 2.5.2, which
    CloudStream asks, takes it for MacCyrillic. It, mpv's uchardet and Apple's Foundation all know these."""
    return srt((n, a, b, f'Это русская реплика {n}, время {a // 60:02d}:{a % 60:02d}, я тебя вижу')
               for n, a, b, _ in mksubs.cues('rus', 600)).encode('cp1251')


DASH, CENC = '{urn:mpeg:dash:schema:mpd:2011}', '{urn:mpeg:cenc:2013}'
ET.register_namespace('', DASH[1:-1])
ET.register_namespace('cenc', CENC[1:-1])
ET.register_namespace('xsi', 'http://www.w3.org/2001/XMLSchema-instance')
Track = collections.namedtuple('Track', 'kind kid files lengths')


def join_manifests(video, audio, video_kid, audio_kid):
    """One DASH manifest of two that hold a stream each. Each AdaptationSet gets ids of its own and says which key it
    needs: ffmpeg leaves that out, and players that read it there (Media3) ask for no key without it."""
    whole = ET.fromstring(video)
    period = whole.find(f'{DASH}Period')
    period[-1].tail = period.text  # The next one is indented like the first.
    period.extend(ET.fromstring(audio).iter(f'{DASH}AdaptationSet'))
    for n, (group, kid) in enumerate(zip(period, (video_kid, audio_kid))):
        for part in (group, *group.iter(f'{DASH}Representation')):
            part.set('id', str(n))
        protection = ET.Element(f'{DASH}ContentProtection', {
            'schemeIdUri': 'urn:mpeg:dash:mp4protection:2011', 'value': 'cenc',
            f'{CENC}default_KID': str(uuid.UUID(kid))})
        protection.tail = group.text
        group.insert(0, protection)
    return '<?xml version="1.0" encoding="utf-8"?>\n' + ET.tostring(whole, encoding='unicode') + '\n'


def parts_of(playlist):
    """The parts of an HLS playlist, each as its two lines."""
    return re.findall(r'(#EXTINF:.*\n[^#\n]+\n)', playlist)


def with_advert(film, advert):
    """The film's list with the advertisement's parts behind its first 20 s, and a cut before and behind them."""
    parts, cut = parts_of(film), '#EXT-X-DISCONTINUITY\n'
    head, end = film[:film.index('#EXTINF')], '#EXT-X-ENDLIST\n'
    return ''.join([head, *parts[:10], cut, *parts_of(advert), cut, *parts[10:], end])


CAPTIONS = {1: [(at, at + 3) for at in range(12, 40, 4)], 3: [(at, at + 1.5) for at in range(26, 40, 4)]}


def caption(channel, at):
    """What a channel of captions says at a moment."""
    return f'CC{channel} at {int(at) // 60:02d}:{int(at) % 60:02d}'


def caption_pairs(channel, rate):
    """What each picture of a film carries for a channel of CEA-608, by the picture's number: orders, each sent twice, and
    letters. A caption is written out of sight and shown at its time, all of it at once."""
    def order(code):
        return [(0x14 if channel % 2 else 0x1C, code)] * 2

    pairs = {}
    for start, end in CAPTIONS[channel]:
        words = caption(channel, start).encode()
        words += b'\0' * (len(words) % 2)
        # Begin one, wipe what is out of sight, the last line, the words.
        written = order(0x20) + order(0x2E) + order(0x70) + [*zip(words[::2], words[1::2])]
        shown = round(start * rate)
        pairs.update(enumerate(written, shown - len(written)))
        pairs.update(enumerate(order(0x2F), shown))
        pairs.update(enumerate(order(0x2C), round(end * rate)))
    return pairs


def captioned(film, rate=24):
    """A raw stream of H.264 with captions in its pictures, as American television sends them: every picture has room for
    a pair of letters in each of the two fields, and most have nothing in it. Channel 1 speaks from 12 s on, channel 3
    from 26 s on."""
    def odd(byte):
        return byte | 0x80 if byte.bit_count() % 2 == 0 else byte

    fields = [caption_pairs(1, rate), caption_pairs(3, rate)]
    out, picture, done = [], 0, 0
    for unit in re.finditer(rb'\x00?\x00\x00\x01(.)(.)', film, re.DOTALL):
        kind, first = unit[1][0] & 0x1F, unit[2][0]
        if kind not in (1, 5) or not first & 0x80:  # A part of a picture, and its first one.
            continue
        triplets = b''.join(bytes([0xFC | n, *map(odd, field.get(picture, (0, 0)))]) for n, field in enumerate(fields))
        triplets += b'\xf8\x80\x80'  # Nothing in the younger CEA-708.
        words = b'\xb5\0\x31GA94\3' + bytes([0x40 | len(triplets) // 3, 0xFF]) + triplets + b'\xff'
        out += [film[done:unit.start()], b'\0\0\0\1\6\4', bytes([len(words)]), words, b'\x80']
        picture, done = picture + 1, unit.start()
    if not picture:
        raise Wrong('there is no picture to put captions in')
    return b''.join([*out, film[done:]])


def tracks_of(manifest):
    """What a manifest says of each AdaptationSet: its kind, its key's id or None, its files' names, the init segment's
    first, and the lengths of the others in seconds."""
    found = []
    for group in ET.fromstring(manifest).iter(f'{DASH}AdaptationSet'):
        stream, protection = group.find(f'{DASH}Representation'), group.find(f'{DASH}ContentProtection')
        template = stream.find(f'{DASH}SegmentTemplate')
        init, media = (template.get(name).replace('$RepresentationID$', stream.get('id'))
                       for name in ('initialization', 'media'))
        lengths = [int(line.get('d')) / int(template.get('timescale')) for line in template.iter(f'{DASH}S')
                   for _ in range(int(line.get('r', 0)) + 1)]
        segments = [re.sub(r'\$Number%0(\d)d\$', lambda digits: f'{number:0{digits[1]}d}', media)
                    for number, _ in enumerate(lengths, int(template.get('startNumber')))]
        kid = protection.get(f'{CENC}default_KID').replace('-', '') if protection is not None else None
        found.append(Track(group.get('contentType'), kid, [init, *segments], lengths))
    return found


# Matroska's names for the parts read or written here.
SEGMENT, SEEKHEAD, SEEK, SEEK_ID, SEEK_POSITION, VOID = 0x18538067, 0x114D9B74, 0x4DBB, 0x53AB, 0x53AC, 0xEC
CLUSTER, CUES, CUE_POINT, CUE_TIME, CUE_PLACE, CUE_CLUSTER = 0x1F43B675, 0x1C53BB6B, 0xBB, 0xB3, 0xB7, 0xF1
Element = collections.namedtuple('Element', 'name start body end')


def elements(data, start, end):
    """The Matroska elements between two offsets, one behind the other."""
    def number(at):
        length = 9 - data[at].bit_length()
        return int.from_bytes(data[at:at + length], 'big'), at + length

    while start < end:
        name, at = number(start)
        size, body = number(at)
        size &= (1 << 7 * (body - at)) - 1
        if body + size > end:
            raise Wrong(f'the Matroska element at byte {start} has no end inside its parent')
        yield Element(name, start, body, body + size)
        start = body + size


def inside(data, parent):
    """An element's children by name; of several with one name, the last."""
    return {e.name: e for e in elements(data, parent.body, parent.end)}


def value(data, element):
    return int.from_bytes(data[element.body:element.end], 'big')


def segment_of(data):
    """A Matroska file's Segment, and the elements in it."""
    segment = next((e for e in elements(data, 0, len(data)) if e.name == SEGMENT), None)
    if segment is None:
        raise Wrong('it is no Matroska file')
    return segment, list(elements(data, segment.body, segment.end))


def second_seekhead(data):
    """The same Matroska file whose first SeekHead names only a second one, at the file's end, and that one what the
    first did, the Cues among them. A player that reads only the first finds no index and can't seek. Nothing else
    moves, so every position the file holds stays true."""
    def element(name, body):
        return name.to_bytes((name.bit_length() + 7) // 8, 'big') + bytes([0x80 | len(body)]) + body

    segment, parts = segment_of(data)
    first, room = parts[:2] if len(parts) > 1 else (segment, segment)
    if (first.name, room.name) != (SEEKHEAD, VOID) or segment.end != len(data) or segment.body - segment.start != 12:
        raise Wrong('it is not laid out as ffmpeg lays a Matroska file out: a SeekHead first, with room behind it')
    front = element(SEEKHEAD, element(SEEK, element(SEEK_ID, SEEKHEAD.to_bytes(4, 'big')) +
                                      element(SEEK_POSITION, (segment.end - segment.body).to_bytes(8, 'big'))))
    # What is left of the room, filled the way ffmpeg fills it: a Void with its size in eight bytes.
    left = room.end - first.start - len(front) - 9
    if left < 0:
        raise Wrong('its first SeekHead has too little room behind it')
    front += bytes([VOID]) + (1 << 56 | left).to_bytes(8, 'big') + bytes(left)
    second = data[first.start:first.end]
    size = (1 << 56 | segment.end - segment.body + len(second)).to_bytes(8, 'big')
    return data[:segment.start + 4] + size + front + data[room.end:] + second


def cues_at_the_end(data):
    """The times in a Matroska file's Cues, in seconds; Wrong unless they stand behind the last Cluster and each points
    at a Cluster."""
    segment, parts = segment_of(data)
    clusters, cues = [e for e in parts if e.name == CLUSTER], next((e for e in parts if e.name == CUES), None)
    if not cues or not clusters:
        raise Wrong('it has no Cues' if clusters else 'it has no Cluster')
    if cues.start < clusters[-1].start:
        raise Wrong('its Cues stand before the last Cluster')
    times, starts = [], {e.start - segment.body for e in clusters}
    for point in elements(data, cues.body, cues.end):
        if point.name == CUE_POINT:
            says = inside(data, point)
            times.append(value(data, says[CUE_TIME]) / 1000)
            if value(data, inside(data, says[CUE_PLACE])[CUE_CLUSTER]) not in starts:
                raise Wrong(f'its cue at {times[-1]:g} s points at no Cluster')
    return times


BEFORE_CHILDREN = {'stsd': 8, 'encv': 78, 'enca': 28, 'hvc1': 78}


def riff(data, start, end):
    """The chunks of an AVI file between two places: name, and where what it holds begins and ends."""
    while start + 8 <= end:
        size = struct.unpack_from('<I', data, start + 4)[0]
        yield data[start:start + 4], start + 8, start + 8 + size
        start += 8 + size + size % 2


def riff_chunk(name, body):
    return name + struct.pack('<I', len(body)) + body + b'\0' * (len(body) % 2)


VOP, USER_DATA = b'\0\0\1\xb6', b'\0\0\1\xb2'
PACKED_BY = b'DivX503b1393p'  # The p says that its B-frames are packed, and decoders go by it.
INCREMENT_BITS = 5  # How many bits a picture's time takes at 25 pictures a second.


def picture_kind(chunk):
    """0, 1 or 2: what an MPEG-4 picture is, I, P or B."""
    return chunk[chunk.index(VOP) + 4] >> 6


def empty_picture(like):
    """A P picture at the time of another one that says of itself that nothing is in it."""
    at = like.index(VOP) + 4
    bits = ''.join(f'{byte:08b}' for byte in like[at:at + 4])
    # Its kind, a 1 for every whole second and a 0, a 1, and the time.
    time = bits.index('0', 2) + 2
    said = '01' + '0' + '1' + bits[time:time + INCREMENT_BITS] + '1' + '0'
    said += '0' + '1' * (7 - len(said) % 8)
    return VOP + int(said, 2).to_bytes(len(said) // 8, 'big')


def packed(film):
    """An AVI film of MPEG-4 with its B-frames packed: the first one lies in one chunk with the picture that has to be
    decoded before it, and an empty picture fills the place that gets free. DivX 5 and Xvid write them like that for
    Windows' old players, which expect a picture for each chunk."""
    out, index, places, biggest = b'', b'', [], 0
    for name, start, end in riff(film, 12, len(film)):
        if name == b'idx1':
            places = [struct.unpack_from('<4sIII', film, at) for at in range(start, end, 16)]
    for name, start, end in riff(film, 12, len(film)):
        if name == b'idx1':
            out += riff_chunk(b'idx1', index)
        elif film[start:start + 4] != b'movi':
            out += riff_chunk(name, film[start:end])
        else:
            chunks = [(chunk, film[a:b]) for chunk, a, b in riff(film, start + 4, end)]
            same('the names in its index', [place[0] for place in places], [chunk for chunk, _ in chunks])
            pictures = [n for n, (chunk, _) in enumerate(chunks) if chunk == b'00dc']
            kinds = [picture_kind(chunks[n][1]) for n in pictures] + [0]
            bodies = [body for _, body in chunks]
            for i, n in enumerate(pictures):
                if kinds[i] == 2 or kinds[i + 1] != 2:
                    continue
                last = i + 1
                while kinds[last + 1] == 2:
                    last += 1
                held = [chunks[pictures[j]][1] for j in range(i + 1, last + 1)]
                for j, body in zip(range(i, last + 1), [bodies[n] + held[0], *held[1:], empty_picture(bodies[n])]):
                    bodies[pictures[j]] = body
            movi = b'movi'
            for (chunk, _), body, (_, flags, _, _) in zip(chunks, bodies, places):
                body = re.sub(re.escape(USER_DATA) + rb'Lavc[0-9.]+', USER_DATA + PACKED_BY, body)
                index += struct.pack('<4sIII', chunk, flags, len(movi), len(body))
                biggest = max(biggest, len(body) if chunk == b'00dc' else 0)
                movi += riff_chunk(chunk, body)
            out += riff_chunk(b'LIST', movi)
    # Its header tells how much room the largest picture takes, and players believe it.
    at = out.find(b'strh\x38\0\0\0vids')
    if at >= 0:
        out = out[:at + 44] + struct.pack('<I', biggest) + out[at + 48:]
    return riff_chunk(b'RIFF', b'AVI ' + out)


def recut(film, rate, miscounted=False):
    """An AVI film of 25 pictures a second whose sound, of `rate` bytes a second, is cut as VirtualDub cuts it: half a
    second in front, and then beside each picture as many bytes as last as long as it does, wherever a frame begins. Its
    header says how many bytes there are, or `miscounted` how many pieces, as in a film of the Internet Archive."""
    top = list(riff(film, 12, len(film)))
    start, end = next((a, b) for _, a, b in top if film[a:a + 4] == b'movi')
    chunks = [(name, film[a:b]) for name, a, b in riff(film, start + 4, end)]
    pictures = [body for name, body in chunks if name == b'00dc']
    sound = b''.join(body for name, body in chunks if name == b'01wb')
    keys = [struct.unpack_from('<I', film, at + 4)[0] for name, a, b in top if name == b'idx1'
            for at in range(a, b, 16) if film[at:at + 4] == b'00dc']
    first, each = rate // 2, rate // 25
    pieces = [sound[:first], *(sound[at:at + each] for at in range(first, len(sound), each))]
    movi, index, flags = [b'movi'], b'', iter(keys)
    size = 4
    for picture, piece in itertools.zip_longest([None, *pictures], pieces):
        for name, body in ((b'00dc', picture), (b'01wb', piece)):
            if body is not None:
                index += struct.pack('<4sIII', name, next(flags) if name == b'00dc' else 16, size, len(body))
                movi.append(riff_chunk(name, body))
                size += len(movi[-1])
    out = b''
    for name, a, b in top:
        if name == b'idx1':
            out += riff_chunk(name, index)
        elif a == start:
            out += riff_chunk(b'LIST', b''.join(movi))
        else:
            out += riff_chunk(name, film[a:b])
    at = out.index(b'strh\x38\0\0\0auds')
    same('what comes behind the header of its sound', out[at + 64:at + 68], b'strf')
    out = bytearray(out)
    # A sample is a byte, and `rate` of them make a second.
    for place, value in ((28, 1), (32, rate), (40, len(pieces) if miscounted else len(sound)), (44, first), (52, 1)):
        struct.pack_into('<I', out, at + place, value)
    struct.pack_into('<H', out, at + 84, 1)
    return riff_chunk(b'RIFF', b'AVI ' + out)


def lengths_in(film):
    """Where an AVI film's header says how long it is, and how long each of its streams is."""
    return [film.index(b'avih') + 8 + 16, *(at.end() + 4 + 32 for at in re.finditer(b'strh', film[:film.index(b'movi')]))]


def untold(film):
    """An AVI film that doesn't say how long it is, as a program leaves it that never came back to its header. Its index
    is there."""
    film = bytearray(film)
    for at in lengths_in(film):
        struct.pack_into('<I', film, at, 0)
    return bytes(film)


def broken(film):
    """An AVI film as a recorder leaves it that dies in the middle of its last piece: without a length, a size or an index,
    though its header says that there is one."""
    chunks = {film[a:a + 4] if name == b'LIST' else name: (a, b) for name, a, b in riff(film, 12, len(film))}
    start, end = chunks[b'movi']
    last = [a for _, a, _ in riff(film, start + 4, end)][-1]
    done = bytearray(untold(film)[:last + 5])
    for at in (4, start - 4):
        struct.pack_into('<I', done, at, 0xffffffff)
    return bytes(done)


def parted(film, borders):
    """An AVI film of ffmpeg's as it writes one of more than a gigabyte: another part of the file begins with each picture of
    these numbers. "idx1" has the first part only, each part ends with an index "ix##" of every stream, and "indx" in the
    header says where those lie, in the room that ffmpeg leaves for it."""
    chunks = {film[a:a + 4] if name == b'LIST' else name: (a, b) for name, a, b in riff(film, 12, len(film))}
    out = bytearray(film[:chunks[b'movi'][0] - 8])
    (first, _), pictures, parts = chunks[b'idx1'], 0, [[]]
    for n, (name, a, b) in enumerate(riff(film, chunks[b'movi'][0] + 4, chunks[b'movi'][1])):
        if name == b'00dc':
            if pictures in borders:
                parts.append([])
            pictures += 1
        parts[-1].append((name, film[a:b], struct.unpack_from('<I', film, first + 16 * n + 4)[0]))
    streams = []
    for name, a, b in riff(film, chunks[b'hdrl'][0] + 4, chunks[b'hdrl'][1]):
        if name == b'avih':
            struct.pack_into('<I', out, a + 16, sum(name == b'00dc' for name, _, _ in parts[0]))
        elif name == b'JUNK':
            # ffmpeg counts the frames of an MP3 as pictures here.
            out[a - 8:a + 16] = struct.pack('<4sI4s4sII', b'LIST', b - a, b'odml', b'dmlh', b - a - 12, sum(map(len, parts)))
        elif film[a:a + 4] == b'strl':
            inside = {name: at for name, at, _ in riff(film, a + 4, b)}
            streams.append((inside[b'JUNK'], struct.unpack_from('<I', film, inside[b'strh'] + 44)[0], []))
    for n, part in enumerate(parts):
        riff_at = len(out) if n else 0
        out += b'RIFF\0\0\0\0AVIX' if n else b''
        list_at, places = len(out), []
        out += b'LIST\0\0\0\0movi'
        for name, body, _ in part:
            places.append(len(out))
            out += riff_chunk(name, body)
        for stream, (_, sample, indexes) in enumerate(streams):
            mine = [(at, *piece) for at, piece in zip(places, part) if int(piece[0][:2]) == stream]
            index = struct.pack('<HBBI4sQI', 2, 0, 1, len(mine), mine[0][1], list_at + 8, 0) + b''.join(
                struct.pack('<II', at - list_at, len(body) | (0 if flags & 16 else 1 << 31)) for at, _, body, flags in mine)
            counted = sum(len(body) for _, _, body, _ in mine) // sample if sample else len(mine)
            indexes.append((mine[0][1], len(out), 8 + len(index), counted))
            out += riff_chunk(b'ix%02d' % stream, index)
        struct.pack_into('<I', out, list_at + 4, len(out) - list_at - 8)
        if n == 0:
            out += riff_chunk(b'idx1', b''.join(struct.pack('<4sIII', name, flags, at - list_at - 8, len(body))
                                                for at, (name, body, flags) in zip(places, part)))
        struct.pack_into('<I', out, riff_at + 4, len(out) - riff_at - 8)
    for at, _, indexes in streams:
        out[at - 8:at - 4] = b'indx'
        struct.pack_into('<HBBI4s', out, at, 4, 0, 0, len(indexes), indexes[0][0])
        for n, (_, *entry) in enumerate(indexes):
            struct.pack_into('<QII', out, at + 24 + 16 * n, *entry)
    return bytes(out)


def picture_places(path):
    """Where the bytes of a film's picture lie, but for its first second: (start, end) of each picture in an AVI or a
    Matroska file. The others cut their pictures into small packets, so there it is one place, all the rest."""
    said = run('ffprobe', '-v', 'error', '-select_streams', 'v', '-show_entries', 'packet=size,pos', '-of', 'csv=p=0',
               path).decode()
    places = [(int(at), int(size)) for size, at in re.findall(r'^(\d+),(\d+)', said, re.M)][25:]
    if path.endswith(('.avi', '.mkv')):
        return [(at + 8, at + size) for at, size in places if size > 16]
    return [(places[0][0], os.path.getsize(path))] if places else []


def spoiled(film, places):
    """A film as a bad line or disc leaves it, the same way each time: in these places one byte in ten thousand is
    another one, and every fiftieth place breaks off in its middle, with zeros for the rest."""
    film, dice = bytearray(film), random.Random(1)
    for n, (start, end) in enumerate(places, 1):
        if n % 50 == 0:
            half = (start + end) // 2
            film[half:end] = bytes(end - half)
        at = start + int(dice.expovariate(1 / 10000))
        while at < end:
            film[at] ^= dice.randrange(1, 256)
            at += 1 + int(dice.expovariate(1 / 10000))
    return bytes(film)


def boxes(data, path, start=0, end=None):
    """The bodies of the MP4 boxes at a path such as moof/traf, as (start, end), in order."""
    kind, _, deeper = path.partition('/')
    end = len(data) if end is None else end
    while start < end:
        size, body = int.from_bytes(data[start:start + 4], 'big'), start + 8
        if size == 1:  # It is a long one, with its size behind its name.
            size, body = int.from_bytes(data[start + 8:start + 16], 'big'), start + 16
        if not body - start <= size <= end - start:
            raise Wrong(f'the MP4 box at byte {start} has no end inside its parent')
        if data[start + 4:start + 8] == kind.encode():
            if deeper:
                yield from boxes(data, deeper, body + BEFORE_CHILDREN.get(kind, 0), start + size)
            else:
                yield body, start + size
        start += size


def no_clear_samples(name, segment):
    """Wrong unless every sample in an encrypted DASH segment has its entry in a senc box."""
    def count(kind, start, end):
        return sum(int.from_bytes(segment[b + 4:b + 8], 'big') for b, _ in boxes(segment, kind, start, end))

    counts = [(count('trun', *f), count('senc', *f)) for f in boxes(segment, 'moof/traf')]
    if not counts or any(samples == 0 or samples != entries for samples, entries in counts):
        raise Wrong(f'{name} has samples in the clear')


def no_clear_packets(name, segment):
    """Wrong when an HLS segment that should be encrypted is a readable transport stream, or no whole cipher blocks."""
    if len(segment) % 16 or set(segment[:188 * 16:188]) == {0x47}:
        raise Wrong(f'{name} is not encrypted')


def steady(packets, low, high):
    """The bit rate of packets, (seconds, bytes) each, in words; Wrong when it leaves low to high Mbit/s over the file
    or in any ten seconds of it."""
    count = max(1, round(max(at for at, _ in packets) / 10))
    tens = [0] * count
    for at, size in packets:
        tens[min(max(int(at // 10), 0), count - 1)] += size * 8 / 1e7
    whole = sum(tens) / count
    if not low <= whole <= high:
        raise Wrong(f'{whole:.1f} Mbit/s over the file, not {low} to {high}')
    for n, rate in enumerate(tens):
        if not low <= rate <= high:
            raise Wrong(f'{rate:.1f} Mbit/s in the ten seconds from {n * 10} s, not {low} to {high}')
    return f'{whole:.1f} Mbit/s, {min(tens):.1f} to {max(tens):.1f} in every 10 s'


def cut_off(promised, last):
    """How much there is of a film that was cut off, in words; Wrong unless its header promises a minute and its last
    packet lies between 25 and 45 s."""
    near('the seconds its header promises', promised, 60, 0.2)
    if not 25 <= last <= 45:
        raise Wrong(f'its last packet lies at {last:.1f} s, not between 25 and 45 s')
    return f'its header promises 60 s, and its last packet lies at {last:.1f} s'


def as_flagged(streams):
    """Wrong unless a film's tracks have FLAGGED's languages, titles and flags, in that order."""
    same('how many tracks it has', len(streams), len(FLAGGED))
    for n, (s, wanted) in enumerate(zip(streams, FLAGGED)):
        tags, flags = s.get('tags', {}), [flag for flag, on in s['disposition'].items() if on]
        same(f'track {n}', (s['codec_name'], tags.get('language'), tags.get('title'), flags), wanted)


def minute_of(playlist):
    """An HLS playlist's segments, each with its length in seconds; Wrong unless they make a minute and the playlist
    ends with them."""
    segments = {name: float(seconds) for seconds, name in re.findall('#EXTINF:([0-9.]+),\n(.+)', playlist)}
    near('its length in seconds', sum(segments.values()), 60, 0.1)
    same("its playlist's last line", playlist.split()[-1], '#EXT-X-ENDLIST')  # Without it ffprobe waits for more.
    return segments


def whole_sound(name, segment, seconds):
    """Wrong unless an fMP4 segment has all the sound its playlist promises, 1024 samples in a packet. ffprobe passes
    over an empty one without a word."""
    packets = sum(int.from_bytes(segment[b + 4:b + 8], 'big') for b, _ in boxes(segment, 'moof/traf/trun'))
    near(f'the seconds of sound in {name}', packets * 1024 / 48000, seconds, 0.01)


def sound_alone(master, streams):
    """Wrong unless an HLS master names a sound codec alone, and ffprobe finds a sound alone behind it."""
    same('the codecs its master names', re.findall('CODECS="(.*?)"', master), ['mp4a.40.2'])
    same('its streams', [s['codec_type'] for s in streams], ['audio'])


def top_field_first(says, seen):
    """Wrong unless an interlaced film says that its top fields come first, and its pictures are that: two moments
    woven into one. seen is what FFmpeg's idet takes each picture for, by its content."""
    same('its field order', says, 'tt')
    if not seen:
        raise Wrong('it has no picture')
    if seen.count('tff') < 0.99 * len(seen):
        kinds = ', '.join(f'{n} {kind}' for kind, n in collections.Counter(seen).most_common())
        raise Wrong(f'its {len(seen)} pictures are, by their content, {kinds}')


def plain_hlg(pictures):
    """Wrong unless a film's pictures, as ffprobe tells of them, name HLG's colours and bring no Dolby Vision metadata,
    with which players take the film for Dolby Vision."""
    if not pictures:
        raise Wrong('it has no picture')
    for picture in pictures:
        same('the colours its pictures name', {name: picture.get(name) for name in HLG}, HLG)
        for data in picture.get('side_data_list', []):
            if 'Dolby Vision' in data['side_data_type']:
                raise Wrong(f"its pictures bring {data['side_data_type']}, so it is no plain HLG")


def same(what, found, wanted):
    """Wrong unless a check found what it wanted."""
    if found != wanted:
        raise Wrong(f'{what}: {found}, not {wanted}')


def near(what, found, wanted, by):
    if abs(found - wanted) > by:
        raise Wrong(f'{what}: {found:.2f}, not {wanted}')


def run(*command, cwd=None):
    """What ffmpeg or ffprobe prints; Wrong with its last words when it fails, a key in them masked."""
    done = subprocess.run(command, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True)
    if done.returncode:
        last = (done.stderr.decode('utf-8', 'replace').strip().splitlines() or ['no reason given'])[-1]
        raise Wrong(f'{command[0]} fails: ' + re.sub('[0-9a-fA-F]{32}', '(key)', last))
    return done.stdout


@functools.lru_cache(maxsize=None)
def packets_of(source, stream, *options, seconds=None, filters=None, cwd=None):
    """The size and MD5 of each packet of a stream (v:0, a:0) as the file holds it, undecoded. options stand before -i,
    filters are bitstream filters."""
    command = ['ffmpeg', '-v', 'error', *options, '-i', source, '-map', f'0:{stream}', '-c', 'copy']
    command += ['-t', str(seconds)] if seconds else []
    command += ['-bsf', filters] if filters else []
    lines = run(*command, '-f', 'framemd5', '-', cwd=cwd).decode().splitlines()
    return [tuple(field.strip() for field in line.split(',')[4:6]) for line in lines if not line.startswith('#')]


def same_packets(what, found, wanted):
    """Wrong unless two streams hold the same packets."""
    if found != wanted:
        first = next((n for n, (a, b) in enumerate(zip(found, wanted)) if a != b), min(len(found), len(wanted)))
        raise Wrong(f"{what} is not its source's from packet {first} on: it has {len(found)}, the source {len(wanted)}")


def streams_of(path):
    return json.loads(run('ffprobe', '-v', 'error', '-of', 'json', '-show_streams', path))['streams']


class Media:
    """A file as ffprobe reads it: its streams, and each one's packets as (seconds, bytes, is it a key frame)."""

    def __init__(self, path):
        self.streams = streams_of(path)
        self.packets = [[] for _ in self.streams]
        with open(path, 'rb') as f:
            listed = f.read().decode().splitlines() if path.endswith('.m3u8') else []
        for line in run('ffprobe', '-v', 'error', '-of', 'csv=p=0', '-show_entries',
                        'packet=stream_index,pts_time,size,flags', path).decode().split():
            stream, at, size, flags = line.split(',')[:4]
            self.packets[int(stream)].append((float(at), int(size), 'K' in flags))
        if any(name.endswith('.ts') for name in [path, *listed]):  # Its clock begins anywhere, the others' at 0.
            begins = min(at for packets in self.packets for at, _, _ in packets)
            self.packets = [[(at - begins, *rest) for at, *rest in packets] for packets in self.packets]

    def lasts(self, n, what, seconds):
        """Wrong unless a stream goes from the first moment to the last."""
        near(f'{what} begins, in seconds', min(self.packets[n])[0], 0, 0.1)
        near(f'{what} ends, in seconds', max(self.packets[n])[0], seconds, 0.2)

    def picture(self, codec, size, seconds, pixels='yuv420p', rate=24):
        """What the picture is, once it is what it should be."""
        s = self.streams[0]
        same('its picture', (s['codec_name'], s['width'], s['height'], s['pix_fmt'], s['r_frame_rate']),
             (codec, *size, pixels, f'{rate}/1'))
        same('the number of its pictures', len(self.packets[0]), rate * seconds)
        self.lasts(0, 'its picture', seconds)
        return f'{codec} {size[0]}x{size[1]}, {rate}/s, {seconds} s'

    def sound(self, codec, layout, seconds, n=1):
        """What a sound track is, once it is what it should be."""
        s = self.streams[n]
        same(f'sound {n}', (s['codec_name'], s['channel_layout'], s['sample_rate']), (codec, layout, '48000'))
        self.lasts(n, f'sound {n}', seconds)
        return f'{codec} {layout}'

    def key_frames(self, every, seconds):
        """Wrong unless a key frame comes every so many seconds, and at no other time."""
        times = [round(at, 2) for at, _, key in self.packets[0] if key]
        if times != list(range(0, seconds, every)):
            raise Wrong(f'its {len(times)} key frames come at {times[:4]}... s, not every {every} s')
        return f'a key frame every {every} s'


def pitch(path, n):
    """A sound track's tone in Hz, to the nearest ten, from how often four seconds of it cross zero upwards."""
    pcm = array.array('h', run('ffmpeg', '-v', 'error', '-ss', '1', '-i', path, '-map', f'0:a:{n}', '-t', '4',
                               '-ac', '1', '-ar', '8000', '-f', 's16le', '-'))
    return round(sum(a < 0 <= b for a, b in zip(pcm, pcm[1:])) / (len(pcm) / 8000) / 10) * 10


P720, P1080 = (1280, 720), (1920, 1080)
SOUNDS = [('AAC', 'aac'), ('AC-3', 'ac3'), ('E-AC-3', 'eac3'), ('DTS', 'dts'), ('TrueHD', 'truehd'), ('FLAC', 'flac'),
          ('Opus', 'opus'), ('MP3', 'mp3')]
STYLED = [('0:00:02.00', '0:00:08.00', r'{\pos(960,200)\c&H0000FF&}Styled line one'),
          ('0:00:10.00', '0:00:16.00', r'{\an7\i1}Styled line two')]
# flags.mkv's tracks: codec, language, title and flags. And the cues of its forced one.
FLAGGED = [('h264', None, None, ['default']), ('aac', 'eng', 'Commentary', ['comment']),
           ('aac', 'eng', 'Film', ['default']), ('aac', 'jpn', 'Film', []),
           ('subrip', 'eng', None, ['forced']), ('subrip', 'eng', None, []), ('subrip', 'spa', None, ['default'])]
FORCED = [(1, 2, 5, 'FORCED cue 1'), (2, 30, 33, 'FORCED cue 2')]
HLG = {'color_primaries': 'bt2020', 'color_transfer': 'arib-std-b67', 'color_space': 'bt2020nc', 'color_range': 'tv'}


def styled_lines(script):
    """An ASS script's lines: (start, end, text) each."""
    fields = [line.split(',', 9) for line in script.splitlines() if line.startswith('Dialogue:')]
    return [(line[1], line[2], line[9]) for line in fields]


class Checks:
    """The checks of the set in a folder, much of which is copied from mkmedia.sh's prog.mp4, the film. A method proves
    the file it is given and says what it found."""

    def __init__(self, folder, film):
        self.folder, self.film = os.path.abspath(folder), os.path.abspath(film)

    def path(self, name):
        return os.path.join(self.folder, name)

    def read(self, name):
        with open(self.path(name), 'rb') as f:
            return f.read()

    def files(self, folder):
        """The files in a folder, without the hidden ones that a look at it with the Finder leaves there."""
        return sorted(name for name in os.listdir(self.path(folder)) if not name.startswith('.'))

    def holds(self, folder, names):
        """Wrong unless a folder holds these files and no other."""
        there = self.files(folder)
        for odd, what in ((set(names) - set(there), 'is missing'), (set(there) - set(names), 'does not belong there')):
            if odd:
                raise Wrong(f'{min(odd)} {what}')

    def keys(self, name='keys.json'):
        """keys.json, as the engines' tests read it."""
        keys = json.loads(self.read(name))
        same('its sets', sorted(keys), ['dash_ck1', 'dash_ck2', 'hls_aes'])
        same('how many keys each has', [len(keys['dash_ck1']), len(set(keys['dash_ck2'].values()))], [1, 2])
        same('what it holds of hls_aes', sorted(keys['hls_aes']), ['iv', 'key'])
        codes = [*keys['dash_ck1'].items(), *keys['dash_ck2'].items(), keys['hls_aes'].values()]
        if not all(re.fullmatch('[0-9a-f]{32}', code) for pair in codes for code in pair):
            raise Wrong('one of its codes is not 32 lowercase hex digits')
        return keys

    def keys_file(self, name):
        self.keys(name)
        return 'a key for dash_ck1, two for dash_ck2, and the key and IV of hls_aes'

    def hevc(self, name, sound='ac3'):
        media = Media(self.path(name))
        said = [media.picture('hevc', P720, 120), media.key_frames(2, 120)]
        rate = sum(size for _, size, _ in media.packets[0]) * 8 / 120 / 1e6
        near("its picture's Mbit/s", rate, 2, 0.4)
        if cues_at_the_end(self.read(name)) != list(range(0, 120, 2)):
            raise Wrong('its Cues do not name every key frame')
        said += [f'{rate:.1f} Mbit/s', media.sound(sound, '5.1(side)', 120), 'its Cues behind the last Cluster']
        return ', '.join(said)

    def hevc_eac3(self, name):
        said = self.hevc(name, 'eac3')
        same_packets('its picture', packets_of(self.path(name), 'v:0'), packets_of(self.path('hevc_ac3.mkv'), 'v:0'))
        return f"{said}; hevc_ac3.mkv's picture"

    def seekhead(self, name):
        said, data, plain = self.hevc(name), self.read(name), self.path('hevc_ac3.mkv')
        for stream in ('v:0', 'a:0'):
            same_packets(f'its {stream}', packets_of(self.path(name), stream), packets_of(plain, stream))
        segment, parts = segment_of(data)
        heads, cues = [e for e in parts if e.name == SEEKHEAD], next(e for e in parts if e.name == CUES)

        def named(head):
            """What a SeekHead names, and where in the file it says that is."""
            entries = [inside(data, e) for e in elements(data, head.body, head.end) if e.name == SEEK]
            return [(value(data, e[SEEK_ID]), segment.body + value(data, e[SEEK_POSITION])) for e in entries]

        same('how many SeekHeads it has', len(heads), 2)
        if named(heads[0]) != [(SEEKHEAD, heads[1].start)] or parts[-1] != heads[1]:
            raise Wrong('its first SeekHead does not name one at the end of the file, and that alone')
        if (CUES, cues.start) not in named(heads[1]):
            raise Wrong('its second SeekHead does not name the Cues')
        return f'{said}; the first SeekHead names only a second one at the end, and that one the Cues'

    def hls(self, name):
        folder, text, keys = os.path.dirname(name), self.read(name).decode(), self.keys()['hls_aes']
        segments = re.findall('^[^#].*', text, re.M)
        self.holds(folder, [*segments, 'index.m3u8', 'key.bin'])
        same('its key lines', re.findall('#EXT-X-KEY:(.*),IV=', text), ['METHOD=AES-128,URI="key.bin"'])
        if re.findall(',IV=0x(.*)', text) != [keys['iv']] or self.read(f'{folder}/key.bin').hex() != keys['key']:
            raise Wrong('its key or its IV is not the one in keys.json')
        near('its length in seconds', sum(map(float, re.findall('#EXTINF:([0-9.]+)', text))), 120, 0.1)
        for segment in segments:
            no_clear_packets(segment, self.read(f'{folder}/{segment}'))
        # Without what only one of the two containers writes: parameter sets and picture delimiters, the ADTS headers.
        bare = 'filter_units=remove_types=7|8|9'
        for stream, ours, films in (('v:0', bare, f'h264_mp4toannexb,{bare}'), ('a:0', 'aac_adtstoasc', None)):
            found = packets_of(self.path(name), stream, '-allowed_extensions', 'ALL', filters=ours)
            same_packets(f'its {stream}', found, packets_of(self.film, stream, seconds=120, filters=films))
        return f'{len(segments)} segments, none of them clear; with key.bin the first 120 s of prog.mp4, bit for bit'

    def dash(self, name, seconds):
        """The tracks of a manifest whose files are all there and add up to its length."""
        tracks = tracks_of(self.read(name).decode())
        same('its AdaptationSets', [t.kind for t in tracks], ['video', 'audio'])
        self.holds(os.path.dirname(name), ['manifest.mpd', *(file for t in tracks for file in t.files)])
        for t in tracks:
            near(f'the seconds of its {t.kind}', sum(t.lengths), seconds, 0.1)
        return tracks

    def dash_packets(self, name, track, *options):
        """The packets of one track of a DASH set, its files read as one."""
        joined, folder = 'concat:' + '|'.join(track.files), self.path(os.path.dirname(name))
        return packets_of(joined, track.kind[0], *options, cwd=folder)

    def dash_20m(self, name):
        tracks = self.dash(name, 180)
        for t in tracks:
            same_packets(f'its {t.kind}', self.dash_packets(name, t), packets_of(self.path('prog_20m.mp4'), t.kind[0]))
        same("the lengths of its picture's segments, in seconds", set(tracks[0].lengths), {4})
        return 'prog_20m.mp4, bit for bit, in segments of 4 s'

    def clearkey(self, name):
        folder, tracks = os.path.dirname(name), self.dash(name, 120)
        keys = self.keys()[folder]
        if {t.kid for t in tracks} != set(keys):
            raise Wrong('its manifest does not name the keys of keys.json')
        for t in tracks:
            init, *segments = t.files
            data, entry = self.read(f'{folder}/{init}'), {'video': 'encv', 'audio': 'enca'}[t.kind]
            protection = f'moov/trak/mdia/minf/stbl/stsd/{entry}/sinf'
            same(f'how its {t.kind} is encrypted',
                 [data[body + 4:body + 8] for body, _ in boxes(data, f'{protection}/schm')], [b'cenc'])
            if [data[body + 8:body + 24].hex() for body, _ in boxes(data, f'{protection}/schi/tenc')] != [t.kid]:
                raise Wrong(f'its {t.kind} does not name the key its manifest names')
            for segment in segments:
                no_clear_samples(segment, self.read(f'{folder}/{segment}'))
            film = packets_of(self.film, f'{t.kind[0]}:0', seconds=120)
            same_packets(f'its {t.kind}', self.dash_packets(name, t, '-decryption_key', keys[t.kid]), film)
            for other in (None, *(keys[kid] for kid in keys if kid != t.kid)):
                try:
                    found = self.dash_packets(name, t, *(('-decryption_key', other) if other else ()))
                except Wrong:
                    continue  # ffmpeg can't even open it.
                readable = len(set(found) & set(film))
                if readable:
                    how = 'the other key' if other else 'no key'
                    raise Wrong(f'{readable} packets of its {t.kind} can be read with {how}')
        found = 'with it the first 120 s of prog.mp4, bit for bit, and no packet of them without it'
        if len(keys) == 1:
            return f'one key for picture and sound: {found}'
        return f'a key each for picture and sound: {found} or with the other'

    def prog_20m(self, name):
        media = Media(self.path(name))
        said = [media.picture('h264', P1080, 180), media.sound('aac', 'stereo', 180),
                steady([(at, size) for packets in media.packets for at, size, _ in packets], 19, 23)]
        with open(self.path(name), 'rb') as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as data:
            if next(boxes(data, 'moov')) > next(boxes(data, 'mdat')):
                raise Wrong('its index stands behind the film, so it is no fast start')
        return ', '.join([*said, 'fast start'])

    def cut(self, name):
        media = Media(self.path(name))
        for stream in ('v:0', 'a:0'):
            # The cut may go through the last packet.
            found, film = packets_of(self.path(name), stream)[:-1], packets_of(self.film, stream, seconds=60)
            same_packets(f'its {stream}', found, film[:len(found)])
        said = cut_off(min(float(s['duration']) for s in media.streams),
                       max(at for packets in media.packets for at, _, _ in packets))
        return f"prog.mp4's beginning, bit for bit; {said}"

    def styled(self, name):
        same('its lines', styled_lines(self.read(name).decode()), STYLED)
        return 'a red line placed at 960,200 from 2 s to 8 s, one in italics at the top left from 10 s to 16 s'

    def ass(self, name):
        same('its streams', [s['codec_name'] for s in streams_of(self.path(name))], ['h264', 'aac', 'ass'])
        for stream in ('v:0', 'a:0'):
            film = packets_of(self.film, stream, seconds=60)
            same_packets(f'its {stream}', packets_of(self.path(name), stream), film)
        track, script = self.subtitles(name, 'ass').decode(), self.read('styled.ass').decode()
        same('its lines', styled_lines(track), styled_lines(script))
        same('its styles', *(re.findall('^Style:.*', text, re.M) for text in (track, script)))
        return "the first 60 s of prog.mp4, bit for bit, with styled.ass's style and lines"

    def ass_heavy(self, name):
        media = Media(self.path(name))
        said = [media.picture('h264', P720, HEAVY_SECONDS), media.sound('aac', 'stereo', HEAVY_SECONDS)]
        same('its lines', styled_lines(self.subtitles(name, 'ass').decode()), styled_lines(heavy_script()))
        return ', '.join([*said, f'{SIGNS} moving signs at once throughout'])

    def subtitles(self, name, kind, n=0):
        """A subtitle track of a film, as a file of its own."""
        return run('ffmpeg', '-v', 'error', '-i', self.path(name), '-map', f'0:s:{n}', '-c', 'copy', '-f', kind, '-')

    def pgs(self, name):
        if self.read(name) != pgs_track():
            raise Wrong('it is not the track accept.py makes')
        return ', '.join(f'"{text}" from {start} s to {end} s' for start, end, text in PGS_CUES)

    def pgs_film(self, name):
        media = Media(self.path(name))
        said = [media.picture('h264', P1080, 14), media.sound('aac', 'stereo', 14)]
        same('its subtitles', media.streams[2]['codec_name'], 'hdmv_pgs_subtitle')
        same('the times of its subtitle packets', [at for at, _, _ in media.packets[2]], [2, 5, 7, 10])
        if pgs_segments(self.subtitles(name, 'sup')) != pgs_segments(self.read('pgs.sup')):
            raise Wrong("its subtitles are not pgs.sup's")
        return ', '.join([*said, "pgs.sup's pictures at 2, 5, 7 and 10 s"])

    def dvb(self, name):
        media = Media(self.path(name))
        same('its streams', [s['codec_name'] for s in media.streams], ['h264', 'aac', 'dvb_subtitle'])
        near('its first subtitle comes, in seconds', min(at for at, _, _ in media.packets[2]), 2, 0.1)
        return "pgs.sup's first picture at 2 s, as DVB has it"

    def russian(self, name):
        if self.read(name) != russian_srt():
            raise Wrong('it is not the text accept.py writes')
        return '150 Russian cues in Windows-1251, one every 4 s'

    def sounds(self, name):
        path, media = self.path(name), Media(self.path(name))
        same('its sounds', [(s.get('tags', {}).get('title'), s['codec_name']) for s in media.streams[1:]], SOUNDS)
        for n, (_, codec) in enumerate(SOUNDS, 1):
            media.sound(codec, 'stereo', 60, n)
        same('their tones in Hz', [pitch(path, n) for n in range(8)], list(range(300, 1100, 100)))
        same_packets('its picture', packets_of(path, 'v:0'), packets_of(self.film, 'v:0', seconds=60))
        titles = ', '.join(title for title, _ in SOUNDS)
        return f"60 s of prog.mp4's picture, bit for bit; {titles}, from 300 to 1000 Hz"

    def flags(self, name):
        path, media = self.path(name), Media(self.path(name))
        as_flagged(media.streams)
        for n in (1, 2, 3):
            media.sound('aac', 'stereo', 60, n)
        same("its sounds' tones in Hz", [pitch(path, n) for n in range(3)], [300, 500, 700])
        for n, cues in enumerate((FORCED, mksubs.cues('eng', 60), mksubs.cues('spa', 60))):
            if self.subtitles(name, 'srt', n).decode() != srt(cues):
                raise Wrong(f'track {4 + n} does not have the cues it should')
        same_packets('its picture', packets_of(path, 'v:0'), packets_of(self.film, 'v:0', seconds=60))
        return ("60 s of prog.mp4's picture, bit for bit; sounds: English commentary, English (default), Japanese; "
                'subtitles: English forced, English, Spanish (default)')

    def sound_only(self, name):
        same('its streams', [s['codec_type'] for s in streams_of(self.path(name))], ['audio'])
        return f"{Media(self.path(name)).sound('aac', 'stereo', 60, 0)}, 60 s, no picture"

    def radio(self, name):
        folder = os.path.dirname(name)
        segments = minute_of(self.read(f'{folder}/sound.m3u8').decode())
        self.holds(folder, ['index.m3u8', 'sound.m3u8', 'init.mp4', *segments])
        media = Media(self.path(name))
        sound_alone(self.read(name).decode(), media.streams)
        for segment, seconds in segments.items():
            whole_sound(segment, self.read(f'{folder}/{segment}'), seconds)
        said = media.sound('aac', 'stereo', 60, 0)
        return f'{said}, 60 s in {len(segments)} segments, no picture, and its master names only the sound'

    def captions(self, name):
        said = Media(self.path(name)).picture('h264', (640, 360), 40)
        # ffmpeg's own reader shows the first channel that speaks, and says of the other nothing.
        srt = run('ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', f'movie={os.path.basename(name)}[out0+subcc]', '-map', '0:s',
                  '-f', 'srt', '-', cwd=os.path.dirname(self.path(name))).decode()
        same('what is said', re.findall(r'CC\d at \d\d:\d\d', srt), [caption(1, start) for start, _ in CAPTIONS[1]])
        starts = [int(whole) + int(part) / 1000 for whole, part in re.findall(r'(\d\d),(\d\d\d) -->', srt)]
        for shown, (start, _) in zip(starts, CAPTIONS[1]):
            near('a caption begins behind the first, in seconds', shown - starts[0], start - CAPTIONS[1][0][0], 0.1)
        same('what its playlist says of captions', b'CLOSED-CAPTIONS' in self.read(name), False)
        return f'{said}, with captions in channels 1 and 3 that its playlist says nothing of'

    def captions_said(self, name):
        text, short = self.read(name).decode(), os.path.basename(name)
        inside = {'empty_master.m3u8': 'empty.m3u8', 'mp4_master.m3u8': 'mp4.m3u8'}.get(short, 'index.m3u8')
        same('its playlists', [line for line in text.splitlines() if not line.startswith('#')], [inside])
        same('its codecs', re.findall('CODECS="([^"]*)"', text), ['avc1.64001e,mp4a.40.2'])
        said = re.findall(r'CLOSED-CAPTIONS=(NONE|"cc")$|INSTREAM-ID="(\w+)"', text, re.MULTILINE)
        what, words = {'none.m3u8': ([('NONE', '')], 'that there are none'),
                       'named.m3u8': ([('', 'CC1'), ('"cc"', '')], 'that they are in channel 1')}.get(short, ([], 'nothing'))
        same('what it says of captions', said, what)
        return f'{inside}, and says of its captions {words}'

    def empty_captions(self, name):
        said, whole = Media(self.path(name)), self.read(os.path.dirname(name) + '/index.m3u8').decode()
        same('its parts', parts_of(self.read(name).decode()), parts_of(whole)[:5])
        first = min(start for start, _ in CAPTIONS[1])
        return f'{said.picture("h264", (640, 360), 10)}, the beginning of index.m3u8, whose first captions come at {first} s'

    def cuts(self, name):
        folder, playlist = os.path.dirname(name), self.read(name).decode()
        files = [part.split('\n')[1] for part in parts_of(playlist)]
        self.holds(folder, ['index.m3u8', *files])
        same('its parts and cuts', [len(parts_of(part)) for part in playlist.split('#EXT-X-DISCONTINUITY')], [10, 4, 8])
        said = []
        for first, last, rate, channels, starts in ((files[0], files[-1], 48000, 2, (1.4, 35.4)),
                                                    (files[10], files[13], 44100, 1, (1.4, 7.4))):
            medias = [Media(self.path(f'{folder}/{file}')) for file in (first, last)]
            for media in medias:
                sound = next(s for s in media.streams if s['codec_type'] == 'audio')
                same("a part's sound", (int(sound['sample_rate']), sound['channels']), (rate, channels))
            for media, start in zip(medias, starts):
                found = float(media.streams[0]['start_time'])
                if abs(found - start) > 0.2:
                    raise Wrong(f'a part begins at {found} on its clock, not at {start}')
            said.append(f'{rate} Hz with {channels}')
        return f'22 parts of 2 s, four of them an advertisement on a clock of its own; sound: {" and ".join(said)}'

    def hlg(self, name):
        media = Media(self.path(name))
        said = [media.picture('hevc', P1080, 20, 'yuv420p10le'), media.sound('aac', 'stereo', 20)]
        same('its profile and tag', [media.streams[0][key] for key in ('profile', 'codec_tag_string')],
             ['Main 10', 'hvc1'])
        # The file names the colours and so does the picture in it, and an engine may ask either.
        data = self.read(name)
        same('the colours the file names',
             [data[start:end] for start, end in boxes(data, 'moov/trak/mdia/minf/stbl/stsd/hvc1/colr')],
             [b'nclx' + struct.pack('>HHHB', 9, 18, 9, 0)])
        # The first five pictures speak for all of them.
        plain_hlg(json.loads(run('ffprobe', '-v', 'error', '-of', 'json', '-select_streams', 'v', '-read_intervals',
                                 '%+#5', '-show_entries', f"frame={','.join(HLG)}:frame_side_data=side_data_type",
                                 self.path(name)))['frames'])
        return ', '.join([*said, 'Main 10, plain HLG with BT.2020 colours'])

    def tv(self, name):
        path, media = self.path(name), Media(self.path(name))
        if set(self.read(name)[::188]) != {0x47}:
            raise Wrong('it is no transport stream')
        said = [media.picture('h264', P1080, 60, rate=25), media.sound('mp2', 'stereo', 60)]
        # A quarter of the columns tells idet as much, in half the time.
        look = 'scale=480:1080:flags=neighbor,idet,metadata=print:key=lavfi.idet.multiple.current_frame:file=-'
        seen = run('ffmpeg', '-v', 'error', '-i', path, '-map', '0:v', '-vf', look, '-f', 'null', '-').decode()
        top_field_first(media.streams[0]['field_order'], re.findall('current_frame=(.*)', seen))
        return ', '.join([*said, 'MPEG-TS, every picture two moments, the top field first'])

    def hi10p(self, name):
        media = Media(self.path(name))
        said = [media.picture('h264', P720, 60, 'yuv420p10le'), media.sound('flac', 'stereo', 60)]
        same('its profile', media.streams[0]['profile'], 'High 10')
        return ', '.join([*said, 'High 10, 10 bits'])

    def container(self, name):
        """A short film in a container of its own, whatever its name says."""
        file, path, data = os.path.basename(name), self.path(name), self.read(name)
        kind, *codecs = CONTAINERS[file]
        same('its container', json.loads(run('ffprobe', '-v', 'error', '-of', 'json', '-show_format', path))
             ['format']['format_name'], kind)
        media, seconds = Media(path), 12 if file == 'disc.m2ts' else 20
        same('its streams', [s['codec_name'] for s in media.streams], codecs)
        begins = min(at for packets in media.packets for at, _, _ in packets)
        for n, packets in enumerate(media.packets):
            if packets:
                near(f'stream {n} begins, in seconds', min(packets)[0] - begins, 0, 0.1)
                near(f'stream {n} ends, in seconds', max(packets)[0] - begins, seconds, 0.2)
        size = 192 if file.endswith('.m2ts') else 188
        if kind == 'mpegts' and set(data[size - 188::size]) != {0x47}:
            raise Wrong(f'its packets have not {size} bytes each')
        same('whether it has an index that only some have', b'keyframes' in data or b'Xing' in data or b'Info' in data[:999],
             file == 'film.flv')
        return f"{kind.split(',')[0]} with {' and '.join(codecs)}, {seconds} s"

    def sample(self, name):
        """What someone else's file holds, as far as ffprobe knows it."""
        said = []
        for s in streams_of(self.path(name)):
            words = [s.get('codec_name', 'something unknown'), s.get('color_transfer', '')]
            words += [f"Dolby Vision profile {d['dv_profile']}" for d in s.get('side_data_list', [])
                      if 'dv_profile' in d]
            said.append(' '.join(filter(None, words)))
        if not said:
            raise Wrong('ffprobe finds nothing in it')
        return ', '.join(said)


# containers/: what ffprobe calls each one, and the codecs in it. It lists an AC-3 beside every TrueHD of a disc, where
# there may be one in the same packets. ffmpeg writes none.
CONTAINERS = {
    'film.mov': ('mov,mp4,m4a,3gp,3g2,mj2', 'h264', 'aac'), 'film.3gp': ('mov,mp4,m4a,3gp,3g2,mj2', 'h264', 'aac'),
    'fragments.mp4': ('mov,mp4,m4a,3gp,3g2,mj2', 'h264', 'aac'), 'indexed.mp4': ('mov,mp4,m4a,3gp,3g2,mj2', 'h264', 'aac'),
    'film.flv': ('flv', 'h264', 'aac'), 'noindex.flv': ('flv', 'h264', 'aac'),
    'vp9_opus.webm': ('matroska,webm', 'vp9', 'opus'), 'vp8_vorbis.webm': ('matroska,webm', 'vp8', 'vorbis'),
    'stream.mp4': ('mpegts', 'h264', 'aac'), 'ac3.m2ts': ('mpegts', 'h264', 'ac3'), 'dts.m2ts': ('mpegts', 'h264', 'dts'),
    'disc.m2ts': ('mpegts', 'h264', 'truehd', 'ac3', 'pcm_bluray', 'eac3'), 'opus.ogg': ('ogg', 'opus'),
    'noindex.mp3': ('mp3', 'mp3'), 'tone.flac': ('flac', 'flac'), 'tone.wav': ('wav', 'pcm_s16le'),
    'tone.aac': ('aac', 'aac'), 'tone.mka': ('matroska,webm', 'aac'),
}


CHECKS = [
    ('keys.json', Checks.keys_file), ('hevc_ac3.mkv', Checks.hevc), ('hevc_eac3.mkv', Checks.hevc_eac3),
    ('seekhead.mkv', Checks.seekhead), ('hls_aes/index.m3u8', Checks.hls), ('dash_ck1/manifest.mpd', Checks.clearkey),
    ('dash_ck2/manifest.mpd', Checks.clearkey), ('prog_20m.mp4', Checks.prog_20m),
    ('dash_20m/manifest.mpd', Checks.dash_20m), ('cut.mp4', Checks.cut), ('styled.ass', Checks.styled),
    ('ass.mkv', Checks.ass), ('ass_heavy.mkv', Checks.ass_heavy), ('pgs.sup', Checks.pgs), ('pgs.mkv', Checks.pgs_film),
    ('dvb.ts', Checks.dvb),
    ('subs_cp1251.srt', Checks.russian), ('sounds.mkv', Checks.sounds), ('hi10p.mkv', Checks.hi10p),
    ('flags.mkv', Checks.flags), ('sound.m4a', Checks.sound_only), ('radio/index.m3u8', Checks.radio),
    ('hlg.mp4', Checks.hlg), ('tv_1080i.ts', Checks.tv), ('cuts/index.m3u8', Checks.cuts),
    ('captions/index.m3u8', Checks.captions), ('captions/mp4.m3u8', Checks.captions), ('captions/none.m3u8', Checks.captions_said),
    ('captions/named.m3u8', Checks.captions_said), ('captions/master.m3u8', Checks.captions_said),
    ('captions/mp4_master.m3u8', Checks.captions_said),
    ('captions/empty_master.m3u8', Checks.captions_said), ('captions/empty.m3u8', Checks.empty_captions),
    *((f'containers/{name}', Checks.container) for name in CONTAINERS),
]


# The set of old formats: codec, how it says that its lines lie (or None), size, the shape of a pixel, the tag
# of its codec in the file (or None) and its sound.
SD, HD, SMALL, WEB = (720, 576), P1080, (352, 288), (640, 352)
# In these the film goes on in another part of its file: after 4 s, and after 10.
PARTS = (100, 250)
OLD = {
    'mpeg2_576i.ts': ('mpeg2video', 'tt', SD, '64:45', None, 'mp2'),
    'mpeg2_1080i.ts': ('mpeg2video', 'tt', HD, '1:1', None, 'mp2'),
    'mpeg2_576p.ts': ('mpeg2video', 'progressive', SD, '64:45', None, 'mp2'),
    'mpeg1.ts': ('mpeg1video', 'progressive', SMALL, '1:1', None, 'mp2'),
    'mpeg1.mpg': ('mpeg1video', 'progressive', SMALL, '1:1', None, 'mp2'),
    'xvid.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_b.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_packed.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_cut.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_cut_ac3.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'ac3'),
    'xvid_cut_mp2.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp2'),
    'xvid_cut_dts.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'dts'),
    'xvid_untold.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_broken.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_parts.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'mp3'),
    'xvid_adpcm_ms.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'adpcm_ms'),
    'xvid_adpcm_ima_wav.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'adpcm_ima_wav'),
    'xvid_wmav1.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'wmav1'),
    'xvid_wmav2.avi': ('mpeg4', None, WEB, '1:1', 'XVID', 'wmav2'),
    'divx3_div3.avi': ('msmpeg4v3', None, WEB, '1:1', 'DIV3', 'mp3'),
    'divx3_mp43.avi': ('msmpeg4v3', None, WEB, '1:1', 'MP43', 'mp3'),
    'divx3_mp42.avi': ('msmpeg4v2', None, WEB, '1:1', 'MP42', 'mp3'),
}


# Of these there is a spoiled copy too, and of every VC-1 film. In two more the size changes after ten seconds.
SPOILED = ['mpeg2_576i.ts', 'mpeg1.ts', 'mpeg1.mpg', 'xvid_b.avi', 'xvid_packed.avi', 'divx3_div3.avi',
           'divx3_mp43.avi', 'divx3_mp42.avi']
SIZES = {'sizes.ts': ('mpeg2video', SD, HD), 'sizes.avi': ('mpeg4', WEB, (320, 176))}


# How many bytes of sound a second have the films whose sound is cut anywhere, and with what its frames begin.
CUT = {'xvid_cut.avi': (16000, b'\xff\xfb'), 'xvid_cut_ac3.avi': (24000, b'\x0b\x77'),
       'xvid_cut_mp2.avi': (24000, b'\xff\xfd'), 'xvid_cut_dts.avi': (96000, b'\x7f\xfe\x80\x01')}

# The number that Windows, and with it an AVI, has for a sound that only our own decoder plays.
NUMBERS = {'adpcm_ms': 0x02, 'adpcm_ima_wav': 0x11, 'wmav1': 0x160, 'wmav2': 0x161}


class OldChecks(Checks):
    """The checks of the set of old formats."""

    def pictures(self, name):
        """The MD5 of every picture of a film in the order they show, all of them decoded; Wrong when one breaks."""
        said = run('ffmpeg', '-v', 'error', '-xerror', '-i', self.path(name), '-map', '0:v', '-fps_mode', 'passthrough',
                   '-f', 'framemd5', '-').decode()
        return [line.split(',')[5].strip() for line in said.splitlines() if not line.startswith('#')]

    def film(self, name):
        codec, order, size, pixel, tag, sound = OLD[name]
        path, streams = self.path(name), streams_of(self.path(name))
        same('its streams', [s['codec_name'] for s in streams], [codec, sound])
        s = streams[0]
        same('its picture', (s['width'], s['height'], s['pix_fmt'], s['sample_aspect_ratio']), (*size, 'yuv420p', pixel))
        said, pictures = [f'{codec} {size[0]}x{size[1]}, 20 s, {sound}'], self.pictures(name)
        same('the number of its pictures', len(pictures), 500)
        if tag:
            same("its codec's tag", s['codec_tag_string'], tag)
            said.append(f'tag {tag}')
        if order == 'progressive':
            same('its field order', s['field_order'], order)
        elif order:
            look = 'idet,metadata=print:key=lavfi.idet.multiple.current_frame:file=-'
            seen = run('ffmpeg', '-v', 'error', '-i', path, '-map', '0:v', '-vf', look, '-f', 'null', '-').decode()
            top_field_first(s['field_order'], re.findall('current_frame=(.*)', seen))
            said.append('every picture two moments, the top field first')
        if name in CUT:
            same("that it shows xvid.avi's pictures", pictures == self.pictures('xvid.avi'), True)
            said.append(self.cut_sound(name, *CUT[name]))
        elif name == 'xvid_untold.avi':
            same("that it is xvid.avi", self.read(name) == untold(self.read('xvid.avi')), True)
            same('how long it says it is', {self.number(name, at) for at in lengths_in(self.read(name))}, {0})
            said.append("its header doesn't say how long it is")
        elif name == 'xvid_broken.avi':
            same("that it is xvid.avi", self.read(name) == broken(self.read('xvid.avi')), True)
            said.append('it breaks off in its last piece, and nothing says so')
        elif name == 'xvid_parts.avi':
            same("that it is xvid.avi", self.read(name) == parted(self.read('xvid.avi'), PARTS), True)
            same("that it shows xvid.avi's pictures", pictures == self.pictures('xvid.avi'), True)
            said.append(f'{1 + len(PARTS)} parts, from picture ' + ' and '.join(map(str, PARTS)))
        elif sound in NUMBERS:
            same("that it shows xvid.avi's pictures", pictures == self.pictures('xvid.avi'), True)
            said.append(self.blocks(name, NUMBERS[sound]))
        elif codec == 'mpeg4':
            said.append(self.packing(name, pictures))
        return ', '.join(said)

    def blocks(self, name, number):
        """How the sound of a film lies in it that comes in blocks, and that Windows has a `number` for."""
        data = self.read(name)
        words = data.index(b'strf', data.index(b'strh\x38\0\0\0auds')) + 8
        said, _, _, second, block = struct.unpack_from('<HHIIH', data, words)
        same("its sound's number", said, number)
        start, end = next((a, b) for _, a, b in riff(data, 12, len(data)) if data[a:a + 4] == b'movi')
        sizes = [b - a for chunk, a, b in riff(data, start + 4, end) if chunk == b'01wb']
        same('the sizes of its pieces', set(sizes), {block})
        near('how long its sound lasts', sum(sizes) / second, 20, 0.2)
        return f'{len(sizes)} blocks of {block} bytes'

    def cut_sound(self, name, rate, head):
        """How the sound of a film lies in it, whose frames begin with `head`."""
        data = self.read(name)
        start, end = next((a, b) for _, a, b in riff(data, 12, len(data)) if data[a:a + 4] == b'movi')
        pieces = [data[a:b] for chunk, a, b in riff(data, start + 4, end) if chunk == b'01wb']
        near('how long its sound lasts', sum(map(len, pieces)) / rate, 20, 0.1)
        whole = sum(piece.startswith(head) for piece in pieces)
        if whole > len(pieces) / 5:
            raise Wrong(f'{whole} of its {len(pieces)} pieces of sound begin with a frame')
        # Whoever puts the pieces together finds whole frames, all of one size or one byte apart.
        sizes = {int(size) for size, _ in self.sound_packets(name)[1:-1]}
        if max(sizes) - min(sizes) > 1:
            raise Wrong(f'its frames have {len(sizes)} sizes')
        said = struct.unpack_from('<I', data, data.index(b'strh\x38\0\0\0auds') + 40)[0]
        same('what its header counts', said, len(pieces) if name == 'xvid_cut.avi' else sum(map(len, pieces)))
        return f'{whole} of its {len(pieces)} pieces of sound begin with a frame'

    def number(self, name, at):
        return struct.unpack_from('<I', self.read(name), at)[0]

    def sound_packets(self, name):
        return packets_of(self.path(name), 'a:0')

    def packing(self, name, pictures):
        """How an MPEG-4 film's B-frames lie in it."""
        data = self.read(name)
        movi = next((a, b) for _, a, b in riff(data, 12, len(data)) if data[a:a + 4] == b'movi')
        # ffmpeg may end with an empty chunk, for "the last picture once more".
        chunks = [data[a:b] for chunk, a, b in riff(data, movi[0] + 4, movi[1]) if chunk == b'00dc' and b > a]
        b_frames = sum(chunk[at + 4] >> 6 == 2 for chunk in chunks for at in self.every(chunk, VOP))
        full = sum(len(self.every(chunk, VOP)) > 1 for chunk in chunks)
        same('how many chunks its picture has', len(chunks), 500)
        if name == 'xvid.avi':
            same('its B-frames', (b_frames, full), (0, 0))
            return 'no B-frames'
        if b_frames < 250:
            raise Wrong(f'it has {b_frames} B-frames only')
        if name == 'xvid_b.avi':
            same('its chunks of more than one picture', full, 0)
            return f'{b_frames} B-frames, a chunk each'
        same('whether it says that they are packed', PACKED_BY in data, True)
        if full < 100:
            raise Wrong(f'{full} chunks only have more than one picture')
        same("that it shows xvid_b.avi's pictures", pictures == self.pictures('xvid_b.avi'), True)
        head = data.index(b'strh') + 8
        same('the room for its largest picture', struct.unpack_from('<I', data, head + 36)[0], max(map(len, chunks)))
        return f'{b_frames} B-frames, {full} chunks of two pictures'

    @staticmethod
    def every(chunk, code):
        return [m.start() for m in re.finditer(re.escape(code), chunk)]

    def vc1(self, name):
        streams = streams_of(self.path(name))
        same('its streams', [(s['codec_name'], s.get('profile')) for s in streams], [('vc1', 'Advanced'), ('aac', 'LC')])
        # Matroska has it as Windows does, with what a decoder needs to begin behind the header.
        data = self.read(name)
        at = data.find(b'WVC1')
        if at < 0 or b'\0\0\1\x0f' not in data[at:at + 200]:
            raise Wrong("its header brings nothing for a decoder to begin with")
        near('the number of its pictures', len(self.pictures(name)), 500, 1)
        s = streams[0]
        return f"vc1 {s['width']}x{s['height']}, 20 s, aac, {s['field_order']}"

    def spoiled(self, name):
        whole = os.path.basename(name)
        found, film = self.read(name), self.read(whole)
        same('whether it is that film with the same damage as always',
             found == spoiled(film, picture_places(self.path(whole))), True)
        return f'{sum(a != b for a, b in zip(found, film))} of its {len(film)} bytes are wrong'

    def sizes(self, name):
        codec, first, then = SIZES[name]
        same('its codec', streams_of(self.path(name))[0]['codec_name'], codec)
        said = run('ffprobe', '-v', 'error', '-select_streams', 'v', '-show_entries', 'frame=width,height', '-of',
                   'csv=p=0', self.path(name)).decode()
        sizes = [(int(w), int(h)) for w, h in re.findall(r'^(\d+),(\d+)', said, re.M)]
        same('its sizes', [size for size, _ in itertools.groupby(sizes)], [first, then])
        near('the number of its pictures', len(sizes), 500, 2)
        return f'{codec}, {first[0]}x{first[1]} and then {then[0]}x{then[1]}'


def check_old(folder):
    """As `check`, for the set of old formats. VC-1 is somebody else's, and may be left out."""
    checks = OldChecks(folder, folder)
    vc1 = [name for name in checks.files('') if name.startswith('vc1_')] if os.path.isdir(folder) else []
    return prove(checks, [*((name, OldChecks.film) for name in OLD), *((name, OldChecks.vc1) for name in vc1),
                          *((name, OldChecks.sizes) for name in SIZES),
                          *((f'spoiled/{name}', OldChecks.spoiled) for name in [*SPOILED, *vc1])])


def check(folder, film, *names):
    """Prints a line for each file of a set, or for the files named; whether all of them are right."""
    checks = Checks(folder, film)
    samples = checks.files('samples') if os.path.isdir(checks.path('samples')) else []
    return prove(checks, [*CHECKS, *((f'samples/{sample}', Checks.sample) for sample in samples)], *names)


def prove(checks, proofs, *names):
    right = True
    for name, proof in proofs:
        if names and name not in names:
            continue
        try:
            if not os.path.isfile(checks.path(name)):
                raise Wrong('it is missing')
            line = f'ok    {name}: {proof(checks, name)}'
        except Exception as e:  # A broken file can trip a reader anywhere, and the other files still get their lines.
            right, line = False, f'WRONG {name}: ' + (str(e) if isinstance(e, Wrong) else f'{type(e).__name__}: {e}')
        print(line, flush=True)
    return right


def main(command='', *args):
    def read(name):
        with open(name, 'rb') as f:
            return f.read()

    def write(name, data):
        with open(name, 'wb') as f:
            f.write(data)

    if command == 'check':
        return 0 if check(*args) else 1
    if command == 'check-old':
        return 0 if check_old(*args) else 1
    if command == 'pgs':
        write(args[0], pgs_track())
    elif command == 'heavy':
        write(args[0], heavy_script().encode())
    elif command == 'cuts':
        write(args[2], with_advert(read(args[0]).decode(), read(args[1]).decode()).encode())
    elif command == 'captions':
        write(args[1], captioned(read(args[0])))
    elif command == 'srt':
        write(args[0], russian_srt())
    elif command == 'join':
        write(args[2], join_manifests(read(args[0]), read(args[1]), *args[3:]).encode())
    elif command == 'pack':
        write(args[1], packed(read(args[0])))
    elif command == 'recut':
        write(args[1], recut(read(args[0]), int(args[2]), 'miscounted' in args[3:]))
    elif command == 'untold':
        write(args[1], untold(read(args[0])))
    elif command == 'broken':
        write(args[1], broken(read(args[0])))
    elif command == 'parts':
        write(args[1], parted(read(args[0]), [int(n) for n in args[2:]]))
    elif command == 'spoil':
        write(args[1], spoiled(read(args[0]), picture_places(args[0])))
    elif command == 'seekhead':
        write(args[1], second_seekhead(read(args[0])))
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main(*sys.argv[1:]))
    except Wrong as e:
        sys.exit(f'accept.py {sys.argv[1]}: {e}')
