"""build_libs.sh against stand-ins for go, gomobile, objdump, javac, xcodebuild and git, in a copy of the package of the
test's own: what each build is run with, the 16 KB check, and the record it leaves. Nothing is compiled. Then the built
files themselves, as they lie in the tree: what the iOS library imports, and that none holds somebody's home folder.

From the repository: python3 -B -m unittest discover -s packages/flutter_torrent_server/tool
"""
import hashlib, io, os, re, shutil, subprocess, tempfile, unittest, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.dirname(HERE)
NDK = '29.0.14206865'
TREE = '4f6a0c1e9b8d7a6c5b4e3d2c1b0a9f8e7d6c5b4a'

STUBS = {
    # go: records its directory, the environment the script must set, and its arguments; `install tool` puts a
    # gomobile that says where it came from into GOBIN; `build -o` writes the file; `mod edit -replace` does it. A build
    # in the module gomobile generates records where that module finds `server`: what Go would write into the library.
    'go': r'''#!/bin/bash
echo "go [$(basename "$PWD")] GOTOOLCHAIN=${GOTOOLCHAIN:-} GOFLAGS=${GOFLAGS-unset} GOEXPERIMENT=${GOEXPERIMENT-unset} CGO_ENABLED=${CGO_ENABLED:-} GOOS=${GOOS:-} GOARCH=${GOARCH:-} GOBIN=${GOBIN:-} | $*" >> "$CALLS"
case "$1" in
  version) echo 'go version go1.26.10 darwin/arm64' ;;
  list) echo 'golang.org/x/mobile v0.0.0-20260908204917-8b95e45f8d3e' ;;
  install)
    mkdir -p "$GOBIN"
    for t in gomobile gobind; do
      printf '#!/bin/bash\nexec "$STUB/gomobile-impl" from-gobin "$@"\n' > "$GOBIN/$t"
      chmod +x "$GOBIN/$t"
    done ;;
  mod)
    if [ "$2" = edit ]; then
      sed "s|^replace server => .*|replace server => ${3#-replace=server=}|" go.mod > new && mv new go.mod
    fi ;;
  build)
    if [ -f go.mod ]; then
      server=$(sed -n 's/^replace server => //p' go.mod)
      echo "linked $server -> $(cd "$server" && pwd -P)" >> "$CALLS"
    fi
    while [ $# -gt 0 ]; do [ "$1" = -o ] && { echo "bin $GOOS/$GOARCH" > "$2"; break; }; shift; done ;;
esac
''',
    # The gomobile on PATH before the script's own: a script that runs it ran an unpinned tool.
    'gomobile': '#!/bin/bash\nexec "$STUB/gomobile-impl" from-path "$@"\n',
    'objdump': r'''#!/bin/bash
echo "objdump $*" >> "$CALLS"
echo 'Program Header:'
echo "    LOAD off    0x0000000000000000 vaddr 0x0000000000000000 paddr 0x0000000000000000 align ${STUB_ALIGN:-2**14}"
echo '         filesz 0x0000000000100000 memsz 0x0000000000100000 flags r-x'
echo "    LOAD off    0x0000000000104000 vaddr 0x0000000000104000 paddr 0x0000000000104000 align 2**14"
echo '         filesz 0x0000000000001000 memsz 0x0000000000002000 flags rw-'
''',
    'javac': '#!/bin/bash\necho "javac 25.0.1" >&2\n',
    'xcodebuild': '#!/bin/bash\necho "Xcode 27.1"\necho "Build version 27A123"\n',
    'git': r'''#!/bin/bash
case "$*" in
  *rev-parse*) echo "$STUB_TREE" ;;
esac
''',
}

# gomobile itself: records where it came from, the NDK, and its arguments; tidies and builds a module of its own that
# names the bound one by its full path, as the real one does for each architecture (parseModuleVersions in its bind.go);
# writes an .aar with four ABIs' libgojni.so, or an xcframework whose plists carry gomobile's build-time versions.
GOMOBILE_IMPL = r'''#!/bin/bash
from=$1
shift
echo "gomobile [$from] [$(basename "$PWD")] ANDROID_NDK_HOME=${ANDROID_NDK_HOME:-} ZERO_AR_DATE=${ZERO_AR_DATE:-} | $*" >> "$CALLS"
out=''
target=''
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out=$2; shift ;;
    -target=*) target=${1#-target=} ;;
  esac
  shift
done
module=$(mktemp -d "$STUB/gomobile-work-XXXXXX")
printf 'module gobind\n\nrequire server v0.0.0\n\nreplace server => %s\n' "$(dirname "$PWD")" > "$module/go.mod"
(cd "$module" && go mod tidy && go build ./gobind) || exit 1
case $target in
  android) python3 -I -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    for abi in ("arm64-v8a", "armeabi-v7a", "x86", "x86_64"):
        z.writestr(f"jni/{abi}/libgojni.so", abi)
    z.writestr("classes.jar", "x")
' "$out"; echo jar > "${out%.aar}-sources.jar" ;;
  ios,iossimulator) python3 -I -c '
import os, plistlib, sys
x = sys.argv[1]
libs = []
for ident in ("ios-arm64_x86_64-simulator", "ios-arm64"):
    d = os.path.join(x, ident, "TorrServer.framework")
    os.makedirs(d)
    with open(os.path.join(d, "Info.plist"), "wb") as f:
        plistlib.dump({"CFBundleIdentifier": "TorrServer", "CFBundleVersion": "0.0.1789858884",
                       "CFBundleShortVersionString": "0.0.1789858884"}, f)
    with open(os.path.join(d, "TorrServer"), "w") as f:
        f.write(ident)
    libs.append({"LibraryIdentifier": ident, "LibraryPath": "TorrServer.framework"})
with open(os.path.join(x, "Info.plist"), "wb") as f:
    plistlib.dump({"AvailableLibraries": libs, "CFBundlePackageType": "XFWK", "XCFrameworkFormatVersion": "1.0"}, f)
' "$out" ;;
esac
'''


class Package:
    """build_libs.sh and its normaliser in a package of the test's own, the stand-ins first on PATH, an SDK with the
    pinned NDK, and a GOFLAGS and GOEXPERIMENT the script must not pass on."""

    def __init__(self, test):
        self.dir = tempfile.TemporaryDirectory()
        test.addCleanup(self.dir.cleanup)
        d = self.dir.name
        self.root = os.path.join(d, 'flutter_torrent_server')
        os.makedirs(os.path.join(self.root, 'tool'))
        shutil.copy(os.path.join(PKG, 'build_libs.sh'), self.root)
        shutil.copy(os.path.join(HERE, 'normalize_xcf.py'), os.path.join(self.root, 'tool'))
        for path in ('go_src/cmd/torrserver', 'go_src/mobile', 'go_src/bindings'):
            os.makedirs(os.path.join(self.root, path))
        self.bin = os.path.join(d, 'bin')
        self.stub = os.path.join(d, 'stub')
        os.makedirs(self.bin)
        os.makedirs(self.stub)
        for name, body in STUBS.items():
            with open(os.path.join(self.bin, name), 'w') as f:
                f.write(body)
            os.chmod(os.path.join(self.bin, name), 0o755)
        with open(os.path.join(self.stub, 'gomobile-impl'), 'w') as f:
            f.write(GOMOBILE_IMPL)
        os.chmod(os.path.join(self.stub, 'gomobile-impl'), 0o755)
        self.sdk = os.path.join(d, 'sdk')
        os.makedirs(os.path.join(self.sdk, 'ndk', NDK))
        with open(os.path.join(self.sdk, 'ndk', NDK, 'source.properties'), 'w') as f:
            f.write(f'Pkg.Desc = Android NDK\nPkg.Revision = {NDK}\n')
        self.calls = os.path.join(d, 'calls')
        self.env = {**{k: v for k, v in os.environ.items() if not k.startswith(('GO', 'ANDROID', 'STUB'))},
                    'PATH': self.bin + os.pathsep + os.environ['PATH'], 'CALLS': self.calls, 'STUB': self.stub,
                    'STUB_TREE': TREE, 'ANDROID_HOME': self.sdk, 'GOFLAGS': '-mod=mod', 'GOEXPERIMENT': 'jsonv2'}

    def run(self, *targets, **env):
        return subprocess.run(['bash', os.path.join(self.root, 'build_libs.sh'), *targets], env={**self.env, **env},
                              capture_output=True, text=True, timeout=60)

    def calls_of(self, tool):
        if not os.path.exists(self.calls):
            return []
        with open(self.calls) as f:
            return [line.rstrip('\n')[len(tool) + 1:] for line in f if line.startswith(tool + ' ')]

    def read(self, *path):
        with open(os.path.join(self.root, *path)) as f:
            return f.read()


# Apple's required-reason APIs a Go binary can import from libSystem, by the privacy manifest category each needs
# (developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api).
REQUIRED_REASON = {
    'NSPrivacyAccessedAPICategoryFileTimestamp': {'stat', 'stat64', 'fstat', 'fstat64', 'fstatat', 'fstatat64', 'lstat',
                                                  'lstat64', 'getattrlist', 'getattrlistbulk', 'fgetattrlist',
                                                  'getattrlistat'},
    'NSPrivacyAccessedAPICategorySystemBootTime': {'mach_absolute_time'},
    'NSPrivacyAccessedAPICategoryDiskSpace': {'statfs', 'statfs64', 'fstatfs', 'fstatfs64', 'statvfs', 'fstatvfs',
                                              'getattrlist', 'fgetattrlist', 'getattrlistat'},
}


class BuildLibs(unittest.TestCase):
    def test_every_bind_carries_the_16kb_flag_and_the_pinned_ndk(self):
        p = Package(self)
        done = p.run('android')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        binds = p.calls_of('gomobile')
        self.assertEqual(len(binds), 1, binds)
        self.assertIn(f'ANDROID_NDK_HOME={p.sdk}/ndk/{NDK} ', binds[0])
        self.assertIn('[mobile]', binds[0])
        self.assertIn('| bind -target=android -androidapi 21 -trimpath '
                      '-ldflags=-s -w -extldflags=-Wl,-z,max-page-size=16384 -o '
                      f'{p.root}/android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar server/bindings',
                      binds[0])
        # Every ABI's library was read.
        self.assertEqual(len(p.calls_of('objdump')), 4)

    def test_a_load_segment_below_16kb_fails_the_build(self):
        p = Package(self)
        done = p.run('android', STUB_ALIGN='2**12')
        self.assertNotEqual(done.returncode, 0)
        self.assertIn('arm64-v8a', done.stderr)
        self.assertIn('16 KB', done.stderr)

    def test_desktop_builds_are_trimmed_and_stripped(self):
        p = Package(self)
        done = p.run('desktop')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        builds = [c for c in p.calls_of('go') if '| build ' in c]
        self.assertEqual(len(builds), 6)
        for c in builds:
            self.assertIn('[go_src] ', c)
            self.assertIn(' CGO_ENABLED=0 ', c)
            self.assertIn('| build -mod=vendor -trimpath -buildvcs=false -ldflags=-s -w -o ', c)
            self.assertTrue(c.endswith(' ./cmd/torrserver'), c)
        names = sorted(os.listdir(os.path.join(p.root, 'assets', 'torrserver')))
        self.assertEqual(names, ['TorrServer-darwin-amd64', 'TorrServer-darwin-arm64', 'TorrServer-linux-amd64',
                                 'TorrServer-linux-arm64', 'TorrServer-windows-amd64.exe',
                                 'TorrServer-windows-arm64.exe'])

    def test_tools_come_from_the_nested_module_not_latest(self):
        p = Package(self)
        done = p.run('android', 'ios')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        installs = [c for c in p.calls_of('go') if '| install ' in c]
        self.assertEqual(len(installs), 1, installs)
        self.assertIn('[mobile] ', installs[0])
        self.assertTrue(installs[0].endswith('| install tool'), installs[0])
        everything = p.calls_of('go') + p.calls_of('gomobile')
        self.assertFalse([c for c in everything if '@latest' in c or '| get ' in c or '| init' in c], everything)
        binds = p.calls_of('gomobile')
        self.assertEqual(len(binds), 2)
        self.assertTrue(all(c.startswith('[from-gobin] [mobile] ') for c in binds), binds)
        self.assertIn('ZERO_AR_DATE=1 | bind -target=ios,iossimulator -trimpath -ldflags=-s -w -buildid= -o '
                      f'{p.root}/ios/TorrServer.xcframework server/bindings', binds[1])

    def test_no_phone_library_is_told_the_path_of_the_checkout(self):
        for target in ('android', 'ios'):
            with self.subTest(target):
                p = Package(self)
                done = p.run(target)
                self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
                # The same words from every checkout, and still this one's go_src.
                self.assertEqual(p.calls_of('linked'), [f"./server -> {os.path.realpath(p.root)}/go_src"])

    def test_the_xcframework_is_normalised(self):
        p = Package(self)
        self.assertEqual(p.run('ios').returncode, 0)
        import plistlib
        xcf = os.path.join(p.root, 'ios', 'TorrServer.xcframework')
        with open(os.path.join(xcf, 'Info.plist'), 'rb') as f:
            top = plistlib.load(f)
        self.assertEqual([lib['LibraryIdentifier'] for lib in top['AvailableLibraries']],
                         ['ios-arm64', 'ios-arm64_x86_64-simulator'])
        for ident in ('ios-arm64', 'ios-arm64_x86_64-simulator'):
            with open(os.path.join(xcf, ident, 'TorrServer.framework', 'Info.plist'), 'rb') as f:
                plist = plistlib.load(f)
            self.assertEqual((plist['CFBundleVersion'], plist['CFBundleShortVersionString']), ('1.0', '1.0'))

    def test_the_record_names_the_toolchain_and_tree(self):
        p = Package(self)
        done = p.run('desktop', 'android')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        # The script's environment, not the caller's.
        for c in p.calls_of('go'):
            self.assertIn('GOTOOLCHAIN=go1.26.10 GOFLAGS=unset GOEXPERIMENT=unset ', c)
        info = p.read('build', 'go-artifacts', 'BUILDINFO')
        for line in ('go: go version go1.26.10 darwin/arm64',
                     'x/mobile: golang.org/x/mobile v0.0.0-20260908204917-8b95e45f8d3e', f'ndk: {NDK}',
                     'javac: javac 25.0.1', 'xcode: Xcode 27.1', f'go_src tree: {TREE}', 'targets: desktop android',
                     "android ldflags: -s -w -extldflags=-Wl,-z,max-page-size=16384"):
            self.assertIn(line + '\n', info)
        sums = p.read('build', 'go-artifacts', 'SHA256SUMS').splitlines()
        self.assertEqual(len(sums), 7, sums)
        with open(os.path.join(p.root, 'assets', 'torrserver', 'TorrServer-linux-arm64'), 'rb') as f:
            digest = hashlib.sha256(f.read()).hexdigest()
        self.assertIn(f'{digest}  assets/torrserver/TorrServer-linux-arm64', sums)
        self.assertTrue(any(s.endswith('  android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar')
                            for s in sums))



class BuiltFramework(unittest.TestCase):
    """The xcframework build_libs.sh last built, read with nm: every required-reason API its Go code imports has its
    category, with a reason, in the plugin's privacy manifest. Apple rejects an app whose manifests miss one."""

    def test_every_required_reason_api_it_imports_is_declared(self):
        binary = os.path.join(PKG, 'ios', 'TorrServer.xcframework', 'ios-arm64', 'TorrServer.framework', 'TorrServer')
        if not os.path.exists(binary) or shutil.which('nm') is None:
            self.skipTest('no built xcframework, or no nm')
        out = subprocess.run(['nm', '-u', binary], capture_output=True, text=True, check=True).stdout
        imported = {line.strip()[1:] for line in out.splitlines() if line.startswith('_')}
        import plistlib
        with open(os.path.join(PKG, 'ios', 'Resources', 'PrivacyInfo.xcprivacy'), 'rb') as f:
            manifest = plistlib.load(f)
        declared = {t['NSPrivacyAccessedAPIType']: t['NSPrivacyAccessedAPITypeReasons']
                    for t in manifest['NSPrivacyAccessedAPITypes']}
        missing = {category: sorted(imported & symbols) for category, symbols in REQUIRED_REASON.items()
                   if imported & symbols and not declared.get(category)}
        self.assertEqual(missing, {})


# A home folder with its user's name: macOS, Linux, Windows.
HOME_FOLDER = re.compile(rb'(/Users/|/home/|[A-Za-z]:[\\/]+Users[\\/]+)[^\x00-\x1f/\\"\'<>|:*?]{1,64}[\\/]')


def home_folders(name, data):
    """Where `data`, or a file packed in it at any depth, holds a home folder: {file: the path's start, cut before the
    name}, as what this prints may be read by anybody."""
    found = {name: m.group(1).decode() + '\u2026' for m in [HOME_FOLDER.search(data)] if m}
    if zipfile.is_zipfile(io.BytesIO(data)):
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            for entry in z.infolist():
                found.update(home_folders(f'{name}!{entry.filename}', z.read(entry)))
    return found


class NoHomeFolder(unittest.TestCase):
    """What ships doesn't say whose computer built it."""

    maxDiff = None

    def test_a_path_is_found_in_a_packed_file_and_reported_without_the_name(self):
        def packed(entry, data):
            out = io.BytesIO()
            with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
                z.writestr(entry, data)
            return out.getvalue()

        for start in ('/Users/', '/home/', 'C:\\Users\\', 'D:/Users/'):
            path = f'\0{start}some.body{start[-1]}src{start[-1]}a.c\0'.encode()
            jar = packed('a/B.class', path * 50)
            self.assertNotIn(b'some.body', jar)
            self.assertEqual(home_folders('x.aar', packed('classes.jar', jar)),
                             {'x.aar!classes.jar!a/B.class': start + '\u2026'})
        self.assertEqual(home_folders('x', b'\0/Users/\0/home/\0https://a.b/home/c\0/_/GOROOT/a.c\0'), {})

    def test_no_library_binary_or_jar_holds_one(self):
        found, read = {}, 0
        for top in (PKG, os.path.join(os.path.dirname(PKG), 'cs3_engine', 'assets', 'engine')):
            for folder, folders, files in os.walk(top):
                # Go's sources, the example app, and what tools leave: nothing there ships.
                folders[:] = [f for f in folders if f not in ('build', 'example', 'go_src') and not f.startswith('.')]
                for file in files:
                    path = os.path.join(folder, file)
                    with open(path, 'rb') as f:
                        data = f.read()
                    if b'\0' in data:  # not a text
                        read += 1
                        found.update(home_folders(os.path.relpath(path, os.path.dirname(PKG)), data))
        if not read:
            self.skipTest('nothing built')
        self.assertEqual(found, {})


if __name__ == '__main__':
    unittest.main()
