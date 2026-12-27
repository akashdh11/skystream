#!/usr/bin/env bash
# The Linux rounds of our libmpv, as root in the Ubuntu VM. turn.sh beside it runs this from the Mac. Each step is a call
# of its own, so that the VM is free for others in between. Everything lies in /srv/libmpv.
#
#   linux.sh make jammy|noble arm64|amd64 PKG_TGZ   a bare Ubuntu 22.04 or 24.04 in a folder, with the package in /pkg
#   linux.sh update jammy|noble arm64|amd64 PKG_TGZ   a newer package in /pkg
#   linux.sh build arm64|amd64                      the library, in 22.04; the same call goes on after a failure
#   linux.sh check jammy|noble arm64|amd64          the whole check on it, in that Ubuntu
#   linux.sh picture jammy|noble arm64|amd64        a film in that Ubuntu's own weston and mutter, over Wayland, each a
#                                                   window on the VM's desktop, where somebody has to be signed in
#   linux.sh x86                                    whether the VM runs x86-64 programs
#   linux.sh remove                                 takes all of it away
#
# amd64 on an arm64 VM needs something that runs x86-64 programs. Parallels' Rosetta does, once the VM is set to it
# (`prlctl set VM --rosetta-linux on`). `linux.sh x86` says whether it is.
set -euo pipefail

die() {
  echo "error: $*" >&2
  exit 1
}

# The folder of a userland, with its /proc.
use() {
  root="/srv/libmpv/$1-$2"
  [[ -d "$root/pkg" ]] || die "no $root: linux.sh make $1 $2 PKG_TGZ comes first"
  mountpoint -q "$root/proc" || mount -t proc proc "$root/proc"
}

# take_package PKG_TGZ: into the folder's /pkg.
take_package() {
  rm -rf "$root/pkg"
  mkdir "$root/pkg"
  tar -xzf "$1" -C "$root/pkg"
}

inside() {
  chroot "$root" env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"
}

# What a program in the folder needs to open a window on the desktop somebody is signed in to, in `desktop`. gsd-media-keys
# has the session's environment, and /proc/1/root is the VM's own file system, seen from inside the folder.
find_desktop() {
  local pid pair runtime='' wayland=''
  pid="$(pgrep -f gsd-media-keys | head -n 1)" || die 'nobody is signed in to the VM; turn.sh sees to that'
  desktop=()
  while IFS= read -r -d '' pair; do
    case "$pair" in
      DISPLAY=*) desktop+=("$pair") ;;
      XAUTHORITY=*) desktop+=("XAUTHORITY=/proc/1/root${pair#*=}") ;;
      XDG_RUNTIME_DIR=*) runtime="${pair#*=}" ;;
      WAYLAND_DISPLAY=*) wayland="${pair#*=}" ;;
    esac
  done < "/proc/$pid/environ"
  [[ -S "$runtime/$wayland" ]] || die "no Wayland desktop at '$runtime/$wayland'"
  desktop+=("WAYLAND_DISPLAY=/proc/1/root$runtime/$wayland")
  ln -sfn /proc/1/root/tmp/.X11-unix "$root/tmp/.X11-unix"
}

[[ $EUID -eq 0 ]] || die 'only root can make and enter these folders'
step="${1:-}"
case "$step $#" in
  'make 4' | 'update 4' | 'check 3' | 'picture 3') [[ "$2 $3" =~ ^(jammy|noble)\ (arm64|amd64)$ ]] || die "not known: $2 $3" ;;
  'build 2') [[ "$2" =~ ^(arm64|amd64)$ ]] || die "not known: $2" ;;
  'remove 1' | 'x86 1') ;;
  *) die 'usage: linux.sh make|update|build|check|picture|x86|remove ... (see the top of this file)' ;;
esac

case "$step" in
  x86)
    grep -qs '^enabled' /proc/sys/fs/binfmt_misc/RosettaLinux || die 'the VM is not set to Rosetta'
    cat /proc/sys/fs/binfmt_misc/RosettaLinux
    ;;
  make)
    root="/srv/libmpv/$2-$3"
    # One that was never finished.
    if [[ -d "$root" && ! -d "$root/pkg" ]]; then
      while mountpoint -q "$root/proc"; do umount "$root/proc"; done
      rm -r --one-file-system "$root"
    fi
    [[ ! -e "$root" ]] || die "$root is there already"
    [[ -f "$4" ]] || die "no file '$4'"
    mirror=http://ports.ubuntu.com/ubuntu-ports
    [[ "$3" != amd64 ]] || mirror=http://archive.ubuntu.com/ubuntu
    command -v debootstrap > /dev/null || {
      apt-get update
      apt-get install -y --no-install-recommends debootstrap
      mkdir -p /srv/libmpv
      touch /srv/libmpv/debootstrap-is-ours
    }
    mkdir -p "$root"
    debootstrap --foreign --variant=minbase --components=main,universe --arch="$3" "$2" "$root" "$mirror"
    # Rosetta opens /proc/self/exe for each program, so /proc has to be there from the first one on. The second stage
    # takes it away and mounts it anew, with programs of the folder: it finds others below the one it takes.
    for _ in 1 2 3 4; do mount -t proc proc "$root/proc"; done
    chroot "$root" /bin/true || die "no program of $3 runs in $root"
    chroot "$root" /debootstrap/debootstrap --second-stage || { tail -n 30 "$root/debootstrap/debootstrap.log"; exit 1; }
    while mountpoint -q "$root/proc"; do umount "$root/proc"; done
    mount -t proc proc "$root/proc"
    printf "deb $mirror %s main universe\n" "$2" "$2-updates" "$2-security" > "$root/etc/apt/sources.list"
    cp --remove-destination -L /etc/resolv.conf "$root/etc/resolv.conf"
    # apt starts no services in there.
    printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"
    chmod 755 "$root/usr/sbin/policy-rc.d"
    take_package "$4"
    echo "$root is ready"
    ;;
  update)
    use "$2" "$3"
    take_package "$4"
    ;;
  build)
    use jammy "$2"
    log="/srv/libmpv/build-$2.log"
    # A unit of its own: a dropped connection to the VM can't end it. Called again, this waits for the one that runs.
    if ! systemctl is-active -q "libmpv-$2"; then
      : > "$log"
      systemd-run --quiet --collect --unit="libmpv-$2" -p StandardOutput="append:$log" -p StandardError="append:$log" \
        chroot "$root" env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root JOBS="${JOBS:-6}" \
        PACK_SOURCES="${PACK_SOURCES:-}" bash /pkg/tool/build_libmpv_linux.sh /out /work
    fi
    while systemctl is-active -q "libmpv-$2"; do sleep 3; done
    cat "$log"
    tail -n 1 "$log" | grep -q 'Now check it with' || die "the build stopped; its logs are in $root/work/log"
    ls -l "$root/out"
    ;;
  check)
    use "$2" "$3"
    if [[ "$2" == noble ]]; then
      inside apt-get update
      # What the app's packages depend on, and what the check itself uses.
      inside apt-get install -y --no-install-recommends binutils ca-certificates openssl python3 libasound2t64 libegl1 \
        libfontconfig1 libfreetype6 libfribidi0 libharfbuzz0b libpulse0 libstdc++6 libva-drm2 libva-wayland2 \
        libva-x11-2 libva2 libwayland-client0 libwayland-cursor0 libwayland-egl1 libx11-6 libxext6 libxfixes3 \
        libxkbcommon0 libxpresent1 libxrandr2 libxss1 zlib1g
      mkdir -p "$root/out"
      cp "/srv/libmpv/jammy-$3/out/"{libmpv.so.2,SHA256SUMS,BUILDINFO} "$root/out/"
    fi
    inside bash -c 'cd /out && sha256sum --check SHA256SUMS && bash /pkg/tool/check_libmpv_linux.sh /out/libmpv.so.2'
    ;;
  picture)
    use "$2" "$3"
    [[ -f "$root/out/libmpv.so.2" ]] || die "no library in $root/out: linux.sh check $2 $3 comes first"
    inside apt-get update
    inside apt-get install -y --no-install-recommends weston mutter dbus libgl1-mesa-dri
    find_desktop
    # Pictures of an earlier call would pass for this one's.
    rm -rf "$root/round"
    failed=
    for compositor in weston mutter; do
      inside "${desktop[@]}" bash /pkg/tool/vm/round.sh "$compositor" /out/libmpv.so.2 /pkg/film.mp4 "/round/$compositor" ||
        failed+=" $compositor"
    done
    ls "$root"/round/*/*.png || true
    [[ -z "$failed" ]] || die "no picture in:$failed; the logs are in $root/round"
    ;;
  remove)
    for proc in /srv/libmpv/*/proc; do
      while mountpoint -q "$proc"; do umount "$proc"; done
    done
    ! grep -q ' /srv/libmpv/' /proc/mounts || die 'something is still mounted below /srv/libmpv'
    [[ ! -e /srv/libmpv/debootstrap-is-ours ]] || apt-get purge -y debootstrap
    rm -r --one-file-system /srv/libmpv
    echo 'all gone'
    ;;
esac
