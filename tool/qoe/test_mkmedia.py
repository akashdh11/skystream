"""mkmedia.sh's ladder with the sound inside, made from a small HLS ladder of a few seconds.

From the repository: python3 -B -m unittest discover -s tool/qoe
"""
import json, os, re, shutil, subprocess, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
HEIGHTS = {1080: 1920, 720: 1280, 480: 854}


def ffmpeg(*args):
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', *args], check=True)


@unittest.skipUnless(shutil.which('ffmpeg') and shutil.which('ffprobe'), 'needs ffmpeg')
class SoundInside(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.media = tempfile.mkdtemp(prefix='mkmedia-')
        cls.addClassCleanup(shutil.rmtree, cls.media)
        hls = ['-f', 'hls', '-hls_time', '1', '-hls_playlist_type', 'vod']
        for height, width in HEIGHTS.items():
            folder = os.path.join(cls.media, 'hls', f'v{height}')
            os.makedirs(folder)
            ffmpeg('-f', 'lavfi', '-i', f'color=size={width}x{height}:rate=12:duration=2', '-c:v', 'libx264',
                   '-preset', 'ultrafast', '-g', '12', *hls, os.path.join(folder, 'index.m3u8'))
        folder = os.path.join(cls.media, 'hls', 'aud_eng')
        os.makedirs(folder)
        ffmpeg('-f', 'lavfi', '-i', 'sine=duration=2', '-c:a', 'aac', *hls, os.path.join(folder, 'index.m3u8'))
        subprocess.run(['bash', os.path.join(HERE, 'mkmedia.sh'), cls.media, 'inside'], check=True,
                       stdout=subprocess.DEVNULL)
        with open(os.path.join(cls.media, 'inside', 'master.m3u8')) as f:
            cls.master = f.read()

    def test_the_master_lists_three_heights_and_no_rendition(self):
        self.assertNotIn('#EXT-X-MEDIA', self.master)
        listed = re.findall(r'RESOLUTION=(\d+)x(\d+),CODECS="avc1\.\w+,mp4a\.40\.2"\n(\S+)', self.master)
        self.assertEqual(listed, [(str(w), str(h), f'{h}/index.m3u8') for h, w in HEIGHTS.items()])

    def test_each_height_has_its_picture_and_its_sound(self):
        for height in HEIGHTS:
            said = subprocess.run(
                ['ffprobe', '-v', 'error', '-show_entries', 'stream=codec_type,height', '-of', 'json',
                 os.path.join(self.media, 'inside', str(height), 'seg000.ts')], check=True, capture_output=True)
            streams = {s['codec_type']: s.get('height') for s in json.loads(said.stdout)['streams']}
            self.assertEqual(streams, {'video': height, 'audio': None})


if __name__ == '__main__':
    unittest.main()
