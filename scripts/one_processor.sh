#!/usr/bin/env bash
# Takes the other processor's code out of a Mac app that is built for one.
#
#   scripts/one_processor.sh APP ARCH        ARCH as lipo names it: arm64, x86_64
#
# Our own code is built for one processor (ARCHS). The player's ready-made
# frameworks have the code of both, and Xcode copies them as they are: 45 MB
# that the Macs an image is for can't run, 23 MB of what a person loads.
#
# It breaks the signature of every program it changes, so the app is signed
# after it. It fails at a program without ARCH's code: that one was put into the
# wrong app.
set -euo pipefail

app=${1:?APP ARCH}
arch=${2:?APP ARCH}

programs=0
while IFS= read -r -d '' file; do
  # Every file is asked, because a program's name doesn't tell that it is one.
  archs=$(lipo -archs "$file" 2> /dev/null) || continue
  programs=$((programs + 1))
  read -r -a archs <<< "$archs"
  case " ${archs[*]} " in
    " $arch ") continue ;;
    *" $arch "*) ;;
    *) echo "::error::${file#"$app"/} is for ${archs[*]} alone, not for $arch"; exit 1 ;;
  esac
  lipo -thin "$arch" "$file" -output "$file.thin"
  [ ! -x "$file" ] || chmod +x "$file.thin"
  # In the old one's place, not into it: macOS remembers a file's signature.
  mv -f "$file.thin" "$file"
  echo "${file#"$app"/}: only $arch of ${archs[*]}"
done < <(find "$app" -type f -print0)

[ "$programs" -gt 0 ] || { echo "::error::there is no program in $app"; exit 1; }
