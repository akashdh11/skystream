"""scripts/go_artifacts_key.sh and scripts/fetch_go_artifacts.sh in a git repository of the test's own, with a stand-in
for gh that serves artifact listings and zips. Nothing reaches GitHub.

From the repository: python3 -B -m unittest discover -s scripts -p 'test_go_artifacts.py'
"""
import hashlib, io, json, os, re, shutil, subprocess, tarfile, tempfile, unittest, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
PKG = 'packages/flutter_torrent_server'
REPO_ID = 4242

# gh: `api repos/{owner}/{repo} --jq .id` gives this repository's id; an artifact listing comes from
# $STUB/<name>.json (none: an empty list); an artifact's zip from $STUB/<id>.zip. Every call is recorded.
GH = r'''#!/bin/bash
echo "gh $*" >> "$CALLS"
args="$*"
case "$args" in
  'auth status'*) exit 0 ;;
  *'--jq .id'*) echo "$STUB_REPO_ID" ;;
  *'actions/artifacts?name='*)
    name=${args#*name=}; name=${name%%&*}
    cat "$STUB/$name.json" 2> /dev/null || echo '{"total_count": 0, "artifacts": []}' ;;
  *'/zip') id=${args%/zip}; id=${id##*/}; cat "$STUB/$id.zip" ;;
  *) exit 1 ;;
esac
'''


def git(cwd, *args):
    env = {**os.environ, 'GIT_AUTHOR_NAME': 't', 'GIT_AUTHOR_EMAIL': 't@t', 'GIT_COMMITTER_NAME': 't',
           'GIT_COMMITTER_EMAIL': 't@t', 'GIT_CONFIG_GLOBAL': os.devnull, 'GIT_CONFIG_SYSTEM': os.devnull}
    return subprocess.run(['git', *args], cwd=cwd, env=env, capture_output=True, text=True, check=True).stdout


class Repo:
    """A repository holding the two scripts and the files the key reads, committed once, and a stand-in gh."""

    def __init__(self, test):
        self.dir = tempfile.TemporaryDirectory()
        test.addCleanup(self.dir.cleanup)
        self.root = os.path.join(self.dir.name, 'repo')
        os.makedirs(os.path.join(self.root, 'scripts'))
        for name in ('go_artifacts_key.sh', 'fetch_go_artifacts.sh'):
            shutil.copy(os.path.join(HERE, name), os.path.join(self.root, 'scripts'))
        for path, text in ((f'{PKG}/go_src/server.go', 'package server\n'), (f'{PKG}/build_libs.sh', '#!/bin/bash\n'),
                           (f'{PKG}/tool/normalize_xcf.py', '# normalise\n'), ('README.md', 'readme\n'),
                           (f'{PKG}/assets/torrserver/.gitkeep', '')):
            self.write(path, text)
        git(self.root, 'init', '-q', '-b', 'master')
        git(self.root, 'add', '-A')
        git(self.root, 'commit', '-q', '-m', 'one')
        self.bin = os.path.join(self.dir.name, 'bin')
        self.stub = os.path.join(self.dir.name, 'stub')
        os.makedirs(self.bin)
        os.makedirs(self.stub)
        with open(os.path.join(self.bin, 'gh'), 'w') as f:
            f.write(GH)
        os.chmod(os.path.join(self.bin, 'gh'), 0o755)
        self.calls = os.path.join(self.dir.name, 'calls')
        self.env = {**os.environ, 'PATH': self.bin + os.pathsep + os.environ['PATH'], 'CALLS': self.calls,
                    'STUB': self.stub, 'STUB_REPO_ID': str(REPO_ID)}

    def write(self, path, text):
        full = os.path.join(self.root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, 'w') as f:
            f.write(text)

    def commit(self, path, text):
        self.write(path, text)
        git(self.root, 'commit', '-q', '-am', f'change {path}')

    def key(self):
        done = subprocess.run(['bash', 'scripts/go_artifacts_key.sh'], cwd=self.root, env=self.env,
                              capture_output=True, text=True)
        return done.stdout.strip()

    def fetch(self, *parts):
        return subprocess.run(['bash', 'scripts/fetch_go_artifacts.sh', *parts], cwd=self.root, env=self.env,
                              capture_output=True, text=True, timeout=60)

    def calls_of_gh(self):
        if not os.path.exists(self.calls):
            return []
        with open(self.calls) as f:
            return [line.rstrip('\n')[3:] for line in f if line.startswith('gh ')]

    def offer(self, name, artifacts):
        """Artifacts named NAME: (id, head_branch, head_repository_id, files {path: bytes}, sums override)."""
        listing = []
        for art_id, branch, head_repo, files, bad in artifacts:
            listing.append({'id': art_id, 'name': name, 'expired': False,
                            'workflow_run': {'id': art_id * 10, 'repository_id': REPO_ID,
                                             'head_repository_id': head_repo, 'head_branch': branch}})
            tar_bytes = io.BytesIO()
            with tarfile.open(fileobj=tar_bytes, mode='w') as t:
                for path, data in files.items():
                    info = tarfile.TarInfo(path)
                    info.size = len(data)
                    t.addfile(info, io.BytesIO(data))
            sums = ''.join(f'{hashlib.sha256(b"x" if bad else data).hexdigest()}  {path}\n'
                           for path, data in files.items())
            with zipfile.ZipFile(os.path.join(self.stub, f'{art_id}.zip'), 'w') as z:
                z.writestr(f'{name}.tar', tar_bytes.getvalue())
                z.writestr('SHA256SUMS', sums)
        with open(os.path.join(self.stub, f'{name}.json'), 'w') as f:
            json.dump({'total_count': len(listing), 'artifacts': listing}, f)


class Key(unittest.TestCase):
    def test_a_file_missing_at_head_gives_no_key(self):
        r = Repo(self)
        git(r.root, 'rm', '-q', f'{PKG}/tool/normalize_xcf.py')
        git(r.root, 'commit', '-q', '-m', 'gone')
        done = subprocess.run(['bash', 'scripts/go_artifacts_key.sh'], cwd=r.root, env=r.env, capture_output=True,
                              text=True)
        self.assertNotEqual(done.returncode, 0)
        self.assertEqual(done.stdout, '')

    def test_the_key_changes_with_go_src_and_the_script_only(self):
        r = Repo(self)
        first = r.key()
        self.assertRegex(first, r'^[0-9a-f]{16}$')
        r.commit('README.md', 'other\n')
        self.assertEqual(r.key(), first)
        r.commit(f'{PKG}/go_src/server.go', 'package server // changed\n')
        second = r.key()
        self.assertNotEqual(second, first)
        r.commit(f'{PKG}/build_libs.sh', '#!/bin/bash\n# changed\n')
        self.assertNotIn(r.key(), (first, second))


class Fetch(unittest.TestCase):
    AAR = f'android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar'

    def test_fetch_refuses_local_changes(self):
        r = Repo(self)
        r.write(f'{PKG}/go_src/server.go', 'package server // not committed\n')
        done = r.fetch('android')
        self.assertNotEqual(done.returncode, 0)
        self.assertIn('local changes', done.stderr)
        self.assertEqual(r.calls_of_gh(), [])

    def test_fetch_takes_only_master_runs_of_this_repository(self):
        r = Repo(self)
        name = f'torrserver-android-{r.key()}'
        r.offer(name, [(11, 'master', 999, {self.AAR: b'fork'}, False),
                       (12, 'feature', REPO_ID, {self.AAR: b'branch'}, False),
                       (13, 'master', REPO_ID, {self.AAR: b'master'}, False)])
        done = r.fetch('android')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        zips = [c for c in r.calls_of_gh() if c.endswith('/zip')]
        self.assertEqual(len(zips), 1, zips)
        self.assertTrue(zips[0].endswith('/actions/artifacts/13/zip'), zips)
        with open(os.path.join(r.root, PKG, self.AAR), 'rb') as f:
            self.assertEqual(f.read(), b'master')

    def test_fetch_refuses_a_bad_checksum(self):
        r = Repo(self)
        name = f'torrserver-android-{r.key()}'
        r.offer(name, [(13, 'master', REPO_ID, {self.AAR: b'master'}, True)])
        done = r.fetch('android')
        self.assertNotEqual(done.returncode, 0)
        self.assertIn('checksum', done.stderr)
        self.assertFalse(os.path.exists(os.path.join(r.root, PKG, self.AAR)))

    def test_fetch_without_a_master_artifact_says_to_build(self):
        r = Repo(self)
        done = r.fetch('android')
        self.assertNotEqual(done.returncode, 0)
        self.assertIn('build_libs.sh', done.stderr)


if __name__ == '__main__':
    unittest.main()
