"""normalize_xcf.py XCFRAMEWORK: gomobile's xcframework without what changes from one build of the same tree to the
next (build_libs.sh). The top Info.plist lists its libraries in a fixed order, and each framework's Info.plist has
version 1.0 rather than the build time gomobile writes (0.0.<epoch>).
"""
import os, plistlib, sys


def normalize(xcf):
    top = os.path.join(xcf, 'Info.plist')
    with open(top, 'rb') as f:
        info = plistlib.load(f)
    info['AvailableLibraries'] = sorted(info.get('AvailableLibraries', []), key=lambda lib: lib['LibraryIdentifier'])
    with open(top, 'wb') as f:
        plistlib.dump(info, f, sort_keys=True)
    for lib in info['AvailableLibraries']:
        path = os.path.join(xcf, lib['LibraryIdentifier'], lib['LibraryPath'], 'Info.plist')
        if not os.path.exists(path):
            continue
        with open(path, 'rb') as f:
            plist = plistlib.load(f)
        for key in ('CFBundleVersion', 'CFBundleShortVersionString'):
            if key in plist:
                plist[key] = '1.0'
        with open(path, 'wb') as f:
            plistlib.dump(plist, f, sort_keys=True)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: normalize_xcf.py XCFRAMEWORK')
    normalize(sys.argv[1])
