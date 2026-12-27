#!/usr/bin/env python3
"""merge_dylib.py DIST_DIR OUTPUT_DIR [TEXT...]: links static libraries into OUTPUT_DIR/SkyMpv.xcframework.

DIST_DIR is what build.sh's program makes: a folder <library>/<platform>/thin/<architecture> for each library, with its
lib and include. The result has one dynamic framework for an iPhone, one for its simulator (arm64) and one for the Mac
(arm64 and x86_64). Each holds libmpv, FFmpeg, libass and everything they need, and exports only what mpv.exports
names. AetherEngine brings another FFmpeg into the same app, so one symbol of ours too many would answer its calls: the
script checks that and fails. It also fails if a framework lacks one of the TEXTs, or if it has a path in it of the
folder that holds the folder of DIST_DIR: with build.sh that is its WORK_DIR.
OUTPUT_DIR/contents.txt says how big each one is, and which protocols its FFmpeg has.

Run it as `python3 -I merge_dylib.py ...`: the inputs are downloads, and nothing in them is to be run."""
import os
import plistlib
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
EXPORTS = os.path.join(HERE, 'mpv.exports')
MINIMUM = {'ios': '18.0', 'macos': '15.0'}
# Platform, variant, its folder in DIST_DIR, SDK and architectures of each framework.
SLICES = [
    ('ios', '', 'ios', 'iphoneos', ['arm64']),
    ('ios', 'simulator', 'isimulator', 'iphonesimulator', ['arm64']),
    ('macos', '', 'macos', 'macosx', ['arm64', 'x86_64']),
]
# These two are linked whole, so that all of their API is there. Of the others comes what is used.
WHOLE = {'libmpv': 'mpv', 'libass': 'ass'}
# The archives of each library, without "lib" and ".a". What else its folder has is part of these, or for tools.
ARCHIVES = {
    'FFmpeg': ['avcodec', 'avdevice', 'avfilter', 'avformat', 'avutil', 'swresample', 'swscale'],
    'lcms2': ['lcms2'], 'libdav1d': ['dav1d'], 'libdovi': ['dovi'], 'libfreetype': ['freetype'],
    'libfribidi': ['fribidi'], 'libharfbuzz': ['harfbuzz'], 'libplacebo': ['placebo'], 'libuavs3d': ['uavs3d'],
    'libuchardet': ['uchardet'], 'libunibreak': ['unibreak'], 'openssl': ['crypto', 'ssl'],
}
# The public headers, and the library each comes with.
HEADERS = {'client.h': 'libmpv', 'stream_cb.h': 'libmpv', 'ass_types.h': 'libass', 'ass.h': 'libass'}
FRAMEWORKS = ['AVFoundation', 'AudioToolbox', 'CoreAudio', 'CoreFoundation', 'CoreGraphics', 'CoreImage',
              'CoreMedia', 'CoreText', 'CoreVideo', 'Foundation', 'IOSurface', 'Metal', 'QuartzCore', 'Security',
              'VideoToolbox']
PLATFORM_FRAMEWORKS = {'ios': ['OpenGLES', 'UIKit'], 'macos': ['AppKit', 'IOKit', 'OpenGL']}
SYSTEM_LIBRARIES = ['bz2', 'c++', 'expat', 'iconv', 'resolv', 'xml2', 'z']


def run(*command):
    subprocess.run(command, check=True)


def output(*command):
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout


def link(dist, folder, platform, variant, sdk, arch, work):
    """Links one architecture of one slice, and returns the path of the dylib and the protocols its FFmpeg has."""
    slice_name = f'{platform}{variant}-{arch}'

    def archive(library, name):
        source = os.path.join(dist, library, folder, 'thin', arch, 'lib', f'lib{name}.a')
        archs = output('lipo', '-archs', source).split()
        if arch not in archs:
            sys.exit(f'{source} is for {archs}')
        if len(archs) == 1:
            return source
        thin = os.path.join(work, f'{slice_name}-{name}.a')
        run('lipo', source, '-thin', arch, '-output', thin)
        return thin

    whole = ['-Wl,-force_load,' + archive(library, name) for library, name in WHOLE.items()]
    rest = [archive(library, name) for library, names in ARCHIVES.items() for name in names]
    dylib = os.path.join(work, slice_name + '.dylib')
    sdk_path = output('xcrun', '--sdk', sdk, '--show-sdk-path').strip()
    inside = 'Versions/A/SkyMpv' if platform == 'macos' else 'SkyMpv'
    command = [
        'xcrun', '--sdk', sdk, 'clang', '-dynamiclib', '-isysroot', sdk_path,
        '-target', f'{arch}-apple-{platform}{MINIMUM[platform]}' + ('-simulator' if variant else ''),
        '-install_name', '@rpath/SkyMpv.framework/' + inside,
        '-Wl,-exported_symbols_list,' + EXPORTS, '-Wl,-dead_strip', '-Wl,-dead_strip_dylibs',
        *whole, *rest,
    ]
    for framework in FRAMEWORKS + PLATFORM_FRAMEWORKS[platform]:
        command += ['-framework', framework]
    command += ['-l' + name for name in SYSTEM_LIBRARIES]
    if platform == 'macos':
        # mpv's own code for the Mac is partly Swift, whose runtime is part of the system.
        toolchain = os.path.dirname(os.path.dirname(output('xcrun', '--find', 'swiftc').strip()))
        command += ['-L' + os.path.join(toolchain, 'lib', 'swift', 'macosx'),
                    '-L' + os.path.join(sdk_path, 'usr', 'lib', 'swift'), '-Wl,-rpath,/usr/lib/swift']
    run(*command, '-o', dylib)
    protocols = re.findall(r' [ds] _ff_(\w+)_protocol$', output('nm', dylib), flags=re.M | re.I)
    run('strip', '-x', dylib)
    return dylib, ' '.join(sorted(protocols))


def framework(headers, platform, variant, dylibs, work):
    """Puts the dylibs of one slice into a framework, and returns its path."""
    path = os.path.join(work, platform + variant, 'SkyMpv.framework')
    # A framework for the Mac has versions, and one for an iPhone is flat.
    root = os.path.join(path, 'Versions', 'A') if platform == 'macos' else path
    resources = os.path.join(root, 'Resources') if platform == 'macos' else root
    for folder in ('Headers', 'Modules'):
        os.makedirs(os.path.join(root, folder))
    os.makedirs(resources, exist_ok=True)
    run('lipo', '-create', *dylibs, '-output', os.path.join(root, 'SkyMpv'))
    for source in headers:
        shutil.copy(source, os.path.join(root, 'Headers'))
    shutil.copy(os.path.join(HERE, 'SkyMpv.h'), os.path.join(root, 'Headers', 'SkyMpv.h'))
    shutil.copy(os.path.join(HERE, 'module.modulemap'), os.path.join(root, 'Modules', 'module.modulemap'))
    minimum = 'LSMinimumSystemVersion' if platform == 'macos' else 'MinimumOSVersion'
    with open(os.path.join(resources, 'Info.plist'), 'wb') as f:
        plistlib.dump({
            'CFBundleDevelopmentRegion': 'en', 'CFBundleExecutable': 'SkyMpv',
            'CFBundleIdentifier': 'dev.akash.skyplayer.SkyMpv', 'CFBundleInfoDictionaryVersion': '6.0',
            'CFBundleName': 'SkyMpv', 'CFBundlePackageType': 'FMWK', 'CFBundleShortVersionString': '1.0',
            'CFBundleVersion': '1', minimum: MINIMUM[platform],
        }, f)
    shutil.copy(os.path.join(HERE, 'PrivacyInfo.xcprivacy'), resources)
    if platform == 'macos':
        os.symlink('A', os.path.join(path, 'Versions', 'Current'))
        for name in ('SkyMpv', 'Headers', 'Modules', 'Resources'):
            os.symlink(os.path.join('Versions', 'Current', name), os.path.join(path, name))
    return path


def declared(header):
    """The functions a public header declares."""
    with open(header) as f:
        text = re.sub(r'/\*.*?\*/|//[^\n]*|#[^\n]*', ' ', f.read(), flags=re.S)
    return set(re.findall(r'\b((?:mpv|ass)_\w+)\s*\(', text))


def check(path, dylibs, texts, dist):
    """Fails unless the framework exports the whole API of its headers and nothing but mpv_* and ass_*, and has what it
    should inside."""
    for dylib in dylibs:
        with open(dylib, 'rb') as f:
            inside = f.read()
        lacks = [text for text in texts if text.encode() not in inside]
        if lacks:
            sys.exit(f'{dylib}: lacks {lacks}')
        ours = re.findall(re.escape(os.fsencode(os.path.dirname(os.path.dirname(dist)))) + rb'[^\0 ]*', inside)
        if ours:
            sys.exit(f'{dylib}: has paths of this machine in it: {[os.fsdecode(path) for path in ours]}')
    binary = os.path.join(path, 'SkyMpv')
    api = set().union(*(declared(os.path.join(path, 'Headers', header)) for header in HEADERS))
    for arch in output('lipo', '-archs', binary).split():
        exported = [line.split()[-1] for line in output('nm', '-arch', arch, '-gUj', binary).splitlines() if line]
        others = [name for name in exported if not name.startswith(('_mpv_', '_ass_'))]
        missing = sorted(api - {name[1:] for name in exported})
        if others or missing:
            sys.exit(f'{binary} ({arch}): exports {others[:20]}, lacks {missing}')
        mpv = sum(name.startswith('_mpv_') for name in exported)
        print(f'{arch}: exports {mpv} mpv_*, {len(exported) - mpv} ass_*, 0 others')


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    dist, out = os.path.realpath(sys.argv[1]), os.path.abspath(sys.argv[2])
    work = os.path.join(out, 'work')
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    made, contents, protocols = [], [], {}
    for platform, variant, folder, sdk, archs in SLICES:
        name = f'{platform} {variant}'.strip()
        dylibs = []
        for arch in archs:
            dylib, protocols[f'{name} {arch}'] = link(dist, folder, platform, variant, sdk, arch, work)
            dylibs.append(dylib)
        headers = [os.path.join(dist, library, folder, 'thin', archs[0], 'include', library[len('lib'):], header)
                   for header, library in HEADERS.items()]
        path = framework(headers, platform, variant, dylibs, work)
        print(name, end=' ')
        check(path, dylibs, sys.argv[3:], dist)
        made += ['-framework', path]
        contents.append(f'{name} ({", ".join(archs)}): {os.path.getsize(os.path.join(path, "SkyMpv"))} bytes')
    if len(set(protocols.values())) > 1:
        sys.exit(f'the protocols are not the same everywhere: {protocols}')
    contents.append('Protocols of its FFmpeg: ' + protocols.popitem()[1])
    result = os.path.join(out, 'SkyMpv.xcframework')
    shutil.rmtree(result, ignore_errors=True)
    run('xcodebuild', '-create-xcframework', *made, '-output', result)
    # xcodebuild lists the frameworks in another order each time. Sorted, the same build gives the same file.
    listing = os.path.join(result, 'Info.plist')
    with open(listing, 'rb') as f:
        info = plistlib.load(f)
    info['AvailableLibraries'].sort(key=lambda entry: entry['LibraryIdentifier'])
    with open(listing, 'wb') as f:
        plistlib.dump(info, f)
    shutil.rmtree(work)
    with open(os.path.join(out, 'contents.txt'), 'w') as f:
        f.write('\n'.join(contents) + '\n')
    print('made', result)


if __name__ == '__main__':
    main()
