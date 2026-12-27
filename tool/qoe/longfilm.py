"""A film N times over, made up as it is read: hours to jump about in, and nothing of it on the disk.

open_film(path, times) reads as an open file does, and has .size. A Matroska film (as ffmpeg writes it) gets new cluster
times and a new index, an MP4 a new sample table; the picture and the sound are read from the film itself. Its index is
where such films mostly have it: at the end of a Matroska film, before the picture in an MP4. index='front' or 'end' puts
it elsewhere, and 'bare' leaves out of a Matroska film's what older files don't have: how long each line of the subtitles
is on and where in its cluster it is. mpv goes back further for each jump then.
"""
import bisect, functools, math, os, struct


class Parts:
    """Bytes of our own and stretches of a file, one after another."""

    def __init__(self, path):
        self.path = path
        self.starts, self.parts, self.size = [], [], 0

    def add(self, part):
        """part: bytes, or (offset in the file, length)."""
        n = len(part) if isinstance(part, bytes) else part[1]
        if n:
            self.starts.append(self.size)
            self.parts.append(part)
            self.size += n

    def read(self, f, at, n):
        i = bisect.bisect_right(self.starts, at) - 1
        part, off = self.parts[i], at - self.starts[i]
        if isinstance(part, bytes):
            return part[off:off + n]
        f.seek(part[0] + off)
        return f.read(min(n, part[1] - off))


class Reader:
    """An open film: seek and read, as of a file."""

    def __init__(self, parts):
        self.parts, self.size, self.at = parts, parts.size, 0
        self.f = open(parts.path, 'rb')

    def seek(self, at):
        self.at = at

    def read(self, n):
        out = bytearray()
        while len(out) < n and self.at < self.size:
            got = self.parts.read(self.f, self.at, n - len(out))
            if not got:
                break
            out += got
            self.at += len(got)
        return bytes(out)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.f.close()


def open_film(path, times=1, index=None):
    if times <= 1 and index is None:
        return Reader(plain(path, os.path.getsize(path)))
    return Reader(parts_of(path, os.stat(path).st_mtime_ns, max(times, 1), index))


def plain(path, size):
    parts = Parts(path)
    parts.add((0, size))
    return parts


@functools.lru_cache(maxsize=8)
def parts_of(path, _changed, times, index):
    kind = os.path.splitext(path)[1].lower()
    if kind not in ('.mkv', '.mp4'):
        raise ValueError(f'only a .mkv or an .mp4 is played several times over, not {os.path.basename(path)}')
    with open(path, 'rb') as f:
        return (matroska if kind == '.mkv' else mp4)(path, f, times, index)


# Matroska: elements of an id, a length and what is in them.
EBML, SEGMENT, SEEK_HEAD, INFO, TRACKS = 0x1A45DFA3, 0x18538067, 0x114D9B74, 0x1549A966, 0x1654AE6B
CLUSTER, CUES, TIME, DURATION, CHECKSUM = 0x1F43B675, 0x1C53BB6B, 0xE7, 0x4489, 0xBF
CUE_POINT, CUE_TIME, CUE_PLACE, CUE_TRACK, CUE_CLUSTER = 0xBB, 0xB3, 0xB7, 0xF7, 0xF1
CUE_IN_CLUSTER, CUE_LASTS = 0xF0, 0xB2


def vint(buf, at, keep):
    """The number at at, and where it ends. keep leaves the length's mark in, as ids have it."""
    first = buf[at]
    n = 9 - first.bit_length()
    value = int.from_bytes(buf[at:at + n], 'big')
    return value if keep else value & ((1 << 7 * n) - 1), at + n


def children(buf, at, end):
    while at < end:
        i, p = vint(buf, at, True)
        n, p = vint(buf, p, False)
        yield i, p, n
        at = p + n


def element(i, body):
    return i.to_bytes((i.bit_length() + 7) // 8, 'big') + (1 << 56 | len(body)).to_bytes(8, 'big') + body


def number(i, value):
    return element(i, value.to_bytes(8, 'big'))


def matroska(path, f, times, index):
    size = os.path.getsize(path)

    def head(at):
        f.seek(at)
        buf = f.read(12)
        i, p = vint(buf, 0, True)
        n, p = vint(buf, p, False)
        return i, at + p, n

    def body(at, n):
        f.seek(at)
        return f.read(n)

    i, at, n = head(0)
    if i != EBML:
        raise ValueError('no Matroska film')
    ebml = body(0, at + n)
    i, at, n = head(at + n)
    begin = at
    info = tracks = cues = None
    clusters = []
    while at < size:
        i, p, n = head(at)
        if i == INFO:
            info = body(p, n)
        elif i == TRACKS:
            tracks = body(p, n)
        elif i == CUES:
            cues = body(p, n)
        elif i == CLUSTER:
            # In front of its blocks: its time, and a checksum and the places of others, which would be wrong from now on.
            start, peek, t = 0, body(p, min(n, 64)), None
            while start < len(peek) - 9 and peek[start] in (TIME, CHECKSUM, 0xA7, 0xAB):
                j, q = vint(peek, start, True)
                m, q = vint(peek, q, False)
                if j == TIME:
                    t = int.from_bytes(peek[q:q + m], 'big')
                start = q + m
            if t is None:
                raise ValueError('a cluster without its time in front')
            clusters.append((at - begin, t, p + start, n - start, start))
        at = p + n
    if not (info and tracks and cues and clusters):
        raise ValueError('a film without an index')
    lasts, kept = 0.0, b''
    for i, p, n in children(info, 0, len(info)):
        if i == DURATION:
            lasts = struct.unpack('>f' if n == 4 else '>d', info[p:p + n])[0]
        elif i != CHECKSUM:
            kept += element(i, info[p:p + n])
    each = math.ceil(lasts)
    info = element(INFO, kept + element(DURATION, struct.pack('>d', each * (times - 1) + lasts)))
    tracks = element(TRACKS, tracks)

    points = []
    for i, p, n in children(cues, 0, len(cues)):
        if i != CUE_POINT:
            continue
        t, places = 0, []
        for j, q, m in children(cues, p, p + n):
            if j == CUE_TIME:
                t = int.from_bytes(cues[q:q + m], 'big')
            elif j == CUE_PLACE:
                got = {k: int.from_bytes(cues[r:r + o], 'big') for k, r, o in children(cues, q, q + m)}
                places.append(got)
        points.append((t, places))

    # What was in front of a cluster's blocks, by where the cluster was.
    before = {c[0]: c[4] for c in clusters}

    def rest_of(got):
        """How long what a place names is on, and where in its cluster it is by now: behind the time, which is 17 bytes."""
        out = b''
        if CUE_LASTS in got:
            out += number(CUE_LASTS, got[CUE_LASTS])
        if CUE_IN_CLUSTER in got:
            out += number(CUE_IN_CLUSTER, got[CUE_IN_CLUSTER] - before[got[CUE_CLUSTER]] + 17)
        return out if index != 'bare' else b''

    def heads(cluster, shift):
        # id 4, length 8, and the time: 1 for its id, 8 for its length, 8 for itself.
        return element(CLUSTER, b'')[:4] + (1 << 56 | (17 + cluster[3])).to_bytes(8, 'big') + number(TIME, cluster[1] + shift)

    # Where each cluster is within one round, by where it was.
    new, once = {}, 0
    for c in clusters:
        new[c[0]] = once
        once += 29 + c[3]

    def cues_from(first):
        return element(CUES, b''.join(
            element(CUE_POINT, number(CUE_TIME, t + k * each) + b''.join(
                element(CUE_PLACE, number(CUE_TRACK, got[CUE_TRACK])
                        + number(CUE_CLUSTER, first + k * once + new[got[CUE_CLUSTER]]) + rest_of(got))
                for got in places))
            for k in range(times) for t, places in points))

    def seek_head(where):
        return element(SEEK_HEAD, b''.join(
            element(0x4DBB, element(0x53AB, i.to_bytes(4, 'big')) + number(0x53AC, at)) for i, at in where))

    # Every number has eight bytes, so no length depends on where something is.
    top = len(seek_head([(INFO, 0), (TRACKS, 0), (CUES, 0)]))
    cues_size = len(cues_from(0))
    front = index == 'front'
    first = top + len(info) + len(tracks) + (cues_size if front else 0)
    cues_at = top + len(info) + len(tracks) if front else first + once * times
    whole = first + once * times + (0 if front else cues_size)

    parts = Parts(path)
    parts.add(ebml + SEGMENT.to_bytes(4, 'big') + (1 << 56 | whole).to_bytes(8, 'big')
              + seek_head([(INFO, top), (TRACKS, top + len(info)), (CUES, cues_at)]) + info + tracks
              + (cues_from(first) if front else b''))
    for k in range(times):
        for c in clusters:
            parts.add(heads(c, k * each))
            parts.add((c[2], c[3]))
    if not front:
        parts.add(cues_from(first))
    return parts


# MP4: boxes of a length, a name and what is in them.
def boxes(buf, at, end):
    while at + 8 <= end:
        n, name = struct.unpack_from('>I4s', buf, at)
        body = at + 8
        if n == 1:
            n, body = struct.unpack_from('>Q', buf, at + 8)[0], at + 16
        elif n == 0:
            n = end - at
        yield name, body, at + n
        at += n


def box(name, body):
    return struct.pack('>I4s', 8 + len(body), name) + body


def times_of(body, scale_at):
    """A header's (version, scale, where its duration is, duration); the scale of tkhd is the film's, not its own."""
    v = body[0]
    at = scale_at[v]
    long = v == 1
    return at, long, struct.unpack_from('>Q' if long else '>I', body, at)[0]


def put_time(body, at, long, value):
    out = bytearray(body)
    if not long and value >= 1 << 32:
        raise ValueError('so many times over the film is too long for its own clock')
    struct.pack_into('>Q' if long else '>I', out, at, value)
    return bytes(out)


def mp4(path, f, times, index):
    size = os.path.getsize(path)
    head, moov, data = b'', None, []
    at = 0
    while at < size:
        f.seek(at)
        top = f.read(16)
        n, name = struct.unpack_from('>I4s', top)
        skip = 8
        if n == 1:
            n, skip = struct.unpack_from('>Q', top, 8)[0], 16
        n = n or size - at
        if name == b'moov':
            f.seek(at + skip)
            moov = f.read(n - skip)
        elif name == b'mdat':
            data.append((at + skip, n - skip))
        elif name == b'moof':
            raise ValueError('a film in fragments')
        elif name == b'ftyp':
            f.seek(at)
            head = f.read(n)
        at += n
    if moov is None or len(data) != 1:
        raise ValueError('an MP4 without its index, or with its film in several places')
    (data_at, data_size), = data
    mvhd = next(moov[b:e] for name, b, e in boxes(moov, 0, len(moov)) if name == b'mvhd')
    film_scale = struct.unpack_from('>I', mvhd, 20 if mvhd[0] else 12)[0]

    def find(buf, *names):
        for name in names:
            b, e = next((b, e) for n, b, e in boxes(buf, 0, len(buf)) if n == name)
            buf = buf[b:e]
        return buf

    traks = [moov[b:e] for name, b, e in boxes(moov, 0, len(moov)) if name == b'trak']

    def scale_of(trak):
        mdhd = find(trak, b'mdia', b'mdhd')
        return struct.unpack_from('>I', mdhd, 20 if mdhd[0] else 12)[0]

    def table(stbl, name, form):
        """A table's rows; none when it isn't there."""
        for n, b, e in boxes(stbl, 0, len(stbl)):
            if n == name:
                count, = struct.unpack_from('>I', stbl, b + 4)
                return [r if len(r) > 1 else r[0] for r in struct.iter_unpack(form, stbl[b + 8:b + 8 + count * struct.calcsize(form)])]
        return None

    # One round lasts as long as its pictures, so that they come as evenly as in the film: some players count them when
    # the length and the rate don't fit. The sound ends with them, or waits for them, or the two would drift apart.
    def lasts_of(trak):
        return sum(n * d for n, d in table(find(trak, b'mdia', b'minf', b'stbl'), b'stts', '>II')) / scale_of(trak)
    pictures = [t for t in traks if find(t, b'mdia', b'hdlr')[8:12] == b'vide']
    each = max(lasts_of(t) for t in pictures or traks)
    all_of_it = each * times

    def new_stbl(stbl, scale, first):
        stts = table(stbl, b'stts', '>II')
        lasts = sum(n * d for n, d in stts)
        out = []
        chunks = table(stbl, b'stco', '>I') or table(stbl, b'co64', '>Q')
        for name, b, e in boxes(stbl, 0, len(stbl)):
            old, flags = stbl[b:e], stbl[b:b + 4]
            if name == b'stts':
                rows, done = [], 0
                for k in range(times):
                    # The last samples end where the next round begins: later, or each a little earlier.
                    ends = round((k + 1) * each * scale)
                    over, tail, body = done + lasts - ends, [], list(stts)
                    while over > 0 and body:
                        n, d = body.pop()
                        less = min(over, d - 1)
                        tail.append((1, d - less))
                        over -= less
                        if n > 1:
                            body.append((n - 1, d))
                    if over < 0:
                        n, d = body.pop()
                        tail.append((1, d - over))
                        if n > 1:
                            body.append((n - 1, d))
                    rows += body + tail[::-1]
                    done = ends
                old = flags + struct.pack('>I', len(rows)) + b''.join(struct.pack('>II', *r) for r in rows)
            elif name in (b'ctts', b'stsc', b'stss'):
                count, = struct.unpack_from('>I', old, 4)
                if name == b'ctts':
                    rows = old[8:] * times
                elif name == b'stsc':
                    rows = b''.join(struct.pack('>III', c + k * len(chunks), n, d) for k in range(times)
                                    for c, n, d in struct.iter_unpack('>III', old[8:]))
                else:
                    samples = sum(n for n, _ in stts)
                    rows = b''.join(struct.pack('>I', s + k * samples) for k in range(times)
                                    for s, in struct.iter_unpack('>I', old[8:]))
                old = flags + struct.pack('>I', count * times) + rows
            elif name == b'stsz':
                same, count = struct.unpack_from('>II', old, 4)
                old = flags + struct.pack('>II', same, count * times) + old[12:] * times
            elif name in (b'stco', b'co64'):
                name = b'co64'
                old = flags + struct.pack('>I', len(chunks) * times) + b''.join(
                    struct.pack('>Q', first + k * data_size + c - data_at) for k in range(times) for c in chunks)
            elif name in (b'sdtp',):
                old = flags + old[4:] * times
            elif name in (b'sbgp', b'sgpd', b'subs', b'saiz', b'saio'):
                # Hints nobody needs, which would be wrong after the first round.
                continue
            out.append(box(name, old))
        return b''.join(out)

    def rebuilt(buf, first, scale=None):
        out = []
        for name, b, e in boxes(buf, 0, len(buf)):
            old = buf[b:e]
            if name == b'trak':
                old = rebuilt(old, first, scale_of(old))
            elif name in (b'mdia', b'minf', b'edts'):
                old = rebuilt(old, first, scale)
            elif name == b'stbl':
                old = new_stbl(old, scale, first)
            elif name in (b'mvhd', b'tkhd', b'mdhd'):
                long = old[0] == 1
                at = (28 if long else 20) if name == b'tkhd' else (24 if long else 16)
                old = put_time(old, at, long, round(all_of_it * (scale if name == b'mdhd' else film_scale)))
            elif name == b'elst':
                count, long = struct.unpack_from('>I', old, 4)[0], old[0] == 1
                last = 8 + (count - 1) * (20 if long else 12)
                was, = struct.unpack_from('>Q' if long else '>I', old, last)
                old = put_time(old, last, long, was + round(each * (times - 1) * film_scale))
            out.append(box(name, old))
        return b''.join(out)

    # Its length doesn't depend on where the film begins: every place has eight bytes.
    front = index != 'end'
    new = box(b'moov', rebuilt(moov, 0))
    first = len(head) + (len(new) if front else 0) + 16
    new = box(b'moov', rebuilt(moov, first))
    parts = Parts(path)
    mdat = struct.pack('>I4sQ', 1, b'mdat', 16 + data_size * times)
    parts.add(head + (new if front else b'') + mdat)
    for _ in range(times):
        parts.add((data_at, data_size))
    if not front:
        parts.add(new)
    return parts
