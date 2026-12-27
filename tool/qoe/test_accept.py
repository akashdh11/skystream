"""accept.py and mkaccept.sh, the engines' acceptance media, on made-up files and a stand-in for ffmpeg: no media and
no ffmpeg needed.

From the repository: python3 -B -m unittest discover -s tool/qoe
"""
import collections, contextlib, io, os, re, signal, struct, subprocess, sys, tempfile, time, unittest
import xml.etree.ElementTree as ET

import accept

HERE = os.path.dirname(os.path.abspath(__file__))
DASH = '{urn:mpeg:dash:schema:mpd:2011}'
VIDEO_KID, AUDIO_KID = '1a' * 16, '2b' * 16


def manifest(kind, timeline):
    """A manifest as ffmpeg's DASH muxer writes one for a single stream."""
    return f'''<?xml version="1.0" encoding="utf-8"?>
<MPD xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="urn:mpeg:dash:schema:mpd:2011"
	xsi:schemaLocation="urn:mpeg:DASH:schema:MPD:2011 DASH-MPD.xsd" type="static" mediaPresentationDuration="PT20.0S">
	<Period id="0" start="PT0.0S">
		<AdaptationSet id="0" contentType="{kind}">
			<Representation id="0" mimeType="{kind}/mp4" bandwidth="1000">
				<SegmentTemplate timescale="1000" initialization="{kind[0]}-init.m4s" startNumber="1"
					media="{kind[0]}-$Number%05d$.m4s">
					<SegmentTimeline>{timeline}</SegmentTimeline>
				</SegmentTemplate>
			</Representation>
		</AdaptationSet>
	</Period>
</MPD>
'''


class JoinedManifest(unittest.TestCase):
    """dash_ck1 and dash_ck2: ffmpeg takes one key a run, so the picture's manifest and the sound's become one."""

    def setUp(self):
        text = accept.join_manifests(manifest('video', '<S t="0" d="10000" r="1" />'),
                                     manifest('audio', '<S t="0" d="9984" /><S d="10016" />'), VIDEO_KID, AUDIO_KID)
        self.text = text
        self.sets = ET.fromstring(text).findall(f'{DASH}Period/{DASH}AdaptationSet')

    def test_it_has_the_picture_and_the_sound_under_ids_of_their_own(self):
        self.assertEqual([s.get('contentType') for s in self.sets], ['video', 'audio'])
        self.assertEqual(len({s.get('id') for s in self.sets}), 2)
        self.assertEqual(len({r.get('id') for s in self.sets for r in s.iter(f'{DASH}Representation')}), 2)

    def test_each_names_its_own_key_id(self):
        for group, kid in zip(self.sets, (VIDEO_KID, AUDIO_KID)):
            protection = group.findall(f'{DASH}ContentProtection')
            self.assertEqual([(p.get('schemeIdUri'), p.get('value')) for p in protection],
                             [('urn:mpeg:dash:mp4protection:2011', 'cenc')])
            said = protection[0].get('{urn:mpeg:cenc:2013}default_KID')
            self.assertRegex(said, r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
            self.assertEqual(said.replace('-', ''), kid)
        # Players that look the attribute up by its usual name find it.
        self.assertEqual(self.text.count(' cenc:default_KID="'), 2)

    def test_the_segments_times_are_kept(self):
        lines = [[dict(s.attrib) for s in group.iter(f'{DASH}S')] for group in self.sets]
        self.assertEqual(lines, [[{'t': '0', 'd': '10000', 'r': '1'}], [{'t': '0', 'd': '9984'}, {'d': '10016'}]])

    def test_the_segments_read_back_with_their_names_and_lengths(self):
        video, audio = accept.tracks_of(self.text)
        self.assertEqual((video.kid, video.files), (VIDEO_KID, ['v-init.m4s', 'v-00001.m4s', 'v-00002.m4s']))
        self.assertEqual((audio.kid, audio.files), (AUDIO_KID, ['a-init.m4s', 'a-00001.m4s', 'a-00002.m4s']))
        self.assertEqual((video.lengths, audio.lengths), ([10, 10], [9.984, 10.016]))


PGS_1 = '''
####. .###. .#### ..... ..#..
#...# #...# #.... ..... .##..
#...# #.... #.... ..... ..#..
####. #.### .###. ..... ..#..
#.... #...# ....# ..... ..#..
#.... #...# ....# ..... ..#..
#.... .#### ####. ..... .###.
'''
PGS_2 = '''
####. .###. .#### ..... .###.
#...# #...# #.... ..... #...#
#...# #.... #.... ..... ....#
####. #.### .###. ..... ...#.
#.... #...# ....# ..... ..#..
#.... #...# ....# ..... .#...
#.... .#### ####. ..... #####
'''


def pgs_segments(track):
    """The segments of a .sup file: (seconds, type, body) each."""
    at = 0
    while at < len(track):
        magic, time, _, kind, size = struct.unpack_from('>2sIIBH', track, at)
        assert magic == b'PG', f'no segment at {at}'
        yield time / 90000, kind, track[at + 13:at + 13 + size]
        at += 13 + size


def pgs_pixels(body):
    """The rows of colour numbers in an object segment (type 0x15), its run lengths undone."""
    width, height = struct.unpack_from('>HH', body, 7)
    data, rows, row, at = body[11:], [], [], 0
    while at < len(data):
        colour, run = data[at], 1
        at += 1
        if colour == 0:
            flags = data[at]
            run, at = flags & 0x3F, at + 1
            if flags & 0x40:
                run, at = run << 8 | data[at], at + 1
            if flags & 0x80:
                colour, at = data[at], at + 1
        if run:
            row += [colour] * run
        else:
            rows.append(row)
            row = []
    assert [len(r) for r in rows] == [width] * height, 'the picture is not the size it says'
    return rows


class PictureSubtitles(unittest.TestCase):
    """pgs.sup, read back here the way a player reads it."""

    def setUp(self):
        self.sets = {}
        for at, kind, body in pgs_segments(accept.pgs_track()):
            self.sets.setdefault(at, {})[kind] = body

    def words_at(self, at):
        """What the display set at a time shows, a # for each lit block; '' when it clears the screen."""
        shown = self.sets[at]
        if not shown[0x16][10]:
            return ''
        light = {shown[0x14][n]: shown[0x14][n + 1] > 128 for n in range(2, len(shown[0x14]), 5)}
        rows, pad, block = pgs_pixels(shown[0x15]), 24, 12
        lines = [''.join('.#'[light[row[x]]] for x in range(pad + 6, len(row) - pad, block))
                 for row in rows[pad + 6:len(rows) - pad:block]]
        # Five blocks a letter and one between two of them.
        return '\n' + ''.join(' '.join(line[n:n + 5] for n in range(0, len(line), 6)) + '\n' for line in lines)

    def test_it_shows_and_clears_two_lines_at_the_four_times(self):
        self.assertEqual({at: self.words_at(at) for at in self.sets}, {2.0: PGS_1, 5.0: '', 7.0: PGS_2, 10.0: ''})

    def test_the_picture_lies_inside_the_film(self):
        for at in (2.0, 7.0):
            film, place = (struct.unpack_from('>HH', self.sets[at][0x16], where) for where in (0, 15))
            size = struct.unpack_from('>HH', self.sets[at][0x15], 7)
            self.assertEqual(film, (1920, 1080))
            self.assertTrue(all(p + s <= f for p, s, f in zip(place, size, film)), (place, size))


class RussianSubtitles(unittest.TestCase):
    """subs_cp1251.srt. Detectors of encodings know these words for Windows-1251; accept.py says which were asked."""

    def test_a_cue_every_4_seconds_in_windows_1251_alone(self):
        data = accept.russian_srt()
        with self.assertRaises(UnicodeDecodeError):
            data.decode('utf-8')
        cues = data.decode('cp1251').strip().split('\n\n')
        self.assertEqual(len(cues), 150)
        self.assertEqual(cues[0], '1\n00:00:00,000 --> 00:00:03,000\n'
                                  'Это русская реплика 1, время 00:00, я тебя вижу')
        self.assertEqual(cues[149], '150\n00:09:56,000 --> 00:09:59,000\n'
                                    'Это русская реплика 150, время 09:56, я тебя вижу')


# Matroska's names for the parts the tests build and look for.
EBML, SEGMENT, SEEKHEAD, SEEK, SEEK_ID, SEEK_POSITION = 0x1A45DFA3, 0x18538067, 0x114D9B74, 0x4DBB, 0x53AB, 0x53AC
VOID, INFO, TRACKS, CLUSTER, CUES = 0xEC, 0x1549A966, 0x1654AE6B, 0x1F43B675, 0x1C53BB6B
CUE_POINT, CUE_TIME, CUE_PLACE, CUE_CLUSTER, TIMESTAMP = 0xBB, 0xB3, 0xB7, 0xF1, 0xE7


def ident(name):
    return name.to_bytes((name.bit_length() + 7) // 8, 'big')


def element(name, body, wide=False):
    """A Matroska element; its size in one byte, or in eight as ffmpeg writes a Segment's."""
    return ident(name) + ((1 << 56 | len(body)).to_bytes(8, 'big') if wide else bytes([0x80 | len(body)])) + body


def number(name, value):
    return element(name, value.to_bytes(8, 'big'))


def matroska(cues_last=True):
    """A small Matroska file laid out as ffmpeg lays one out: a SeekHead with room behind it, three Clusters 2 s apart
    and the Cues behind the last (or before the first)."""
    def seek(name, position):
        return element(SEEK, element(SEEK_ID, ident(name)) + number(SEEK_POSITION, position))

    def cue(n, place):
        return element(CUE_POINT, number(CUE_TIME, n * 2000) + element(CUE_PLACE, number(CUE_CLUSTER, place)))

    def build(places):
        """The Segment's body with these places written into it, and where its parts have come to stand."""
        places = collections.defaultdict(int, places)
        parts = [(SEEKHEAD, element(SEEKHEAD, b''.join(seek(name, places[name]) for name in (INFO, TRACKS, CUES)))),
                 (VOID, element(VOID, bytes(90))),
                 (INFO, element(INFO, b'\x01' * 9)), (TRACKS, element(TRACKS, b'\x02' * 30))]
        clusters = [(n, element(CLUSTER, number(TIMESTAMP, n * 2000) + bytes([n + 3]) * 40)) for n in range(3)]
        cues = [(CUES, element(CUES, b''.join(cue(n, places[n]) for n in range(3))))]
        parts += clusters + cues if cues_last else cues + clusters
        at, found = 0, {}
        for name, part in parts:
            found[name] = at
            at += len(part)
        return b''.join(part for _, part in parts), found

    _, places = build({})
    body, _ = build(places)
    return element(EBML, b'\x05' * 20) + element(SEGMENT, body, wide=True)


def children(data, start, end):
    """The elements between two offsets, as (name, start, start of the body, end), read here without accept.py."""
    while start < end:
        n = next(i for i in range(8) if data[start] & 0x80 >> i) + 1
        name, at = int.from_bytes(data[start:start + n], 'big'), start + n
        n = next(i for i in range(8) if data[at] & 0x80 >> i) + 1
        size, body = int.from_bytes(data[at:at + n], 'big') & (1 << 7 * n) - 1, at + n
        yield name, start, body, body + size
        start = body + size


def entries(data, seekhead, segment_body):
    """A SeekHead's entries: what each names, and where in the file it says that is."""
    found = []
    for name, _, body, end in children(data, *seekhead):
        if name == SEEK:
            said = {n: int.from_bytes(data[b:e], 'big') for n, _, b, e in children(data, body, end)}
            found.append((said[SEEK_ID], segment_body + said[SEEK_POSITION]))
    return found


class SecondSeekHead(unittest.TestCase):
    """seekhead.mkv: the first SeekHead names only a second one at the end of the file, and that one the Cues."""

    def setUp(self):
        self.plain = matroska()
        self.changed = accept.second_seekhead(self.plain)
        _, self.segment = children(self.plain, 0, len(self.plain))
        self.room = [c for c in children(self.plain, self.segment[2], self.segment[3]) if c[0] in (SEEKHEAD, VOID)]

    def test_every_other_byte_stays_where_it_was(self):
        size_at, body = self.segment[1] + 4, self.segment[2]
        self.assertEqual(self.changed[:size_at], self.plain[:size_at])
        self.assertEqual(self.room[0][1], body)
        behind = self.room[1][3]
        self.assertEqual(self.changed[behind:len(self.plain)], self.plain[behind:])

    def test_the_segments_size_is_true(self):
        _, segment = children(self.changed, 0, len(self.changed))
        self.assertEqual((segment[2], segment[3]), (self.segment[2], len(self.changed)))
        # And its children end where it ends, one behind the other.
        *_, last = children(self.changed, segment[2], segment[3])
        self.assertEqual((last[0], last[3]), (SEEKHEAD, len(self.changed)))

    def test_the_first_names_only_the_second_and_the_second_the_cues(self):
        body, end = self.segment[2], len(self.changed)
        level = {start: (name, inner, stop) for name, start, inner, stop in children(self.changed, body, end)}
        first = level[body]
        self.assertEqual(first[0], SEEKHEAD)
        (named, at), = entries(self.changed, first[1:], body)
        self.assertEqual((named, level[at][0]), (SEEKHEAD, SEEKHEAD))
        self.assertGreater(at, max(start for start, (name, _, _) in level.items() if name == CUES))
        second = entries(self.changed, level[at][1:], body)
        self.assertEqual([name for name, _ in second], [INFO, TRACKS, CUES])
        self.assertEqual([level[place][0] for _, place in second], [INFO, TRACKS, CUES])

    def test_a_file_without_room_in_front_is_refused(self):
        with self.assertRaises(accept.Wrong):
            accept.second_seekhead(element(EBML, b'') + element(SEGMENT, element(INFO, b'\x01'), wide=True))


def box(kind, *bodies):
    body = b''.join(bodies)
    return struct.pack('>I4s', 8 + len(body), kind.encode()) + body


def segment(samples, protected):
    """A DASH media segment of so many samples, of which so many have an entry in its senc; None for no senc at all."""
    senc = box('senc', struct.pack('>II', 0, protected), bytes(8 * protected)) if protected is not None else b''
    fragment = box('traf', box('tfhd', bytes(8)), box('trun', struct.pack('>II', 0, samples)), senc)
    return box('styp', b'msdh') + box('moof', box('mfhd', bytes(8)), fragment) + box('mdat', bytes(64))


class Checks(unittest.TestCase):
    """What the set's own checks refuse."""

    def assertWrong(self, words, call, *args):
        with self.assertRaises(accept.Wrong) as caught:
            call(*args)
        self.assertIn(words, str(caught.exception))

    def test_a_dash_segment_with_samples_in_the_clear(self):
        accept.no_clear_samples('v-00001.m4s', segment(240, 240))
        self.assertWrong('v-00002.m4s', accept.no_clear_samples, 'v-00002.m4s', segment(240, None))
        self.assertWrong('v-00003.m4s', accept.no_clear_samples, 'v-00003.m4s', segment(240, 239))
        self.assertWrong('v-00004.m4s', accept.no_clear_samples, 'v-00004.m4s', box('mdat', bytes(64)))

    def test_a_transport_stream_segment_in_the_clear(self):
        packet = b'\x47' + bytes(187)
        self.assertWrong('seg001.ts', accept.no_clear_packets, 'seg001.ts', packet * 16)
        # A cipher's output has no byte that repeats every 188, and ends on a block of 16.
        encrypted = bytes(n * 7 % 256 for n in range(188 * 16))
        accept.no_clear_packets('seg000.ts', encrypted)
        self.assertWrong('seg002.ts', accept.no_clear_packets, 'seg002.ts', encrypted + b'\0')

    def test_cues_that_are_not_behind_the_last_cluster(self):
        self.assertEqual(accept.cues_at_the_end(matroska()), [0, 2, 4])
        self.assertWrong('before the last Cluster', accept.cues_at_the_end, matroska(cues_last=False))

    def test_a_cue_that_points_at_no_cluster(self):
        data = bytearray(matroska())
        at = data.rindex(ident(CUE_CLUSTER) + b'\x88') + 9
        data[at] ^= 1
        self.assertWrong('Cluster', accept.cues_at_the_end, bytes(data))

    def test_a_bit_rate_out_of_range_over_the_file_or_in_any_ten_seconds(self):
        def packets(*mbits):
            """A packet a second, each ten seconds of them at its own rate."""
            return [(n * 10 + s, int(rate * 1e6 / 8)) for n, rate in enumerate(mbits) for s in range(10)]

        self.assertIn('20.0', accept.steady(packets(20, 20, 20), 19, 23))
        self.assertWrong('from 10 s', accept.steady, packets(20, 18.5, 21), 19, 23)
        self.assertWrong('from 20 s', accept.steady, packets(20, 21, 23.5), 19, 23)
        self.assertWrong('over the file', accept.steady, packets(12, 12, 12), 19, 23)

    def test_a_cut_off_film_that_is_not_what_an_engine_should_meet(self):
        self.assertIn('35.9 s', accept.cut_off(60.01, 35.9))
        self.assertWrong('59.9 s', accept.cut_off, 60.01, 59.9)  # Nothing was cut off.
        self.assertWrong('12.0 s', accept.cut_off, 60.01, 12)
        self.assertWrong('its header promises', accept.cut_off, 36, 35.9)  # Its index was made after the cut.

    def test_tracks_that_are_not_flagged_as_they_should_be(self):
        def track(codec, language=None, title=None, *flags):
            """A stream as ffprobe tells of it."""
            tags = {name: said for name, said in (('language', language), ('title', title)) if said}
            return {'codec_name': codec, 'tags': tags,
                    'disposition': {flag: int(flag in flags) for flag in ('default', 'forced', 'comment')}}

        def tracks(**changed):
            right = {'picture': track('h264', None, None, 'default'),
                     'commentary': track('aac', 'eng', 'Commentary', 'comment'),
                     'english': track('aac', 'eng', 'Film', 'default'), 'japanese': track('aac', 'jpn', 'Film'),
                     'forced': track('subrip', 'eng', None, 'forced'), 'whole': track('subrip', 'eng'),
                     'spanish': track('subrip', 'spa', None, 'default')}
            return [stream for stream in {**right, **changed}.values() if stream]

        accept.as_flagged(tracks())
        for words, wrong in (
                ('track 1', {'commentary': track('aac', 'eng', 'Commentary', 'default', 'comment')}),
                ('track 1', {'commentary': track('aac', 'eng', 'Commentary')}),
                ('track 1', {'commentary': track('aac', 'jpn', 'Commentary', 'comment')}),
                ('track 1', {'commentary': track('aac', 'eng', 'Film', 'comment')}),
                ('track 2', {'english': track('aac', 'eng', 'Film')}),
                ('track 3', {'japanese': track('aac', 'eng', 'Film')}),
                ('track 4', {'forced': track('subrip', 'eng')}),
                ('track 5', {'whole': track('subrip', 'eng', None, 'forced')}),
                ('track 6', {'spanish': track('subrip', 'spa')}),
                ('how many', {'spanish': None})):
            self.assertWrong(words, accept.as_flagged, tracks(**wrong))

    def test_a_radio_show_that_is_not_sound_alone(self):
        master = '#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-STREAM-INF:BANDWIDTH=129914,CODECS="mp4a.40.2"\nsound.m3u8\n\n'
        sound, picture = {'codec_type': 'audio'}, {'codec_type': 'video'}
        accept.sound_alone(master, [sound])
        self.assertWrong('video', accept.sound_alone, master, [picture, sound])
        self.assertWrong('avc1', accept.sound_alone, master.replace('mp4a', 'avc1.64001f,mp4a'), [sound])

    def test_a_radio_show_that_lacks_some_of_its_minute(self):
        def playlist(lengths, end='#EXT-X-ENDLIST\n'):
            """A playlist as ffmpeg writes it."""
            segments = ''.join(f'#EXTINF:{seconds:.6f},\nseg{n:03d}.m4s\n' for n, seconds in enumerate(lengths))
            return f'#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:6\n#EXT-X-MAP:URI="init.mp4"\n{segments}{end}'

        lengths = [6.016, 5.994667, 5.994667, 5.994667] * 2 + [6.016, 5.994667, 0.021333]
        self.assertEqual(accept.minute_of(playlist(lengths)),
                         {f'seg{n:03d}.m4s': seconds for n, seconds in enumerate(lengths)})
        self.assertWrong('54.02', accept.minute_of, playlist(lengths[1:]))
        self.assertWrong('ENDLIST', accept.minute_of, playlist(lengths, end=''))  # More may come, as in a live one.
        # The segments themselves, the last of which has a single packet.
        accept.whole_sound('seg009.m4s', segment(281, None), 5.994667)
        accept.whole_sound('seg010.m4s', segment(1, None), 0.021333)
        self.assertWrong('seg009.m4s: 5.97', accept.whole_sound, 'seg009.m4s', segment(280, None), 5.994667)
        self.assertWrong('seg010.m4s: 0.00', accept.whole_sound, 'seg010.m4s', b'', 0.021333)
        self.assertWrong('no end', accept.whole_sound, 'seg010.m4s', segment(1, None)[:-1], 0.021333)

    def test_an_interlaced_film_that_is_none(self):
        accept.top_field_first('tt', ['tff'] * 199 + ['undetermined'])
        self.assertWrong('progressive', accept.top_field_first, 'progressive', ['tff'] * 200)
        # The film says it is interlaced, and its pictures are one moment each, or two in the wrong order.
        self.assertWrong('200 progressive', accept.top_field_first, 'tt', ['progressive'] * 200)
        self.assertWrong('200 bff', accept.top_field_first, 'tt', ['bff'] * 200)
        self.assertWrong('10 progressive', accept.top_field_first, 'tt', ['tff'] * 190 + ['progressive'] * 10)
        self.assertWrong('no picture', accept.top_field_first, 'tt', [])

    def test_an_hlg_film_that_players_take_for_something_else(self):
        def picture(*side, transfer='arib-std-b67'):
            """A picture as ffprobe tells of it."""
            return {'color_range': 'tv', 'color_space': 'bt2020nc', 'color_primaries': 'bt2020',
                    'color_transfer': transfer, **({'side_data_list': [{'side_data_type': s} for s in side]} if side else {})}

        plain = [picture('H.26[45] User Data Unregistered SEI message'), picture()]
        accept.plain_hlg(plain)
        # As VideoToolbox makes it, all of it or a part.
        vision = picture('Dolby Vision RPU Data', 'Dolby Vision Metadata')
        self.assertWrong('Dolby Vision', accept.plain_hlg, [vision, vision])
        self.assertWrong('Dolby Vision', accept.plain_hlg, [*plain, vision])
        self.assertWrong('smpte2084', accept.plain_hlg, [*plain, picture(transfer='smpte2084')])
        self.assertWrong('no picture', accept.plain_hlg, [])

    def test_a_file_too_few_or_too_many_is_named(self):
        with tempfile.TemporaryDirectory() as folder:
            # The Finder leaves its own file in a folder somebody looked into, and that is no fault of the set's.
            for name in ('v-00001.m4s', 'v-00002.m4s', '.DS_Store'):
                open(os.path.join(folder, name), 'w').close()
            holds = accept.Checks(folder, 'prog.mp4').holds
            holds('', ['v-00001.m4s', 'v-00002.m4s'])
            self.assertWrong('v-00003.m4s is missing', holds, '', ['v-00001.m4s', 'v-00002.m4s', 'v-00003.m4s'])
            self.assertWrong('v-00002.m4s', holds, '', ['v-00001.m4s'])

    def test_every_sample_has_a_line_and_a_hidden_file_none(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()) as said:
            os.mkdir(os.path.join(folder, 'samples'))
            for name in ('dvd.idx', 'HDR.mp4', '.DS_Store'):
                open(os.path.join(folder, 'samples', name), 'w').close()
            accept.check(folder, os.path.join(folder, 'prog.mp4'))
        self.assertEqual([line.split(': ')[0] for line in said.getvalue().splitlines() if 'samples/' in line],
                         ['WRONG samples/HDR.mp4', 'WRONG samples/dvd.idx'])

    def test_only_the_files_named_are_proven(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()) as said:
            self.assertFalse(accept.check(folder, os.path.join(folder, 'prog.mp4'), 'ass_heavy.mkv'))
        self.assertEqual(said.getvalue(), 'WRONG ass_heavy.mkv: it is missing\n')

    def test_the_heavy_script_has_as_many_signs_at_every_moment(self):
        lines = accept.styled_lines(accept.heavy_script())
        self.assertEqual(len(lines), 24 * 150)
        self.assertEqual((lines[0][:2], lines[-1][:2]), (('0:00:00.00', '0:00:04.00'), ('0:09:56.00', '0:10:00.00')))
        starts = [start for start, _, _ in lines]
        self.assertEqual({starts.count(start) for start in starts}, {24})
        for _, _, text in lines:
            self.assertRegex(text, r'^\{\\an5\\move\([-0-9,]+\)\\blur2\\fad\(300,300\)\\c&H[0-9A-F]{6}&'
                                   r'\\t\(.*\)\}Sign \d+$')

    def test_every_missing_file_has_a_line_of_its_own(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()) as said:
            self.assertFalse(accept.check(folder, os.path.join(folder, 'prog.mp4')))
        lines = said.getvalue().splitlines()
        for name in ('hevc_ac3.mkv', 'hevc_eac3.mkv', 'seekhead.mkv', 'hls_aes/index.m3u8', 'dash_ck1/manifest.mpd',
                     'dash_ck2/manifest.mpd', 'prog_20m.mp4', 'dash_20m/manifest.mpd', 'cut.mp4', 'ass.mkv',
                     'ass_heavy.mkv', 'styled.ass', 'pgs.mkv', 'pgs.sup', 'dvb.ts', 'subs_cp1251.srt',
                     'sounds.mkv', 'hi10p.mkv', 'keys.json', 'flags.mkv', 'sound.m4a',
                     'radio/index.m3u8', 'hlg.mp4', 'tv_1080i.ts'):
            self.assertEqual([line.startswith('WRONG') for line in lines if f' {name}:' in line], [True], name)


# What the header of an AVI says about a sound: nothing true.
SOUND = accept.riff_chunk(b'strh', b'auds'.ljust(56, b'\7')) + accept.riff_chunk(b'strf', b'\7' * 18)


def avi(kinds, header=b''):
    """An AVI of MPEG-4 pictures of these kinds (I, P, B) in the order they are decoded, a sound chunk behind each. A
    picture holds its number."""
    movi, index = b'movi', b''
    for n, kind in enumerate(kinds):
        # The kind, no whole second, a 1, the time in 5 bits, a 1, and a 1: there is something in it.
        bits = f'{"IPB".index(kind):02b}' + '0' + '1' + f'{n % 25:05b}' + '1' + '1' + '01111'
        said = accept.USER_DATA + b'Lavc1.2.3' if kind == 'I' else b''
        for name, body in ((b'00dc', said + accept.VOP + int(bits, 2).to_bytes(2, 'big') + b'picture %d' % n),
                           (b'01wb', b'sound %d' % n)):
            index += struct.pack('<4sIII', name, 16 if kind == 'I' else 0, len(movi), len(body))
            movi += accept.riff_chunk(name, body)
    return accept.riff_chunk(b'RIFF', b'AVI ' + accept.riff_chunk(b'LIST', b'hdrl' + header)
                             + accept.riff_chunk(b'LIST', movi) + accept.riff_chunk(b'idx1', index))


class PackedFrames(unittest.TestCase):
    """accept.packed: an MPEG-4 film's B-frames as DivX and Xvid pack them."""

    def read(self, film):
        """What each picture chunk holds, as "P5 B6" with the pictures' numbers or "-" for an empty one, the sounds, and
        the index."""
        parts = {film[a:a + 4] if name == b'LIST' else name: (a, b) for name, a, b in accept.riff(film, 12, len(film))}
        start, end = parts[b'movi']
        chunks = [(name, a, b) for name, a, b in accept.riff(film, start + 4, end)]
        index = [struct.unpack_from('<4sIII', film, at) for at in range(*parts[b'idx1'], 16)]
        for (name, a, b), (named, _, at, size) in zip(chunks, index, strict=True):
            self.assertEqual((named, start + at + 8, size), (name, a, b - a))
        pictures = []
        for name, a, b in chunks:
            if name == b'00dc':
                parts_of = film[a:b].split(accept.VOP)[1:]
                pictures.append(' '.join('IPB'[it[0] >> 6] + it[2:].replace(b'picture ', b'').decode()
                                         if b'picture' in it else '-' for it in parts_of))
        return pictures, [film[a:b] for name, a, b in chunks if name == b'01wb'], index

    def test_the_first_b_frame_goes_into_the_chunk_before_and_an_empty_one_takes_the_last_place(self):
        pictures, sounds, index = self.read(accept.packed(avi('IPBBPBPIBB')))
        self.assertEqual(pictures, ['I0', 'P1 B2', 'B3', '-', 'P4 B5', '-', 'P6', 'I7 B8', 'B9', '-'])
        self.assertEqual(sounds, [b'sound %d' % n for n in range(10)])
        self.assertEqual([flags for name, flags, _, _ in index if name == b'00dc'], [16, 0, 0, 0, 0, 0, 0, 16, 0, 0])

    def test_it_says_that_they_are_packed(self):
        film = accept.packed(avi('IPB'))
        self.assertIn(b'DivX503b1393p', film)
        self.assertNotIn(b'Lavc', film)

    def test_an_empty_picture_has_the_time_of_the_one_it_stands_for(self):
        film = accept.packed(avi('IPB'))
        empty = film.rindex(accept.VOP) + 4
        self.assertEqual(f'{int.from_bytes(film[empty:empty + 2], "big"):016b}', '01' '0' '1' '00001' '1' '0' '01111')

    def test_the_header_knows_the_largest_picture(self):
        film = avi('IPB')
        header = accept.riff_chunk(b'strh', b'vids'.ljust(56, b'\0'))
        film = film[:12] + accept.riff_chunk(b'LIST', b'hdrl' + header) + film[12:]
        done = accept.packed(film)
        room = struct.unpack_from('<I', done, done.index(b'strh') + 8 + 36)[0]
        start, end = next((a, b) for _, a, b in accept.riff(done, 12, len(done)) if done[a:a + 4] == b'movi')
        self.assertEqual(room, max(b - a for name, a, b in accept.riff(done, start + 4, end) if name == b'00dc'))

    def test_a_film_without_b_frames_stays_as_it_is_but_for_who_made_it(self):
        self.assertEqual(self.read(accept.packed(avi('IPPI')))[0], ['I0', 'P1', 'P2', 'I3'])


class SoundCutAnywhere(unittest.TestCase):
    """accept.recut: a film's sound in pieces of another size, whose header miscounts them."""

    def film(self, sound, pictures):
        """An AVI of so many pictures, and the sound in pieces of 100 bytes behind them."""
        chunks = [(b'00dc', b'picture %d' % n) for n in range(pictures)]
        chunks += [(b'01wb', sound[at:at + 100]) for at in range(0, len(sound), 100)]
        movi, index = b'movi', b''
        for n, (name, body) in enumerate(chunks):
            index += struct.pack('<4sIII', name, 16 if n % 2 == 0 else 0, len(movi), len(body))
            movi += accept.riff_chunk(name, body)
        return accept.riff_chunk(b'RIFF', b'AVI ' + accept.riff_chunk(b'LIST', b'hdrl' + SOUND)
                                 + accept.riff_chunk(b'LIST', movi) + accept.riff_chunk(b'idx1', index))

    def test_half_a_second_and_then_a_piece_for_each_picture(self):
        sound = bytes(n % 251 for n in range(1050))
        done = accept.recut(self.film(sound, pictures=3), 1000)
        top = {done[a:a + 4] if name == b'LIST' else name: (a, b) for name, a, b in accept.riff(done, 12, len(done))}
        start, end = top[b'movi']
        chunks = list(accept.riff(done, start + 4, end))
        names, pieces = [name for name, _, _ in chunks], [done[a:b] for name, a, b in chunks if name == b'01wb']
        # The sound lasts longer than the picture here.
        self.assertEqual(names, [b'01wb', *[b'00dc', b'01wb'] * 3, *[b'01wb'] * 11])
        self.assertEqual([len(piece) for piece in pieces], [500, *[40] * 13, 30])
        self.assertEqual(b''.join(pieces), sound)
        index = [struct.unpack_from('<4sIII', done, at) for at in range(*top[b'idx1'], 16)]
        self.assertEqual([(name, start + at + 8, size) for name, _, at, size in index],
                         [(name, a, b - a) for name, a, b in chunks])
        self.assertEqual([flags for name, flags, _, _ in index if name == b'00dc'], [16, 0, 16])

        head = done.index(b'strh') + 8
        self.assertEqual(struct.unpack_from('<II', done, head + 20), (1, 1000), 'a sample is a byte')
        self.assertEqual(struct.unpack_from('<II', done, head + 32), (1050, 500), 'the bytes are counted')
        other = accept.recut(self.film(sound, pictures=3), 1000, miscounted=True)
        self.assertEqual(struct.unpack_from('<I', other, head + 32), (15,), 'the pieces are')
        self.assertEqual(struct.unpack_from('<I', done, head + 44), (1,))


class Untold(unittest.TestCase):
    """accept.untold: a film whose header doesn't say how long it is."""

    def test_every_length_is_gone_and_nothing_else(self):
        main = accept.riff_chunk(b'avih', bytes(range(1, 57)))
        streams = [accept.riff_chunk(b'LIST', b'strl' + accept.riff_chunk(b'strh', kind + bytes(range(5, 57))))
                   for kind in (b'vids', b'auds')]
        # Whatever stands in the film itself stays, by whatever name.
        movi = accept.riff_chunk(b'LIST', b'movi' + accept.riff_chunk(b'00dc', b'strh' * 20))
        film = accept.riff_chunk(b'RIFF', b'AVI ' + accept.riff_chunk(b'LIST', b'hdrl' + main + b''.join(streams)) + movi)
        done = accept.untold(film)
        self.assertEqual(len(done), len(film))
        others = [at for at in range(len(film)) if film[at] != done[at]]
        first, second = (at.start() + 8 for at in list(re.finditer(b'strh', film))[:2])
        places = [film.index(b'avih') + 8 + 16, first + 32, second + 32]
        self.assertEqual(others, [place + n for place in places for n in range(4)])
        self.assertEqual({done[at] for at in others}, {0})


class Broken(unittest.TestCase):
    """accept.broken: a film whose recorder died."""

    def test_it_ends_in_its_last_piece_and_no_size_is_known(self):
        main = accept.riff_chunk(b'avih', bytes(range(1, 57)))
        head = accept.riff_chunk(b'LIST', b'hdrl' + main)
        pieces = [accept.riff_chunk(name, bytes([n]) * 21) for n, name in enumerate((b'00dc', b'01wb', b'00dc'))]
        movi = accept.riff_chunk(b'LIST', b'movi' + b''.join(pieces))
        film = accept.riff_chunk(b'RIFF', b'AVI ' + head + movi + accept.riff_chunk(b'idx1', bytes(48)))
        done = accept.broken(film)
        whole = film.index(pieces[2])
        self.assertEqual(done[whole:], pieces[2][:13])
        list_at = film.index(movi)
        self.assertEqual((done[4:8], done[list_at + 4:list_at + 8]), (b'\xff' * 4, b'\xff' * 4))
        self.assertEqual(done[list_at + 8:whole], film[list_at + 8:whole])


class Parted(unittest.TestCase):
    """accept.parted: a film as one of more than a gigabyte lies in its file."""

    def test_every_piece_is_there_and_the_indexes_name_its_place(self):
        room = accept.riff_chunk(b'JUNK', bytes(24 + 16 * 4))
        streams = [accept.riff_chunk(b'LIST', b'strl' + accept.riff_chunk(b'strh', kind + bytes(40) + bytes([sample]) + bytes(11)) + room)
                   for kind, sample in ((b'vids', 0), (b'auds', 2))]
        head = accept.riff_chunk(b'LIST', b'hdrl' + accept.riff_chunk(b'avih', bytes(56)) + b''.join(streams) +
                                 accept.riff_chunk(b'JUNK', bytes(260)))
        pieces = [(name, bytes([n]) * (20 + n), 16 if n % 4 == 0 else 0)
                  for n in range(10) for name in (b'00dc', b'01wb')]
        movi = accept.riff_chunk(b'LIST', b'movi' + b''.join(accept.riff_chunk(name, body) for name, body, _ in pieces))
        index = accept.riff_chunk(b'idx1', b''.join(struct.pack('<4sIII', name, flags, 0, 0) for name, _, flags in pieces))
        film = accept.riff_chunk(b'RIFF', b'AVI ' + head + movi + index)
        done = accept.parted(film, (3, 7))

        riffs = list(accept.riff(done, 0, len(done)))
        self.assertEqual([done[a:a + 4] for _, a, _ in riffs], [b'AVI ', b'AVIX', b'AVIX'])
        self.assertEqual(riffs[-1][2], len(done))
        self.assertEqual(struct.unpack_from('<I', done, done.index(b'avih') + 8 + 16), (3,))
        self.assertEqual(struct.unpack_from('<I', done, done.index(b'dmlh') + 8), (20,))
        named = []
        for stream, at in enumerate(at.end() + 4 for at in re.finditer(b'indx', done)):
            self.assertEqual(struct.unpack_from('<HHI4s', done, at), (4, 0, 3, (b'00dc', b'01wb')[stream]))
            for n in range(3):
                place, size, counted = struct.unpack_from('<QII', done, at + 24 + 16 * n)
                name, length, longs, kind, count, _, base = struct.unpack_from('<4sIHHI4sQ', done, place)
                self.assertEqual((name, length, longs, kind), (b'ix0%d' % stream, size - 8, 2, 256))
                mine = []
                for entry in range(count):
                    start, length = struct.unpack_from('<II', done, place + 32 + 8 * entry)
                    body = done[base + start:base + start + (length & 0x7fffffff)]
                    mine.append((base + start, done[base + start - 8:base + start - 4], body, 0 if length >> 31 else 16))
                self.assertEqual(counted, count if stream == 0 else sum(len(body) for _, _, body, _ in mine) // 2)
                named += mine
        self.assertEqual([piece for _, *piece in sorted(named)], [list(piece) for piece in pieces])
        # The old index counts from the name of its list, and has nothing of the other parts.
        a, b = next((a, b) for name, a, b in accept.riff(done, 12, riffs[0][2]) if name == b'idx1')
        self.assertEqual(b - a, 16 * 6)
        for at, (name, body, _) in zip(range(a, b, 16), pieces):
            place = done.index(b'movi') + struct.unpack_from('<I', done, at + 8)[0]
            self.assertEqual((done[place:place + 4], done[place + 8:place + 8 + len(body)]), (name, body))


class Spoiled(unittest.TestCase):
    """accept.spoiled: a film with damage in it."""

    def test_the_damage_lies_in_the_places_named_and_is_always_the_same(self):
        film = bytes(range(1, 201)) * 1000
        places = [(at, at + 1500) for at in range(10000, 190000, 2000)]
        done = accept.spoiled(film, places)
        self.assertEqual((len(done), done), (len(film), accept.spoiled(film, places)))
        wrong = [at for at, (a, b) in enumerate(zip(done, film)) if a != b]
        self.assertEqual([at for at in wrong if not any(a <= at < b for a, b in places)], [])
        # The fiftieth place breaks off in its middle, and every ten thousandth byte or so of the rest is wrong.
        half = set(range(places[49][0] + 750, places[49][1]))
        self.assertTrue(half.issubset(wrong))
        self.assertIn(len(set(wrong) - half), range(5, 30))

    def test_a_film_without_a_place_stays_as_it_is(self):
        self.assertEqual(accept.spoiled(b'film', []), b'film')


# A stand-in for ffmpeg and ffprobe: it writes down what it was asked, can't encode with the encoders in $LACKS, fails
# the command that has $BREAKS in it, and otherwise puts the made-up file of that kind where the output goes. The
# command that has $HANGS in it runs until Ctrl-C and then ends as ffmpeg does, with an exit code of its own.
FFMPEG = '''#!/bin/bash
echo "${0##*/} $*" >> "$HOME/asked"
if [[ -n "$HANGS" && "$*" == *"$HANGS"* ]]; then
  trap 'exit 255' INT
  : > "$HOME/hangs"
  while :; do sleep 0.05; done
fi
[[ "$*" != *muxer=dash* || " $LACKS " == *" dash "* ]] || echo "  -format_options <dictionary>"
for lacking in $LACKS; do [[ " $* " != *" $lacking "* ]] || { echo "no $lacking here" >&2; exit 1; }; done
[[ -z "$BREAKS" || "$*" != *"$BREAKS"* ]] || { echo "a made-up failure of $*" >&2; exit 1; }
out="${!#}"
[[ "$0" == *ffprobe || "$*" == *" -f null "* || "$out" != *.* ]] ||
  cp "$HOME/made.${out##*.}" "$out" 2> /dev/null || : > "$out"
'''
# One for python3: this Python, which calls a set of those files proven when $PROVEN is yes.
PYTHON = f'''#!/bin/bash
[ "${{3%-old}} $PROVEN" = "check yes" ] || exec "{sys.executable}" "$@"
'''
# One for df: a disk with $FREE GB left.
DF = '''#!/bin/bash
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\\n/dev/disk1 0 0 %d 0%% /\\n' $((FREE * 1048576))
'''
# And one for mv, which fails like ffmpeg's. $KILLS is a signal and a folder's name, such as "TERM accept": the script
# gets the signal while that folder is being renamed, and half a second to do something about it.
MV = '''#!/bin/bash
[[ -z "$BREAKS" || "$*" != *"$BREAKS"* ]] || { echo "a made-up failure of $*" >&2; exit 1; }
[[ -z "$KILLS" || "$1" != */"${KILLS#* }" ]] || { kill -"${KILLS% *}" $PPID; sleep 0.5; }
exec /bin/mv "$@"
'''


class Script(unittest.TestCase):
    """mkaccept.sh: the whole set or none, and one plain sentence when something it needs is missing."""
    MEDIA = ['prog.mp4', 'subs_eng.srt', 'subs_spa.srt']
    SET = ['ass.mkv', 'ass_heavy.mkv', 'captions', 'containers', 'cut.mp4', 'cuts', 'dash_20m', 'dash_ck1', 'dash_ck2', 'dvb.ts', 'flags.mkv',
           'hevc_ac3.mkv', 'hevc_eac3.mkv', 'hi10p.mkv', 'hlg.mp4', 'hls_aes', 'keys.json', 'pgs.mkv', 'pgs.sup',
           'prog_20m.mp4', 'radio', 'seekhead.mkv', 'sound.m4a', 'sounds.mkv', 'styled.ass', 'subs_cp1251.srt',
           'tv_1080i.ts']

    def setUp(self):
        # Where Ctrl-C is ignored, as in a script's background job, bash can't be told to mind it.
        self.addCleanup(signal.signal, signal.SIGINT, signal.signal(signal.SIGINT, signal.default_int_handler))
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = os.path.realpath(folder.name)
        self.media = os.path.join(self.dir, 'media')
        for name in self.MEDIA:
            self.write(f'media/{name}', 'made by mkmedia.sh')
        self.write('made.mp4', 'a film to cut')
        self.write('made.mpd', manifest('video', '<S t="0" d="10000" r="1" />'))
        self.write('made.m3u8', '#EXTM3U\n#EXTINF:2.0,\nmade.ts\n#EXT-X-ENDLIST\n')
        with open(os.path.join(self.dir, 'made.mkv'), 'wb') as f:
            f.write(matroska())
        with open(os.path.join(self.dir, 'made.h264'), 'wb') as f:
            f.write(b'\0\0\0\1\x65\x88')
        with open(os.path.join(self.dir, 'made.avi'), 'wb') as f:
            f.write(avi('IPPI', accept.riff_chunk(b'avih', bytes(56)) + SOUND))
        # The system's tools are the rest of the PATH: no ffmpeg of the computer's own.
        for name, text in (('ffmpeg', FFMPEG), ('ffprobe', FFMPEG), ('python3', PYTHON), ('df', DF), ('mv', MV)):
            os.chmod(self.write(f'bin/{name}', text), 0o755)

    def write(self, name, text):
        path = os.path.join(self.dir, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w') as f:
            f.write(text)
        return path

    def start(self, *args, **standins):
        """The script at work, in a process group of its own as from a terminal; standins are what the stand-ins go
        by."""
        env = {'PATH': f'{self.dir}/bin:/usr/bin:/bin:/usr/sbin:/sbin', 'HOME': self.dir, 'LACKS': '', 'BREAKS': '',
               'HANGS': '', 'KILLS': '', 'PROVEN': '', 'FREE': '3', **standins}
        run = subprocess.Popen(['bash', os.path.join(HERE, 'mkaccept.sh'), *(args or [self.media])],
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env,
                               start_new_session=True)
        self.addCleanup(self.end, run)
        return run

    def end(self, run):
        """No run outlives its test, not even one that hangs when the test fails."""
        if run.poll() is None:
            os.killpg(run.pid, signal.SIGKILL)
            run.communicate()

    def run_it(self, *args, **standins):
        """Its exit code and what it printed."""
        run = self.start(*args, **standins)
        out, err = run.communicate()
        return run.returncode, out, err

    def until(self, hangs, **standins):
        """The script, come as far as the ffmpeg command that has these words and held there."""
        there, deadline = os.path.join(self.dir, 'hangs'), time.time() + 60
        if os.path.exists(there):
            os.remove(there)
        run = self.start(HANGS=hangs, **standins)
        while not os.path.exists(there):
            self.assertIsNone(run.poll(), 'it ended before that')
            self.assertLess(time.time(), deadline, 'it never came to that')
            time.sleep(0.02)
        return run

    def ctrl_c(self, run):
        """Its exit code after Ctrl-C, which reaches every process of the group."""
        os.killpg(run.pid, signal.SIGINT)
        run.communicate()
        return run.returncode

    def left(self, folder=''):
        """What the media folder holds, or a folder in it."""
        return sorted(os.listdir(os.path.join(self.media, folder)))

    def assertStops(self, words, *args, **standins):
        """It ends with one line of its own that has these words in it, and no trace of a set."""
        before = self.left()
        code, out, err = self.run_it(*args, **standins)
        self.assertEqual((code, out), (1, ''))
        self.assertRegex(err, '^mkaccept.sh: .*\n$')
        self.assertIn(words, err)
        self.assertEqual(self.left(), before)

    def test_an_encoder_that_is_missing_is_named(self):
        for encoder in ('libx264', 'aac', 'ac3', 'eac3', 'dca', 'truehd', 'flac', 'libmp3lame', 'mp2'):
            with self.subTest(encoder):
                self.assertStops(encoder, LACKS=encoder)
        self.assertStops('with libx265\n', LACKS='hevc_videotoolbox libx265')
        self.assertStops('with libx265 in 10 bits\n', LACKS='p010le libx265')
        self.assertStops('opus', LACKS='libopus opus')

    def test_an_ffmpeg_that_cannot_encrypt_dash_is_refused(self):
        self.assertStops('DASH', LACKS='dash')

    def test_a_disk_too_full_is_refused(self):
        self.assertStops('3 GB of free disk', FREE='2')

    def test_ffmpegs_tools_and_mkmedias_files_are_asked_for(self):
        for name in self.MEDIA:
            os.rename(f'{self.media}/{name}', f'{self.dir}/{name}')
            self.assertStops(f'{name}, which mkmedia.sh makes')
            os.rename(f'{self.dir}/{name}', f'{self.media}/{name}')
        os.remove(f'{self.dir}/bin/ffprobe')
        self.assertStops('ffprobe')

    def test_a_folder_that_is_not_there_is_named(self):
        self.assertStops('/no/such/samples', self.media, '/no/such/samples')
        self.assertStops('no set', self.media, 'check')
        self.assertStops('no set', self.media, 'heavy')
        self.assertStops('no set', self.media, 'cuts')
        self.assertStops('no set', self.media, 'captions')
        self.assertStops('no set', self.media, 'containers')

    def test_it_does_without_videotoolbox_and_libopus(self):
        self.run_it(LACKS='h264_videotoolbox hevc_videotoolbox libopus')
        with open(f'{self.dir}/asked') as f:
            real = [line for line in f if line.startswith('ffmpeg') and ' -f null ' not in line]
        for name, encoder in (('hevc_ac3.mkv', 'libx265'), ('prog_20m.mp4', 'libx264'), ('pgs.mkv', 'libx264'),
                              ('hlg.mp4', 'libx265'), ('sounds.mkv', 'opus')):
            self.assertEqual([f' {encoder} ' in line for line in real if line.endswith(f' {name}\n')], [True], name)
        self.assertFalse([line for line in real if 'videotoolbox' in line])

    def test_a_proven_set_takes_the_old_ones_place(self):
        self.write('media/accept/old.mkv', 'the old set')
        code, out, err = self.run_it(PROVEN='yes')
        self.assertEqual((code, self.left()), (0, ['accept', *self.MEDIA]), err)
        self.assertIn(f'{self.media}/accept', out)
        self.assertEqual(self.left('accept'), self.SET)

    def test_the_film_of_many_signs_joins_a_set_made_before_it(self):
        self.write('media/accept/keys.json', 'the old set')
        # A film that is none, and an ffmpeg that fails, leave the set as it was.
        for standins, said in (({}, 'not put in place'), ({'BREAKS': 'ass_heavy.mkv'}, 'a made-up failure')):
            code, _, err = self.run_it(self.media, 'heavy', **standins)
            self.assertEqual(code, 1)
            self.assertIn(said, err)
            self.assertOldSet()
        code, out, err = self.run_it(self.media, 'heavy', PROVEN='yes')
        self.assertEqual((code, self.left()), (0, ['accept', *self.MEDIA]), err)
        self.assertEqual(self.left('accept'), ['ass_heavy.mkv', 'keys.json'])
        self.assertIn('accept/ass_heavy.mkv', out)

    def test_the_film_with_an_advertisement_joins_a_set_made_before_it(self):
        self.write('media/accept/keys.json', 'the old set')
        self.assertEqual(self.run_it(self.media, 'cuts')[0], 1)
        self.assertOldSet()
        for _ in range(2):  # The second takes the first one's place.
            code, out, err = self.run_it(self.media, 'cuts', PROVEN='yes')
            self.assertEqual((code, self.left()), (0, ['accept', *self.MEDIA]), err)
            self.assertEqual(self.left('accept'), ['cuts', 'keys.json'])
            self.assertIn('index.m3u8', self.left('accept/cuts'))
            self.assertNotIn('advert.m3u8', self.left('accept/cuts'))
        self.assertIn('accept/cuts', out)

    def test_the_film_with_captions_joins_a_set_made_before_it(self):
        self.write('media/accept/cut.mp4', 'the old set')
        self.assertEqual(self.run_it(self.media, 'captions')[0], 1)
        self.assertEqual(self.left('accept'), ['cut.mp4'])
        for _ in range(2):  # The second takes the first one's place.
            code, out, err = self.run_it(self.media, 'captions', PROVEN='yes')
            self.assertEqual((code, self.left()), (0, ['accept', *self.MEDIA]), err)
            self.assertEqual(self.left('accept'), ['captions', 'cut.mp4'])
            self.assertEqual(self.left('accept/captions'),
                             ['empty.m3u8', 'empty_master.m3u8', 'index.m3u8', 'master.m3u8', 'mp4.m3u8', 'mp4_master.m3u8',
                              'named.m3u8', 'none.m3u8'])
        self.assertIn('accept/captions', out)

    def test_each_picture_has_room_for_captions_and_they_are_shown_at_their_times(self):
        begins, goes_on, sound = b'\0\0\0\1\x65\x88', b'\0\0\1\x65\x08', b'\0\0\0\1\x06\x05'
        film = accept.captioned((sound + begins + goes_on) * 24 * 40)
        units = film.split(b'\0\0\0\1\6\4\x14\xb5\0\x31GA94\3\x43\xff')[1:]
        self.assertEqual(len(units), 24 * 40)
        self.assertTrue(all(unit[9:].startswith(b'\xff\x80' + begins + goes_on) for unit in units))
        # A letter has one bit more when that makes their number odd.
        pairs = [(unit[1] & 0x7F, unit[2] & 0x7F, unit[4] & 0x7F, unit[5] & 0x7F) for unit in units]
        self.assertEqual({pair for pair in pairs[:11 * 24]}, {(0, 0, 0, 0)})
        self.assertEqual([pairs[n][:2] for n in (12 * 24, 15 * 24)], [(0x14, 0x2F), (0x14, 0x2C)])
        self.assertEqual(b''.join(bytes(pair[:2]) for pair in pairs[12 * 24 - 6:12 * 24]), b'CC1 at 00:12')
        self.assertEqual({pair[2:] for pair in pairs[:25 * 24]}, {(0, 0)})
        self.assertEqual(pairs[26 * 24][2:], (0x14, 0x2F))
        with self.assertRaises(accept.Wrong):
            accept.captioned(sound)

    def test_the_containers_join_a_set_made_before_them(self):
        self.write('media/accept/cut.mp4', 'the old set')
        for standins, said in (({}, 'none is put in place'), ({'BREAKS': 'noindex.flv'}, 'a made-up failure')):
            code, _, err = self.run_it(self.media, 'containers', **standins)
            self.assertEqual((code, self.left('accept')), (1, ['cut.mp4']), err)
            self.assertIn(said, err)
        for _ in range(2):  # The second take the first ones' place.
            code, out, err = self.run_it(self.media, 'containers', PROVEN='yes')
            self.assertEqual((code, self.left()), (0, ['accept', *self.MEDIA]), err)
            self.assertEqual(self.left('accept'), ['containers', 'cut.mp4'])
            self.assertEqual(self.left('accept/containers'), sorted(accept.CONTAINERS))
        self.assertIn('accept/containers', out)

    def test_the_advertisement_stands_behind_twenty_seconds_of_the_film(self):
        def made(name, parts):
            return '#EXTM3U\n' + ''.join(f'#EXTINF:2.0,\n{name}{n}.ts\n' for n in range(parts)) + '#EXT-X-ENDLIST\n'

        lines = accept.with_advert(made('film', 12), made('advert', 2)).splitlines()
        self.assertEqual([line for line in lines if not line.startswith('#EXTINF')],
                         ['#EXTM3U', *(f'film{n}.ts' for n in range(10)), '#EXT-X-DISCONTINUITY', 'advert0.ts',
                          'advert1.ts', '#EXT-X-DISCONTINUITY', 'film10.ts', 'film11.ts', '#EXT-X-ENDLIST'])

    def test_the_old_formats_are_a_set_of_their_own(self):
        self.write('media/accept/keys.json', 'the old set')
        self.write('raw/one.vc1', 'raw')
        # Films that are none, and an ffmpeg that fails, leave nothing.
        for standins, said in (({}, 'not put in place'), ({'BREAKS': 'xvid_b.avi'}, 'a made-up failure')):
            code, _, err = self.run_it(self.media, 'old', **standins)
            self.assertEqual(code, 1)
            self.assertIn(said, err)
            self.assertOldSet()
        code, out, err = self.run_it(self.media, 'old', f'{self.dir}/raw', PROVEN='yes')
        self.assertEqual((code, self.left()), (0, ['accept', 'accept-old', *self.MEDIA]), err)
        self.assertEqual(self.left('accept'), ['keys.json'])
        self.assertEqual(self.left('accept-old'), sorted([*accept.OLD, *accept.SIZES, 'spoiled', 'vc1_one.mkv']))
        self.assertEqual(self.left('accept-old/spoiled'), sorted([*accept.SPOILED, 'vc1_one.mkv']))
        self.assertIn(f'{self.media}/accept-old', out)
        # Without a VC-1 stream the set is whole too, and a new one takes its place.
        self.assertEqual(self.run_it(self.media, 'old', PROVEN='yes')[0], 0)
        self.assertEqual(self.left('accept-old'), sorted([*accept.OLD, *accept.SIZES, 'spoiled']))
        # A new set of the others leaves it alone, and `check` looks at both.
        self.assertEqual(self.run_it(PROVEN='yes')[0], 0)
        self.assertEqual(self.left(), ['accept', 'accept-old', *self.MEDIA])
        code, out, _ = self.run_it(self.media, 'check')
        self.assertEqual(code, 1)
        self.assertIn('WRONG xvid_b.avi', out)

    def test_what_the_old_formats_need_is_named(self):
        for encoder in ('mpeg1video', 'mpeg2video', 'mpeg4', 'msmpeg4', 'msmpeg4v2', 'mp2', 'libmp3lame', 'aac', 'ac3', 'dca',
                        'adpcm_ms', 'adpcm_ima_wav', 'wmav1', 'wmav2'):
            with self.subTest(encoder):
                self.assertStops(f'with {encoder}\n', self.media, 'old', LACKS=encoder)
        self.assertStops('/no/such/vc1', self.media, 'old', '/no/such/vc1')
        self.write('raw/notes.txt', 'nothing')
        self.assertStops('no .vc1 file', self.media, 'old', f'{self.dir}/raw')

    def test_a_run_that_fails_leaves_the_old_set_and_nothing_else(self):
        self.write('media/accept/keys.json', 'the old set')
        for breaks, proven, said in (('hevc_ac3.mkv', '', 'a made-up failure'), ('sounds.mkv', '', 'a made-up failure'),
                                     # Made to its end, of files that are none of what they should be.
                                     ('', '', 'not put in place'),
                                     # The second rename fails, so the old set has to come back.
                                     ('accept.building', 'yes', 'a made-up failure')):
            with self.subTest(breaks):
                code, _, err = self.run_it(BREAKS=breaks, PROVEN=proven)
                self.assertEqual(code, 1)
                self.assertIn(said, err)
                self.assertOldSet()

    def assertOldSet(self):
        self.assertEqual((self.left(), self.left('accept')), (['accept', *self.MEDIA], ['keys.json']))

    def test_ctrl_c_ends_it_while_it_tries_the_encoders_and_while_it_works(self):
        self.write('media/accept/keys.json', 'the old set')
        for at in ('h264_videotoolbox', 'libmp3lame', 'prog_20m.mp4'):
            with self.subTest(at):
                self.assertEqual(self.ctrl_c(self.until(at, PROVEN='yes')), 130)
                self.assertOldSet()

    def test_a_signal_during_the_renames_does_not_stop_it(self):
        # It would clean up while a set is on its way from one name to another, and take it for gone or for half made.
        for kills in ('TERM accept', 'TERM accept.building', 'HUP accept', 'INT accept'):
            with self.subTest(kills):
                self.write('media/accept/old.mkv', 'the old set')
                code, _, err = self.run_it(PROVEN='yes', KILLS=kills)
                self.assertEqual((code, self.left()), (0, ['accept', *self.MEDIA]), err)
                self.assertEqual(self.left('accept'), self.SET)

    def test_after_a_kill_between_the_renames_the_next_run_puts_the_old_set_back(self):
        self.write('media/accept/keys.json', 'the old set')
        self.assertEqual(self.run_it(PROVEN='yes', KILLS='KILL accept')[0], -signal.SIGKILL)
        self.assertNotIn('accept', self.left())
        # Even one that stops early does.
        self.assertEqual(self.run_it(LACKS='aac')[0], 1)
        self.assertOldSet()

    def test_what_a_killed_run_left_goes_and_a_persons_own_copy_stays(self):
        for left in ('accept/old.mkv', 'accept.mkaccept-old/older.mkv', 'accept.building/half.mkv',
                     'accept.old/mine.mkv'):
            self.write(f'media/{left}', '')
        code, _, err = self.run_it(PROVEN='yes')
        self.assertEqual((code, self.left()), (0, ['accept', 'accept.old', *self.MEDIA]), err)
        self.assertEqual((self.left('accept'), self.left('accept.old')), (self.SET, ['mine.mkv']))

    def test_a_second_run_stops_while_the_first_is_at_work(self):
        self.write('media/accept/keys.json', 'the old set')
        first = self.until('prog_20m.mp4')
        self.assertStops('another run is making a set')
        self.ctrl_c(first)
        self.assertOldSet()
        code, _, err = self.run_it(PROVEN='yes')
        self.assertEqual((code, len(self.left('accept')) > 1), (0, True), err)

    def test_no_key_is_printed(self):
        # ffmpeg repeats an option it can't take, and the key is one.
        code, out, err = self.run_it(BREAKS='encryption_key')
        self.assertEqual(code, 1)
        self.assertIn('encryption_key=(key)', err)
        self.assertNotRegex(out + err, '[0-9a-fA-F]{32}')

    def test_samples_are_copied_flat_and_two_of_a_name_are_refused(self):
        for name in ('films/HDR.mp4', 'films/._HDR.mp4', 'subtitles/dvd.idx', 'subtitles/README.md', 'pgs.mkv'):
            self.write(f'samples/{name}', name)
        os.symlink('samples', f'{self.dir}/link')
        code, _, err = self.run_it(self.media, f'{self.dir}/link', PROVEN='yes')
        self.assertEqual((code, self.left('accept/samples')), (0, ['HDR.mp4', 'dvd.idx']), err)
        self.write('samples/more/HDR.mp4', 'another')
        self.assertStops('two files called HDR.mp4', self.media, f'{self.dir}/samples')


if __name__ == '__main__':
    unittest.main()
