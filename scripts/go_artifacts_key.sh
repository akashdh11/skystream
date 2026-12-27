#!/bin/bash
# scripts/go_artifacts_key.sh: the key TorrServer's CI artifacts are named by (torrserver-<part>-<key>; built by
# .github/workflows/go-artifacts.yml, fetched by scripts/fetch_go_artifacts.sh). 16 hex digits from what the
# artifacts are built from at HEAD: go_src's tree, build_libs.sh and normalize_xcf.py, and the pins the workflow
# adds to them (PINS). Nothing else changes it, so a commit that leaves them alone reuses master's artifacts.
set -euo pipefail
cd "$(dirname "$0")/.."
PKG=packages/flutter_torrent_server
# The JDK whose javac compiles the Android library's Java (go-artifacts.yml's setup-java).
PINS='temurin-25'
# Each object first: one missing at HEAD gives no key at all, never one without it.
src=$(git rev-parse "HEAD:$PKG/go_src")
script=$(git rev-parse "HEAD:$PKG/build_libs.sh")
normalizer=$(git rev-parse "HEAD:$PKG/tool/normalize_xcf.py")
printf 'go_src %s\nbuild_libs.sh %s\nnormalize_xcf.py %s\npins %s\n' "$src" "$script" "$normalizer" "$PINS" |
  if command -v sha256sum > /dev/null; then sha256sum; else shasum -a 256; fi | cut -c1-16
