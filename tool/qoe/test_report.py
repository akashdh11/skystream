"""report.py: its rules, its cells and --compare. From the repository: python3 -B -m unittest discover -s tool/qoe"""
import contextlib, io, json, os, tempfile, unittest

import report

HERE = os.path.dirname(os.path.abspath(__file__))


def row(**over):
    """A drop20-hls row that keeps every rule: the picture held through 7.2 s still, a reopen 1.4 s after the server."""
    r = {
        'scenario': 'drop20-hls', 'media': 'hls', 'outageMs': 20000, 'playingAtEnd': True, 'finalState': 'playing',
        'pictureMovingAtEnd': True, 'pictureFrozenMs': 7200, 'startupViews': 0, 'heldPictureSeen': True,
        'statusSeen': ['reconnecting'],
        'reopens': [{'afterCutMs': 21300, 'reason': 'retry', 'keptPicture': True}],
        'waits': [{'afterCutMs': 16200, 'label': 'reconnecting', 'ms': 5050}],
        'checks': [{'afterCutMs': 16100, 'sourceIndex': 0, 'kind': 'network', 'status': None},
                   {'afterCutMs': 21200, 'sourceIndex': 0, 'kind': 'answers', 'status': 206}],
        'failovers': [], 'gaveUp': None, 'signs': ['videoStarved'], 'reopenAfterServerMs': 1400, 'spotOffMs': -500,
    }
    r.update(over)
    return r


def ladder(**over):
    """A live-dash-ladder row that keeps its rules: Auto at the top height throughout, the 720p pick at 720p."""
    r = {'scenario': 'live-dash-ladder', 'ladder': [1080, 720, 480], 'topHeight': 1080,
         'autoSegments': [1080] * 7, 'pickedHeight': 720, 'pickedSegments': [720] * 4}
    r.update(over)
    return r


class LadderRule(unittest.TestCase):
    def test_auto_at_the_top_and_a_pick_at_its_height_passes(self):
        self.assertIsNone(report.ladder_rule(ladder()))
        self.assertEqual(report.ladder(ladder()), 'PASS (Auto 1080p ×7; 720p pick ×4)')

    def test_a_step_down_during_auto_is_named(self):
        # The Android emulators step down on decode trouble: Auto is judged up to it (the row cuts its segments there).
        r = ladder(autoSegments=[1080] * 3, stepDownMs=12300)
        self.assertIsNone(report.ladder_rule(r))
        self.assertEqual(report.ladder(r), 'PASS (Auto 1080p ×3 until a step-down at 12.3 s; 720p pick ×4)')

    def test_auto_under_the_top_fails(self):
        # v2.9.0's predictive on a live HLS ladder: one segment at the top, then the lowest rendition (2026-10-21).
        r = ladder(autoSegments=[1080] + [480] * 6)
        self.assertEqual(report.ladder_rule(r), 'Auto: 6 of 7 video segments under 1080p (480p ×6)')
        self.assertTrue(report.ladder(r).startswith('**FAIL**: '))

    def test_a_pick_that_plays_another_height_fails(self):
        r = ladder(pickedSegments=[720, 1080, 480, 720])
        self.assertEqual(report.ladder_rule(r), '720p pick: 2 of 4 video segments at another height (1080p ×1, 480p ×1)')

    def test_a_part_with_no_segments_fails(self):
        self.assertEqual(report.ladder_rule(ladder(autoSegments=[])), 'Auto: no video segments served')
        self.assertEqual(report.ladder_rule(ladder(pickedSegments=[])), '720p pick: no video segments served')

    def test_the_ladder_rows_are_judged_by_the_rule_alone(self):
        rows = {sc for _, sc, f in report.ROWS if f is report.ladder_cell}
        self.assertEqual(rows, {'live-hls-ladder', 'live-dash-ladder', 'dash-ladder'})
        self.assertTrue(all(report.recorded_only(sc) for sc in rows))
        self.assertEqual(report.ladder_cell([ladder(), ladder(autoSegments=[480])]),
                         '**FAIL** 1 of 2: Auto: 1 of 1 video segments under 1080p (480p ×1)')


def hostile(**over):
    """An onecon-mp4 row that played to the end: every seek resumed, the ended card up, nothing reopened."""
    r = {'scenario': 'onecon-mp4', 'seeks': [{'nativeResumeMs': 900}, {'nativeResumeMs': 1100}, {'resumeMs': 800},
                                              {'nativeResumeMs': 700}],
         'endedCard': True, 'afterEnd': [], 'reopens': [], 'failovers': [], 'gaveUp': None, 'signs': [], 'refused': {}}
    r.update(over)
    return r


def step(seconds, resumed=900, went=True, said=False, on=3900):
    return {'step': seconds, 'nativeResumeMs': resumed, 'said': said, 'playedOnMs': on, **({} if went else {'went': False})}


def no(seconds, **over):
    return step(seconds, **{'resumed': None, 'went': False, 'said': True, **over})


def whole(*seeks, **over):
    """A norange-mp4 row: the step back landed, the others were refused in words, and the film played on."""
    r = {'scenario': 'norange-mp4', 'seeks': list(seeks) or [no(60), step(-30), no(120), no(510)], 'reopens': [],
         'failovers': [], 'gaveUp': None, 'signs': []}
    r.update(over)
    return r


class WholeRule(unittest.TestCase):
    def test_a_film_that_goes_where_it_can_and_says_no_elsewhere_passes(self):
        self.assertIsNone(report.whole_rule(whole()))
        self.assertEqual(report.whole(whole()), 'PASS (1 of 4 seeks landed, the rest refused in words)')
        # An engine that holds more of the film gets further.
        self.assertIsNone(report.whole_rule(whole(step(60), step(-30), no(120), no(480))))

    def test_what_breaks_it(self):
        for row, words in [
            (whole(no(60, said=False), step(-30), no(510)), 'seek 1 was refused without a word'),
            (whole(no(60), step(-30, resumed=None), no(510)), 'seek 2 never resumed'),
            (whole(no(60), no(-30), no(510)), 'seek 2, a step back, was refused'),
            (whole(no(60, on=0), step(-30), no(510)), 'the film stood after seek 1, which was refused'),
            (whole(no(60), step(-30, on=100), no(510)), 'the film stood after seek 2'),
            (whole(no(60), step(-30), step(510)), 'the last seek was not refused'),
            (whole(seeks=[]), 'no seeks'),
            (whole(reopens=[{'reason': 'retry'}]), 'reopened 1 time'),
            (whole(gaveUp='sessionCap'), 'gave up (sessionCap)'),
        ]:
            self.assertEqual(report.whole_rule(row), words)


class HostileRule(unittest.TestCase):
    def test_a_hostile_host_played_to_the_end_passes(self):
        self.assertIsNone(report.hostile_rule(hostile()))
        self.assertEqual(report.hostile(hostile()), 'PASS (played to the end; 4 seeks resumed)')

    def test_a_false_end_fails(self):
        self.assertEqual(report.hostile_rule(hostile(signs=['falseEnd'])), 'a false end')

    def test_a_reopen_fails(self):
        self.assertEqual(report.hostile_rule(hostile(reopens=[{'reason': 'retry'}, {'reason': 'retry'}])),
                         'reopened 2 times')

    def test_a_step_down_is_the_decoders_not_the_hosts(self):
        # The phone's burst503-hls (p2p1-android-add1): one step-down, the emulator's decoder overwhelmed, and the
        # film played to the end with no segment lost; the ladder rows read step-downs the same way.
        self.assertIsNone(report.hostile_rule(hostile(reopens=[{'reason': 'step-down'}])))
        self.assertEqual(report.hostile_rule(hostile(reopens=[{'reason': 'step-down'}, {'reason': 'retry'}])),
                         'reopened 1 time')

    def test_a_seek_that_never_resumed_fails(self):
        self.assertEqual(report.hostile_rule(hostile(seeks=[{'nativeResumeMs': 900}, {'nativeResumeMs': None}])),
                         'seek 2 never resumed')

    def test_no_ended_card_fails(self):
        self.assertEqual(report.hostile_rule(hostile(endedCard=False)), 'no ended card')

    def test_a_lost_segment_fails(self):
        self.assertEqual(report.hostile_rule(hostile(scenario='burst503-hls', segmentsLost=2)), '2 segments lost')

    def test_a_part_that_is_gone_may_cost_a_reopen_and_nothing_more(self):
        def lost(**over):
            return hostile(**{'scenario': 'lostpart-hls', 'seeks': [{'nativeResumeMs': 900}, {'nativeResumeMs': 700}],
                              'signs': ['engineError'], 'reopens': [{'reason': 'past-hole'}], 'requestsRead': True,
                              'refused': {'injected': 4}, 'overLostPartMs': 29400, **over})
        self.assertIsNone(report.hostile_rule(lost()))
        self.assertEqual(report.hostile(lost()),
                         'PASS (played to the end; 2 seeks resumed; over the lost part in 29.4 s)')
        # An engine that leaves the part out by itself.
        self.assertIsNone(report.hostile_rule(lost(signs=[], reopens=[])))
        for over, said in ((dict(gaveUp='noSourceLeft'), 'gave up (noSourceLeft)'),
                           (dict(failovers=[{'to': 1}]), 'failed over to source 1'),
                           (dict(reopens=[{'reason': 'past-hole'}, {'reason': 'retry'}]), 'reopened 1 time'),
                           (dict(requestsRead=False), "the server's list of requests was not read"),
                           (dict(refused={}), 'the lost part was never asked for'),
                           (dict(overLostPartMs=None), 'it never played behind the lost part'),
                           (dict(endedCard=False), 'no ended card'),
                           (dict(segmentsLost=1), '1 segment lost')):
            self.assertEqual(report.hostile_rule(lost(**over)), said)


class FromStart(unittest.TestCase):
    def cell(self, *firsts, engine='media3'):
        rows = [{'scenario': 'resume-norange-mp4', 'engine': engine, 'ttffMs': 1500, 'firstPosMs': at} for at in firsts]
        return report.from_start_cell(rows, 'android', 'resume-norange-mp4')

    def test_a_film_that_began_at_its_start_is_only_timed(self):
        self.assertNotIn('FAIL', self.cell(0, 400))

    def test_one_that_began_elsewhere_or_says_nothing_fails(self):
        self.assertTrue(self.cell(0, 183000).startswith('**FAIL** 1 of 2 began elsewhere (183.0 s)'))
        self.assertTrue(self.cell(None).startswith('**FAIL** 1 of 1 began elsewhere (no first position)'))

    def test_libvlc_begins_at_the_place_and_is_only_timed(self):
        self.assertNotIn('FAIL', self.cell(183000, engine='vlc'))


def headered(**over):
    """A header-cookie-hls row whose every request carried its headers."""
    r = {'scenario': 'header-cookie-hls', 'played': True, 'refused': {}, 'userAgents': ['Mozilla/5.0 X'],
         'mediaServed': 24, 'requests': 30}
    r.update(over)
    return r


class HeaderRule(unittest.TestCase):
    def test_every_header_on_every_request_passes(self):
        self.assertIsNone(report.header_rule(headered()))
        self.assertEqual(report.headers_kept(headered()), 'PASS (24 media requests, one agent)')

    def test_a_refused_request_names_its_header(self):
        self.assertEqual(report.header_rule(headered(refused={'require:Origin': 3})),
                         '3 requests refused (require:Origin)')

    def test_two_agents_fail(self):
        self.assertEqual(report.header_rule(headered(userAgents=['Mozilla/5.0 X', 'Dart/3.13 (dart:io)'])),
                         '2 user agents: Mozilla/5.0 X, Dart/3.13 (dart:io)')

    def test_two_agents_name_where_each_came_from(self):
        r = headered(userAgents=['Mozilla/5.0 X', 'Dart/3.13 (dart:io)'],
                     agentFirst={'Mozilla/5.0 X': 'GET /hls/master.m3u8', 'Dart/3.13 (dart:io)': 'HEAD /hls/master.m3u8'})
        self.assertEqual(report.header_rule(r),
                         '2 user agents: Mozilla/5.0 X (first GET /hls/master.m3u8), '
                         'Dart/3.13 (dart:io) (first HEAD /hls/master.m3u8)')

    def test_nothing_served_fails(self):
        self.assertEqual(report.header_rule(headered(played=False, failed='no moving picture', mediaServed=0)),
                         "didn't play (no moving picture)")
        self.assertEqual(report.header_rule(headered(mediaServed=0)), 'no media served')

    def test_the_proxys_reason_is_told_and_what_was_refused_before_it_is_no_fault(self):
        r = headered(via='proxy', proxyReason='cookies', refusedFirst={'cookie:qoesrv': 40}, jump={'landedOffMs': 120})
        self.assertIsNone(report.header_rule(r))
        self.assertEqual(report.headers_kept(r), 'PASS (24 media requests, one agent, through the proxy: cookies)')
        self.assertIn('no reason told', report.headers_kept(headered(via='proxy')))

    def test_a_jump_that_never_lands_fails(self):
        self.assertEqual(report.header_rule(headered(jump={'landedOffMs': None})), 'the jump never landed')


def through_proxy(**over):
    """A row through the local proxy that kept every rule."""
    r = headered(scenario='proxy-headers-hls', reason='headers', stalls=0, playingAtEnd=True, startupViews=0)
    r.update(over)
    return r


class ProxyRule(unittest.TestCase):
    def test_a_film_through_the_proxy_passes_with_what_it_cost(self):
        self.assertIsNone(report.proxy_rule(through_proxy()))
        self.assertEqual(report.proxied(through_proxy(height=1080.0, cpuMsPerMinute=840, bulkBytes=100_000_000,
                                                      bulkMbps=212.5,
                                                      bulkCpuMsPerMb=9.1)),
                         'PASS (24 media requests, 1080 lines at the end, 840 ms of processor time a minute, '
                         '4K at up to 212.5 Mbit/s, 9.1 ms a megabyte)')

    def test_a_film_that_ends_or_starts_anew_after_its_first_picture_fails(self):
        for ended in (False, None):
            self.assertEqual(report.proxy_rule(through_proxy(playingAtEnd=ended)), 'no longer played at its end')
        self.assertEqual(report.proxy_rule(through_proxy(startupViews=1)), 'started anew 1 time')

    def test_an_interceptors_way_that_is_too_slow_for_4k_fails(self):
        def read(mbps, count=100_000_000):
            return report.proxy_rule(through_proxy(bulkMbps=mbps, bulkBytes=count))

        self.assertIsNone(read(25.0))
        self.assertEqual(read(6.0), 'carries 6.0 Mbit/s, and 4K takes 25')
        for none in (0.0, None):
            self.assertEqual(read(none), 'carries 0 Mbit/s, and 4K takes 25')
        self.assertEqual(read(300.0, 65536), 'read 0 MB of the 4K film, not 100')
        self.assertEqual(report.proxy_rule(through_proxy(bulkMbps=300.0)), 'read 0 MB of the 4K film, not 100')

    def test_it_keeps_the_header_rows_rule(self):
        self.assertEqual(report.proxy_rule(through_proxy(refused={'require:X-Sky-Signature': 1})),
                         '1 request refused (require:X-Sky-Signature)')

    def test_a_film_that_stood_still_fails_and_a_jump_has_to_land(self):
        self.assertEqual(report.proxy_rule(through_proxy(stalls=2)), 'stood still 2 times')
        # A jump waits for its first picture, which counts as standing still.
        self.assertIsNone(report.proxy_rule(through_proxy(stalls=1, jump={'landedOffMs': -900})))
        for jump in (None, {'landedOffMs': None}):
            self.assertEqual(report.proxy_rule(through_proxy(jump=jump)), 'the jump never landed')
        landed = {'landedOffMs': 40}
        self.assertEqual(report.proxy_rule(through_proxy(stalls=2, stallsBeforeJump=1, jump=landed)),
                         'stood still 1 time before the jump')
        self.assertEqual(report.proxy_rule(through_proxy(stalls=9, stallsBeforeJump=0, jump=landed)),
                         'stood still 8 times after the jump')

    def test_a_film_that_never_asked_the_dns_service_fails(self):
        r = through_proxy(scenario='proxy-doh-hls', reason='dnsOverHttps')
        self.assertIsNone(report.proxy_rule({**r, 'lookups': 1}))
        for none in (0, None):
            self.assertEqual(report.proxy_rule({**r, 'lookups': none}), 'nobody asked the DNS service')

    def test_the_engines_dns_follows_the_setting(self):
        r = {'scenario': 'engine-dns', 'links': [True, False, True]}
        self.assertEqual(report.proxied(r), 'PASS')
        self.assertEqual(report.proxy_rule({**r, 'links': [True, True, True]}),
                         'links with the DNS service, without, with it again: [True, True, True]')

    def test_an_extensions_own_playlist_plays_only_with_the_dns_service(self):
        r = {'scenario': 'inline-dns', 'plays': [True, False, True], 'lookups': 2}
        self.assertEqual(report.proxied(r), 'PASS')
        for plays in ([True, True, True], [False, False, False], None):
            self.assertEqual(report.proxy_rule({**r, 'plays': plays}),
                             f'plays with the DNS service, without, with it again: {plays}')
        for none in (0, None):
            self.assertEqual(report.proxy_rule({**r, 'lookups': none}), 'nobody asked the DNS service')

    def test_the_play_that_has_to_fail_does_not_fail_the_row(self):
        r = {'scenario': 'inline-dns', 'plays': [True, False, True], 'lookups': 2,
             'why': [None, 'The only source would not play', None]}
        self.assertEqual(report.cell([r], 'linux', 'inline-dns', report.proxy_cell), 'PASS')

    def test_the_rows_are_judged_by_this_rule_alone(self):
        self.assertTrue(all(report.recorded_only(sc) for sc in report.PROXY_ROWS))


class TlsRule(unittest.TestCase):
    def test_tls13_played_passes(self):
        r = {'scenario': 'tls13-only', 'played': True, 'handshakes': [{'ok': True, 'version': 'TLSv1.3'}]}
        self.assertIsNone(report.tls_rule(r))
        self.assertEqual(report.tls(r), 'PASS (TLSv1.3)')

    def test_a_jump_in_it_has_to_land(self):
        r = {'scenario': 'tls13-only', 'played': True, 'handshakes': [{'ok': True, 'version': 'TLSv1.3'}],
             'jump': {'landedOffMs': 12}}
        self.assertIsNone(report.tls_rule(r))
        self.assertEqual(report.tls_rule({**r, 'jump': {'landedOffMs': None}}), 'the jump never landed')

    def test_a_protocol_refusal_names_the_version(self):
        r = {'scenario': 'tls13-only', 'played': False, 'handshakes': [{'ok': False, 'class': 'protocol'}]}
        self.assertEqual(report.tls_rule(r), 'refused: the client offered TLS 1.2 or older')

    def test_a_trust_refusal_says_it_is_not_a_tls13_result(self):
        r = {'scenario': 'tls13-only', 'played': False, 'handshakes': [{'ok': False, 'class': 'trust'}]}
        self.assertEqual(report.tls_rule(r), "not a TLS 1.3 result: the client didn't trust the test CA")

    def test_a_skipped_target_says_no_trust(self):
        rows = [{'scenario': 'tls13-only', 'skipped': 'no trust without the owner or root'}]
        self.assertEqual(report.cell(rows, 'android', 'tls13-only', report.tls_cell),
                         'skipped: no trust without the owner or root')


class TorrentPortRule(unittest.TestCase):
    def ok(self, **over):
        r = {'scenario': 'torrent-8090-taken', 'died': False, 'serverPort': 51234, 'holderSawToken': False,
             'played': True}
        r.update(over)
        return r

    def test_a_moved_server_that_played_passes(self):
        self.assertIsNone(report.torrent_port_rule(self.ok()))
        self.assertEqual(report.torrent_port(self.ok()), 'PASS (port 51234)')

    def test_a_process_that_died_fails(self):
        self.assertEqual(report.torrent_port_rule(self.ok(died=True)), 'the app died')

    def test_the_token_sent_to_the_holder_fails(self):
        self.assertEqual(report.torrent_port_rule(self.ok(holderSawToken=True)),
                         "the app sent its token to the port's holder")

    def test_the_held_port_fails(self):
        self.assertEqual(report.torrent_port_rule(self.ok(serverPort=8090)), 'its server reports the held port 8090')


class LoaderRules(unittest.TestCase):
    def test_with_the_loader_a_drop20_reopen_fails(self):
        r = row(scenario='drop20-hls', loader=True)
        self.assertEqual(report.outage_rule(r), 'with the loader: reopened 1 time')

    def test_without_the_loader_p1s_rules_stand(self):
        self.assertIsNone(report.outage_rule(row()))

    def test_with_the_loader_drop20_mp4_frozen_past_1_5_s_fails(self):
        r = row(scenario='drop20-mp4', media='file', loader=True, reopens=[], pictureFrozenMs=1600, spotOffMs=None,
                reopenAfterServerMs=None)
        self.assertEqual(report.outage_rule(r), 'with the loader: frozen 1.6 s, over 1.5 s')

    def test_with_the_loader_busy503_needs_no_busy_checks(self):
        # The loader honours Retry-After under libVLC: the app sees no failure, so checks no server (R14).
        r = row(scenario='busy503-ra', loader=True, reopens=[], checks=[], waits=[], statusSeen=[],
                reopenAfterServerMs=None, pictureFrozenMs=900)
        self.assertIsNone(report.outage_rule(r))

    def test_with_the_loader_drop60_hls_needs_its_line_not_a_wait(self):
        # Held under libVLC, a 60 s drop may stall the picture with no recovery wait of the app's at all; the hold's
        # own line says Reconnecting… over a picture frozen past 2 s (P2 Part 1 fix pass), and the viewer must see it.
        r = row(scenario='drop60-hls', loader=True, outageMs=60000, reopens=[], checks=[], waits=[],
                statusSeen=['reconnecting'], reopenAfterServerMs=None, pictureFrozenMs=52000)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, statusSeen=[])),
                         "'Reconnecting…' never showed over the picture")
        # A picture that hardly stood still has no line to show.
        self.assertIsNone(report.outage_rule(dict(r, statusSeen=[], pictureFrozenMs=2500)))

    def test_with_the_loader_any_wait_is_asked_of_the_screen(self):
        # drop60-mp4 through the loader (p2p1-macos): held 62 s under libVLC, the picture stalled 10.8 s under the
        # hold's own line and no recovery wait began; the line is the wait the viewer sees.
        r = row(scenario='drop60-mp4', media='file', loader=True, outageMs=60000, reopens=[], checks=[], waits=[],
                statusSeen=['reconnecting'], reopenAfterServerMs=None, pictureFrozenMs=11000, spotOffMs=None)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, statusSeen=[])),
                         "'Reconnecting…' never showed over the picture")
        # Without the loader the wait itself is asked for, as before.
        self.assertEqual(report.outage_rule(dict(r, loader=None)), 'no wait labelled reconnecting')

    def test_with_the_loader_reading_on_is_timed_by_its_retry_steps(self):
        # The loader asks again 0.5, 1, 2, 4, then every 5 s: its read after the server answers comes up to 5 s
        # later, and the app's part of it on top (the matrix's drop60-hls and outage120-hls: 2.7-2.8 s).
        r = row(scenario='outage120-hls', loader=True, outageMs=120000, reopens=[], pictureFrozenMs=110000,
                reopenAfterServerMs=5600)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, reopenAfterServerMs=6400)),
                         'read on 6.4 s after the server answered, past 6.0 s')
        # A reopen of the app's own is held to the 2.5 s.
        self.assertEqual(report.outage_rule(dict(r, reopens=row()['reopens'], reopenAfterServerMs=3100)),
                         'reopened 3.1 s after the server answered, past 2.5 s')

    def test_with_the_loader_a_gone_source_may_fail_over_with_no_check(self):
        # The loader hears 403 on the stream's own address and says gone: the screen fails over without checking.
        r = two_source(loader=True, checks=[])
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, failovers=[])),
                         'expected one failover, to source 1, not []')
        self.assertEqual(report.outage_rule(two_source(checks=[])), 'no check answered gone')

    def test_without_the_loader_busy503_still_needs_its_checks(self):
        r = row(scenario='busy503-ra', reopens=[], checks=[], waits=[], statusSeen=[], reopenAfterServerMs=None)
        self.assertEqual(report.outage_rule(r), 'no check answered busy')

    def test_loader_killed_needs_a_restart(self):
        r = row(scenario='loader-killed', reopens=[], restartMs=None, reopenAfterServerMs=None)
        self.assertEqual(report.outage_rule(r), 'the loader was never started again')

    def test_the_p2_targets_table_judges_the_before(self):
        rows = {'drop20-mp4': [row(scenario='drop20-mp4', media='file')]}
        col = type('Col', (), {'name': 'macos', 'target': 'macos', 'readings': rows, 'headers': []})()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            report.p2_targets([col])
        self.assertIn('| A 20 s drop on a file: no reopen, frozen ≤ 1 s | **missed**: reopened 1 time |', out.getvalue())

    def test_the_loader_table_says_which_rows_went_through_it(self):
        rows = {'drop20-hls': [row(loader=True), row(loader=True)], 'drop20-mp4': [row(), row(loader=True)],
                'busy503-ra': [row(loader=None)]}
        col = type('Col', (), {'name': 'macos', 'target': 'macos', 'readings': rows, 'headers': []})()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            report.loader_table([col])
        text = out.getvalue()
        self.assertIn('| drop20-hls | loader |', text)
        self.assertIn('| drop20-mp4 | mixed |', text)
        self.assertIn('| busy503-ra | — |', text)


class P2Rows(unittest.TestCase):
    def test_every_p2_row_has_its_line_and_is_never_compared(self):
        lines = {sc for _, sc, _ in report.ROWS}
        for sc in ('header-cookie-hls', 'header-dash', 'php-playlist', 'login-hls', 'norange-mp4', 'onecon-mp4', 'etagflip-mp4',
                   'chunked-mp4', 'burst503-hls', 'lostpart-hls', 'tls13-only', 'torrent-8090-taken', 'loader-killed'):
            self.assertIn(sc, lines, sc)
            self.assertTrue(report.recorded_only(sc), sc)


class OutageRule(unittest.TestCase):
    def test_a_recovery_that_keeps_every_rule_passes(self):
        self.assertIsNone(report.outage_rule(row()))
        self.assertEqual(report.outage(row()), 'PASS (still 7.2 s; reopened 1.4 s after the server)')

    def test_a_picture_frozen_under_running_audio_fails(self):
        # Part 2's macOS drop20-hls: the audio ran the clock to the end, the picture had stood still since cut + 15.6 s.
        r = row(pictureMovingAtEnd=False, pictureFrozenMs=59400, reopens=[], waits=[], checks=[], signs=[],
                statusSeen=[], heldPictureSeen=False, reopenAfterServerMs=None, spotOffMs=None)
        self.assertEqual(report.outage_rule(r), "the picture isn't moving at the end (playing)")
        self.assertTrue(report.outage(r).startswith('**FAIL**: '))

    def test_a_moving_picture_with_the_player_not_playing_fails(self):
        r = row(playingAtEnd=False, finalState='buffering')
        self.assertEqual(report.outage_rule(r), 'not playing at the end (buffering)')

    def test_a_row_with_no_decoder_counts_cannot_pass(self):
        self.assertEqual(report.outage_rule(row(pictureMovingAtEnd=None)),
                         "the picture wasn't measured: no decoder counts")

    def test_a_part_2_row_cannot_pass(self):
        # The fields Parts 1 and 2 reported, and nothing about the picture.
        old = {'scenario': 'drop20-hls', 'ttffMs': 1461, 'stalls': 1, 'stalledMs': 148, 'endedOrError': False,
               'startupViews': 0, 'playingAtEnd': True, 'finalState': 'playing', 'endPosMs': 83798}
        self.assertEqual(report.outage_rule(old), "the picture wasn't measured: no decoder counts")

    def test_giving_up_fails(self):
        self.assertEqual(report.outage_rule(row(gaveUp='sessionCap')), 'gave up (sessionCap)')

    def test_a_failover_from_the_only_source_fails(self):
        r = row(failovers=[{'afterCutMs': 30000, 'to': 1, 'reason': 'failover'}])
        self.assertEqual(report.outage_rule(r), 'failed over to source 1')

    def test_the_start_up_view_over_a_same_source_recovery_fails(self):
        self.assertEqual(report.outage_rule(row(startupViews=8)), 'the start-up view was up for 2.0 s')

    def test_a_reopen_that_dropped_the_picture_fails(self):
        r = row(reopens=[{'afterCutMs': 21300, 'reason': 'retry', 'keptPicture': False}])
        self.assertEqual(report.outage_rule(r), "a reopen didn't keep the picture")

    def test_a_reopen_the_output_never_held_fails(self):
        self.assertEqual(report.outage_rule(row(heldPictureSeen=False)), 'no reopen held the picture on screen')

    def test_a_wait_with_no_status_line_fails(self):
        self.assertEqual(report.outage_rule(row(statusSeen=[])),
                         "a wait with no 'Reconnecting…' or 'Waiting for network…' over the picture")
        # A reopen that needed no wait can be over between two looks at the screen.
        self.assertIsNone(report.outage_rule(row(statusSeen=[], waits=[])))

    def test_a_picture_still_longer_than_the_outage_and_4_s_fails(self):
        self.assertIsNone(report.outage_rule(row(pictureFrozenMs=24000)))
        self.assertEqual(report.outage_rule(row(pictureFrozenMs=24100)),
                         'the picture stood still 24.1 s, through a 20.0 s outage')

    def test_a_reopen_far_from_where_the_picture_stopped_fails(self):
        self.assertIsNone(report.outage_rule(row(spotOffMs=-6000)))
        self.assertEqual(report.outage_rule(row(spotOffMs=-7000)), 'reopened -7.0 s from where the picture stopped')
        mp4 = row(scenario='drop20-mp4', media='file', spotOffMs=2500)
        self.assertEqual(report.outage_rule(mp4), 'reopened 2.5 s from where the picture stopped')
        self.assertEqual(report.outage_rule(row(spotOffMs=None)), 'the reopen has no start to judge')

    def test_a_reopen_late_after_the_server_answered_fails(self):
        self.assertIsNone(report.outage_rule(row(reopenAfterServerMs=2500)))
        self.assertEqual(report.outage_rule(row(reopenAfterServerMs=3100)),
                         'reopened 3.1 s after the server answered, past 2.5 s')
        self.assertEqual(report.outage_rule(row(reopenAfterServerMs=None)),
                         'no request of the reopen reached the server after it answered')

    def test_a_stall_has_no_reopen_timing(self):
        # The stalled server answers throughout, so there is no moment it "answers again" to time a reopen from.
        ridden = row(scenario='stall20-hls', pictureFrozenMs=11000, reopens=[], waits=[], checks=[], signs=[],
                     statusSeen=[], heldPictureSeen=False, reopenAfterServerMs=None, spotOffMs=None)
        self.assertIsNone(report.outage_rule(ridden))
        self.assertEqual(report.outage(ridden), 'PASS (still 11.0 s)')
        reopened = row(scenario='stall20-hls', reopenAfterServerMs=None)
        self.assertIsNone(report.outage_rule(reopened))
        self.assertEqual(report.outage(reopened), 'PASS (still 7.2 s)')
        # A time the row doesn't judge isn't printed either.
        self.assertEqual(report.outage(row(scenario='stall20-hls', reopenAfterServerMs=600)), 'PASS (still 7.2 s)')


def two_source(**over):
    """A gone403-2src row that keeps every rule: A answered 403 until it had been asked for 50 s, and recovery failed
    over to B."""
    r = row(scenario='gone403-2src', outageMs=150000, pictureFrozenMs=60000, pictureFrozeAfterCutMs=22000,
            startupViews=6, heldPictureSeen=False,
            statusSeen=['reconnecting'], reopens=[], waits=[{'afterCutMs': 23000, 'label': 'reconnecting'}],
            signs=['videoStarved'],
            checks=[{'afterCutMs': 23000 + ms, 'sourceIndex': 0, 'kind': 'gone', 'status': 403}
                    for ms in (0, 5000, 15000, 30000, 50000)],
            failovers=[{'afterCutMs': 73100, 'to': 1, 'reason': 'failover'}],
            reopenAfterServerMs=None, spotOffMs=-800)
    r.update(over)
    return r


class NewRows(unittest.TestCase):
    def test_a_long_drop_waits_with_reconnecting_over_the_picture(self):
        r = row(scenario='drop60-hls', outageMs=60000, pictureFrozenMs=47000)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, waits=[])), 'no wait labelled reconnecting')
        self.assertEqual(report.outage_rule(dict(r, statusSeen=['waitingForNetwork'])),
                         "'Reconnecting…' never showed over the picture")

    def test_an_engine_that_waits_by_itself_needs_the_line_and_no_wait_of_the_apps(self):
        r = row(scenario='drop60-mp4', media='file', outageMs=60000, pictureFrozenMs=24000, engine='mpv', reopens=[],
                waits=[], checks=[], signs=[], reopenAfterServerMs=None, spotOffMs=None)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, statusSeen=[])), "'Reconnecting…' never showed over the picture")
        self.assertIsNone(report.outage_rule(dict(r, statusSeen=[], pictureFrozenMs=1000)))
        self.assertEqual(report.outage_rule(dict(r, engine='vlc')), 'no wait labelled reconnecting')

    def test_no_part_of_a_film_may_be_left_out(self):
        r = row(scenario='drop60-hls', outageMs=60000, pictureFrozenMs=1000, engine='mpv', reopens=[], waits=[],
                checks=[], signs=[], reopenAfterServerMs=None, spotOffMs=None, skippedMs=1100)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, skippedMs=11834)), '11.8 s of the film were left out')

    def test_offline_waits_for_the_network_and_has_no_server_to_time_from(self):
        r = row(scenario='offline-120', outageMs=120000, pictureFrozenMs=104000, statusSeen=['waitingForNetwork'],
                waits=[{'afterCutMs': 24000, 'label': 'waitingForNetwork', 'ms': 99000}], reopenAfterServerMs=None)
        self.assertIsNone(report.outage_rule(r))
        self.assertEqual(report.outage_rule(dict(r, statusSeen=['reconnecting'])),
                         "'Waiting for network…' never showed over the picture")

    def test_a_source_that_refuses_is_asked_for_a_while_first(self):
        self.assertIsNone(report.outage_rule(two_source()))
        self.assertEqual(report.outage(two_source()), 'PASS (still 60.0 s)')
        self.assertEqual(report.outage_rule(two_source(statusSeen=[])), "'Reconnecting…' never showed over the picture")
        self.assertEqual(report.outage_rule(two_source(failovers=[])), 'expected one failover, to source 1, not []')

        def left(at):
            return report.outage_rule(two_source(failovers=[{'afterCutMs': at, 'to': 1, 'reason': 'failover'}]))
        self.assertEqual(left(23100), 'failed over 1.1 s after the picture stood still, before 45.0 s')
        self.assertIsNone(left(85000))
        self.assertEqual(left(95000), 'failed over 73.0 s after the picture stood still, past 70.0 s')
        # An engine that asked by itself all the time: the app's own check comes with the failover.
        self.assertIsNone(report.outage_rule(two_source(
            engine='media3', pictureFrozeAfterCutMs=18500, waits=[],
            checks=[{'afterCutMs': 77500, 'sourceIndex': 0, 'kind': 'gone', 'status': 403}],
            failovers=[{'afterCutMs': 77500, 'to': 1, 'reason': 'failover'}])))
        # An older row doesn't say when the picture stood: it counts from the first check.
        self.assertEqual(report.outage_rule(two_source(
            pictureFrozeAfterCutMs=None, failovers=[{'afterCutMs': 23100, 'to': 1, 'reason': 'failover'}])),
            'failed over 0.1 s after the first gone check, before 45.0 s')
        self.assertEqual(report.outage_rule(two_source(checks=[])), 'no check answered gone')

    def test_a_host_down_fails_over_after_30_s_of_no_answer(self):
        def down(at):
            return two_source(scenario='hostdown-2src', outageMs=120000, pictureFrozenMs=35000,
                              checks=[{'afterCutMs': 20000, 'sourceIndex': 0, 'kind': 'network', 'status': None},
                                      {'afterCutMs': 20050, 'sourceIndex': 1, 'kind': 'answers', 'status': 206}],
                              failovers=[{'afterCutMs': at, 'to': 1, 'reason': 'failover'}])
        self.assertIsNone(report.outage_rule(down(51000)))
        self.assertEqual(report.outage_rule(down(45000)),
                         'failed over 25.0 s after the first network check, before 28.0 s')
        self.assertEqual(report.outage_rule(down(65000)),
                         'failed over 45.0 s after the first network check, past 40.0 s')

    def test_busy_checks_wait_as_long_as_retry_after_asks(self):
        def busy(*at, after=4200):
            return row(scenario='busy503-ra', outageMs=29000, pictureFrozenMs=14000, waits=[],
                       checks=[{'afterCutMs': t, 'sourceIndex': 0, 'kind': 'busy', 'status': 503} for t in at],
                       reopenAfterServerMs=after)
        self.assertIsNone(report.outage_rule(busy(20000, 24100)))
        self.assertEqual(report.outage_rule(busy(20000, 22000)),
                         'busy checks only 2.0 s apart, sooner than Retry-After asked')
        self.assertEqual(report.outage_rule(busy(20000, 24100, after=11000)),
                         'reopened 11.0 s after the server answered, past 10.5 s')
        self.assertEqual(report.outage_rule(busy()), 'no check answered busy')

    def test_a_live_reopen_starts_at_the_edge_and_has_more_time(self):
        live = row(scenario='live-drop20', media='live', spotOffMs=None, reopenAfterServerMs=4000)
        self.assertIsNone(report.outage_rule(live))
        self.assertEqual(report.outage_rule(dict(live, reopenAfterServerMs=5000)),
                         'reopened 5.0 s after the server answered, past 4.5 s')

    def test_an_outage_that_what_was_loaded_carried_is_no_failure(self):
        def through(scenario, **over):
            return row(scenario=scenario, engine='media3', pictureFrozenMs=1466, failovers=[], reopens=[], waits=[],
                       checks=[], signs=[], statusSeen=[], heldPictureSeen=False, reopenAfterServerMs=None,
                       spotOffMs=None, **over)
        self.assertIsNone(report.outage_rule(through('drop60-hls')))
        for name in ('gone403-2src', 'busy503-ra', 'hostdown-2src'):
            self.assertEqual(report.outage_cell([through(name)]), 'not judged: it played on from what it had loaded')
        # One that did stop, or that gave up, is held to every rule.
        self.assertEqual(report.outage_rule(dict(through('drop60-hls'), pictureFrozenMs=9000)),
                         "'Reconnecting…' never showed over the picture")
        self.assertEqual(report.outage_rule(through('gone403-2src', gaveUp='network')), 'gave up (network)')

    def test_a_row_whose_request_log_went_unread_says_so(self):
        # Windows, P1 Part 3: the suite's read of the server's log timed out, and the row read as a reopen that never
        # reached the server.
        unread = row(reopenAfterServerMs=None, requestsRead=False)
        self.assertEqual(report.outage_rule(unread), "the server's request log could not be read: no reopen timing")

    def test_every_new_row_has_its_line_in_the_table(self):
        rows = {sc for _, sc, f in report.ROWS if f is report.outage_cell}
        for name in ('drop60-mp4', 'drop60-hls', 'outage120-hls', 'offline-120', 'gone403-2src', 'busy503-ra',
                     'hostdown-2src', 'live-drop20'):
            self.assertIn(name, rows)
            self.assertIn(name, report.EXPECT)


class EndedFilm(unittest.TestCase):
    def test_a_clean_end_keeps_the_card_and_reopens_nothing(self):
        self.assertEqual(report.ended_film({'endedCard': True, 'afterEnd': []}), 'card; nothing reopened')

    def test_an_end_read_as_a_failure_says_what_followed(self):
        self.assertEqual(report.ended_film({'endedCard': False, 'afterEnd': ['error', 'reopen']}),
                         'NO CARD; error, reopen')


class RealTorrent(unittest.TestCase):
    def test_a_real_torrent_reads_its_start_settings_and_peers(self):
        row = {
            'scenario': 'torrent-sintel', 'ttffMs': 14200,
            'torrent': {'settings': 'applied', 'setMs': 2310},
            'readBack': {'CacheSize': 268435456, 'ReaderReadAHead': 75},
            'peersAtFirstFrame': 18,
        }
        self.assertEqual(
            report.torrent(row),
            '14.2; applied 256 MB / 75 %; set 2.3 s; 18 peers')

    def test_a_torrent_whose_server_was_up_says_so(self):
        row = {'scenario': 'torrent-sintel-again', 'ttffMs': 9000,
               'torrent': {'settings': 'unchanged'},
               'readBack': {'CacheSize': 268435456, 'ReaderReadAHead': 75},
               'peersAtFirstFrame': 9}
        self.assertEqual(report.torrent(row),
                         '9.0; unchanged 256 MB / 75 %; 9 peers')

    def test_a_torrent_server_that_failed_to_start_says_so(self):
        # Task 9: a failed start is logged as failed, no longer as serverUp.
        row = {'scenario': 'torrent-sintel', 'torrent': {'settings': 'failed', 'wantMb': 256, 'wantAhead': 75,
                                                         'error': 'no server'}}
        self.assertEqual(report.torrent(row), '**failed start** (no server; wanted 256 MB / 75 %)')



class TorrentCache(unittest.TestCase):
    """TorrServer's cache under the suite's seeder (P2 Part 2, Task 20): a line per grid point, a column per target,
    and rule R8's verdict."""

    def setUp(self):
        self.logs = Logs(self)

    @staticmethod
    def row(rate, mb, piece, held, rss):
        return {'scenario': 'torrent-cache', 'seedRate': str(rate), 'cacheMb': mb, 'pieceMb': piece,
                'capacityMb': float(mb), 'heldMaxMb': round(mb * held, 1), 'heldRatio': held,
                'rssGrowthMb': round(mb * rss, 1), 'rssRatio': rss}

    def test_each_grid_point_is_a_line_and_r8_names_where_it_crossed(self):
        runs = [self.logs.write(f'c{i}.log', r) for i, r in enumerate([
            self.row(5, 64, 1.0, 1.06, 1.9), self.row(20, 64, 8.0, 1.41, 2.6), self.row(40, 256, 1.0, 2.1, 3.0)])]
        with contextlib.redirect_stdout(io.StringIO()) as out:
            report.main([f"android={','.join(runs)}"])
        text = out.getvalue()
        self.assertIn('| 5 MB/s, 64 MB cache, 1 MiB pieces | held 1.06× (67.8 of 64 MB), RSS +121.6 MB (1.9×) |', text)
        self.assertIn('| 40 MB/s, 256 MB cache, 1 MiB pieces | held 2.1× (537.6 of 256 MB), RSS +768 MB (3×) |', text)
        self.assertIn('R8: crossed at 5–20 MB/s: android 20 MB/s, 64 MB cache, 8 MiB pieces (held 1.41×)', text)

    def test_r8_holds_when_only_a_rate_past_the_swarms_crosses(self):
        log = self.logs.write('c.log', self.row(40, 64, 1.0, 2.1, 3.0))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            report.main([f'android={log}'])
        self.assertIn('R8: not crossed at 5–20 MB/s', out.getvalue())


class Logs:
    """Log files in a folder of the test's own: write(name, rows, extra lines) returns its path."""

    def __init__(self, test):
        self.dir = tempfile.TemporaryDirectory()
        test.addCleanup(self.dir.cleanup)

    def path(self, name):
        return os.path.join(self.dir.name, name)

    def write(self, name, *items):
        with open(self.path(name), 'w') as f:
            for item in items:
                f.write((item if isinstance(item, str) else 'QOE ' + json.dumps(item)) + '\n')
        return self.path(name)


def start(sc='start-mp4-8M', ttff=2000, **over):
    return {'scenario': sc, 'ttffMs': ttff, 'firstPosMs': 400, 'leaveMs': 60, **over}


def quiet(f, *args):
    with contextlib.redirect_stdout(io.StringIO()) as out:
        result = f(*args)
    return result, out.getvalue()


class Readings(unittest.TestCase):
    def setUp(self):
        self.logs = Logs(self)

    def test_repeats_are_readings_and_a_later_log_of_a_run_replaces_a_row(self):
        main = self.logs.write('main.log', start('warmup', 1165), start(ttff=2000), start('seeks-hls-8M', 1800))
        rerun = self.logs.write('rerun.log', start('warmup', 3320), start('seeks-hls-8M', 1700))
        rep = self.logs.write('rep.log', start('warmup', 1200), start(ttff=2100))
        col = report.column('macos', f'{main}+{rerun},{rep}')
        self.assertEqual([r['ttffMs'] for r in col.readings['start-mp4-8M']], [2000, 2100])
        self.assertEqual([r['ttffMs'] for r in col.readings['seeks-hls-8M']], [1700])
        # Every log's warm-up is one more reading of the first open, and none replaces another (Part 2 read a rerun's
        # cold 3.3 s for its full run's 1.2 s).
        self.assertEqual([r['ttffMs'] for r in col.readings['warmup']], [1165, 3320, 1200])

    def test_a_manifest_names_a_targets_logs(self):
        main = self.logs.write('p5-macos.log', start('warmup', 1000), start(ttff=2000))
        self.logs.write('p5-macos-fresh-memory-4k.log', start('warmup', 1100), {'scenario': 'memory-4k', 'growthMb': 90})
        self.logs.write('p5-macos-rep1.log', start('warmup', 1200), start(ttff=2050))
        self.logs.write('p5-macos-pkg-keep_picture_test.log', 'All tests passed!')
        manifest = {'name': 'p5-macos', 'target': 'macos', 'runs': [
            {'role': 'main', 'log': 'p5-macos.log', 'exit': 0},
            {'role': 'fresh', 'log': 'p5-macos-fresh-memory-4k.log', 'exit': 0},
            {'role': 'repeat', 'log': 'p5-macos-rep1.log', 'exit': 0},
            {'role': 'package', 'log': 'p5-macos-pkg-keep_picture_test.log', 'test': 'keep_picture_test.dart',
             'exit': 1}]}
        with open(self.logs.path('p5-macos-manifest.json'), 'w') as f:
            json.dump(manifest, f)
        col = report.column('macos', self.logs.path('p5-macos-manifest.json'))
        self.assertEqual([r['ttffMs'] for r in col.readings['start-mp4-8M']], [2000, 2050])
        self.assertEqual([r['ttffMs'] for r in col.readings['warmup']], [1000, 1100, 1200])
        self.assertEqual(col.readings['memory-4k'][0]['growthMb'], 90)
        self.assertIn(main, col.logs)
        self.assertIn('package tests 0/1 passed (failed: keep_picture_test.dart)', report.header(col))

    def test_a_row_that_ran_while_frames_stopped_is_left_out(self):
        log = self.logs.write('run.log', start(ttff=2000), 'CS3-FRAMES-BACK after 169 s', start('live-hls-start', 900))
        col = report.column('macos', log)
        self.assertEqual(col.readings['live-hls-start'], [])
        self.assertEqual(col.voided, [('live-hls-start', 'frames stopped for 169 s')])
        self.assertIn('left out: live-hls-start (frames stopped for 169 s)', report.header(col))

    def test_a_row_that_ran_while_the_mac_was_busy_is_left_out(self):
        log = self.logs.write('run.log', start(tag='start-mp4-8M-1', ttff=2000), start('start-hls-8M', tag='hls-1'))
        # NAME-server.csv: when each row's requests reached the server; NAME-host.csv: the Mac's load every 30 s.
        with open(self.logs.path('run-server.csv'), 'w') as f:
            f.write('R,1000000.0,1,GET,/prog.mp4?qoe=start-mp4-8M-1,,200,0,0\n'
                    'R,1020000.0,2,GET,/prog.mp4?qoe=start-mp4-8M-1,bytes=9-,206,9,99\n'
                    'R,1100000.0,3,GET,/hls/master.m3u8?qoe=hls-1,,200,0,0\n')
        with open(self.logs.path('run-host.csv'), 'w') as f:
            f.write('load,1000,1.0,1.0,1.0,40.0,\nload,1030,1.2,1.0,1.0,20.0,\n'
                    'load,1090,9.5,3.0,1.5,310.0,qemu-system-aarch64\n')
        col = report.column('macos', log)
        self.assertEqual(col.voided, [('start-hls-8M', 'other work took 3.1 cores (qemu-system-aarch64)')])
        self.assertEqual(len(col.readings['start-mp4-8M']), 1)
        self.assertIn('load 1.2 median, 9.5 max; other work at most 3.1 cores', report.header(col))

    def test_the_header_names_the_tree_and_the_devices_clock(self):
        log = self.logs.write(
            'run.log', 'QOE-RUN ' + json.dumps({'tree': '012e5dc4', 'dirty': True, 'startedMs': 1792200000000}),
            start(serverOffsetMs=-3000), start('start-hls-8M', serverOffsetMs=-3200))
        text = report.header(report.column('androidtv', log))
        self.assertTrue(text.startswith('**androidtv**: tree 012e5dc4 (dirty); 2026-'), text)
        # The server's clock minus the device's: the device runs 3.1 s ahead of the Mac.
        self.assertIn('device clock +3100 ms against the Mac', text)


class Cells(unittest.TestCase):
    def test_a_cell_prints_the_median_its_range_and_how_many(self):
        self.assertEqual(report.spread([2100, 1900, 2300]), '2.1 [1.9–2.3] ×3')
        self.assertEqual(report.spread([2100]), '2.1')
        self.assertEqual(report.spread([]), '—')
        self.assertEqual(report.spread([12, 19], 'ms'), '16 [12–19] ×2')

    def test_one_reading_of_a_noisy_cell_is_marked(self):
        # An HLS start can't be read from one run anywhere; a file start can on macOS, not on the phone.
        self.assertEqual(report.start_cell([start(ttff=2000)], 'macos', 'start-mp4-8M'), '2.0')
        self.assertEqual(report.start_cell([start(ttff=2000)], 'android', 'start-mp4-8M'), '2.0 (1 run)')

    def test_an_hls_start_counts_from_motion_and_a_file_from_its_first_report(self):
        hls = [start('start-hls-8M', 2400, firstPosMs=1000), start('start-hls-8M', 2100, firstPosMs=500)]
        self.assertEqual(report.start_cell(hls, 'macos', 'start-hls-8M'), '1.5 [1.4–1.6] ×2 (first report 2.2 [2.1–2.4] ×2)')
        # The suite's own startMs where it has one.
        self.assertEqual(report.start_figure('start-hls-8M', start('start-hls-8M', 2400, startMs=1300)), 1300)
        # A file's first report is the steadier figure (research A: 17 ms against 250 ms of spread on macOS).
        self.assertEqual(report.start_figure('start-mp4-8M', start(ttff=2000, firstPosMs=651)), 2000)

    def test_stalls_print_what_the_viewer_saw_and_the_flashes(self):
        rows = [{'visibleStalls': 1, 'visibleStalledMs': 2500, 'flashes': 3},
                {'visibleStalls': 1, 'visibleStalledMs': 3100, 'flashes': 1}]
        self.assertEqual(report.stall_text(rows), '1 [1–1] ×2 visible (2.8 [2.5–3.1] ×2 s), 2 [1–3] ×2 flashes')
        self.assertEqual(report.stall_text([{'stalls': 3, 'stalledMs': 1200}]), '3 stalls (1.2 s)')

    def test_memory_grows_within_the_plan_or_says_it_did_not(self):
        fine = {'scenario': 'memory-4k', 'growthMb': 180, 'maxRssMb': 900,
                'plan': {'ringMb': 172, 'capMb': 512, 'bitrateFrom': 'sizeAndRuntime', 'freeMb': 3000}}
        # Growth in a fresh process has no same-tree figures yet: one reading is marked.
        self.assertEqual(report.memory([fine], 'macos', 'memory-4k'), '+180 (1 run); ring 172 + 25; max 900 MB')
        over = dict(fine, growthMb=260)
        self.assertEqual(report.memory([over, over, fine], 'macos', 'memory-4k'),
                         '+260 [180–260] ×3; ring 172 + 25 **over the plan**; max 900 [900–900] ×3 MB')
        # Research A: in 7 of 31 runs the 4K file planned from the label's guess, not its real size.
        guess = dict(fine, plan={'ringMb': 172, 'bitrateFrom': 'assumed'})
        self.assertIn('**plan not as intended** (assumed, not sizeAndRuntime)', report.memory([guess], 'macos', 'memory-4k'))
        # An older row: growth from its two readings, the plan from the QoE log's buffer event.
        old = {'scenario': 'memory-mp4-30M', 'maxRssMb': 700, 'rssAtOpenMb': 592, 'buffer': {'ringMb': 61}}
        self.assertEqual(report.memory([old], 'android', 'memory-mp4-30M'),
                         '+108 (1 run); ring 61 + 25 **over the plan**; max 700 MB')

    def test_a_row_the_suite_skipped_says_why(self):
        rows = [{'scenario': 'offline-120', 'skipped': 'no Android device'}]
        self.assertEqual(report.cell(rows, 'macos', 'offline-120', report.outage_cell), 'skipped: no Android device')

    def test_an_outage_line_loads_with_its_lists(self):
        logs = Logs(self)
        path = logs.write('run.log', '00:12 +3: drop20-hls', row())
        rows = report.load(path)
        self.assertEqual(report.cell([rows['drop20-hls']], 'macos', 'drop20-hls', report.outage_cell),
                         'PASS (still 7.2 s; reopened 1.4 s after the server)')

    def test_an_outage_read_several_times_counts_its_failures(self):
        rows = [row(), row(), row(reopenAfterServerMs=3100)]
        self.assertEqual(report.outage_cell(rows), '**FAIL** 1 of 3: reopened 3.1 s after the server answered, past 2.5 s')
        self.assertEqual(report.outage_cell(rows[:2]), 'PASS ×2')

    def test_failed_readings_are_counted_beside_the_others(self):
        rows = [start(ttff=2000), {'scenario': 'start-mp4-8M', 'failed': True}]
        self.assertEqual(report.cell(rows, 'macos', 'start-mp4-8M', report.start_cell), '2.0 (1 FAILED)')
        self.assertEqual(report.cell(rows[1:], 'macos', 'start-mp4-8M', report.start_cell), 'FAILED')
        self.assertEqual(report.cell([], 'macos', 'start-mp4-8M', report.start_cell), 'not run')


def v1_lines(base, new):
    """The rule report.py used before Part 5 (kept here as the fixture's reference): a time 10 % and 200 ms worse,
    any rise in stalls, memory 10 % up."""
    lines = []
    for sc, now in new.items():
        was = base.get(sc)
        if not was or now.get('failed'):
            continue
        for key in ('ttffMs', 'finalResumeMs', 'stalledMs', 'leaveMs'):
            if isinstance(now.get(key), int) and isinstance(was.get(key), int):
                if now[key] > was[key] * 1.1 and now[key] - was[key] > 200:
                    lines.append(f'{sc} {key}')
        if isinstance(now.get('stalls'), int) and isinstance(was.get('stalls'), int) and now['stalls'] > was['stalls']:
            lines.append(f'{sc} stalls')
        if isinstance(now.get('maxRssMb'), int) and isinstance(was.get('maxRssMb'), int) and now['maxRssMb'] > was['maxRssMb'] * 1.1:
            lines.append(f'{sc} maxRssMb')
    return lines


class SameTreePairs(unittest.TestCase):
    """Research A's 17 pairs of runs of one app tree (testdata/same-tree-pairs.json): nothing changed between the two
    runs of a pair, so every line a rule prints about them is a false one."""

    def setUp(self):
        with open(os.path.join(HERE, 'testdata', 'same-tree-pairs.json')) as f:
            data = json.load(f)
        self.logs = Logs(self)
        self.pairs = data['pairs']
        self.paths = {run: self.logs.write(run + '.log', *lines) for run, lines in data['logs'].items()}

    def common(self, a, b):
        A, B = report.load(self.paths[a]), report.load(self.paths[b])
        keep = [sc for sc in A if sc in B and not A[sc].get('failed') and not B[sc].get('failed')
                and not A[sc].get('skipped')]
        return {sc: A[sc] for sc in keep}, {sc: B[sc] for sc in keep}

    def test_the_old_rule_flags_reruns_of_one_tree(self):
        lines = compared = 0
        for _, a, b in self.pairs:
            A, B = self.common(a, b)
            lines += len(v1_lines(A, B)) + len(v1_lines(B, A))
            compared += 2 * len(A)
        self.assertEqual((lines, compared), (137, 330))

    def test_the_new_rule_flags_none_of_them(self):
        flagged, repeats = [], 0
        for target, a, b in self.pairs:
            for base, new in ((a, b), (b, a)):
                with tempfile.TemporaryDirectory() as d:
                    out = os.path.join(d, 'base.json')
                    report.write_baseline([report.column(target, self.paths[base])], out)
                    found, _ = quiet(report.compare, [report.column(target, self.paths[new])],
                                     report.load_baselines(out))
                flagged += [text for kind, text in found if kind == 'REGRESSION']
                repeats += sum(1 for kind, _ in found if kind == 'NEEDS REPEATS')
        self.assertEqual(flagged, [])
        # What one run can't tell apart is asked for again instead.
        self.assertGreater(repeats, 0)


class Compare(unittest.TestCase):
    def setUp(self):
        self.logs = Logs(self)

    def baseline(self, target, *runs):
        """A v2 baseline from runs, each a list of rows."""
        paths = [self.logs.write(f'base{i}.log', *rows) for i, rows in enumerate(runs)]
        out = self.logs.path('baselines.json')
        report.write_baseline([report.column(target, ','.join(paths))], out)
        return report.load_baselines(out)

    def compare(self, target, baselines, *runs):
        paths = [self.logs.write(f'new{i}.log', *rows) for i, rows in enumerate(runs)]
        found, _ = quiet(report.compare, [report.column(target, ','.join(paths))], baselines)
        return found

    def test_a_crossed_median_is_flagged_and_asks_for_five(self):
        base = self.baseline('macos', *[[start('start-hls-8M', t, firstPosMs=500)] for t in (2000, 2050, 1980)])
        found = self.compare('macos', base, *[[start('start-hls-8M', t, firstPosMs=500)] for t in (2400, 2300, 1990)])
        self.assertEqual(found, [('REGRESSION', 'macos start-hls-8M start: 1.5 -> 1.8 (limit +0.2; 3 vs 3 readings; '
                                                'take 5 before ruling)')])
        # One high reading moves no median.
        self.assertEqual(self.compare('macos', base, *[[start('start-hls-8M', t, firstPosMs=500)]
                                                       for t in (2900, 2010, 2040)]), [])

    def test_a_noisy_cell_read_once_needs_repeats(self):
        base = self.baseline('macos', [start('start-hls-8M', 2000, firstPosMs=500)])
        found = self.compare('macos', base, [start('start-hls-8M', 2500, firstPosMs=500)])
        self.assertEqual(found, [('NEEDS REPEATS', 'macos start-hls-8M start: 1.5 -> 2.0 (limit +0.2; 1 vs 1 '
                                                   'readings; this cell needs 3)')])

    def test_a_steady_cell_read_once_is_flagged(self):
        base = self.baseline('macos', [start(ttff=2000)])
        self.assertEqual(self.compare('macos', base, [start(ttff=2150)]), [])
        self.assertEqual(self.compare('macos', base, [start(ttff=2250)]),
                         [('REGRESSION', 'macos start-mp4-8M start: 2.0 -> 2.2 (limit +0.2; 1 vs 1 readings; '
                                         'take 5 before ruling)')])

    def test_a_targets_allowance_widens_its_limit(self):
        # The phone's file starts move 672 ms between runs of one tree: three readings each, 600 ms up, is noise.
        base = self.baseline('android', *[[start(ttff=t)] for t in (3000, 3100, 3050)])
        self.assertEqual(self.compare('android', base, *[[start(ttff=t)] for t in (3650, 3700, 3600)]), [])
        found = self.compare('android', base, *[[start(ttff=t)] for t in (3800, 3750, 3900)])
        self.assertEqual([k for k, _ in found], ['REGRESSION'])
        self.assertIn('limit +0.7', found[0][1])

    def test_stalls_count_only_what_the_viewer_saw(self):
        def storm(count, stalled, flashes=0):
            return {'scenario': 'storm-mp4-30M', 'finalResumeMs': 500, 'visibleStalls': count,
                    'visibleStalledMs': stalled, 'flashes': flashes, 'leaveMs': 60}
        base = self.baseline('macos', [storm(1, 2000)])
        # One more stall with half a second more of it: within the noise.
        self.assertEqual(self.compare('macos', base, [storm(2, 2500)]), [])
        self.assertEqual([t for _, t in self.compare('macos', base, [storm(1, 3100)])],
                         ['macos storm-mp4-30M stalledTime: 2.0 -> 3.1 (limit +1.0; 1 vs 1 readings; take 5 before '
                          'ruling)'])
        # One more stall with a second more of it, or two more stalls.
        self.assertEqual([t.split(':')[0] for _, t in self.compare('macos', base, [storm(2, 3100)])],
                         ['macos storm-mp4-30M visibleStalls', 'macos storm-mp4-30M stalledTime'])
        self.assertEqual([t.split(':')[0] for _, t in self.compare('macos', base, [storm(3, 2600)])],
                         ['macos storm-mp4-30M visibleStalls'])
        # Flashes from none to two guard the stall grace (FORK.md 36).
        self.assertIn('flashes', ' '.join(t for _, t in self.compare('macos', base, [storm(1, 2000, flashes=2)])))

    def test_memory_is_judged_on_the_memory_rows_growth_only(self):
        def memory(*grown):
            return [[{'scenario': 'memory-mp4-30M', 'growthMb': g, 'maxRssMb': 800},
                     {'scenario': 'seeks-mp4-30M', 'maxRssMb': 600 + g, 'seeks': []}] for g in grown]
        base = self.baseline('macos', *memory(100, 95, 105))
        # Another row's resident memory is reported, not judged.
        self.assertEqual(self.compare('macos', base, *memory(120, 118, 122)), [])
        self.assertEqual([t for _, t in self.compare('macos', base, *memory(140, 135, 150))],
                         ['macos memory-mp4-30M growth: 100 -> 140 (limit +25; 3 vs 3 readings; take 5 before ruling)'])
        self.assertEqual([k for k, _ in self.compare('macos', base, *memory(140))], ['NEEDS REPEATS'])

    def test_rule_based_and_recorded_rows_are_left_out(self):
        rows = [row(leaveMs=60), {'scenario': 'trigger-home', 'leaveMs': 60, 'pausedAfterMs': 1000},
                {'scenario': 'smoke-mux', 'ttffMs': 1000, 'leaveMs': 60}, {'scenario': 'torrent-sintel', 'ttffMs': 9000}]
        base = self.baseline('macos', rows)
        self.assertEqual(report.block(base, 'vlc')['targets']['macos'], {})
        worse = [dict(r, leaveMs=9000, ttffMs=90000) for r in rows]
        self.assertEqual(self.compare('macos', base, worse), [])

    def test_seek_resumes_come_from_the_native_reports(self):
        def seeks(*steps):
            return {'scenario': 'seeks-mp4-30M', 'seeks': [{'step': 10, 'resumeMs': 300, 'nativeResumeMs': n}
                                                           for n in steps]}
        base = self.baseline('macos', [seeks(200, 250, 300, 260)])
        found = self.compare('macos', base, [seeks(900, 800, 700, 850)])
        self.assertEqual([t for _, t in found], ['macos seeks-mp4-30M seekResume: 0.3 -> 0.8 (limit +0.4; 1 vs 1 '
                                                 'readings; take 5 before ruling)'])
        # A step the native reports never resumed within 15 s.
        self.assertIn('seekNever', ' '.join(t for _, t in self.compare('macos', base, [seeks(200, None, 300, 260)])))

    def test_the_archived_v1_file_reads_as_one_reading_each(self):
        old = report.load_baselines(os.path.join(HERE, 'baselines-2026-10-13.json'))
        self.assertEqual(old['version'], 1)
        targets = report.block(old, 'vlc')['targets']
        self.assertEqual(targets['macos']['start-mp4-8M']['start']['n'], 1)
        self.assertNotIn('drop20-hls', targets['macos'])

    def test_a_baseline_keeps_medians_and_raises_an_allowance_its_repeats_need(self):
        base = self.baseline('macos', *[[start(ttff=t)] for t in (2000, 2010, 2400)])
        self.assertEqual(base['version'], 3)
        held = report.block(base, 'vlc')
        self.assertEqual(held['targets']['macos']['start-mp4-8M']['start'],
                         {'median': 2010, 'min': 2000, 'max': 2400, 'n': 3})
        # 390 ms above the median in these readings: more than research A's 27 ms for a macOS file start.
        self.assertEqual(held['allowances']['macos']['fileStart'], 390)
        self.assertEqual(base['overheadMb'], report.OVERHEAD_MB)

    def test_main_exits_1_on_a_regression_only(self):
        base = self.baseline('macos', [start(ttff=2000), start('start-hls-8M', 2000, firstPosMs=500)])
        path = self.logs.path('baselines.json')
        hls = self.logs.write('hls.log', start('start-hls-8M', 2600, firstPosMs=500))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            report.main([f'macos={hls}', '--compare', path])
        self.assertIn('NEEDS REPEATS macos start-hls-8M', out.getvalue())
        mp4 = self.logs.write('mp4.log', start(ttff=2600))
        with contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as stop:
            report.main([f'macos={mp4}', '--compare', path])
        self.assertEqual(stop.exception.code, 1)
        self.assertIsNotNone(base)


class Engines(unittest.TestCase):
    """Two engines behind one player: whose rows a column holds, and whose baseline it is held against."""

    def setUp(self):
        self.logs = Logs(self)

    def column(self, target, name, *rows, engine='media3'):
        rows = [dict(r, engine=engine) if engine else r for r in rows]
        return report.column(target, self.logs.write(name, *rows))

    def write(self, path, *cols):
        report.write_baseline(list(cols), path)
        with open(path) as f:
            return json.load(f)

    def test_a_row_that_names_no_engine_is_libvlcs(self):
        self.assertEqual(self.column('android', 'old.log', start(), engine=None).engine, 'vlc')
        self.assertEqual(self.column('android', 'new.log', start()).engine, 'media3')
        # The runner writes a failed row, and it knows no engine.
        failed = self.logs.write('failed.log', dict(start(), engine='media3'))
        with open(failed, 'a') as f:
            f.write('00:10 +1 -1: seeks-mp4-8M [E]\n')
        col = report.column('android', failed)
        self.assertTrue(col.readings['seeks-mp4-8M'][0]['failed'])
        self.assertEqual(col.engine, 'media3')

    def test_the_header_says_which_engine_played(self):
        self.assertIn('engine media3', report.header(self.column('android', 'a.log', start())))
        self.assertIn('engine vlc', report.header(self.column('android', 'b.log', start(), engine=None)))

    def test_rows_of_two_engines_are_no_column(self):
        mixed = report.column('android', '+'.join([
            self.logs.write('one.log', dict(start(), engine='vlc')),
            self.logs.write('two.log', dict(start('start-mkv-8M'), engine='media3'))]))
        with contextlib.redirect_stderr(io.StringIO()) as err, self.assertRaises(SystemExit) as stop:
            report.header(mixed)
        self.assertEqual(stop.exception.code, 2)
        self.assertIn('android holds rows of media3 and vlc', err.getvalue())

    def test_a_run_that_two_engines_played_gives_each_its_column(self):
        # An iPhone's: its own engine plays all but the encrypted films, which are mpv's.
        both = '+'.join([
            self.logs.write('one.log', dict(start(), engine='apple')),
            self.logs.write('two.log', dict(start('start-mkv-8M'), engine='mpv'))])
        for name, engine, row in [('ios', 'apple', 'start-mp4-8M'), ('ios-mpv', 'mpv', 'start-mkv-8M')]:
            of = report.column(name, f'{both}@{engine}')
            self.assertEqual((of.engine, of.target, list(of.readings)), (engine, 'ios', [row]))

    def test_a_v2_file_reads_as_libvlcs(self):
        path = self.logs.path('v2.json')
        cell = {'median': 2000, 'min': 2000, 'max': 2000, 'n': 1}
        with open(path, 'w') as f:
            json.dump({'version': 2, 'made': '2026-10-21', 'trees': {'macos': ['f5523ae0']},
                       'allowances': {'macos': {'fileStart': 27}}, 'overheadMb': {'macos': 25},
                       'targets': {'macos': {'start-mp4-8M': {'start': cell}}}}, f)
        base = report.load_baselines(path)
        self.assertEqual(report.block(base, 'vlc')['targets']['macos']['start-mp4-8M']['start'], cell)
        self.assertEqual(report.block(base, 'media3'), {})
        found, _ = quiet(report.compare, [self.column('macos', 'n.log', start(ttff=2600), engine=None)], base)
        self.assertEqual([k for k, _ in found], ['REGRESSION'])

    def test_writing_one_engine_keeps_the_others(self):
        path = self.logs.path('both.json')
        self.write(path, self.column('android', 'v.log', start(ttff=3000), engine='vlc'),
                   self.column('macos', 'm.log', start(ttff=2000), engine='vlc'))
        both = self.write(path, self.column('android', 'x.log', start(ttff=1500)))
        self.assertEqual((both['version'], sorted(both['engines'])), (3, ['media3', 'vlc']))
        starts = {(e, t): rows['start-mp4-8M']['start']['median']
                  for e, held in both['engines'].items() for t, rows in held['targets'].items()}
        self.assertEqual(starts, {('vlc', 'android'): 3000, ('vlc', 'macos'): 2000, ('media3', 'android'): 1500})
        # One target measured again leaves the engine's other targets.
        again = self.write(path, self.column('android', 'y.log', start(ttff=2900), engine='vlc'))
        self.assertEqual({t: rows['start-mp4-8M']['start']['median']
                          for t, rows in again['engines']['vlc']['targets'].items()}, {'android': 2900, 'macos': 2000})

    def test_a_column_is_held_against_its_own_engine_or_the_one_named(self):
        path = self.logs.path('base.json')
        self.write(path, self.column('macos', 'v.log', start(ttff=2000), engine='vlc'))
        slower = self.logs.write('slow.log', dict(start(ttff=2600), engine='media3'))
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            report.main([f'macos={slower}', '--compare', path])
        self.assertIn('macos: media3 has no baseline here', out.getvalue())
        self.assertNotIn('REGRESSION', out.getvalue())
        out = io.StringIO()
        with contextlib.redirect_stdout(out), self.assertRaises(SystemExit) as stop:
            report.main([f'macos={slower}', '--compare', path, '--baseline-engine', 'vlc'])
        self.assertEqual(stop.exception.code, 1)
        self.assertIn("engine media3, against vlc's baseline", out.getvalue())
        self.assertIn('REGRESSION macos start-mp4-8M start: 2.0 -> 2.6', out.getvalue())

    def test_an_engine_the_baselines_lack_stops_the_comparison(self):
        path = self.logs.path('base.json')
        self.write(path, self.column('macos', 'v.log', start(), engine='vlc'))
        log = self.logs.write('n.log', start())
        for args, why in ((['--compare', path, '--baseline-engine', 'mpv'], 'holds no engine mpv (it holds vlc)'),
                          (['--baseline-engine', 'vlc'], '--baseline-engine needs --compare')):
            with self.subTest(why), contextlib.redirect_stdout(io.StringIO()), \
                    contextlib.redirect_stderr(io.StringIO()) as err, self.assertRaises(SystemExit) as stop:
                report.main([f'macos={log}', *args])
            self.assertEqual(stop.exception.code, 2)
            self.assertIn(why, err.getvalue())

    def test_only_libvlc_has_to_keep_the_picture_through_a_reopen(self):
        # Any other engine reopens behind the start-up view: 1.5 s of it here.
        behind = row(startupViews=6, heldPictureSeen=False,
                     reopens=[{'afterCutMs': 21300, 'reason': 'retry', 'keptPicture': False}])
        self.assertEqual(report.outage_rule(dict(behind, engine='vlc')), 'the start-up view was up for 1.5 s')
        self.assertEqual(report.outage_rule(behind), 'the start-up view was up for 1.5 s')
        self.assertIsNone(report.outage_rule(dict(behind, engine='media3')))
        self.assertEqual(report.outage(dict(behind, engine='media3')),
                         'PASS (still 7.2 s; start-up view 1.5 s; reopened 1.4 s after the server)')

    def test_the_other_outage_rules_hold_for_every_engine(self):
        behind = row(startupViews=6, heldPictureSeen=False,
                     reopens=[{'afterCutMs': 21300, 'reason': 'retry', 'keptPicture': False}])
        for engine in ('vlc', 'media3'):
            with self.subTest(engine):
                long = dict(behind, engine=engine, startupViews=0, pictureFrozenMs=24100, heldPictureSeen=True,
                            reopens=[{'afterCutMs': 21300, 'reason': 'retry', 'keptPicture': True}])
                self.assertEqual(report.outage_rule(long), 'the picture stood still 24.1 s, through a 20.0 s outage')
        self.assertEqual(report.outage_rule(dict(behind, engine='media3', pictureFrozenMs=24100)),
                         'the picture stood still 24.1 s, through a 20.0 s outage')
        self.assertEqual(report.outage_rule(dict(behind, engine='media3', statusSeen=[])),
                         "a wait with no 'Reconnecting…' or 'Waiting for network…' over the picture")

    def test_a_verdict_says_when_the_position_stood_in_for_the_picture(self):
        by_position = row(engine='mpv', picture='position')
        self.assertEqual(report.outage_cell([by_position]),
                         'PASS (still 7.2 s; reopened 1.4 s after the server), judged by the position')
        self.assertEqual(report.outage_cell([by_position, by_position]), 'PASS ×2, judged by the position')
        self.assertEqual(report.outage_cell([dict(by_position, gaveUp='sessionCap')]),
                         '**FAIL**: gave up (sessionCap), judged by the position')
        self.assertEqual(report.trigger_cell([away(engine='mpv', picture='position')]),
                         'PASS (paused 2.7 s, moving again 4.4 s), judged by the position')

    def test_ten_opens_show_the_memory_and_are_compared_on_its_growth(self):
        def opens(second, tenth):
            return {'scenario': 'open-close-10', 'rssAfter2Mb': second, 'rssAfter10Mb': tenth,
                    'growthMb': tenth - second, 'rssAfterMb': [second] * 9 + [tenth]}
        self.assertIn('open-close-10', [sc for _, sc, _ in report.ROWS])
        self.assertEqual(report.open_close([opens(458, 405)]), '458 → 405 MB (-53)')
        self.assertEqual(report.open_close([opens(400, 410), opens(400, 430), opens(400, 420)]),
                         '400 [400–400] ×3 → 420 [410–430] ×3 MB (+20)')
        path = self.logs.path('ten.json')
        runs = ','.join(self.logs.write(f'b{i}.log', dict(opens(400, 400 + g), engine='vlc'))
                        for i, g in enumerate((0, 5, 10)))
        report.write_baseline([report.column('macos', runs)], path)
        leak = ','.join(self.logs.write(f'l{i}.log', dict(opens(400, 400 + g), engine='vlc'))
                        for i, g in enumerate((60, 70, 65)))
        found, _ = quiet(report.compare, [report.column('macos', leak)], report.load_baselines(path))
        self.assertEqual([t.split(' (')[0] for _, t in found], ['macos open-close-10 growth: 5 -> 65'])


def on_the_port(sc, **over):
    """A row of the engines behind the port that keeps its rule."""
    r = {'scenario': sc, 'engine': 'media3', 'troubles': [], **{
        'back-seek': {'seeks': [{'step': -25, 'nativeResumeMs': 180, 'resumeMs': 180}], 'backBuffer': True,
                      'refetchedMb': 0.0, 'pictureFrozenMs': 1000, 'pictureMovingAtEnd': True, 'visibleStalls': 0},
        'back-seek-2s': {'seeks': [{'step': -25, 'nativeResumeMs': 180, 'resumeMs': 180}], 'backBuffer': True,
                         'refetchedMb': 0.0, 'pictureFrozenMs': 1000, 'pictureMovingAtEnd': True, 'visibleStalls': 0},
        'budget-20m': {'budgetMb': 64, 'heldReadings': 170, 'heldMaxMb': 67, 'maxRssMb': 420, 'visibleStalls': 0},
        'live-hls-throttle': {'ladder': [1080, 720, 480], 'throttledTo': 4000, 'heightBefore': 1080,
                              'heightAfter': 720, 'longestWaitMs': 1200, 'playingAtEnd': True,
                              'pictureFrozenMs': 1000, 'pictureMovingAtEnd': True},
        'uhd-film': {'said': ['Now in 1080p. 4K is too heavy for this device.'], 'lowered': True,
                     'loweredAtMs': 16400, 'heightBefore': 2160, 'heightAfter': 1080, 'playedOnMs': 14200,
                     'droppedBefore': 180, 'shownBefore': 220, 'pictureFrozenMs': 900, 'pictureMovingAtEnd': True,
                     'playingAtEnd': True, 'startupViews': 0},
        'clearkey-1': {'videoDecoder': 'c2.android.avc.decoder', 'audioDecoder': 'c2.android.aac.decoder',
                       'pictureFrozenMs': 1000, 'pictureMovingAtEnd': True, 'soundOn': True},
        'mkv-cues-end': {'lengthMs': 120005, 'seeks': [{'step': 91, 'nativeResumeMs': 900}], 'playingAtEnd': True,
                         'pictureFrozenMs': 1000, 'pictureMovingAtEnd': True, 'visibleStalls': 0},
        'ass-heavy': {'signsOn': True, 'signsGone': True, 'fpsWithSigns': 23.8, 'fpsWithout': 24.0,
                      'droppedWithSigns': 3, 'growthMb': 12, 'visibleStalls': 0},
        'pgs': {'listed': ['application/pgs'], 'chosen': True, 'stayedOn': True, 'playedToTheEnd': True},
        'next-ready': {'siteMs': 10000, 'nextMs': 1400, 'askedAhead': True},
        'slow-2src': {'waitsBefore': 3, 'waitedBeforeMs': 9000, 'changedAtMs': 71000, 'backMs': 1900,
                      'movedMs': 300, 'waitsAfter': 0, 'playedOnMs': 59200, 'playingAtEnd': True,
                      'said': ['Now from Quick. Slow came too slowly.']},
    }[sc]}
    r.update(over)
    return r


class EngineRows(unittest.TestCase):
    """The rows of the engines behind the player's port: each by a rule of its own."""

    def says(self, rule, sc, **over):
        return rule(on_the_port(sc, **over))

    def test_a_row_that_keeps_its_rule_passes_and_says_its_figures(self):
        cells = {sc: f for _, sc, f in report.ROWS}
        for sc, text in {
            'back-seek': 'PASS (180 ms; 0.0 MB fetched again)',
            'back-seek-2s': 'PASS (180 ms; 0.0 MB fetched again)',
            'budget-20m': 'PASS (67 MB held of 64; 420 MB in all)',
            'live-hls-throttle': 'PASS (1080p → 720p; longest wait 1.2 s)',
            'uhd-film': 'PASS (2160p → 1080p after 16.4 s; 45 % dropped at 2160p)',
            'clearkey-1': 'PASS (c2.android.avc.decoder, c2.android.aac.decoder)',
            'mkv-cues-end': 'PASS (0.9 s)',
            'ass-heavy': 'PASS (23.8 pictures a second with the signs, 24.0 without; 3 dropped; +12 MB)',
            'pgs': 'PASS (application/pgs)',
            'next-ready': 'PASS (1.4 s)',
            'slow-2src': 'PASS (after 3 waits, 71.0 s; the picture back after 1.9 s)',
        }.items():
            self.assertEqual(cells[sc]([on_the_port(sc)]), text)

    def test_the_rows_are_in_the_table_and_have_no_baseline(self):
        table = {sc for _, sc, _ in report.ROWS}
        self.assertLessEqual(report.ENGINE_ROWS, table)
        for sc in report.ENGINE_ROWS:
            self.assertTrue(report.recorded_only(sc))
            self.assertEqual(report.metrics(sc, {'leaveMs': 300, 'refetchedMb': 9}), {})

    def test_a_picture_that_nobody_counted_is_no_pass_and_no_failure(self):
        cells = {sc: f for _, sc, f in report.ROWS}
        for sc in ('live-hls-throttle', 'clearkey-1', 'ass-heavy'):
            for uncounted in ({'picture': 'position'}, {'pictureMovingAtEnd': None, 'pictureFrozenMs': None}):
                if sc == 'ass-heavy' and 'picture' not in uncounted:
                    continue
                with self.subTest(sc=sc, uncounted=uncounted):
                    self.assertEqual(cells[sc]([on_the_port(sc, **uncounted)]),
                                     'not judged: the engine counts no pictures')
        # What is broken all the same is said.
        self.assertEqual(cells['live-hls-throttle']([on_the_port('live-hls-throttle', picture='position',
                                                                 heightAfter=1080)]),
                         '**FAIL**: still 1080p a minute after, judged by the position')
        # After a seek the position is proof enough, and the cell says so.
        self.assertEqual(cells['mkv-cues-end']([on_the_port('mkv-cues-end', picture='position')]),
                         'PASS (0.9 s), judged by the position')
        for sc in ('back-seek', 'mkv-cues-end'):
            self.assertEqual(cells[sc]([on_the_port(sc, pictureMovingAtEnd=None, pictureFrozenMs=None)]),
                             'not judged: nobody read whether the picture moves')
        passed, open_ = on_the_port('clearkey-1'), on_the_port('clearkey-1', picture='position')
        self.assertEqual(cells['clearkey-1']([passed, open_]),
                         'not judged 1 of 2: the engine counts no pictures')
        self.assertEqual(cells['clearkey-1']([passed, open_, on_the_port('clearkey-1', soundOn=False)]),
                         '**FAIL** 1 of 3: no sound track on, judged by the position')

    def test_the_player_having_to_act_breaks_every_rule(self):
        cells = {sc: f for _, sc, f in report.ROWS}
        for sc in ('back-seek', 'budget-20m', 'live-hls-throttle', 'uhd-film', 'clearkey-1', 'mkv-cues-end',
                   'ass-heavy', 'pgs', 'next-ready', 'slow-2src'):
            self.assertEqual(cells[sc]([on_the_port(sc, troubles=['error', 'reopen'])]), '**FAIL**: an error')

    def test_a_4k_film_in_automatic_quality(self):
        rule = report.uhd_rule
        kept = {'lowered': False, 'said': [], 'loweredAtMs': None, 'heightAfter': 2160, 'droppedBefore': 4,
                'shownBefore': 950}
        self.assertIsNone(self.says(rule, 'uhd-film', **kept))
        self.assertEqual(report.uhd(on_the_port('uhd-film', **kept)), 'PASS (kept 2160p; 0 % dropped at 2160p)')
        self.assertEqual(self.says(rule, 'uhd-film', **dict(kept, droppedBefore=500, shownBefore=500)),
                         'dropped 50 % of the pictures, and stayed at 2160p')
        self.assertEqual(self.says(rule, 'uhd-film', **dict(kept, said=['This video is too heavy for this device.'])),
                         'said "This video is too heavy for this device." at 2160p, and didn\'t go down')
        self.assertEqual(self.says(rule, 'uhd-film', **dict(kept, heightAfter=1080)), 'went to 1080p without a word')
        self.assertEqual(self.says(rule, 'uhd-film', heightAfter=2160),
                         'said that it went down, and still loads 2160p')
        self.assertEqual(self.says(rule, 'uhd-film', startupViews=3), 'the start-up view came over the film')
        self.assertEqual(self.says(rule, 'uhd-film', playedOnMs=2000), 'played 2.0 s of the last 15')
        self.assertEqual(self.says(rule, 'uhd-film', heightBefore=None), 'no picture was loaded')
        low = self.says(rule, 'uhd-film', heightBefore=1080)
        self.assertIsInstance(low, report.NotJudged)
        self.assertEqual(low, 'automatic quality never went over 1080p here')

    def test_a_seek_back(self):
        rule = report.back_seek_row_rule
        self.assertEqual(self.says(rule, 'back-seek', seeks=[{'step': -25, 'nativeResumeMs': None}]), 'never resumed')
        # The way from the key frame is part of it: 2 s at most in the one film, 10 s in the other.
        for sc, within in (('back-seek-2s', 500), ('back-seek', 750)):
            self.assertIsNone(self.says(rule, sc, seeks=[{'step': -25, 'nativeResumeMs': within - 1}]))
            self.assertEqual(self.says(rule, sc, seeks=[{'step': -25, 'nativeResumeMs': within}]),
                             f'resumed after {within} ms, not within {within}')
        self.assertEqual(self.says(rule, 'back-seek', refetchedMb=24.1), 'fetched 24.1 MB again')
        # An engine that keeps nothing behind may ask again, if it is quick; without the log nobody knows.
        self.assertIsNone(self.says(rule, 'back-seek', refetchedMb=24.1, backBuffer=False))
        unread = on_the_port('back-seek')
        del unread['refetchedMb']
        cell = {sc: f for _, sc, f in report.ROWS}['back-seek']
        self.assertEqual(cell([unread]), "not judged: 180 ms, but the server's log wasn't read: nobody knows what was "
                                         'fetched again')
        self.assertEqual(cell([dict(unread, backBuffer=False)]),
                         'PASS (180 ms; the server log not read, keeps nothing behind)')
        self.assertEqual(self.says(rule, 'back-seek', visibleStalls=2), 'stalled 2 times')
        self.assertEqual(self.says(rule, 'back-seek', pictureMovingAtEnd=False, pictureFrozenMs=5000),
                         'the picture stood still for 5.0 s')

    def test_a_source_that_comes_too_slowly(self):
        for over, text in (
                ({'changedAtMs': None, 'waitsBefore': 9}, 'stayed with the slow source (9 waits)'),
                ({'changedAtMs': None, 'waitsBefore': 1}, 'stayed with the slow source (1 wait)'),
                ({'waitsBefore': 2}, 'left the source after 2 waits'),
                ({'waitsBefore': 2, 'waitedBeforeMs': 30500}, None),
                ({'backMs': None}, 'the other source never showed a picture'),
                ({'backMs': 10100}, '10.1 s without a picture, not within 10.0'),
                ({'movedMs': -9000}, 'went on -9.0 s away from where it was'),
                ({'waitsAfter': 1}, 'stalled 1 time in the other source too'),
                ({'playedOnMs': 20000}, 'played 20.0 s of the minute after it'),
                ({'playingAtEnd': False}, 'played 59.2 s of the minute after it'),
                ({'said': []}, 'changed the source without a word'),
                ({'said': ['Now in 720p. The connection is too slow for 1080p.']}, None)):
            self.assertEqual(self.says(report.slow_source_rule, 'slow-2src', **over), text)

    def test_the_next_episode(self):
        rule = report.next_rule
        self.assertEqual(self.says(rule, 'next-ready', nextMs=None), 'the next episode never showed a picture')
        self.assertEqual(self.says(rule, 'next-ready', nextMs=5000), '5.0 s, not within 5.0')
        # A quick one that had to ask proves nothing: the row's site isn't quick.
        self.assertEqual(self.says(rule, 'next-ready', askedAhead=False), 'its links were asked for only then (1.4 s)')
        # An engine that gets nothing ready, a TV's or on mobile data, has kept the rule with that.
        cell = {sc: f for _, sc, f in report.ROWS}['next-ready']
        self.assertEqual(cell([on_the_port('next-ready', mayPreload=False, preloaded=False)]),
                         'PASS (1.4 s; the engine gets nothing ready here)')
        # One that can has to have some of it, and to play that.
        there = {'mayPreload': True, 'preloaded': True, 'readyMb': 6.29, 'againMb': 0.12}
        for text, over in {
            'PASS (1.4 s; 6.29 MB of it there, 0.12 MB of them fetched again)': {},
            '**FAIL**: the engine could have had its start, and had nothing (1.4 s)': {'preloaded': False},
            '**FAIL**: only 0.0 MB of it there by then': {'readyMb': 0.0, 'againMb': 0.0},
            '**FAIL**: fetched 6.29 of the 6.29 MB again that were there': {'againMb': 6.29},
            "not judged: 1.4 s, but the server's log wasn't read: nobody knows what was there": {'readyMb': None},
        }.items():
            self.assertEqual(cell([on_the_port('next-ready', **{**there, **over})]), text)

    def test_what_a_film_may_hold(self):
        rule = report.budget_rule
        self.assertIsNone(self.says(rule, 'budget-20m', heldMaxMb=80))
        self.assertEqual(self.says(rule, 'budget-20m', heldMaxMb=81), 'held 81 MB of a budget of 64')
        self.assertEqual(self.says(rule, 'budget-20m', heldMaxMb=None), 'never said how much it holds')
        self.assertIsNone(self.says(rule, 'budget-20m', heldMaxMb=32))
        self.assertEqual(self.says(rule, 'budget-20m', heldMaxMb=31), 'held 31 MB at most of a budget of 64')
        self.assertEqual(self.says(rule, 'budget-20m', visibleStalls=1), 'stalled 1 time')
        self.assertIsInstance(self.says(rule, 'budget-20m', heldReadings=3), report.NotJudged)
        self.assertEqual(self.says(rule, 'budget-20m', budgetMb=None), 'the log names no budget')

    def test_a_live_link_that_gets_too_slow(self):
        rule, sc = report.throttle_rule, 'live-hls-throttle'
        self.assertEqual(self.says(rule, sc, heightAfter=1080), 'still 1080p a minute after')
        # The sound plays on over a decoder that shows nothing of the new size.
        self.assertEqual(self.says(rule, sc, heightAfter=1080, pictureFrozenMs=41000, pictureMovingAtEnd=False),
                         'the picture stood still for 41.0 s')
        self.assertEqual(self.says(rule, sc, longestWaitMs=3100), 'waited 3.1 s for data, over 3.0 s')
        self.assertEqual(self.says(rule, sc, playingAtEnd=False), 'no longer played at its end')
        self.assertEqual(self.says(rule, sc, heightBefore=480),
                         'played 480p before the link got slow: nothing to step down to')
        self.assertEqual(self.says(rule, sc, heightBefore=None), 'no height before the link got slow')
        self.assertIsInstance(self.says(rule, sc, heightAfter=None), report.NotJudged)
        # Nor does a missing height hide a wait or a picture that stands.
        self.assertEqual(self.says(rule, sc, heightAfter=None, longestWaitMs=3100), 'waited 3.1 s for data, over 3.0 s')

    def test_clearkey(self):
        rule, sc = report.clearkey_rule, 'clearkey-1'
        self.assertEqual(self.says(rule, sc, neverPlayed='no moving picture in 60 s'),
                         "didn't play (no moving picture in 60 s)")
        self.assertEqual(self.says(rule, sc, pictureMovingAtEnd=False, pictureFrozenMs=9000),
                         'the picture stood still for 9.0 s')
        self.assertEqual(self.says(rule, sc, soundOn=False), 'no sound track on')
        # That the second key opens the sound is for the engines' own suites.
        self.assertEqual(report.clearkey(dict(on_the_port(sc), scenario='clearkey-2')),
                         'PASS (c2.android.avc.decoder, c2.android.aac.decoder; the sound has a key of its own, and '
                         'nobody listened)')

    def test_an_index_at_the_end(self):
        rule, sc = report.cues_rule, 'mkv-cues-end'
        self.assertEqual(self.says(rule, sc, seeks=[{'step': 91, 'nativeResumeMs': None}]), 'the seek never landed')
        self.assertEqual(self.says(rule, sc, playingAtEnd=False), 'no longer played at its end')
        self.assertEqual(self.says(rule, sc, lengthMs=0), 'the film had no length')
        self.assertEqual(self.says(rule, sc, pictureMovingAtEnd=False, pictureFrozenMs=5000),
                         'the picture stood still for 5.0 s')

    def test_many_moving_signs(self):
        rule, sc = report.signs_rule, 'ass-heavy'
        self.assertIsNone(self.says(rule, sc, fpsWithSigns=21.6))
        self.assertEqual(self.says(rule, sc, fpsWithSigns=21.5),
                         '21.5 pictures a second with the signs, 24.0 without')
        self.assertEqual(self.says(rule, sc, fpsWithout=None), 'no pictures counted')
        self.assertEqual(self.says(rule, sc, signsOn=False), "the signs weren't on")
        self.assertEqual(self.says(rule, sc, signsGone=False), "the signs didn't go when they were switched off")
        # Six pictures a second with them and without: that says something of the device alone.
        self.assertIsInstance(self.says(rule, sc, fpsWithSigns=6.0, fpsWithout=6.1), report.NotJudged)
        self.assertEqual(self.says(rule, sc, visibleStalls=2), 'stalled 2 times')
        self.assertEqual(self.says(rule, sc, growthMb=51), '51 MB more after three minutes, over 50')
        self.assertIsInstance(self.says(rule, sc, growthMb=None), report.NotJudged)

    def test_picture_subtitles(self):
        rule = report.pgs_rule
        self.assertEqual(self.says(rule, 'pgs', listed=[]), 'no subtitle track listed')
        self.assertEqual(self.says(rule, 'pgs', chosen=False), "the track didn't come on")
        self.assertEqual(self.says(rule, 'pgs', stayedOn=False), 'the track went off while the film played')
        self.assertEqual(self.says(rule, 'pgs', playedToTheEnd=False), "didn't play to its end")

    def test_ten_opens_of_a_new_engine_go_by_a_limit(self):
        def opens(*after, engine='mpv'):
            return {'scenario': 'open-close-10', 'rssAfter2Mb': after[1], 'rssAfter10Mb': after[-1],
                    'growthMb': after[-1] - after[1], 'rssAfterMb': list(after), 'engine': engine}
        # Something over 5 MB is kept by each open.
        self.assertEqual(report.open_close([opens(395, *(400 + 6 * i for i in range(9)))]),
                         '**FAIL**, over 30 MB: 400 → 448 MB (+48), six opens keep +36 MB')
        self.assertEqual(report.open_close([opens(395, *(400 + 5 * i for i in range(9)))]),
                         '400 → 440 MB (+40), six opens keep +30 MB')
        # A round on Windows that kept nothing, with its last reading the highest.
        swings = (898, 972, 974, 895, 965, 978, 980, 885, 955, 1038)
        self.assertEqual(report.open_close([opens(*swings)]), '972 → 1038 MB (+66), six opens keep -10 MB')
        # And one whose last reading happens to be low doesn't hide what is kept.
        self.assertIn('**FAIL**', report.open_close([opens(400, 520, 400, 410, 420, 430, 440, 450, 460, 455)]))
        for never in ({}, {'rssAfterMb': [400] * 9}, {'rssAfterMb': [400] * 9 + [None]}):
            self.assertEqual(report.open_close([dict({'scenario': 'open-close-10', 'engine': 'mpv'}, **never)]),
                             'not judged: the memory was never read')
        # libVLC's own figure is its baseline.
        self.assertEqual(report.open_close([opens(*swings, engine='vlc')]), '972 → 1038 MB (+66)')


def away(**over):
    """A trigger-home row that keeps every rule: paused 2.7 s after Home, moving again 4.4 s after the return, at the
    same spot, nothing recovered (research B, 2.3)."""
    r = {'scenario': 'trigger-home', 'trigger': 'home', 'pausedAfterMs': 2700, 'movingAgainMs': 4400,
         'spotOffMs': 0, 'picturesAway': 0, 'eventsAfterCut': ['lifecycle', 'lifecycle'], 'startupViews': 0,
         'pid': {'before': 10970, 'after': 10970}}
    r.update(over)
    return r


class TriggerRule(unittest.TestCase):
    def test_leaving_and_coming_back_keeps_every_rule(self):
        self.assertIsNone(report.trigger_rule(away()))
        self.assertEqual(report.trigger(away()), 'PASS (paused 2.7 s, moving again 4.4 s)')

    def test_each_rule_of_leaving_and_coming_back(self):
        for over, why in (
                ({'pausedAfterMs': None}, 'never paused after leaving'),
                ({'pausedAfterMs': 5100}, 'paused 5.1 s after leaving, past 5.0 s'),
                ({'picturesAway': 12}, '12 pictures decoded while away'),
                ({'movingAgainMs': None}, 'not moving again after the return'),
                ({'movingAgainMs': 8100}, 'moving again 8.1 s after the return, past 8.0 s'),
                ({'spotOffMs': 7000}, 'came back 7.0 s from where it left'),
                ({'eventsAfterCut': ['lifecycle', 'error', 'check', 'reopen']}, 'a error after the trigger'),
                ({'eventsAfterCut': ['wait']}, 'a wait after the trigger'),
                ({'startupViews': 4}, 'the start-up view was up for 1.0 s')):
            with self.subTest(why):
                self.assertEqual(report.trigger_rule(away(**over)), why)
                self.assertEqual(report.trigger(away(**over)), f'**FAIL**: {why}')

    def test_the_other_away_triggers_share_the_rule(self):
        for name in ('trigger-recents', 'trigger-screen', 'trigger-standby', 'trigger-tv-home',
                     'trigger-ios-background'):
            self.assertIsNone(report.trigger_rule(away(scenario=name)))
            self.assertEqual(report.trigger_rule(away(scenario=name, pausedAfterMs=None)), 'never paused after leaving')

    def test_no_engine_and_no_target_may_reopen_after_a_return(self):
        # An engine makes its player anew by itself, and the app has no part in it.
        for platform, engine in (('android', 'media3'), ('ios', 'aether'), ('windows', 'mpv')):
            r = away(platform=platform, engine=engine)
            self.assertEqual(report.trigger(r), 'PASS (paused 2.7 s, moving again 4.4 s)')
            self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['open', 'reopen'])), 'a reopen after the trigger')

    def test_a_viewers_pause_outlasts_home(self):
        # A player that never plays again after the return has no spotOffMs (awayMeasures needs it to move): where it
        # ended against where it was at the return is endOffMs.
        r = away(scenario='trigger-home-paused', finalState='paused', pausedAfterMs=None, movingAgainMs=None,
                 spotOffMs=None, endOffMs=40)
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger_rule(dict(r, finalState='playing')), 'not paused at the end (playing)')
        self.assertEqual(report.trigger_rule(dict(r, endOffMs=2000)), 'the position moved 2.0 s while paused')
        self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['reopen'])), 'a reopen after the trigger')

    def test_a_call_pauses_and_plays_on_without_a_reopen(self):
        # No engine says that the phone rang. The film shows it: paused at the ring, still while it rings, and playing
        # again where it was once the call is over.
        r = away(scenario='trigger-call', eventsAfterCut=[])
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger(r), 'PASS (paused 2.7 s, moving again 4.4 s)')
        for over, why in (
                ({'pausedAfterMs': None}, 'never paused while the phone rang'),
                ({'pausedAfterMs': 5100}, 'paused 5.1 s after leaving, past 5.0 s'),
                ({'picturesAway': 480}, '480 pictures decoded while away'),
                # Research B, finding 1: the call's end read as a pause nobody asked for.
                ({'movingAgainMs': None}, 'not moving again after the return'),
                ({'eventsAfterCut': ['error', 'check', 'reopen']}, 'a error after the trigger'),
                ({'spotOffMs': 7000}, 'came back 7.0 s from where it left')):
            with self.subTest(why):
                self.assertEqual(report.trigger_rule(dict(r, **over)), why)
        # A run saved from an engine that did say it is judged the same way.
        said = dict(r, eventsAfterCut=['interruption', 'interruption'], interruptions=['focusLostTransient', 'none'])
        self.assertIsNone(report.trigger_rule(said))
        self.assertEqual(report.trigger_rule(dict(said, pausedAfterMs=None)), 'never paused while the phone rang')

    def test_pip_keeps_playing_and_reopens_nothing(self):
        r = away(scenario='trigger-pip', pausedAfterMs=None, movingAgainMs=None, picturesAway=520,
                 eventsAfterCut=['lifecycle'], pinned=[True, True, False])
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger_rule(dict(r, picturesAway=0)), 'the picture stood still in PiP')
        self.assertEqual(report.trigger_rule(dict(r, pinned=[False, False, False])), 'never in PiP')
        self.assertEqual(report.trigger_rule(dict(r, pinned=[True, True, True])), 'still in PiP after the return')
        self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['reopen'])), 'a reopen after the trigger')
        # Left with Home, the film goes there by itself.
        home = dict(r, scenario='trigger-pip-home')
        self.assertIsNone(report.trigger_rule(home))
        self.assertEqual(report.trigger_rule(dict(home, pinned=[False, False, False])), 'never in PiP')

    def test_a_frozen_app_survives_and_then_comes_back_as_home(self):
        r = away(scenario='trigger-frozen', afterReturnMs=101000)
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger_rule(dict(r, pid={'before': 10970, 'after': 11520})),
                         "the process didn't survive (10970 became 11520)")
        # Research B, finding 12, and a silent stream (Task 14's audioStarved), in the 100 s after the return.
        for sign in ('videoStarved', 'audioStarved'):
            starved = dict(r, eventsAfterCut=['error', 'check', 'reopen'], signs=[sign])
            self.assertEqual(report.trigger_rule(starved), f'{sign} after the return')
        self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['error', 'check', 'reopen'])),
                         'a error after the trigger')
        # The starved watch needs the 100 s after the return.
        self.assertEqual(report.trigger_rule(dict(r, afterReturnMs=60000)),
                         'watched 60.0 s after the return, short of 100.0 s')

    def test_the_outage_like_triggers_keep_the_outage_rules(self):
        airplane = row(scenario='trigger-airplane', outageMs=90000, pictureFrozenMs=57000,
                       statusSeen=['waitingForNetwork'], reopenAfterServerMs=None,
                       waits=[{'afterCutMs': 38900, 'label': 'waitingForNetwork', 'ms': 51000}])
        self.assertIsNone(report.trigger_rule(airplane))
        self.assertEqual(report.trigger_rule(dict(airplane, waits=[])), 'no wait labelled waitingForNetwork')
        self.assertEqual(report.trigger(airplane), 'PASS (still 57.0 s)')
        blackhole = row(scenario='trigger-vm-blackhole')
        self.assertIsNone(report.trigger_rule(blackhole))
        self.assertEqual(report.trigger_rule(dict(blackhole, reopenAfterServerMs=3000)),
                         'reopened 3.0 s after the server answered, past 2.5 s')
        # PiP draws the video alone: no status line is asked for there.
        pip = row(scenario='trigger-pip-drop', statusSeen=[])
        self.assertIsNone(report.trigger_rule(pip))
        self.assertEqual(report.trigger_rule(dict(pip, waits=[])), 'no wait labelled reconnecting')

    def test_a_vm_paused_through_the_whole_drop_may_play_on(self):
        # P1 Part 5's Windows round: the server was back by the resume, the HLS reader asked again and the picture
        # moved 0.9 s after the return, with no reopen and no wait - better than the reconnect the rule asked for.
        on = row(scenario='trigger-vm-pause-drop', outageMs=30000, pictureFrozenMs=1005, reopens=[], waits=[],
                 checks=[], signs=[], statusSeen=[], heldPictureSeen=False, reopenAfterServerMs=None, spotOffMs=None)
        self.assertIsNone(report.trigger_rule(on))
        # One that reopens is judged as the outage rows are.
        reopened = row(scenario='trigger-vm-pause-drop', outageMs=30000)
        self.assertIsNone(report.trigger_rule(reopened))
        self.assertEqual(report.trigger_rule(dict(reopened, statusSeen=[])),
                         "a wait with no 'Reconnecting…' or 'Waiting for network…' over the picture")
        self.assertEqual(report.trigger_rule(dict(reopened, reopenAfterServerMs=3000)),
                         'reopened 3.0 s after the server answered, past 2.5 s')

    def test_a_handover_shows_no_stall(self):
        r = away(scenario='trigger-handover', pausedAfterMs=None, movingAgainMs=None, visibleStalls=0, eventsAfterCut=['network'])
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger_rule(dict(r, visibleStalls=1)), '1 stalls of 250 ms or more')
        self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['network', 'reopen'])), 'a reopen after the trigger')

    def test_a_suspend_plays_on_with_one_reopen_at_most(self):
        r = away(scenario='trigger-vm-pause', pausedAfterMs=None, eventsAfterCut=['error', 'check', 'reopen'],
                 spotOffMs=-3000)
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger_rule(dict(r, movingAgainMs=None)), 'not playing again after the return')
        self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['reopen', 'reopen'])), '2 reopens after the return')
        self.assertEqual(report.trigger_rule(dict(r, eventsAfterCut=['reopen', 'failover'])), 'a failover after the trigger')
        self.assertEqual(report.trigger_rule(dict(r, spotOffMs=-6500)), 'came back -6.5 s from where it left')
        self.assertIsNone(report.trigger_rule(dict(r, scenario='trigger-doze-standin')))

    def test_minimized_the_desktop_plays_on(self):
        r = away(scenario='trigger-minimize', pausedAfterMs=None, picturesAway=1400, eventsAfterCut=['lifecycle'])
        self.assertIsNone(report.trigger_rule(r))
        self.assertEqual(report.trigger_rule(dict(r, picturesAway=0)), 'the picture stood still while minimized')

    def test_every_trigger_has_a_rule(self):
        import triggers
        self.assertEqual(sorted(report.TRIGGER_RULES), sorted(f'trigger-{name}' for name in triggers.TRIGGERS))


class Tables(unittest.TestCase):
    def setUp(self):
        self.logs = Logs(self)

    def test_the_triggers_and_the_smoke_get_tables_of_their_own(self):
        log = self.logs.write('run.log', away(), {'scenario': 'trigger-call', 'skipped': 'the phone emulator only'},
                              {'scenario': 'trigger-frozen', 'failed': 'the device never brought the app back'},
                              {'scenario': 'smoke-mux', 'kind': 'hls', 'host': 'test-streams.mux.dev', 'ttffMs': 1500,
                               'startMs': 1400, 'seeks': [{'resumeMs': 600}, {'resumeMs': 2200}], 'audioTracks': 1,
                               'switch': {'tracks': 1}, 'visibleStalls': 0, 'events': [],
                               'heights': {'seen': [720, 1080], 'end': 1080}, 'maxRssMb': 230, 'verdict': 'played'},
                              {'scenario': 'smoke-apple', 'kind': 'hls', 'host': 'devstreaming-cdn.apple.com',
                               'startMs': 2600, 'switch': {'tracks': 3, 'switchedMs': 40, 'settledMs': 1270,
                                                           'rebufferMs': 0},
                               'visibleStalls': 1, 'events': [{'kind': 'reopen', 'atMs': 5000, 'reason': 'retry'}],
                               'heights': {'seen': [540, 1080], 'end': 1080}, 'verdict': 'played'},
                              {'scenario': 'smoke-ard', 'kind': 'cloudstream', 'host': 'ard.example',
                               'verdict': 'failed: no links'})
        with contextlib.redirect_stdout(io.StringIO()) as out:
            report.main([f'android={log}'])
        text = out.getvalue()
        self.assertIn('| trigger-home | PASS (paused 2.7 s, moving again 4.4 s) |', text)
        self.assertIn('| trigger-call | skipped: the phone emulator only |', text)
        self.assertIn('| smoke-mux (test-streams.mux.dev) | start 1.4 s; seeks 0.6–2.2 s; 1 audio track; 0 stalls, '
                      '0 reopens; 1080p; 230 MB |', text)
        self.assertIn('| smoke-apple (devstreaming-cdn.apple.com) | start 2.6 s; audio 1.3 s, no rebuffer; 1 stalls, '
                      '1 reopens; 1080p |', text)
        self.assertIn('| smoke-ard (ard.example) | failed: no links |', text)
        # A row whose device never brought the app back says what the device said.
        self.assertIn('| trigger-frozen | FAILED: the device never brought the app back |', text)

    def test_the_hosts_get_a_table_of_their_own(self):
        plain = {'scenario': 'host-plain', 'ttffMs': 3500, 'jumpMs': [1500, 1600, 1700, 3600, 4000], 'waits': 0,
                 'waitedMs': 0, 'lost': False, 'reopens': []}
        phone = self.logs.write('phone.log', plain,
                                {'scenario': 'host-403for45', 'ttffMs': 1600, 'jumpMs': [1000, 1000, 1000, None, None],
                                 'waits': 1, 'waitedMs': 12340, 'lost': True, 'reopens': ['retry', 'retry']},
                                {'scenario': 'host-noopenrange', 'ttffMs': None, 'lost': True, 'why': 'no moving picture'},
                                {'scenario': 'host-page', 'ttffMs': None, 'lost': True, 'why': 'noSourceLeft', 'saidMs': 4210},
                                {'scenario': 'host-hls-late', 'ttffMs': 2000, 'waits': 1, 'waitedMs': 21000, 'leaptMs': 36000,
                                 'lost': False, 'reopens': []})
        mac = self.logs.write('mac.log', plain, {'scenario': 'hostdown-2src', 'ttffMs': 900})
        with contextlib.redirect_stdout(io.StringIO()) as out:
            report.main([f'android={phone}', f'macos={mac}'])
        text = out.getvalue()
        self.assertIn('### Hosts (recorded, not compared)', text)
        same = 'start 3.5 s; 0 stalls; jumps 1.5 1.6 1.7 3.6 4.0'
        self.assertIn(f'| host-plain | {same} | {same} |', text)
        self.assertIn('| host-403for45 | start 1.6 s; 1 stalls 12.3 s; jumps 1.0 1.0 1.0 - -; 2 reopens; **lost** |', text)
        self.assertIn('| host-noopenrange | **no picture**: no moving picture |', text)
        self.assertIn('| host-page | **no picture**: noSourceLeft, said after 4.2 s |', text)
        self.assertIn('| host-hls-late | start 2.0 s; 1 stalls 21.0 s; 36.0 s left out |', text)
        self.assertNotIn('| hostdown-2src | start', text)

    def test_the_specs_targets_apart_from_the_comparison(self):
        log = self.logs.write(
            'run.log', {'scenario': 'switch-audio-mkv', 'switches': [{'switchedMs': 900, 'rebufferMs': 0}]},
            # An HLS rendition switch counts until the new track settled (Task 21).
            {'scenario': 'switch-audio-hls', 'switches': [{'switchedMs': 300, 'settledMs': 1600, 'rebufferMs': 300}]},
            {'scenario': 'leave-during-stall-hls', 'leaveMs': 60, 'leaveBlockMs': 140},
            {'scenario': 'seeks-hls-8M', 'seeks': [{'resumeMs': 3000, 'landedOffMs': -4400, 'nativeResumeMs': 2100,
                                                    'nativeLandedOffMs': -3100},
                                                   {'resumeMs': None, 'nativeResumeMs': None}]},
            {'scenario': 'collapse-hls', 'visibleStalls': 2, 'visibleStalledMs': 4100, 'flashes': 0},
            # The pause's resume from the native reports where measured, as a seek's.
            {'scenario': 'pause-180', 'resumeMs': 900, 'nativeResumeMs': 260, 'endedOrError': False},
            start(engineMs=1200))
        for target, line in (
                ('macos', '| HLS seeks at 8 Mbit/s: never lost, landing within a segment | **missed**: 1 lost, '
                          'landed up to 3.1 s off |'),
                ('macos', '| A 30 → 3 → 30 Mbit/s collapse: ≤ 1 stall | **missed**: 2 stalls |'),
                ('macos', '| A 3-minute pause, then play: ≤ 0.3 s, no false end | met: 0.3 s |'),
                ('macos', '| A 3-minute pause, then play: moving again (s) | 0.3 (1 run); no false end |'),
                ('macos', "| A file at 8 Mbit/s: libVLC's part ≤ 1.6 s | met: 1.2 s |"),
                ('android', "| A file at 8 Mbit/s: libVLC's part ≤ 1.6 s | 1.2 s (debug: its own baseline) |"),
                ('macos', '| Audio switch, MKV: ≤ 1.4 s, no rebuffer | met: 0.9 s, rebuffer 0.0 s |'),
                ('macos', '| Audio switch, HLS: ≤ 1.4 s, no rebuffer | **missed**: 1.6 s, rebuffer 0.3 s |'),
                ('macos', '| Leaving a stall: the longest UI pause < 100 ms | **missed**: 140 ms |'),
                ('android', '| Leaving a stall: the longest UI pause < 100 ms | — |')):
            with self.subTest(target=target, line=line):
                with contextlib.redirect_stdout(io.StringIO()) as out:
                    report.main([f'{target}={log}'])
                self.assertIn(line, out.getvalue())

    def test_a_track_pick_may_stand_for_a_second_with_mpv_and_nowhere_else(self):
        def rows(first, second):
            return self.logs.write(f'run-{first}-{second}.log', *(
                {'scenario': sc, 'switches': [{'switchedMs': 100, 'settledMs': 100, 'rebufferMs': ms}
                                              for ms in (first, second)]}
                for sc in ('switch-audio-mkv', 'switch-audio-hls', 'switch-subs-mkv')))
        # The longer of a row's two picks counts, and one second is still right.
        for target, first, second, limit, said in (
                ('windows', 200, 1000, 'the film stands ≤ 1 s', 'met: 0.1 s, rebuffer 1.0 s'),
                ('linux', 1100, 0, 'the film stands ≤ 1 s', '**missed**: 0.1 s, rebuffer 1.1 s'),
                ('macos', 200, 0, 'no rebuffer', '**missed**: 0.1 s, rebuffer 0.2 s'),
                ('android', 0, 0, 'no rebuffer', 'met: 0.1 s, rebuffer 0.0 s')):
            with self.subTest(target=target), contextlib.redirect_stdout(io.StringIO()) as out:
                report.main([f'{target}={rows(first, second)}'])
            for row in ('Audio switch, MKV', 'Audio switch, HLS', 'Subtitle switch, MKV'):
                lines = [x for x in out.getvalue().splitlines() if x.startswith(f'| {row}: ≤ 1.4 s')]
                self.assertEqual(sorted(lines), sorted([
                    f'| {row}: ≤ 1.4 s, {limit} | {said} |',
                    f"| {row}: ≤ 1.4 s, {'no rebuffer' if 'stands' in limit else 'the film stands ≤ 1 s'} | — |"]))

    def test_the_app_part_comes_from_the_servers_log(self):
        log = self.logs.write('run.log', 'QOE-RUN ' + json.dumps({'tree': 'x', 'profile': True}),
                              start('warmup', 1200, tag='w', pushEpochMs=1000000, serverOffsetMs=10),
                              start(tag='a', pushEpochMs=2000000, serverOffsetMs=10))
        with open(self.logs.path('run-server.csv'), 'w') as f:
            # A check's first kilobyte and a HEAD don't count: the player's own first request does.
            f.write('R,1000095.0,1,GET,/prog.mp4?qoe=w,,200,0,0\n'
                    'R,2000020.0,2,HEAD,/prog.mp4?qoe=a,,200,0,0\n'
                    'R,2000025.0,3,GET,/prog.mp4?qoe=a,bytes=0-1023,206,0,1023\n'
                    'R,2000040.0,4,GET,/prog.mp4?qoe=a,,200,0,0\n')
        self.assertEqual(report.app_part(report.column('macos', log)), ([30.0], [85.0]))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            report.main([f'macos={log}'])
        self.assertIn('met: warm 30 ms, cold 85 ms', out.getvalue())


if __name__ == '__main__':
    unittest.main()


class RefetchedMb(unittest.TestCase):
    """P2 Part 2, Task 8: the bytes a row asked the server for again, from NAME-server.csv."""

    def setUp(self):
        self.logs = Logs(self)

    def csv(self, text):
        path = self.logs.path('t-server.csv')
        with open(path, 'w') as f:
            f.write(text)
        return path

    def test_the_worked_case(self):
        # p2p1-macos's seeks-mp4-8M: the back seek read 7,028,736 bytes of the open's read again, and one seek
        # 281,936 bytes of the one before it.
        traffic = report.row_traffic(os.path.join(HERE, 'testdata', 'refetch-seeks-mp4-8M-server.csv'))
        self.assertEqual(traffic['seeks-mp4-8M-1792656181699']['refetched'], 7310672)
        log = self.logs.write('run.log', {'scenario': 'seeks-mp4-8M', 'tag': 'seeks-mp4-8M-1792656181699'})
        with open(os.path.join(HERE, 'testdata', 'refetch-seeks-mp4-8M-server.csv')) as f, \
                open(self.logs.path('run-server.csv'), 'w') as out:
            out.write(f.read())
        self.assertEqual(report.column('macos', log).readings['seeks-mp4-8M'][0]['refetchedMb'], 7.31)

    def test_seek_pictures_are_no_film_fetched_again(self):
        # A phone's: the film is read on from 0, and after 20 s two pictures are read beside it, far ahead, where the
        # film comes later. Then the viewer goes back to 5 MB, which was there, and 1 MB more.
        text = ('R,1000.0,1,GET,/prog.mp4?qoe=t-1,,200,0,99999999\n'
                'R,21000.0,2,GET,/prog.mp4?qoe=t-1,bytes=40000000-,206,40000000,99999999\nX,21900.0,2,1500000,E\n'
                'R,22000.0,3,GET,/prog.mp4?qoe=t-1,bytes=60000000-,206,60000000,99999999\nX,24000.0,3,9000000,E\n'
                'X,42000.0,1,80000000,E\n'
                'R,41000.0,4,GET,/prog.mp4?qoe=t-1,bytes=79000000-,206,79000000,99999999\nD,44000.0,4,20000000,3\n')
        got = report.row_traffic(self.csv(text))['t-1']
        self.assertEqual((got['refetched'], got['refetchedByFilm']), (11500000, 1000000))
        for made, again in ((True, 1.0), (False, 11.5), (None, 11.5)):
            row = {'scenario': 'back-seek', 'tag': 't-1', 'hasSeekPictures': made}
            log = self.logs.write('run.log', {k: v for k, v in row.items() if v is not None})
            with open(self.logs.path('run-server.csv'), 'w') as out:
                out.write(text)
            self.assertEqual(report.column('android', log).readings['back-seek'][0]['refetchedMb'], again)

    def test_a_seek_of_the_film_counts_however_short_its_read_is(self):
        # Three quick ones: each read ends a second after the next has begun, and the last goes on.
        got = report.row_traffic(self.csv(
            'R,1000.0,1,GET,/prog.mp4?qoe=t-1,,200,0,99999999\n'
            'R,9000.0,2,GET,/prog.mp4?qoe=t-1,bytes=9000000-,206,9000000,99999999\nX,10000.0,1,10000000,E\n'
            'R,9500.0,3,GET,/prog.mp4?qoe=t-1,bytes=9200000-,206,9200000,99999999\nX,9600.0,2,500000,E\n'
            'D,30000.0,3,50000000,20\n'))['t-1']
        self.assertEqual(got['refetchedByFilm'], got['refetched'])
        self.assertEqual(got['refetched'], 500000 + 800000)

    def test_the_probe_is_left_out(self):
        # The app's own check reads the first kilobyte (bytes=0-1023) before libVLC and again in recovery.
        traffic = report.row_traffic(self.csv(
            'R,1000.0,1,GET,/prog.mp4?qoe=t-1,bytes=0-1023,206,0,1023\nD,1001.0,1,1024,0.001\n'
            'R,1002.0,2,GET,/prog.mp4?qoe=t-1,bytes=0-,206,0,9999999\nD,1500.0,2,5000000,0.5\n'
            'R,1600.0,3,GET,/prog.mp4?qoe=t-1,bytes=0-1023,206,0,1023\nD,1601.0,3,1024,0.001\n'))
        self.assertEqual(traffic['t-1']['refetched'], 0)

    def test_untagged_children_belong_to_the_row(self):
        # An HLS segment that doesn't inherit the playlist's query is the row's until the next row's first request.
        traffic = report.row_traffic(self.csv(
            'R,1000.0,1,GET,/hls/master.m3u8?qoe=hls-1,,200,0,99\nD,1001.0,1,100,0.001\n'
            'R,1002.0,2,GET,/hls/seg0.ts,,200,0,499999\nD,1100.0,2,500000,0.1\n'
            'R,1200.0,3,GET,/hls/seg0.ts,,200,0,499999\nX,1250.0,3,300000,BrokenPipeError\n'
            'R,1300.0,4,GET,/prog.mp4?qoe=next-1,bytes=0-,206,0,9999999\nD,1400.0,4,500000,0.1\n'
            'R,1500.0,5,GET,/hls/seg0.ts,,200,0,499999\nD,1600.0,5,500000,0.1\n'))
        self.assertEqual(traffic['hls-1']['refetched'], 300000)
        self.assertEqual(traffic['next-1']['refetched'], 0)

    def test_what_was_there_of_the_next_episode(self):
        # The film, the check of the next one's link, then two requests for it: one through before "Next", which was at
        # 5000, and one under way, which goes on. The last one asks for the beginning once more.
        log = self.logs.write('run.log', {'scenario': 'next-ready', 'tag': 'n-1', 'pressedEpochMs': 5000})
        with open(self.logs.path('run-server.csv'), 'w') as out:
            out.write('R,1000.0,1,GET,/r/n-1/prog.mp4?qoe=n-1,bytes=0-,206,0,9999999\nD,1900.0,1,9000000,0.9\n'
                      'R,2000.0,2,GET,/r/n-1/prog.mp4?qoe=n-1&part=2,bytes=0-1023,206,0,1023\nD,2001.0,2,1024,0.001\n'
                      'R,3000.0,3,GET,/r/n-1/prog.mp4?qoe=n-1&part=2,bytes=0-,206,0,9999999\nX,3500.0,3,2000000,E\n'
                      'R,4000.0,4,GET,/r/n-1/prog.mp4?qoe=n-1&part=2,bytes=2000000-,206,2000000,9999999\n'
                      'P,4250.0,4,2500000\nP,4500.0,4,3000000\nP,5250.0,4,4000000\nD,6000.0,4,7000000,2.0\n'
                      'R,5100.0,5,GET,/r/n-1/prog.mp4?qoe=n-1&part=2,bytes=0-,206,0,9999999\nD,5200.0,5,500000,0.1\n')
        [row] = report.column('macos', log).readings['next-ready']
        self.assertEqual((row['readyMb'], row['againMb']), (3.0, 0.5))


class Fill16(unittest.TestCase):
    """P2 Part 2, Task 8: how fast the main read filled in its first 16 s (research E, section 2)."""

    def test_the_cpu_runs(self):
        # The phone's 4K row, loader off (3.86 MB/s) and through the loader at nice 0 (2.57, under the file's 2.64).
        for name, rate in (('off-1', 3.86), ('on-1', 2.57)):
            traffic = report.row_traffic(os.path.join(HERE, 'testdata', f'fill16-cpu-{name}-server.csv'))
            [tag] = [t for t in traffic if t.startswith('memory-4k')]
            self.assertEqual(traffic[tag]['fill16'], rate, name)


class Fill16AllReads(unittest.TestCase):
    """P2 Part 2, Task 18 (Phase B's M5): with parallel ranges the file comes over several reads at once, and the fill
    rate counts every read of it from the main one's start, not the main one alone."""

    def setUp(self):
        self.logs = Logs(self)

    def test_every_read_of_the_file_from_the_main_ones_start_counts(self):
        path = self.logs.path('t-server.csv')
        with open(path, 'w') as f:
            # A cut opener before the main read (left out), the main read and two helpers' ranges, each about 1 MB/s.
            f.write('R,500.0,1,GET,/big4k.mp4?qoe=memory-4k-1,bytes=0-,206,0,99999999\nX,560.0,1,720896,BrokenPipeError\n'
                    'R,1000.0,2,GET,/big4k.mp4?qoe=memory-4k-1,bytes=0-,206,0,99999999\nP,5000.0,2,4000000\n'
                    'R,1500.0,3,GET,/big4k.mp4?qoe=memory-4k-1,bytes=4194304-8388607,206,4194304,99999999\n'
                    'P,5000.0,3,7694304\n'
                    'R,1500.0,4,GET,/big4k.mp4?qoe=memory-4k-1,bytes=8388608-12582911,206,8388608,99999999\n'
                    'P,5000.0,4,11888608\n')
        traffic = report.row_traffic(path)
        # 4.0 + 3.5 + 3.5 MB in the 4 s from the main read's start: 2.75 MB/s, where the main read alone is 1.0.
        self.assertEqual(traffic['memory-4k-1']['fill16'], 2.75)


class Judge(unittest.TestCase):
    def test_megabytes_and_rates(self):
        # Bytes read again: worse past max(1 MB, 10 %); the fill rate: worse when it falls past 10 %.
        base = {'median': 7.31, 'n': 3}
        self.assertEqual(report.judge('macos', 'seeks-mp4-8M', 'refetched', base, [8.5, 8.4, 8.6], None, None, {}),
                         ('REGRESSION', 'macos seeks-mp4-8M refetched: 7.31 -> 8.50 (limit +1.00; 3 vs 3 readings; '
                                        'take 5 before ruling)'))
        self.assertIsNone(report.judge('macos', 'seeks-mp4-8M', 'refetched', base, [8.2, 8.1, 8.3], None, None, {}))
        base = {'median': 3.86, 'n': 3}
        self.assertEqual(report.judge('android', 'memory-4k', 'fill16', base, [3.3, 3.2, 3.4], None, None, {}),
                         ('REGRESSION', 'android memory-4k fill16: 3.86 -> 3.30 (limit -0.39; 3 vs 3 readings; '
                                        'take 5 before ruling)'))
        self.assertIsNone(report.judge('android', 'memory-4k', 'fill16', base, [3.6, 3.5, 3.7], None, None, {}))
        self.assertIsNone(report.judge('android', 'memory-4k', 'fill16', base, [4.5, 4.4, 4.6], None, None, {}))


class ReadLog(unittest.TestCase):
    def setUp(self):
        self.logs = Logs(self)

    def test_did_not_complete_is_a_failure(self):
        # A run adb cut short prints every row it didn't reach this way (P2 Part 2 research E, section 5).
        log = self.logs.write('run.log', start(ttff=2000), '09:05 +15 ~27: drop20-mp4 - did not complete [E]')
        with open(self.logs.path('run-summary.txt'), 'w') as f:
            f.write('run.log exit 1; 1 QOE lines; ANR 0, FATAL 0, adb restarted 2×\n')
        self.assertEqual(report.load(log)['drop20-mp4'], {'scenario': 'drop20-mp4', 'failed': True, 'cut': True})
        self.assertIn('cut short: run.log (1 row did not complete; adb restarted 2×)',
                      report.header(report.column('android', log)))

    def test_a_row_in_pieces_is_one_row(self):
        # Android's log drops what a line has past its first thousand signs.
        def pieces(r, size=20):
            text = json.dumps(r)
            parts = [text[i:i + size] for i in range(0, len(text), size)]
            return [f'12-23 14:30:00.689 1 1 I flutter : QOE-PART {i}/{len(parts)}|{part}|'
                    for i, part in enumerate(parts, 1)]
        row1, row2 = {'scenario': 'busy503-ra', 'says': 'a | b |'}, {'scenario': 'pgs', 'ttffMs': 1200}
        cut = 'QOE ' + json.dumps(row1)[:30]
        log = self.logs.write('run.log', cut, *pieces(row1), 'a line between', *pieces(row2))
        self.assertEqual(report.load(log), {'busy503-ra': row1, 'pgs': row2})
        # One that lost a piece is no row, and spoils none.
        log = self.logs.write('run2.log', cut, *pieces(row1)[:-1], *pieces(row2))
        self.assertEqual(report.load(log), {'pgs': row2})
        lost = pieces(row1)
        del lost[1]
        self.assertEqual(report.load(self.logs.write('run3.log', *lost, *pieces(row2))), {'pgs': row2})


class Part2Targets(unittest.TestCase):
    """P2 Part 2's targets (Task 9): a pass and a miss for each target group."""

    def test_the_back_seeks_resume_within_1_s_on_desktops_and_ios_and_3_s_on_the_emulators(self):
        def row(minus60, dwell):
            return {'seeks': [{'step': 10, 'nativeResumeMs': 400}, {'step': -10, 'nativeResumeMs': 300},
                              {'step': 60, 'nativeResumeMs': 900}, {'step': -60, 'nativeResumeMs': minus60},
                              {'step': -15, 'dwell': True, 'nativeResumeMs': dwell}]}
        # Each step on its own: the slower of the two (the review's C1).
        self.assertEqual(report.back_seek_resume(row(800, 1000)), 1000)
        self.assertTrue(report.back_seek_rule([row(800, 1000)], 'macos', None)[0])
        self.assertFalse(report.back_seek_rule([row(1100, 1300)], 'windows', None)[0])
        self.assertTrue(report.back_seek_rule([row(2800, 2900)], 'android', None)[0])
        self.assertFalse(report.back_seek_rule([row(3100, 3300)], 'androidtv', None)[0])
        # The four original steps stay the seek resume the v2 baseline compares (R1).
        self.assertEqual(report.seek_resumes(row(800, 1000)), [400, 300, 900, 800])

    def test_hls_seeks_at_30_mbit_resume_within_1_s_on_desktops_and_ios_and_no_worse_on_the_emulators(self):
        def row(ms):
            return {'seeks': [{'step': step, 'nativeResumeMs': ms} for step in (10, -10, 60, -60)]}
        self.assertTrue(report.hls30_seek_rule([row(900)], 'ios', None)[0])
        self.assertFalse(report.hls30_seek_rule([row(1200)], 'linux', None)[0])
        # The emulators: v2's own +10 s and -60 s steps (the review's I1).
        base = {'fetchedSeekResume': {'median': 2000, 'n': 3}}
        self.assertTrue(report.hls30_seek_rule([row(2100)], 'android', base)[0])
        self.assertFalse(report.hls30_seek_rule([row(5000)], 'android', base)[0])
        self.assertIsNone(report.hls30_seek_rule([row(2100)], 'androidtv', None)[0], 'no baseline to hold it to')

    def test_no_more_than_1_mb_fetched_again_on_the_seek_and_storm_rows(self):
        self.assertTrue(report.refetched_rule([{'refetchedMb': 0.8}], 'macos', None)[0])
        self.assertFalse(report.refetched_rule([{'refetchedMb': 7.31}], 'macos', None)[0])

    def test_a_4k_film_from_a_host_that_limits_each_connection_stops_once_and_never_when_it_is_opened_again(self):
        def row(stalls=1, ms=8900, again=0, at_once=4):
            return {'visibleStallsAfterStart': stalls, 'stalledAfterStartMs': ms, 'maxConcurrent': 4,
                    'againStalls': again, 'againConcurrent': at_once}

        def verdict(*rows):
            return report.connrate_rule(list(rows), 'android', None)[0]

        self.assertTrue(verdict(row()))
        self.assertTrue(verdict(row(stalls=0, ms=0)))
        self.assertTrue(verdict(row(ms=12000)))
        self.assertFalse(verdict(row(ms=12001)), 'a wait that is too long')
        self.assertFalse(verdict(row(stalls=2)), 'a second wait')
        self.assertFalse(verdict(row(again=1)), 'a wait in the second open')
        self.assertFalse(verdict(row(at_once=1)), 'the second open began with one connection')
        self.assertFalse(verdict(row(), row(again=1)), 'one bad run of two')

    def test_a_4k_row_that_never_opened_the_film_again_misses_or_isnt_judged(self):
        self.assertFalse(report.connrate_rule([{'visibleStallsAfterStart': 7, 'stalledAfterStartMs': 46000}],
                                              'android', None)[0], 'too many waits already')
        verdict, text = report.connrate_rule([{'visibleStallsAfterStart': 1, 'stalledAfterStartMs': 8900,
                                               'maxConcurrent': 4}], 'android', None)
        self.assertIsNone(verdict)
        self.assertIn('not opened again', text)

    def test_the_tvs_ui_stays_under_100_ms_through_a_loader_burst(self):
        self.assertTrue(report.burst_ui_rule([{'uiPauseMs': 80}], 'androidtv', None)[0])
        self.assertFalse(report.burst_ui_rule([{'uiPauseMs': 120}], 'androidtv', None)[0])

    def test_the_4k_rows_growth_falls_300_mb_on_macos_and_150_on_ios_and_is_no_worse_elsewhere(self):
        base = {'growth': {'median': 500, 'n': 3}}
        self.assertTrue(report.memory_part2_rule([{'growthMb': 190}], 'macos', base)[0])
        self.assertFalse(report.memory_part2_rule([{'growthMb': 250}], 'macos', base)[0])
        self.assertTrue(report.memory_part2_rule([{'growthMb': 340}], 'ios', base)[0])
        self.assertFalse(report.memory_part2_rule([{'growthMb': 400}], 'ios', base)[0])
        self.assertTrue(report.memory_part2_rule([{'growthMb': 520}], 'android', base)[0])
        self.assertFalse(report.memory_part2_rule([{'growthMb': 600}], 'android', base)[0])
        self.assertIsNone(report.memory_part2_rule([{'growthMb': 100}], 'macos', None)[0], 'no baseline')

    def test_the_8m_storm_is_a_stall_row_with_a_table_line(self):
        self.assertIn('storm-mp4-8M', report.STALL_ROWS)
        self.assertIn('storm-mp4-8M', [sc for _, sc, _ in report.ROWS])

    def test_the_new_rows_have_table_lines_and_the_burst_is_a_ui_row(self):
        names = [sc for _, sc, _ in report.ROWS]
        self.assertIn('connrate-4k', names)
        self.assertIn('loader-burst-ui', names)
        self.assertEqual(report.UI_ROWS['loader-burst-ui'], 'uiPauseMs')
        rows = [{'visibleStallsAfterStart': 1, 'stalledAfterStartMs': 2400, 'maxConcurrent': 1}]
        cell = dict((sc, f) for _, sc, f in report.ROWS)['connrate-4k'](rows, 'android', 'connrate-4k')
        self.assertEqual(cell, '1 stall after the start (2.4 s); 1 read at once')
        rows[0].update({'againStalls': 0, 'againConcurrent': 4})
        cell = dict((sc, f) for _, sc, f in report.ROWS)['connrate-4k'](rows, 'android', 'connrate-4k')
        self.assertEqual(cell, '1 stall after the start (2.4 s); 1 read at once; opened again: 0 stalls, '
                               '4 at once in its first second')

    def test_the_table_prints_each_targets_verdict(self):
        logs = Logs(self)
        log = logs.write('run.log', {'scenario': 'connrate-4k', 'visibleStallsAfterStart': 2,
                                     'stalledAfterStartMs': 9000, 'maxConcurrent': 1})
        _, out = quiet(report.p2_part2_targets, [report.column('android', log)], None)
        self.assertIn('### P2 targets (Part 2)', out)
        self.assertIn('**missed**: 2 visible stalls after the start (9.0 s); at most 1 read at once', out)


class MaxConcurrent(unittest.TestCase):
    def test_the_most_reads_with_progress_in_one_quarter_second(self):
        logs = Logs(self)
        path = logs.path('t-server.csv')
        with open(path, 'w') as f:
            f.write('R,1000.0,1,GET,/big4k.mp4?qoe=c-1,bytes=0-,206,0,9999\n'
                    'R,1001.0,2,GET,/big4k.mp4,bytes=5000-,206,5000,9999\n'
                    'R,1002.0,3,GET,/big4k.mp4,bytes=8000-,206,8000,9999\n'
                    'P,1100.0,1,100\nP,1150.0,2,5100\nP,1200.0,3,8100\nP,1400.0,1,200\nP,1450.0,2,5200\n'
                    'D,1500.0,1,300,0.5\nD,1500.0,2,300,0.5\nD,1500.0,3,200,0.5\n')
        self.assertEqual(report.row_traffic(path)['c-1']['maxConcurrent'], 3)
        self.assertNotIn('againConcurrent', report.row_traffic(path)['c-1'])

    def test_a_second_open_is_counted_in_its_first_second_alone(self):
        logs = Logs(self)
        path = logs.path('t-server.csv')

        def served(second):
            with open(path, 'w') as f:
                f.write('R,1000.0,1,GET,/r/c-1/big4k.mp4?qoe=c-1,bytes=0-,206,0,9999\n'
                        'P,1100.0,1,5000\nD,1500.0,1,5000,0.5\n' + second)
            return report.row_traffic(path)['c-1']

        ask = 'R,{t},{id},GET,/r/c-1/big4k.mp4?again=1&qoe=c-1,bytes={a}-,206,{a},9999\n'
        both = served(ask.format(t=9000.0, id=2, a=0) + ask.format(t=9020.0, id=3, a=4000) +
                      'P,9260.0,2,900\nP,9280.0,3,900\nD,9900.0,2,1000,0.9\nD,9900.0,3,1000,0.9\n')
        self.assertEqual(both['againConcurrent'], 2)
        self.assertEqual(both['refetched'], 0, 'the film is fetched anew')
        late = served(ask.format(t=9000.0, id=2, a=0) + ask.format(t=10100.0, id=3, a=4000) +
                      'P,9260.0,2,900\nP,10360.0,2,1900\nP,10370.0,3,900\nD,10900.0,2,2000,1.9\nD,10900.0,3,1000,0.8\n')
        self.assertEqual(late['againConcurrent'], 1, 'the other connection came after the first second')
        self.assertEqual(late['maxConcurrent'], 2)


class Part2ReviewFixes(unittest.TestCase):
    """Phase B's review (C1, I1, I3, and M1, M7, M12 re-graded): what the owner's Part 2 table would have said wrong."""

    @staticmethod
    def seeks(minus60, dwell=None, plus10=400, minus10=300, plus60=900):
        steps = [{'step': 10, 'nativeResumeMs': plus10}, {'step': -10, 'nativeResumeMs': minus10},
                 {'step': 60, 'nativeResumeMs': plus60}, {'step': -60, 'nativeResumeMs': minus60}]
        if dwell != 'absent':
            steps.append({'step': -15, 'dwell': True, 'nativeResumeMs': dwell})
        return {'seeks': steps}

    def test_an_instant_dwell_step_doesnt_hide_a_slow_minus_60_step(self):
        # macOS's before: the -60 s step took 1,430 ms, the dwell 4 ms (libVLC's own ring).
        verdict, text = report.back_seek_rule([self.seeks(1430, 4)], 'macos', None)
        self.assertFalse(verdict, text)
        self.assertIn('−60 s 1.4 s', text)
        self.assertIn('dwell 0.0 s', text)
        self.assertEqual(report.back_seek_resume(self.seeks(1430, 4)), 1430)

    def test_a_back_seek_that_never_resumed_misses(self):
        verdict, text = report.back_seek_rule([self.seeks(None, 4)], 'macos', None)
        self.assertFalse(verdict)
        self.assertIn('never resumed', text)
        self.assertIsNone(report.back_seek_resume(self.seeks(None, 4)))

    def test_hls_seeks_are_judged_on_the_steps_onto_fetched_segments(self):
        # +10 s and -60 s land on fetched segments (spec 11); +60 s and -10 s go to the network.
        fast = self.seeks(600, 'absent', plus10=400, minus10=5000, plus60=5000)
        self.assertEqual(report.fetched_seek_resume(fast), 600)
        self.assertTrue(report.hls30_seek_rule([fast], 'ios', None)[0])
        self.assertFalse(report.hls30_seek_rule([self.seeks(600, 'absent', plus10=1500)], 'ios', None)[0])
        self.assertFalse(report.hls30_seek_rule([self.seeks(None, 'absent')], 'linux', None)[0])

    def test_the_emulators_hls_seeks_are_held_to_v2s_same_steps(self):
        base = {'fetchedSeekResume': {'median': 3000, 'n': 3}, 'seekResume': {'median': 9000, 'n': 3}}
        self.assertTrue(report.hls30_seek_rule([self.seeks(3100, 'absent', plus10=2000)], 'android', base)[0])
        self.assertFalse(report.hls30_seek_rule([self.seeks(9000, 'absent', plus10=2000)], 'android', base)[0])
        self.assertIsNone(report.hls30_seek_rule([self.seeks(3100, 'absent')], 'androidtv',
                                                 {'seekResume': {'median': 9000, 'n': 3}})[0])

    def test_the_v2_baseline_holds_the_fetched_steps_for_hls_at_30_mbit(self):
        with open(os.path.join(os.path.dirname(os.path.abspath(report.__file__)), 'baselines.json')) as f:
            targets = json.load(f)['engines']['vlc']['targets']
        for target in ('android', 'androidtv', 'ios', 'macos', 'windows', 'linux'):
            cell = targets[target]['seeks-hls-30M'].get('fetchedSeekResume')
            self.assertTrue(cell and number_like(cell.get('median')), f'{target}: {cell}')

    def test_one_run_that_fetched_again_misses_the_refetch_target(self):
        verdict, text = report.refetched_rule([{'refetchedMb': 0.2}, {'refetchedMb': 20.0}, {'refetchedMb': 0.3}],
                                              'macos', None)
        self.assertFalse(verdict, text)
        self.assertIn('20.00 MB', text)

    def test_a_reopen_is_served_from_the_store(self):
        targets = {sc: check for _, sc, check in report.P2_PART2_TARGETS}
        for sc in ('resume-mp4-8M', 'switch-audio-hls'):
            self.assertIn(sc, targets)
            self.assertTrue(targets[sc]([{'refetchedMb': 0.4}], 'android', None)[0])
            self.assertFalse(targets[sc]([{'refetchedMb': 12.1}], 'android', None)[0])

    def test_libvlcs_ring_is_16_mib_for_a_file_the_loader_serves(self):
        # A memory row as the suite writes it: its own plan (no media) and the QoE log's buffer event.
        def row(ring, loader=True):
            return {'loader': loader, 'plan': {'ringMb': ring, 'capMb': 512},
                    'buffer': {'media': 'httpFile', 'ringMb': ring, 'capMb': 512}}
        rule = report.ring_rule
        self.assertTrue(rule([row(16)], 'android', None)[0])
        verdict, text = rule([row(152)], 'android', None)
        self.assertFalse(verdict)
        self.assertIn('152 MiB', text)
        self.assertIsNone(rule([row(152, loader=False)], 'android', None)[0],
                          'a file the loader didn\'t serve says nothing')

    def test_a_failed_row_reads_missed_and_an_unmeasured_one_reads_not_judged(self):
        logs = Logs(self)
        log = logs.write('run.log', {'scenario': 'seeks-mp4-8M', 'failed': True}, {'scenario': 'connrate-4k'})
        _, out = quiet(report.p2_part2_targets, [report.column('android', log)], None)
        line = next(x for x in out.splitlines() if x.startswith('| Back seeks, MP4 at 8 Mbit/s'))
        self.assertIn('**missed**: 1 of 1 run failed', line)
        line = next(x for x in out.splitlines() if x.startswith('| 4K from a host'))
        self.assertIn('not judged: not measured', line)

    def test_a_desktops_memory_growth_counts_the_loaders_helper(self):
        mib = 1 << 20
        at_open = {'sys': 50 * mib, 'heapReleased': 10 * mib}
        at_end = {'sys': 150 * mib, 'heapReleased': 10 * mib}
        r = {'growthMb': 100, 'loaderMemAtOpen': at_open, 'loaderMem': at_end}
        self.assertEqual(report.growth({**r, 'platform': 'macos'}), 200)
        self.assertEqual(report.growth({**r, 'platform': 'windows'}), 200)
        self.assertEqual(report.growth({**r, 'platform': 'android'}), 100, 'the loader runs in the app there')
        self.assertEqual(report.growth({'growthMb': 100, 'platform': 'macos'}), 100, 'an older row: the app alone')


def number_like(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


class LoaderMemoryAllowance(unittest.TestCase):
    """P2 Part 2, Task 13 (R12): through the loader, a memory row is allowed libVLC's effective ring (16 MiB) plus the
    store's RAM window, and the target's overhead."""

    @staticmethod
    def row(growth):
        return {'growthMb': growth, 'plan': {'ringMb': 16, 'capMb': 512},
                'buffer': {'media': 'httpFile', 'ringMb': 16, 'ramWindowMb': 32, 'readAheadMb': 945}}

    def test_the_memory_allowance_is_the_effective_ring_plus_the_ram_window(self):
        # macOS: 16 + 32 + 25 = 73 MB.
        ok, text = report.memory_ok('macos')([self.row(70)])
        self.assertTrue(ok, text)
        self.assertIn('16 MB ring + 32 MB RAM window', text)
        self.assertFalse(report.memory_ok('macos')([self.row(80)])[0])
        cell = report.memory([self.row(80)], 'macos', 'memory-4k')
        self.assertIn('ring 16 + window 32 + 25', cell)
        self.assertIn('**over the plan**', cell)

    def test_a_row_with_no_ram_window_is_allowed_its_ring_alone(self):
        r = {'growthMb': 500, 'plan': {'ringMb': 512}}
        self.assertTrue(report.memory_ok('macos')([r])[0])
        self.assertNotIn('window', report.memory([r], 'macos', 'memory-4k'))
